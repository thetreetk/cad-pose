"""A demo prefab and a demo system made from it.

- Prefab "drop": a tee on a header, a riser, a ball valve, a tail and an elbow.
- System "header": three copies of the drop on one header pipe, the way
  prefabs multiply and snap.

    python prefab_drain_drop.py OUT_DIR

Writes drop.step/.glb and header_system.step/.glb. Shapes are simplified
stand-ins, not any maker's real part. Units are millimetres, Z is up.
"""

import sys
from pathlib import Path

import cadquery as cq

from pipe_parts import elbow, pipe

OD, WALL = 21.3, 2.77  # 1/2 in. nominal pipe
BODY = OD + 8  # fitting body diameter
GALV = cq.Color(0.62, 0.64, 0.67)
BRASS = cq.Color(0.78, 0.63, 0.32)
LEVER = cq.Color(0.80, 0.15, 0.12)

TEE = 60.0  # tee run length; the branch is half of it
RISER, VALVE, TAIL, BEND = 220.0, 70.0, 100.0, 30.0
SPACING = 600.0  # drop spacing on the header


def along_x(x: float, z: float = 0.0) -> cq.Location:
    """Location turning a +Z part to run along +X, starting at (x, 0, z)."""
    return cq.Location((x, 0, z), (0, 1, 0), 90)


def tee() -> cq.Workplane:
    """Run along X centred on the origin, branch pointing down (-Z).

    The branch is a hair narrower than the run: two equal cylinders meet in a
    singular curve that does not survive a STEP round trip cleanly.
    """
    run = cq.Workplane("YZ").workplane(offset=-TEE / 2).circle(BODY / 2).extrude(TEE)
    branch = cq.Workplane("XY").circle(BODY / 2 - 0.5).extrude(-TEE / 2)
    bore = cq.Workplane("YZ").workplane(offset=-TEE / 2).circle(OD / 2 - WALL).extrude(TEE)
    bore_branch = cq.Workplane("XY").circle(OD / 2 - WALL - 0.5).extrude(-TEE / 2)
    return run.union(branch).cut(bore).cut(bore_branch)


def ball_valve() -> tuple[cq.Workplane, cq.Workplane]:
    """Body along Z from 0 to VALVE, and a lever on its side."""
    body = (
        cq.Workplane("XY")
        .polygon(6, OD + 14)
        .extrude(VALVE)
        .edges("|Z")
        .fillet(2)
        .faces(">Z")
        .workplane()
        .hole(OD - 2 * WALL)
    )
    stem = cq.Workplane("XZ").center(0, VALVE / 2).circle(5).extrude(-(OD / 2 + 16))
    handle = cq.Workplane("XY").box(90, 10, 4).translate((30, OD / 2 + 18, VALVE / 2))
    return body.union(stem), handle


def drop(name: str = "drop") -> cq.Assembly:
    """One prefab. Origin is the tee centre on the header line."""
    a = cq.Assembly(name=name)
    a.add(tee(), name="tee", color=GALV)
    z = -TEE / 2 - RISER
    a.add(pipe(RISER, OD, WALL), name="riser", color=GALV, loc=cq.Location((0, 0, z)))
    z -= VALVE
    body, handle = ball_valve()
    a.add(body, name="valve", color=BRASS, loc=cq.Location((0, 0, z)))
    a.add(handle, name="lever", color=LEVER, loc=cq.Location((0, 0, z)))
    z -= TAIL
    a.add(pipe(TAIL, OD, WALL), name="tail", color=GALV, loc=cq.Location((0, 0, z)))
    # The elbow's arc starts at x = BEND facing Z; shift it onto the tail's end.
    a.add(elbow(OD, WALL, BEND), name="elbow", color=GALV, loc=cq.Location((-BEND, 0, z)))
    return a


def header_system(count: int = 3) -> cq.Assembly:
    """`count` drops on one header: the prefab multiplied and snapped."""
    a = cq.Assembly(name="header_system")
    lead = 150.0
    x = 0.0
    a.add(pipe(lead, OD, WALL), name="lead_in", color=GALV, loc=along_x(x))
    x += lead
    for i in range(count):
        a.add(drop(f"drop_{i + 1}"), loc=cq.Location((x + TEE / 2, 0, 0)))
        x += TEE
        gap = SPACING - TEE if i < count - 1 else lead
        a.add(pipe(gap, OD, WALL), name=f"header_{i + 1}", color=GALV, loc=along_x(x))
        x += gap
    return a


def main(out_dir: str) -> None:
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    for name, assy in (("drop", drop()), ("header_system", header_system())):
        assy.export(str(out / f"{name}.step"))
        assy.export(str(out / f"{name}.glb"))
    print(f"wrote drop and header_system (STEP + GLB) to {out}")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: python prefab_drain_drop.py OUT_DIR")
    main(sys.argv[1])
