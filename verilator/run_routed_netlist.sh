#!/usr/bin/env bash
# Copyright (c) 2026 ETH Zurich and University of Bologna.
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
#
# Boot programs on the final routed netlist (openroad/out/croc.v), through the IO
# pads. Zero-delay: it checks function, run_sta.sh checks timing.
#
# Usage: ./run_routed_netlist.sh [program.hex ...]   (default: hello world, unit tests)
# Needs the programs from: make -C sw
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
source ../env.sh > /dev/null
[[ "$CROC_PDK" == sg13cmos5l ]] || { echo "[ERROR][SIM] Only CROC_PDK=sg13cmos5l is supported" >&2; exit 1; }
B=obj_dir_routed; mkdir -p "$B"
# Filler cells and bond pads have no function. Verilator does not take a chip input
# on an inout pin, so the input pad model gets an input pin in a local copy.
sed -E '/^ *sg13(g2|cmos5l)_fill_[0-9]+ .*\(\);$/d; /^ *bondpad5l_70x70 /d' "../openroad/out/${PROJ_NAME}.v" > "$B/routed.v"
sed -E '/^module sg13cmos5l_IOPadIn /,/^endmodule/s/inout pad;/input pad;/' \
    ../technology/verilog/sg13cmos5l_io.v > "$B/io.v"
./run_verilator.sh --flist-netlist > /dev/null
grep -v 'yosys/out/netlist_debug.v' croc_netlist_yosys.f > "$B/routed.f"
verilator -Wno-fatal -Wno-style -Wno-BLKANDNBLK -Wno-WIDTHEXPAND -Wno-WIDTHTRUNC -Wno-WIDTHCONCAT \
    -Wno-ASCRANGE --binary -j "${VERILATOR_JOBS:-4}" --timing --autoflush --unroll-count 1 --unroll-stmts 1 \
    --x-assign fast --x-initial fast -O3 --top tb_croc_soc --Mdir "$B" \
    -f "$B/routed.f" -f technology_netlist_yosys.f \
    "$B/io.v" \
    "$B/routed.v" ../rtl/test/croc_soc_routed_wrapper.sv > "$B/build.log" 2>&1 \
    || { grep -E '%Error' "$B/build.log" | head -20 >&2; echo "[ERROR][SIM] build failed, see verilator/$B/build.log" >&2; exit 1; }
if [[ $# -eq 0 ]]; then
    set -- ../sw/bin/helloworld.hex
    for hex in ../sw/bin/test/*.hex; do
        # test_idma waits forever on a chip without the optional iDMA
        if [[ "$hex" == */test_idma.hex ]] && grep -q "iDMAEnable *= *1.b0" ../rtl/croc_pkg.sv; then
            echo "SKIPPED test_idma.hex: iDMAEnable is 0 in rtl/croc_pkg.sv"; continue
        fi
        set -- "$@" "$hex"
    done
fi
fail=0
for hex in "$@"; do
    log="$B/$(basename "$hex" .hex).log"
    timeout "${SIM_TIMEOUT:-3600}" "$B/Vtb_croc_soc" "+binary=$hex" > "$log" 2>&1 || true
    if grep -q "\[JTAG\] Simulation finished: SUCCESS" "$log"; then echo "PASSED $(basename "$hex")"
    else echo "FAILED $(basename "$hex"), see verilator/$log"; fail=1; fi
done
exit "$fail"
