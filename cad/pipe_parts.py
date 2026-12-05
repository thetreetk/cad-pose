"""Simple pipe parts made with CadQuery, saved as STEP (for CAD) and GLB (for the 3D view).

    python pipe_parts.py OUT_DIR

Sizes are plain millimetres. Real parts should come from the maker's own CAD;
these are stand-ins for testing the pipeline end to end.
"""

import sys
from pathlib import Path

import cadquery as cq


def pipe(length: float, od: float, wall: float) -> cq.Workplane:
    """Straight pipe along +Z."""
    return cq.Workplane("XY").circle(od / 2).circle(od / 2 - wall).extrude(length)


def elbow(od: float, wall: float, bend_radius: float, angle: float = 90.0) -> cq.Workplane:
    """Bent pipe: a ring swept around an arc in the XZ plane."""
    ring = (
        cq.Workplane("XY")
        .moveTo(bend_radius, 0)
        .circle(od / 2)
        .circle(od / 2 - wall)
    )
    return ring.revolve(angle, (0, 0, 0), (0, 1, 0))  # axis: the workplane's Y axis


def save(shape: cq.Workplane, out: Path, name: str) -> None:
    cq.exporters.export(shape, str(out / f"{name}.step"))
    assy = cq.Assembly(shape, name=name, color=cq.Color(0.62, 0.64, 0.67))
    assy.export(str(out / f"{name}.glb"))


def main(out_dir: str) -> None:
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    save(pipe(length=300, od=21.3, wall=2.77), out, "pipe_300")
    save(elbow(od=21.3, wall=2.77, bend_radius=30), out, "elbow_90")
    print(f"wrote STEP and GLB files to {out}")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: python pipe_parts.py OUT_DIR")
    main(sys.argv[1])
