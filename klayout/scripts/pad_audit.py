#!/usr/bin/env python3
"""Measure the bond-pad rules straight from a GDS, without the DRC deck.

For every bond pad (dfpad 41/0 polygon) it reports, in um:
  exit depth   how far the metal that leaves the pad toward the chip interior
               stays continuous over the full width of the interface, per metal
               layer (Pad.fR_*: recommended >= 7.0)
  to Activ     smallest distance from the passivation opening to Activ outside
               the seal ring (Pad.d1R: recommended >= 11.2)
  to seal      smallest distance from the opening to the seal ring's Activ
               (Pad.d: mandatory >= 7.5; Pad.dR: recommended >= 25.0)
  gates        gate area under the opening (Pad.jR: none allowed)

The region definitions follow sg13cmos5l_maximal.drc / 6_9_pad.drc, the code is
independent of them. Distances are exact to 1 nm (bisection on KLayout's own
separation check, Euclidean metric as in the deck).

Usage: pad_audit.py <layout.gds[.gz]> [top_cell=croc_chip_sealed]
"""
import sys

import klayout.db as db

LAYERS = {
    "Activ": (1, 0), "GatPoly": (5, 0), "Passiv": (9, 0), "EdgeSeal": (39, 0),
    "dfpad": (41, 0), "Recog": (99, 0),
    "M1": (8, 0), "M2": (10, 0), "M3": (30, 0), "M4": (50, 0), "TM1": (126, 0),
}
METALS = ("M1", "M2", "M3", "M4", "TM1")
EXIT_REQ, D1R_REQ, D_REQ, DR_REQ = 7.0, 11.2, 7.5, 25.0
CAP_UM = 40.0          # distances are searched up to here
RING_UM = 330.0        # the pad ring zone, measured from the chip edge

path = sys.argv[1]
topname = sys.argv[2] if len(sys.argv) > 2 else "croc_chip_sealed"
ly = db.Layout()
ly.read(path)
top = ly.cell(topname)
if top is None:
    raise SystemExit(f"cell {topname} not found in {path}")
dbu = ly.dbu
U = lambda um: int(round(um / dbu))
chip = top.bbox()
W, H = chip.width(), chip.height()
li = {name: ly.layer(*ld) for name, ld in LAYERS.items()}


def shapes_in(name, box):
    """Merged flat region of one layer from all shapes touching the box."""
    return db.Region(db.RecursiveShapeIterator(ly, top, li[name], box)).merged()


def min_sep(a, b):
    """Smallest Euclidean distance (um) between two regions; None if either is
    empty, inf if farther apart than CAP_UM."""
    if a.is_empty() or b.is_empty():
        return None
    cap = U(CAP_UM)
    if a.separation_check(b, cap).is_empty():
        return float("inf")
    lo, hi = 0, cap                       # min distance is in [lo, hi)
    while hi - lo > 1:
        mid = (lo + hi) // 2
        if a.separation_check(b, mid).is_empty():
            lo = mid
        else:
            hi = mid
    return lo * dbu


# --- the pads: dfpad polygons in the ring zone ------------------------------
ring = U(RING_UM)
ring_boxes = [db.Box(0, 0, W, ring), db.Box(0, H - ring, W, H),
              db.Box(0, ring, ring, H - ring), db.Box(W - ring, ring, W, H - ring)]
pads = db.Region()
for b in ring_boxes:
    pads += shapes_in("dfpad", b)
pads.merge()
pad_polys = list(pads.each())

rows = []
for p in pad_polys:
    bb = p.bbox()
    cx, cy = (bb.left + bb.right) // 2, (bb.bottom + bb.top) // 2
    dist = {"S": cy, "N": H - cy, "W": cx, "E": W - cx}
    side = min(dist, key=dist.get)
    rot = {"S": 0, "W": 1, "N": 2, "E": 3}[side]      # canonical: interior is +y
    T = db.Trans(rot, False, 0, 0)

    win = bb.enlarged(U(CAP_UM + 5), U(CAP_UM + 5))
    pad_c = db.Region(p).transformed(T)
    pbb = pad_c.bbox()
    row = {"side": side, "x_um": bb.left * dbu, "y_um": bb.bottom * dbu,
           "size_um": (bb.width() * dbu, bb.height() * dbu)}

    # exit depth per metal, measured through the interior-facing edge
    for m in METALS:
        metal = shapes_in(m, win)
        hit = metal.interacting(db.Region(p))
        exit_c = (hit - db.Region(p)).transformed(T)
        band = exit_c & db.Region(db.Box(pbb.left, pbb.top, pbb.right, pbb.top + 1))
        if band.is_empty():
            row[m] = None                              # nothing leaves the pad here
            continue
        depth = float("inf")
        for seg in band.each():
            s = seg.bbox()
            strip = db.Region(db.Box(s.left, pbb.top, s.right, pbb.top + U(CAP_UM)))
            unc = strip - exit_c
            d = CAP_UM if unc.is_empty() else (unc.bbox().bottom - pbb.top) * dbu
            depth = min(depth, d)
        row[m] = depth

    opening = shapes_in("Passiv", win) & db.Region(p)
    activ = shapes_in("Activ", win)
    seal_marker = shapes_in("EdgeSeal", win)
    recog = shapes_in("Recog", win)
    row["to_activ"] = min_sep(opening, activ - seal_marker)
    row["to_seal"] = min_sep(opening, (activ & seal_marker) - recog)
    gate = shapes_in("GatPoly", win) & activ
    row["gate_um2"] = ((gate & opening).area()) * dbu * dbu
    rows.append(row)


# --- report ------------------------------------------------------------------
def fmt(v):
    return "  -  " if v is None else (" >40 " if v == float("inf") else f"{v:5.2f}")


per_side = ", ".join("%s: %d" % (s, sum(1 for r in rows if r["side"] == s)) for s in "SENW")
sizes = sorted({r["size_um"] for r in rows})
print(path)
print("chip %.0f x %.0f um, %d pads (%s), pad sizes %s" % (W * dbu, H * dbu, len(rows), per_side, sizes))
print()
print(f"{'':10s}{'M1':>6s}{'M2':>6s}{'M3':>6s}{'M4':>6s}{'TM1':>6s}  {'to Activ':>9s}{'to seal':>9s}{'gate um2':>10s}")
for stat, fn in (("min", min), ("max", max)):
    for side in "SENW":
        sel = [r for r in rows if r["side"] == side]
        cells = []
        for k in METALS + ("to_activ", "to_seal"):
            vals = [r[k] for r in sel if r[k] is not None]
            cells.append(fmt(fn(vals)) if vals else "  -  ")
        g = fn(r["gate_um2"] for r in sel)
        print(f"{stat + ' ' + side:10s}" + "".join(f"{c:>6s}" for c in cells[:5]) +
              f"  {cells[5]:>9s}{cells[6]:>9s}{g:10.2f}")
print()


def count(pred):
    return sum(1 for r in rows if pred(r))


print("pads failing each rule (of %d):" % len(rows))
for m in METALS:
    n = count(lambda r, m=m: r[m] is not None and r[m] < EXIT_REQ - 1e-9)
    present = count(lambda r, m=m: r[m] is not None)
    print(f"  Pad.fR_{m:<4s} (exit >= {EXIT_REQ}):  {n:3d}   [{present} pads have {m} leaving the pad]")
print(f"  Pad.d1R  (to Activ >= {D1R_REQ}): {count(lambda r: r['to_activ'] is not None and r['to_activ'] < D1R_REQ - 1e-9):3d}")
print(f"  Pad.d    (to seal  >= {D_REQ}):  {count(lambda r: r['to_seal'] is not None and r['to_seal'] < D_REQ - 1e-9):3d}   (mandatory)")
print(f"  Pad.dR   (to seal  >= {DR_REQ}): {count(lambda r: r['to_seal'] is not None and r['to_seal'] < DR_REQ - 1e-9):3d}")
print(f"  Pad.jR   (gate under opening):  {count(lambda r: r['gate_um2'] > 0):3d}")
worst = lambda k: min((r[k], r["side"], r["x_um"], r["y_um"]) for r in rows if r[k] is not None)
print()
print("tightest margins over all pads:")
for k, req, label in (("M2", EXIT_REQ, "exit M2"), ("M3", EXIT_REQ, "exit M3"), ("M4", EXIT_REQ, "exit M4"),
                      ("TM1", EXIT_REQ, "exit TM1"), ("to_activ", D1R_REQ, "to Activ"), ("to_seal", DR_REQ, "to seal ")):
    v = worst(k)
    print(f"  {label}: {v[0]:6.3f} um  (rule {req}, margin {v[0] - req:+.3f})  pad {v[1]} at ({v[2]:.1f}, {v[3]:.1f})")
