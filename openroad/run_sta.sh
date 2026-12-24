#!/usr/bin/env bash
# Copyright (c) 2026 ETH Zurich and University of Bologna.
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
#
# Signoff timing of the finished design: RC extraction from the detailed routes,
# then setup and hold at the slow, typical and fast corners.
#
# Usage: ./run_sta.sh [out/croc.odb [out/croc.sdc]]
# Results: openroad/sta/ (summary.txt, setup_*.rpt, hold_*.rpt, croc.spef)
# Exit status: 0 if setup and hold are met at every corner.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
source ../env.sh > /dev/null

export STA_ODB="${1:-out/${PROJ_NAME}.odb}"
export STA_SDC="${2:-${STA_ODB%.odb}.sdc}"
export STA_OUT=sta
export STA_RCX_RULES="$IHP_PDK_DIR/libs.tech/librelane/IHP_rcx_patterns.rules"
[[ "$CROC_PDK" == sg13cmos5l ]] || { echo "[ERROR][STA] Only CROC_PDK=sg13cmos5l is supported" >&2; exit 1; }

# The public mirror in ihp13/pdk has no slow-corner libraries, so all
# corners come from the PDK checkout. SRAM: the banks this design uses.
C="$IHP_G2_DIR/libs.ref/sg13g2_stdcell/lib/sg13g2_stdcell"
S="$IHP_G2_DIR/libs.ref/sg13g2_sram/lib/RM_IHPSG13_1P_512x32_c2_bm_bist"
I="$IHP_CMOS5L_DIR/libs.ref/sg13cmos5l_io/lib/sg13cmos5l_io"
export STA_LIBS_ss="$PDK_LIB_SS_CELLS ${S}_slow_1p08V_125C.lib $PDK_LIB_SS_IOS"
export STA_LIBS_tt="${C}_typ_1p20V_25C.lib ${S}_typ_1p20V_25C.lib ${I}_typ_1p2V_3p3V_25C.lib"
export STA_LIBS_ff="${C}_fast_1p32V_m40C.lib ${S}_fast_1p32V_m55C.lib ${I}_fast_1p32V_3p6V_m40C.lib"
for f in "$STA_ODB" "$STA_SDC" "$STA_RCX_RULES" $STA_LIBS_ss $STA_LIBS_tt $STA_LIBS_ff; do
    [[ -f "$f" ]] || { echo "[ERROR][STA] Missing input: $f" >&2; exit 1; }
done

mkdir -p "$STA_OUT"
openroad -no_init -exit scripts/signoff_sta.tcl > "$STA_OUT/sta.log" 2>&1 \
    || { tail -20 "$STA_OUT/sta.log" >&2; echo "[ERROR][STA] OpenROAD failed, see openroad/$STA_OUT/sta.log" >&2; exit 1; }
grep '^STA ' "$STA_OUT/sta.log" > "$STA_OUT/summary.txt"
cat "$STA_OUT/summary.txt"
grep -q '^STA done' "$STA_OUT/summary.txt" || { echo "[ERROR][STA] incomplete run" >&2; exit 1; }
# six lines (3 corners x setup, hold), all without violations
if [[ "$(grep -cE '^STA (ss|tt|ff) (setup|hold) .* violations=0$' "$STA_OUT/summary.txt")" -eq 6 ]]; then
    echo "[INFO][STA] PASSED: setup and hold met at ss, tt and ff with extracted RC"
else
    echo "[ERROR][STA] FAILED: timing violations, see openroad/$STA_OUT/" >&2
    exit 1
fi
