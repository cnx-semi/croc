#!/bin/bash
# Copyright (c) 2026 ETH Zurich and University of Bologna.
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
#
# Authors:
# - Philippe Sauter <phsauter@iis.ee.ethz.ch>
# - Thomas Benz     <tbenz@iis.ee.ethz.ch>
#
# Environment setup for Croc SoC ASIC flow
# This file is sourced by all scripts to set up tool paths and PDK location

# Determine repository root
export CROC_ROOT="$(realpath "$(dirname "${BASH_SOURCE[0]}")")"
echo "[INFO][ENV] Croc root: $CROC_ROOT"


######################
# Project Settings
######################
export PROJ_NAME="${PROJ_NAME:-croc}"
export TOP_DESIGN="${TOP_DESIGN:-croc_chip}"
if [[ -z "${CROC_PDK:-}" ]]; then
    if [[ "${PDK:-}" == "sg13g2" || "${PDK:-}" == "sg13cmos5l" ]]; then
        echo "[WARNING][ENV] Ignoring PDK=$PDK. Use CROC_PDK to select the Croc PDK."
    fi
    export CROC_PDK="sg13cmos5l"
fi

# Explicit file basenames used by downstream scripts. Directory/source
# selection lives below; cell names and basenames stay spelled out here.
export PDK_STDCELL_LEF_FILE="sg13g2_stdcell.lef"
export PDK_STDCELL_GDS_FILE="sg13g2_stdcell.gds"
export PDK_STDCELL_LIB_TT_FILE="sg13g2_stdcell_typ_1p20V_25C.lib"
export PDK_STDCELL_LIB_FF_FILE="sg13g2_stdcell_fast_1p32V_m40C.lib"
export CROC_TECHNOLOGY_VIEW=""

# IHP PDK checkouts (KLayout DRC/LVS decks, filler macros, layer maps).
# IHP_PDK_ROOT selects a shared location holding ihp-sg13cmos5l/ and
# ihp-sg13g2/ side by side (the 5-layer PDK symlinks into its sibling
# ../ihp-sg13g2, so both must live in the same directory). Unset, the repo's
# own submodules are used. The design inputs (LEF, Liberty, GDS) are not read
# from here: they come from the pinned mirror in ihp13/pdk, see below.
if [[ -n "${IHP_PDK_ROOT:-}" ]]; then
    IHP_CMOS5L_DIR="$IHP_PDK_ROOT/ihp-sg13cmos5l"
    IHP_G2_DIR="$IHP_PDK_ROOT/ihp-sg13g2"
    if [[ ! -d "$IHP_CMOS5L_DIR" || ! -d "$IHP_G2_DIR" ]]; then
        echo "[ERROR][ENV] IHP_PDK_ROOT=$IHP_PDK_ROOT must contain ihp-sg13cmos5l/ and ihp-sg13g2/" >&2
        return 1 2>/dev/null || exit 1
    fi
else
    IHP_CMOS5L_DIR="$CROC_ROOT/ihp13/sg13cmos5l"
    IHP_G2_DIR="$CROC_ROOT/ihp13/sg13g2/ihp-sg13g2"
fi

export IHP_CMOS5L_DIR IHP_G2_DIR

case "$CROC_PDK" in
    sg13cmos5l)
        export IHP_PDK_DIR="$IHP_CMOS5L_DIR"
        export BENDER_PDK_ARGS="-D IHP_SG13CMOS5L=1"
        export PDK_TECH_LEF_FILE="sg13cmos5l_tech.lef"
        export PDK_IO_LEF_FILE="sg13cmos5l_io.lef"
        export PDK_IO_GDS_FILE="sg13cmos5l_io.gds"
        export PDK_IO_LIB_TT_FILE="sg13cmos5l_io_typ_1p2V_3p3V_25C.lib"
        export PDK_IO_LIB_FF_FILE="sg13cmos5l_io_fast_1p32V_3p6V_m40C.lib"
        export PDK_BONDPAD_LEF="bondpad5l_70x70.lef"
        export PDK_BONDPAD_GDS="bondpad5l_70x70.gds"
        export KLAYOUT_PATH="$IHP_PDK_DIR/libs.tech/klayout"
        # Slow corner: not in the public mirror, read from the PDK checkouts
        export PDK_LIB_SS_CELLS="$IHP_G2_DIR/libs.ref/sg13g2_stdcell/lib/sg13g2_stdcell_slow_1p08V_125C.lib"
        export PDK_LIB_SS_IOS="$IHP_CMOS5L_DIR/libs.ref/sg13cmos5l_io/lib/sg13cmos5l_io_slow_1p08V_3p0V_125C.lib"
        export PDK_DIR_LIB_SS_SRAMS="$IHP_G2_DIR/libs.ref/sg13g2_sram/lib"
        ;;
    sg13g2)
        export IHP_PDK_DIR="$IHP_G2_DIR"
        export BENDER_PDK_ARGS=""
        export PDK_TECH_LEF_FILE="sg13g2_tech.lef"
        export PDK_IO_LEF_FILE="sg13g2_io.lef"
        export PDK_IO_GDS_FILE="sg13g2_io.gds"
        export PDK_IO_LIB_TT_FILE="sg13g2_io_typ_1p2V_3p3V_25C.lib"
        export PDK_IO_LIB_FF_FILE="sg13g2_io_fast_1p32V_3p6V_m40C.lib"
        export PDK_BONDPAD_LEF="bondpad_70x70.lef"
        export PDK_BONDPAD_GDS="bondpad_70x70.gds"
        export KLAYOUT_PATH="$IHP_PDK_DIR/libs.tech/klayout"
        ;;
    *)
        echo "[ERROR][ENV] Unknown CROC_PDK '$CROC_PDK'" >&2
        return 1 2>/dev/null || exit 1
        ;;
esac


###################
# PDK Discovery
###################
# `technology/` is the active PDK directory. It contains Liberty, LEF,
# Verilog, and GDS files. Cockpit provides it on ETH systems; elsewhere,
# env.sh creates a link to ihp13/pdk.

PUBLIC_PDK_ROOT="$CROC_ROOT/ihp13/pdk"
if [[ "${CROC_SKIP_TECH_SETUP:-0}" != "1" ]]; then
    if ! "$CROC_ROOT/scripts/setup_technology.sh" --quiet; then
        return 1 2>/dev/null || exit 1
    fi
else
    echo "[INFO][ENV] Skipping technology setup"
fi

if [[ -e "${CROC_ROOT}/technology" || ( "${CROC_SKIP_TECH_SETUP:-0}" == "1" && -d "$PUBLIC_PDK_ROOT" ) ]]; then

    if [[ -e "${CROC_ROOT}/technology" ]]; then
        export PDK_ROOT="$CROC_ROOT/technology"
    else
        # Dry runs use the public mirror directly without creating technology/.
        export PDK_ROOT="$PUBLIC_PDK_ROOT"
    fi
    public_pdk_realpath="$(realpath -m "$PUBLIC_PDK_ROOT")"
    technology_realpath="$(realpath -m "$PDK_ROOT")"
    if [[ "$technology_realpath" == "$public_pdk_realpath" ]]; then
        export CROC_TECHNOLOGY_VIEW="public mirror"
    else
        export CROC_TECHNOLOGY_VIEW="local technology directory"
    fi

    export PDK_DIR_LEF_TECH="$PDK_ROOT/lef"
    export PDK_DIR_LEF_CELLS="$PDK_ROOT/lef"
    export PDK_DIR_LEF_SRAMS="$PDK_ROOT/lef"
    export PDK_DIR_LEF_IOS="$PDK_ROOT/lef"
    export PDK_DIR_LEF_BOND="$PDK_ROOT/lef"
    export PDK_DIR_LIB_CELLS="$PDK_ROOT/lib"
    export PDK_DIR_LIB_SRAMS="$PDK_ROOT/lib"
    export PDK_DIR_LIB_IOS="$PDK_ROOT/lib"
    export PDK_DIR_GDS_CELLS="$PDK_ROOT/gds"
    export PDK_DIR_GDS_SRAMS="$PDK_ROOT/gds"
    export PDK_DIR_GDS_IOS="$PDK_ROOT/gds"
    export PDK_DIR_GDS_BOND="$PDK_ROOT/gds"

else
    echo "[WARNING][ENV] PDK not found. Initialize cockpit or ensure ihp13/pdk exists"
    export PDK_ROOT=""  # Set to empty to avoid unbound variable error
    export KLAYOUT_PATH="" # Set to empty to avoid unbound variable error
fi

echo "[INFO][ENV] PDK root: $PDK_ROOT"
echo "[INFO][ENV] Croc PDK: $CROC_PDK"
echo "[INFO][ENV] Active technology view: ${CROC_TECHNOLOGY_VIEW:-<none>}"
echo "[INFO][ENV] IHP PDK checkout: $IHP_PDK_DIR"
echo "[INFO][ENV] KLayout path: $KLAYOUT_PATH"
echo "[INFO][ENV] Bender PDK args: ${BENDER_PDK_ARGS:-<none>}"
echo "[INFO][ENV] Tech LEF: $PDK_TECH_LEF_FILE"
echo "[INFO][ENV] IO LEF/GDS: $PDK_IO_LEF_FILE/$PDK_IO_GDS_FILE"
echo "[INFO][ENV] IO Liberty tt/ff: $PDK_IO_LIB_TT_FILE/$PDK_IO_LIB_FF_FILE"
echo "[INFO][ENV] Bondpad LEF/GDS: $PDK_BONDPAD_LEF/$PDK_BONDPAD_GDS"
export KLAYOUT_TECH="$CROC_PDK"
export PDK_LAYER_MAP_FILE="$KLAYOUT_PATH/tech/${CROC_PDK}.map"
