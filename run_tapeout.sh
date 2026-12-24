#!/usr/bin/env bash
# Copyright (c) 2026 ETH Zurich and University of Bologna.
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
#
# From the routed design (openroad/out) to a checked GDS in tapeout/.
# Every check has to pass or nothing is packaged. See doc/TAPEOUT.md.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
ROOT="$PWD"

JOBS="${DRC_JOBS:-4}"
START=pnr
show_help() {
    cat <<'HELP'
Usage: ./run_tapeout.sh [--from STAGE] [--jobs N]

Stages, in order:
    pnr       check the OpenROAD logs and the routing DRC report
    sta       extracted-RC timing, setup and hold at ss/tt/ff
    gds       GDS, bond pad exits, seal ring, fill
    drc       full KLayout DRC, recommended rules and antenna included
    precheck  IHP's minimal pre-check DRC
    lvs       layout against netlist
    package   tapeout/: GDS, netlist, reports, checksums

    --from STAGE   resume there; earlier stages must already have passed
                   on the same layout
    --jobs N       DRC workers (default 4, about 7 GB of memory with 6)

Run yosys/run_synthesis.sh --synth and openroad/run_backend.sh --all first.
HELP
}
while [[ $# -gt 0 ]]; do
    case "$1" in
        --from) START="${2:?--from needs a stage}"; shift 2 ;;
        --jobs) JOBS="${2:?--jobs needs a number}"; shift 2 ;;
        -h|--help) show_help; exit 0 ;;
        *) echo "[ERROR][TAPEOUT] Unknown option: $1" >&2; exit 2 ;;
    esac
done
STAGES=(pnr sta gds drc precheck lvs package)
[[ " ${STAGES[*]} " == *" $START "* ]] || { echo "[ERROR][TAPEOUT] Unknown stage: $START" >&2; exit 2; }

source ./env.sh > /dev/null
# Bond pads 5 um outward, seal ring 65 um from the die: closes the recommended
# Pad.* rules. Chip 2046 x 2046 um. See doc/DRC_SIGNOFF.md.
export PAD_EXIT_SHIFT_UM="${PAD_EXIT_SHIFT_UM:-5}"
export SEAL_RING_SPACE="${SEAL_RING_SPACE:-65}"

GDS="klayout/out/${PROJ_NAME}.filled.gds.gz"
STATE="$ROOT/klayout/out/.tapeout"
LOGS="$ROOT/tapeout-logs"
mkdir -p "$STATE" "$LOGS"

say() { echo "$(date '+%F %T') [TAPEOUT] $*" | tee -a "$LOGS/status.txt"; }
die() { say "FAILED: $*"; exit 1; }

# What a stage's result depends on. A pass is recorded with this hash, so a
# result for another layout or database is never packaged.
input_hash() {
    case "$1" in
        pnr|sta|gds) sha256sum openroad/out/"$PROJ_NAME".{odb,def,sdc} | sha256sum ;;
        drc|precheck) sha256sum "$GDS" ;;
        lvs) sha256sum "$GDS" "openroad/out/$PROJ_NAME.odb" | sha256sum ;;
    esac | cut -d' ' -f1
}

do_pnr() {
    ! grep -H '\[ERROR' openroad/logs/*.log || return 1
    local rpt="openroad/reports/04_${PROJ_NAME}_route_drc.rpt"
    [[ -f "$rpt" && ! -s "$rpt" ]] || { echo "routing violations or no report: $rpt"; return 1; }
    [[ "$(grep -c 'All shapes on net V.. are connected' openroad/logs/05_finishing.log)" -eq 2 ]]
}
do_sta() { openroad/run_sta.sh; }
do_gds() {
    rm -f klayout/out/*.gds.gz
    ( cd klayout && ./run_finishing.sh --gds --seal --fill ) || return 1
    [[ -f "$GDS" ]] || return 1
    python3 klayout/scripts/pad_audit.py "$GDS" "${TOP_DESIGN}_sealed"
}
do_drc() {
    rm -rf klayout/drc-full
    # run_drc.py also returns non-zero for violations; the count decides
    ( cd klayout && ./run_drc.sh --full --jobs "$JOBS" ) || echo "run_drc.sh returned $?"
    ! grep -F " generated an exception:" klayout/drc-full/drc-coordinator.log || return 1
    python3 klayout/scripts/drc_summary.py klayout/drc-full
    grep -F "KLayout DRC Check Passed" klayout/drc-full/drc-coordinator.log
}
do_precheck() {
    local run="$ROOT/klayout/ihp-precheck-run"
    rm -rf "$run"; mkdir -p "$run"
    # flags as in IHP's Open-Silicon-MPW submission guidance
    python3 "$KLAYOUT_PATH/tech/drc/run_drc.py" --precheck_drc --no_offgrid --no_angle \
        --disable_extra_rules --no_recommended --mp="$JOBS" --density_thr="$JOBS" \
        --path="$ROOT/$GDS" --topcell="${TOP_DESIGN}_sealed" --run_dir="$run" \
        2>&1 | tee "$run/coordinator.log" || true
    ! grep -F " generated an exception:" "$run/coordinator.log" || return 1
    python3 klayout/scripts/drc_summary.py "$run"
    grep -F "KLayout DRC Check Passed" "$run/coordinator.log"
}
do_lvs() { ( cd klayout && ./run_lvs.sh ); }

do_package() {
    local out=tapeout s
    for s in pnr sta gds drc precheck lvs; do
        [[ "$(cat "$STATE/$s" 2>/dev/null)" == "$(input_hash "$s")" ]] \
            || { echo "stage '$s' has not passed on this layout"; return 1; }
    done
    rm -rf "$out"; mkdir -p "$out/reports"
    cp "$GDS" "$out/${TOP_DESIGN}_sealed.gds.gz"
    cp "klayout/lvs-run/${TOP_DESIGN}.schematic.cdl" "$out/${TOP_DESIGN}.cdl"
    cp "openroad/out/$PROJ_NAME.v" "$out/${TOP_DESIGN}.v"
    cp "openroad/out/$PROJ_NAME.sdc" openroad/sta/croc.spef "$out/"
    cp openroad/sta/summary.txt "$out/reports/sta-summary.txt"
    cp klayout/lvs-run/lvs-verdict.txt "$out/reports/"
    cp "$LOGS"/{gds,drc,precheck}.log "$LOGS/status.txt" "$out/reports/"
    python3 - "$GDS" "${TOP_DESIGN}_sealed" > "$out/MANIFEST.txt" <<'PY'
import sys
import klayout.db as db
ly = db.Layout(); ly.read(sys.argv[1])
top = [c.name for c in ly.top_cells()]
assert top == [sys.argv[2]], f"unexpected top cells {top}"
b = ly.top_cell().dbbox()
print(f"top cell:        {top[0]}\nchip size:       {b.width():.3f} x {b.height():.3f} um\ndatabase unit:   {ly.dbu} um")
PY
    {
        echo "process:         $CROC_PDK"
        echo "PDK commit:      $(git -C "$IHP_CMOS5L_DIR" rev-parse HEAD) (ihp-sg13cmos5l)"
        echo "                 $(git -C "$IHP_G2_DIR" rev-parse HEAD) (IHP-Open-PDK)"
        echo "design commit:   $(git rev-parse HEAD)$(git diff --quiet HEAD || echo ' + uncommitted changes')"
        echo "seal ring gap:   $SEAL_RING_SPACE um, pad shift $PAD_EXIT_SHIFT_UM um"
        echo "tools:           $(klayout -v), OpenROAD $(openroad -version | head -1)"
        echo "date:            $(date -I)"
    } >> "$out/MANIFEST.txt"
    ( cd "$out" && find . -type f ! -name SHA256SUMS | sort | xargs sha256sum > SHA256SUMS )
    cat "$out/MANIFEST.txt"
}

run=0
for s in "${STAGES[@]}"; do
    [[ "$s" == "$START" ]] && run=1
    [[ "$run" -eq 1 ]] || continue
    say "START  $s"
    t0=$SECONDS
    rm -f "$STATE/$s"
    # not "do_x || ...": bash ignores set -e inside a function called that way
    set +e; ( set -e; "do_$s" ) > "$LOGS/$s.log" 2>&1; rc=$?; set -e
    [[ "$rc" -eq 0 ]] || { tail -15 "$LOGS/$s.log"; die "$s, see tapeout-logs/$s.log"; }
    [[ "$s" == package ]] || input_hash "$s" > "$STATE/$s"
    say "PASSED $s ($(( (SECONDS - t0) / 60 )) min)"
done
say "READY  tapeout/${TOP_DESIGN}_sealed.gds.gz"
