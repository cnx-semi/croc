#!/usr/bin/env python3
"""Give every bond pad a metal exit of at least 7 um, and more room to the IO
cell's active area, by moving it outward.

The vendor IO cell has a 3 um pad pin, a 4 um gap, and supply rails that start
7 um from its edge; the bond pad abuts the pin. The exit-length rule
(Pad.fR_*, recommended) wants the metal that leaves the pad to cover a strip 7 um
deep, and the pad-to-Activ rule (Pad.d1R, recommended) wants the pad opening
11.2 um from the cell's Activ, which is 8.1 um away. Moving each bond pad
outward by S um and filling the gap it leaves with metal on M2/M3/M4/TM1, the
width of the pad, makes the exit S + 3 um deep and the Activ distance 8.1 + S.
The vendor cell is not touched; the added metal is on the pad's own net, in
space outside the cell that nothing else uses.

The pad moves toward the seal ring, so the seal ring has to move out by at
least as much (SEAL_RING_SPACE in run_finishing.sh) or the mandatory
pad-to-seal-ring spacing (Pad.d, 7.5 um) is lost. The chip grows by 2 * S,
unless the OpenROAD die is made smaller by the same amount.

Usage: pad_exit_fix.py <in.gds> <out.gds> <shift_um> <die_w_um> <die_h_um> <chip_cell>
"""
import sys

import klayout.db as db

# (layer, datatype) of M2, M3, M4, TopMetal1
BRIDGE_LAYERS = ((10, 0), (30, 0), (50, 0), (126, 0))
BONDPAD_CELL = "bondpad5l_70x70"
# A pad further than this from the die edge is not part of a peripheral pad
# ring, and "outward" is not defined for it.
MAX_EDGE_DISTANCE_UM = 10.0


def main():
    if len(sys.argv) != 7:
        print(__doc__)
        sys.exit(1)
    inp, outp = sys.argv[1], sys.argv[2]
    shift_um = float(sys.argv[3])
    die_w_um, die_h_um = float(sys.argv[4]), float(sys.argv[5])
    chip = sys.argv[6]

    ly = db.Layout()
    ly.read(inp)
    top = ly.cell(chip)
    if top is None:
        raise SystemExit(f"[ERROR][KLayout] cell {chip} not found in {inp}")
    s = int(round(shift_um / ly.dbu))
    die_w = int(round(die_w_um / ly.dbu))
    die_h = int(round(die_h_um / ly.dbu))
    max_dist = int(round(MAX_EDGE_DISTANCE_UM / ly.dbu))
    layers = [ly.layer(*ld) for ld in BRIDGE_LAYERS]

    moved = {}
    for inst in list(top.each_inst()):
        if inst.cell.name != BONDPAD_CELL:
            continue
        b = inst.bbox()
        # distance of the pad's outer edge to each die edge
        dist = {"S": b.bottom, "N": die_h - b.top, "W": b.left, "E": die_w - b.right}
        side = min(dist, key=dist.get)
        if dist[side] > max_dist:
            raise SystemExit(
                f"[ERROR][KLayout] bond pad at ({b.left * ly.dbu:.3f}, "
                f"{b.bottom * ly.dbu:.3f}) um is {dist[side] * ly.dbu:.1f} um from the "
                f"nearest die edge; this step assumes a peripheral pad ring")
        if side == "N":
            move, gap = db.Trans(0, s), db.Box(b.left, b.bottom, b.right, b.bottom + s)
        elif side == "S":
            move, gap = db.Trans(0, -s), db.Box(b.left, b.top - s, b.right, b.top)
        elif side == "E":
            move, gap = db.Trans(s, 0), db.Box(b.left, b.bottom, b.left + s, b.top)
        else:
            move, gap = db.Trans(-s, 0), db.Box(b.right - s, b.bottom, b.right, b.top)
        inst.transform(move)
        for li in layers:
            top.shapes(li).insert(gap)
        moved[side] = moved.get(side, 0) + 1

    n = sum(moved.values())
    if n == 0:
        raise SystemExit(f"[ERROR][KLayout] no {BONDPAD_CELL} instance in {chip}")
    print(f"[INFO][KLayout] {n} bond pads moved outward by {shift_um} um "
          f"({', '.join(f'{k}: {v}' for k, v in sorted(moved.items()))}); "
          f"bridge metal on M2/M3/M4/TM1")
    ly.write(outp)


if __name__ == "__main__":
    main()
