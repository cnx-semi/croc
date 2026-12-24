#! /bin/bash
# Copyright 2026 ETH Zurich and University of Bologna.
# Solderpad Hardware License, Version 0.51, see LICENSE for details.
# SPDX-License-Identifier: SHL-0.51
#
# Authors:
# - Thomas Benz  <tbenz@iis.ee.ethz.ch>

# KLayout batch mode to create the sealring and metal fill

set -e  # Exit on error
set -u  # Error on undefined vars


DRYRUN=0
for arg in "$@"; do
    [[ "$arg" == -n || "$arg" == --dry-run ]] && DRYRUN=1
done

if [[ "$DRYRUN" -eq 1 ]]; then
    export CROC_SKIP_TECH_SETUP=1
fi

################
# Setup
################
# Source environment
source "../env.sh"


###############
# Technology
###############

# Gap between the OpenROAD die edge and the seal ring's outer edge, per side.
# 42 um puts the bond pad openings 7.7 um from the seal ring's active area; the
# mandatory pad-to-seal-ring rule (Pad.d) is 7.5 um.
SEAL_RING_BASE=42

# Optional: move every bond pad PAD_EXIT_SHIFT_UM outward (integer um) and
# bridge the gap with metal, which closes the recommended Pad.fR_* and Pad.d1R
# findings (scripts/pad_exit_fix.py, doc/DRC_SIGNOFF.md). 0 (default) leaves the
# pads where OpenROAD placed them. 4 is the least that works, 5 is used and
# verified. The seal ring moves out with the pads by default, so the chip
# grows by 2 * PAD_EXIT_SHIFT_UM unless the OpenROAD die is made smaller.
PAD_EXIT_SHIFT_UM="${PAD_EXIT_SHIFT_UM:-0}"
if [[ ! "$PAD_EXIT_SHIFT_UM" =~ ^[0-9]+$ ]]; then
    echo "[ERROR][KLayout] PAD_EXIT_SHIFT_UM must be a whole number of um, got '$PAD_EXIT_SHIFT_UM'" >&2
    exit 1
fi
if (( PAD_EXIT_SHIFT_UM > 0 && PAD_EXIT_SHIFT_UM < 4 )); then
    echo "[ERROR][KLayout] PAD_EXIT_SHIFT_UM=$PAD_EXIT_SHIFT_UM is too small: the exit metal is 3 um + shift and" \
         "Pad.fR_* wants 7 um (use 0 for off, or at least 4)" >&2
    exit 1
fi

# Seal ring gap. Default: base + pad shift, which keeps the pad-to-seal-ring
# spacing as it is without the shift. Set SEAL_RING_SPACE=65 with a shift of 5
# to also meet the recommended 25 um pad-to-seal-ring spacing (Pad.dR).
SEAL_RING_SPACE="${SEAL_RING_SPACE:-$(( SEAL_RING_BASE + PAD_EXIT_SHIFT_UM ))}"
if [[ ! "$SEAL_RING_SPACE" =~ ^[0-9]+$ ]]; then
    echo "[ERROR][KLayout] SEAL_RING_SPACE must be a whole number of um, got '$SEAL_RING_SPACE'" >&2
    exit 1
fi
if (( SEAL_RING_SPACE < SEAL_RING_BASE + PAD_EXIT_SHIFT_UM )); then
    echo "[ERROR][KLayout] SEAL_RING_SPACE=$SEAL_RING_SPACE leaves the bond pads closer than 7.5 um to the" \
         "seal ring (Pad.d, mandatory): need at least $(( SEAL_RING_BASE + PAD_EXIT_SHIFT_UM )) with" \
         "PAD_EXIT_SHIFT_UM=$PAD_EXIT_SHIFT_UM" >&2
    exit 1
fi

##############################
# Helper Functions (inline)
##############################

show_help() {
  cat <<EOF
Finishing (KLayout) Coordinator

Usage: ./run_finishing.sh [OPTIONS]

Options:
    --help, -h          Show this help message
    --dry-run, -n       Only print commands instead of executing
    --verbose, -v       Print commands while executing
    --gds               Convert DEF to GDS
    --seal              Create seal ring and merge it with GDS
    --fill-metal        Add metal filling to sealed GDS
    --fill-activ        Add activ filling to metal-filled GDS (takes a long time)
    --fill              Add metal and activ filling to sealed GDS (takes a long time)

Environment:
    PAD_EXIT_SHIFT_UM   Move the bond pads this many um outward and bridge the gap
                        with metal (default 0 = off). Closes the recommended
                        Pad.fR_* and Pad.d1R findings. The seal ring moves out
                        with the pads: the chip grows by 2x this value.
    SEAL_RING_SPACE     Die edge to seal ring gap in um (default 42 + shift)

Examples:
    # Convert DEF to GDS
    ./run_finishing.sh --gds

    # Convert DEF to GDS and add seal ring
    ./run_finishing.sh --gds --seal

    # Same, with the bond pad exit fix (2010 x 2010 um chip)
    PAD_EXIT_SHIFT_UM=5 ./run_finishing.sh --gds --seal

EOF
    exit 0
}


run_cmd() {
    if [ "$DRYRUN" = 1 ]; then
        printf '%s\n' "$1"
    else
        eval $1
    fi
}


supports_split_topmetal_fill() {
    grep -q "no_topmetal_1" "$KLAYOUT_PATH/tech/scripts/filler.py"
}


collect_def_to_gds_inputs() {
    lef_files="$(find "$PDK_DIR_LEF_TECH" -name "$PDK_TECH_LEF_FILE" -exec realpath {} \;) \
         $(find "$PDK_DIR_LEF_CELLS" -name "$PDK_STDCELL_LEF_FILE" -exec realpath {} \;) \
         $(find "$PDK_DIR_LEF_SRAMS" -name 'RM_IHPSG13*.lef' -exec realpath {} \;) \
         $(find "$PDK_DIR_LEF_IOS" -name "$PDK_IO_LEF_FILE" -exec realpath {} \;) \
         $(find "$PDK_DIR_LEF_BOND" -name "$PDK_BONDPAD_LEF" -exec realpath {} \;)"

    local required_gds_files=(
        "$PDK_DIR_GDS_CELLS/$PDK_STDCELL_GDS_FILE"
        "$PDK_DIR_GDS_SRAMS/RM_IHPSG13_1P_512x32_c2_bm_bist.gds"
        "$PDK_DIR_GDS_IOS/$PDK_IO_GDS_FILE"
        "$PDK_DIR_GDS_BOND/$PDK_BONDPAD_GDS"
    )

    gds_files="${required_gds_files[*]}"
    [[ "$DRYRUN" -eq 1 ]] && return 0

    local missing_gds=0
    for gds_file in "${required_gds_files[@]}"; do
        if [[ ! -f "$gds_file" ]]; then
            missing_gds=1
            break
        fi
    done

    if [[ "$missing_gds" -eq 1 && "$CROC_TECHNOLOGY_VIEW" == "public mirror" ]]; then
        echo "[INFO][KLayout] Downloading missing public PDK GDS"
        "$CROC_ROOT/scripts/download_gds.sh"
    fi

    for gds_file in "${required_gds_files[@]}"; do
        if [[ ! -f "$gds_file" ]]; then
            echo "[ERROR][KLayout] Missing required GDS: $gds_file" >&2
            exit 1
        fi
    done

    gds_files="$(find "$PDK_DIR_GDS_CELLS" -name "$PDK_STDCELL_GDS_FILE" -exec realpath {} \;) \
         $(find "$PDK_DIR_GDS_SRAMS" -name 'RM_IHPSG13*.gds' -exec realpath {} \;) \
         $(find "$PDK_DIR_GDS_IOS" -name "$PDK_IO_GDS_FILE" -exec realpath {} \;) \
         $(find "$PDK_DIR_GDS_BOND" -name "$PDK_BONDPAD_GDS" -exec realpath {} \;)"
}


def_to_gds() {
    collect_def_to_gds_inputs
    run_cmd "mkdir -p out"
    run_cmd "echo [INFO][KLayout] Running LEF/DEF to stream"
    run_cmd "klayout -nc -rx -zz \
        -rd gds_allow_empty=True \
        -rd design_name=\"$TOP_DESIGN\" \
        -rd in_def=\"../openroad/out/${PROJ_NAME}.def\" \
        -rd layer_map=\"$PDK_LAYER_MAP_FILE\" \
        -rd lef_files=\"$lef_files\" \
        -rd gds_files=\"$gds_files\" \
        -rd out_file=\"out/${PROJ_NAME}.gds.gz\" \
        -rm scripts/def2stream.py \
        > out/def2stream.log"
}


derive_seal_dimensions() {
    local die_um
    read -r -a die_um < <(grep DIEAREA "../openroad/out/${PROJ_NAME}.def" | grep -oE '[0-9]+' | tail -n 2 | xargs)

    die_width=$(( die_um[-2] / 1000 ))
    die_height=$(( die_um[-1] / 1000 ))
    seal_width=$(( die_width + 2 * SEAL_RING_SPACE ))
    seal_height=$(( die_height + 2 * SEAL_RING_SPACE ))
}

generate_seal_ring() {
    local width="$1"
    local height="$2"

    run_cmd "klayout -nc -rx -zz \
        -r scripts/generate_seal_ring.py \
        -rd width=$width  \
        -rd height=$height \
        -rd output=out/seal_ring.gds.gz \
        > out/gen_seal.log"
}

gen_seal_ring() {
    run_cmd "echo [INFO][KLayout] Creating seal ring"

    if [[ "$DRYRUN" -eq 1 ]]; then
        run_cmd 'die_um=($(grep DIEAREA ../openroad/out/${PROJ_NAME}.def | grep -oE "[0-9]+" | tail -n 2 | xargs))'
        run_cmd 'die_width=$(( die_um[-2] / 1000 ))'
        run_cmd 'die_height=$(( die_um[-1] / 1000 ))'
        run_cmd "seal_width=\$(( die_width + 2 * SEAL_RING_SPACE ))"
        run_cmd "seal_height=\$(( die_height + 2 * SEAL_RING_SPACE ))"
        run_cmd 'echo [INFO][KLayout] Read ../openroad/out/${PROJ_NAME}.def - die area: ${die_width} um x ${die_height} um'
        run_cmd 'echo [INFO][KLayout] Chip dimensions with seal: ${seal_width} um x ${seal_height} um'
        generate_seal_ring '$seal_width' '$seal_height'
        return
    fi

    derive_seal_dimensions
    run_cmd "echo [INFO][KLayout] Read ../openroad/out/${PROJ_NAME}.def - die area: ${die_width} um x ${die_height} um"
    run_cmd "echo [INFO][KLayout] Chip dimensions with seal: ${seal_width} um x ${seal_height} um"
    generate_seal_ring "$seal_width" "$seal_height"
}


pad_exit() {
    run_cmd "echo [INFO][KLayout] Moving bond pads outward by ${PAD_EXIT_SHIFT_UM} um"
    local die_w die_h
    if [[ "$DRYRUN" -eq 1 ]]; then
        die_w='$die_width'
        die_h='$die_height'
    else
        derive_seal_dimensions
        die_w="$die_width"
        die_h="$die_height"
    fi
    run_cmd "python3 scripts/pad_exit_fix.py \
        out/${PROJ_NAME}.gds.gz out/${PROJ_NAME}.padexit.gds.gz \
        $PAD_EXIT_SHIFT_UM $die_w $die_h $TOP_DESIGN \
        > out/pad_exit.log"
}


merge_seal_ring() {
    local chip_gds="out/${PROJ_NAME}.gds.gz"
    if [[ "$PAD_EXIT_SHIFT_UM" -gt 0 ]]; then
        pad_exit
        chip_gds="out/${PROJ_NAME}.padexit.gds.gz"
    fi
    run_cmd "echo [INFO][KLayout] Merging seal ring"
    run_cmd "klayout -nc -rx -zz \
        -rm scripts/merge_sealring.py \
        -rd chip_gds=${chip_gds} \
        -rd seal_gds=out/seal_ring.gds.gz \
        -rd dx_um=$SEAL_RING_SPACE \
        -rd dy_um=$SEAL_RING_SPACE \
        -rd top_name=${TOP_DESIGN}_sealed \
        -rd out_gds=out/${PROJ_NAME}.sealed.gds.gz \
        > out/merge_seal.log"
}


fill_metal() {
    run_cmd "echo [INFO][KLayout] Filling routing metals for $CROC_PDK"
    if [[ "$CROC_PDK" == "sg13cmos5l" ]]; then
        fill_flags="-rd no_activ"
    elif supports_split_topmetal_fill; then
        fill_flags="-rd no_topmetal_2 -rd no_activ"
    else
        fill_flags="-rd no_topmetal -rd no_activ"
    fi
    # PDK_ROOT/PDK: the filler macro builds its own path as
    # $PDK_ROOT/$PDK/libs.tech/klayout/tech/macros/..., the ETH cockpit
    # convention. env.sh's PDK_ROOT points at the flat public mirror instead
    # (ihp13/pdk, no libs.tech/), so it must be overridden here or this call
    # fails outside ETH systems. Both come from the active PDK checkout
    # (IHP_PDK_DIR from env.sh: the shared one if IHP_PDK_ROOT is set, else the
    # repo's submodule). See doc/DRC_SIGNOFF.md.
    run_cmd "PDK_ROOT=\"$(dirname "$IHP_PDK_DIR")\" PDK=\"$(basename "$IHP_PDK_DIR")\" klayout -n $KLAYOUT_TECH -zz \
        -r $KLAYOUT_PATH/tech/scripts/filler.py \
        -rd output_file=out/${PROJ_NAME}.metfilled.gds.gz \
        $fill_flags \
        out/${PROJ_NAME}.sealed.gds.gz \
        > out/merge_seal.log"
}


fill_activ() {
    run_cmd "echo [INFO][KLayout] Filling active layers for $CROC_PDK"
    if [[ "$CROC_PDK" == "sg13cmos5l" ]]; then
        fill_flags="-rd no_metal"
    elif supports_split_topmetal_fill; then
        fill_flags="-rd no_topmetal_2 -rd no_topmetal_1 -rd no_metal"
    else
        fill_flags="-rd no_topmetal -rd no_metal"
    fi
    # Same PDK_ROOT/PDK override as fill_metal() above.
    run_cmd "PDK_ROOT=\"$(dirname "$IHP_PDK_DIR")\" PDK=\"$(basename "$IHP_PDK_DIR")\" klayout -n $KLAYOUT_TECH -zz \
        -r $KLAYOUT_PATH/tech/scripts/filler.py \
        -rd output_file=out/${PROJ_NAME}.vendorfilled.gds.gz \
        $fill_flags \
        out/${PROJ_NAME}.metfilled.gds.gz"

    # Supplemental fill: the vendor filler above does exactly one grid-aligned
    # pass per layer, which leaves signoff-DRC density gaps in routing-dense
    # areas (IHP-Open-PDK issue #438, open upstream). This closes them with
    # additional offset passes on M1/M2/M3 -- the layers that actually need
    # it for this design -- so that out/${PROJ_NAME}.filled.gds.gz is already
    # the signoff-ready file with no extra step. Full writeup, verification,
    # and what's still NOT closeable this way: doc/DRC_SIGNOFF.md.
    run_cmd "echo [INFO][KLayout] Supplemental M1/M2/M3 fill -- closes vendor single-pass density gaps"
    run_cmd "python3 scripts/extra_metal_fill.py \
        out/${PROJ_NAME}.vendorfilled.gds.gz out/${PROJ_NAME}.filled.gds.gz 8,10,30"
}


####################
# Parse Arguments
####################

# default action if no argument is given
if [ $# -eq 0 ]; then
    show_help
    return 0
fi

# check for global arguments
for arg in "$@"; do
    [[ "$arg" == -v || "$arg" == --verbose ]] && set -x
    [[ "$arg" == -n || "$arg" == --dry-run ]] && DRYRUN=1
done

# parse arguments
while [[ $# -gt 0 ]]; do
    case "$1" in
        --help|-h)
            show_help
            ;;
        --verbose|-v)
            shift
            ;;
        --dry-run|-n)
            shift
            ;;
        # script-specific commands
        --gds)
            def_to_gds
            shift
            ;;
        --seal)
            gen_seal_ring
            merge_seal_ring
            shift
            ;;
        --fill-metal)
            fill_metal
            shift
            ;;
        --fill-activ)
            fill_activ
            shift
            ;;
        --fill)
            fill_metal
            fill_activ
            shift
            ;;
        # Error handling
        *)
            echo "[ERROR] Unknown option: $1 (use --help for usage)" >&2
            exit 1
            ;;
    esac
done
