"""MMC drawing sheet as AutoLISP: a hidden-line front view of a prefab, written as data for
mmcsheet.lsp, so CADCraft (or AutoCAD/BricsCAD) draws the finished sheet.

    python lisp_sheet.py OUT_DIR
    cadcraft-cli run --metric --cmd 'appload {"path":"cad/mmcsheet.lsp"}' \
        --cmd 'appload {"path":"OUT_DIR/drop_sheet.lsp"}' --save sheet.dxf --export sheet.pdf

Writes OUT_DIR/drop_sheet.lsp (loads mmcsheet.lsp from the same folder and draws).
Front view looks along +Y: drawing right is model +X, drawing up is model +Z. Units mm.
"""

import datetime as dt
import sys
from itertools import pairwise
from pathlib import Path

import cadquery as cq
import numpy as np
from OCP.BRepAdaptor import BRepAdaptor_Curve
from OCP.GCPnts import GCPnts_QuasiUniformDeflection
from OCP.gp import gp_Ax2, gp_Dir, gp_Pnt
from OCP.HLRAlgo import HLRAlgo_Projector
from OCP.HLRBRep import HLRBRep_Algo, HLRBRep_HLRToShape
from OCP.TopAbs import TopAbs_EDGE
from OCP.TopExp import TopExp_Explorer
from OCP.TopoDS import TopoDS

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "builder"))
from cadpose_builder import balloons as bl

# Parts of the drop prefab, as one table row each: assembly names -> description.
PARTS = [
    (("tee",), "TEE 1/2 NPT (STAND-IN)"),
    (("riser",), "PIPE 1/2 SCH 40 X 220"),
    (("valve", "lever"), "BALL VALVE 1/2 NPT (STAND-IN)"),
    (("tail",), "PIPE 1/2 SCH 40 X 100"),
    (("elbow",), "ELBOW 90 1/2 (STAND-IN)"),
]


def hlr_segments(shape: cq.Shape, deflection: float = 0.2) -> list[tuple]:
    """Visible lines of the front view as 2D segments (x right, y up)."""
    algo = HLRBRep_Algo()
    algo.Add(shape.wrapped)
    # Viewer on -Y looking +Y: normal toward the viewer is -Y, x axis +X, so y is +Z.
    algo.Projector(
        HLRAlgo_Projector(gp_Ax2(gp_Pnt(0, 0, 0), gp_Dir(0, -1, 0), gp_Dir(1, 0, 0)))
    )
    algo.Update()
    algo.Hide()
    hlr = HLRBRep_HLRToShape(algo)
    segs = []
    for comp in (hlr.VCompound(), hlr.OutLineVCompound()):
        if comp is None or comp.IsNull():
            continue
        ex = TopExp_Explorer(comp, TopAbs_EDGE)
        while ex.More():
            curve = BRepAdaptor_Curve(TopoDS.Edge_s(ex.Current()))
            pts = GCPnts_QuasiUniformDeflection(curve, deflection)
            xy = [
                (pts.Value(i).X(), pts.Value(i).Y())
                for i in range(1, pts.NbPoints() + 1)
            ]
            segs += [(*a, *b) for a, b in pairwise(xy) if a != b]
            ex.Next()
    return segs


def part_shapes(assy: cq.Assembly) -> dict[str, cq.Shape]:
    """Each child's shape in assembly coordinates."""
    out = {}
    for child in assy.children:
        shapes = [
            s
            for o in child.obj.objects
            for s in ([o] if isinstance(o, cq.Shape) else [])
        ]
        out[child.name] = cq.Compound.makeCompound(shapes).moved(child.loc)
    return out


def anchors(shape: cq.Shape) -> list[list[float]]:
    """Arrow points on a part in view coordinates: its centre first, then along its long side."""
    bb = shape.BoundingBox()
    cx, cz = (bb.xmin + bb.xmax) / 2, (bb.zmin + bb.zmax) / 2
    pts = [[cx, cz]]
    if bb.zlen >= bb.xlen:
        pts += [[cx, bb.zmin + f * bb.zlen] for f in (0.3, 0.7, 0.15, 0.85)]
    else:
        pts += [[bb.xmin + f * bb.xlen, cz] for f in (0.3, 0.7, 0.15, 0.85)]
    return pts


def lisp_str(s: str) -> str:
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def num(v: float) -> str:
    return f"{v:.3f}".rstrip("0").rstrip(".")


def sheet_lisp(title: str, job: str) -> str:
    import prefab_drain_drop as p

    assy = p.drop()
    whole = assy.toCompound()
    segs = hlr_segments(whole)
    a = np.array(segs)
    box = (
        a[:, [0, 2]].min(),
        a[:, [1, 3]].min(),
        a[:, [0, 2]].max(),
        a[:, [1, 3]].max(),
    )
    tall = (box[3] - box[1]) > 1.6 * (box[2] - box[0])
    style = (
        dict(bl.STYLE, aspect=10 / 16) if tall else bl.STYLE
    )  # portrait for tall runs
    fx0, fy0, fx1, fy1 = bl.frame_rect(box, style)
    view_x1 = fx1
    # Room on the right for the parts table and title block (0.40 W of the final width).
    fx1 = fx0 + (fx1 - fx0) / 0.58
    W = fx1 - fx0

    shapes = part_shapes(assy)
    cands = []
    for n, (names, _) in enumerate(PARTS, 1):
        pts = anchors(cq.Compound.makeCompound([shapes[k] for k in names]))
        cands.append((n, pts, False))
    # Points every ~2 mm along every line, so balloons keep clear of long straight runs.
    line_pts = np.vstack(
        [
            np.linspace(
                sg[:2],
                sg[2:],
                max(2, int(np.hypot(sg[2] - sg[0], sg[3] - sg[1]) / 2) + 1),
            )
            for sg in a
        ]
    )
    # Balloons stay left of the table column.
    placed = bl.place_balloons(cands, (fx0, fy0, view_x1, fy1), line_pts, style=style)

    dims = [  # overall height on the right, offset of the elbow below
        (box[2], box[3], box[2], box[1], box[2] + 0.06 * W, (box[1] + box[3]) / 2),
        (box[0], box[1], box[2], box[1], (box[0] + box[2]) / 2, box[1] - 0.05 * W),
    ]

    out = [
        ";;; Generated by lisp_sheet.py - do not edit; re-run the generator.",
        ";;; Load mmcsheet.lsp first.",
        "(mmc-sheet (list",
        f"  (list 'frame {num(fx0)} {num(fy0)} {num(fx1)} {num(fy1)})",
        f"  (cons 'title {lisp_str(title)})",
        f"  (cons 'job {lisp_str(job)})",
        '  (cons \'scale "1:1 (MM)")',
        f"  (cons 'date {lisp_str(dt.datetime.now(dt.UTC).date().isoformat())})",
        "  (cons 'lines '(",
    ]
    out += ["    (" + " ".join(num(v) for v in s) + ")" for s in segs]
    out += ["  ))", "  (cons 'balloons '("]
    out += [
        f"    ({b['number']} {num(b['anchor'][0])} {num(b['anchor'][1])} "
        f"{num(b['at'][0])} {num(b['at'][1])})"
        for b in placed
    ]
    out += ["  ))", "  (cons 'parts '("]
    out += [f"    ({n} 1 {lisp_str(d)})" for n, (_, d) in enumerate(PARTS, 1)]
    out += ["  ))", "  (cons 'dims '("]
    out += ["    (" + " ".join(num(v) for v in d) + ")" for d in dims]
    out += ["  ))", "))", "(princ)"]
    return "\n".join(line for line in out if line != "") + "\n"


def main(out_dir: str) -> None:
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    text = sheet_lisp("DRAIN DROP PREFAB", "DEMO JOB - SHEET 1 OF 1")
    (out / "drop_sheet.lsp").write_text(text)
    print(f"wrote {out / 'drop_sheet.lsp'} ({text.count(chr(10))} lines)")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: python lisp_sheet.py OUT_DIR")
    main(sys.argv[1])
