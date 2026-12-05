"""Join one part or prefab to another by their ports.

snap_transform(fixed, moving) gives the 4x4 transform that carries the moving port onto
the fixed one: same point, opposite directions (they face each other). Turning about the
pipe axis is free; `roll_deg` sets it. With `engagement_mm` the male end is pushed that far
into the female opening (thread make-up); 0 leaves the end faces touching.
"""

import math

from . import geom
from .threads import can_join, max_engagement_mm


def snap_transform(fixed, moving, roll_deg=0.0, engagement_mm=0.0):
    fd, md = geom.unit(fixed["direction"]), geom.unit(moving["direction"])
    rot = geom.rotation_between(md, geom.mul(fd, -1.0))
    if roll_deg:
        rot = geom.matmul(geom.axis_angle(fd, math.radians(roll_deg)), rot)
    p = geom.apply(rot, moving["point"])
    target = geom.add(fixed["point"], geom.mul(fd, -engagement_mm))
    return geom.matmul(geom.translation(geom.sub(target, p)), rot)


def place_port(port, m):
    """A port carried by transform m (as a new dict)."""
    out = dict(port)
    out["point"] = geom.apply(m, port["point"])
    out["direction"] = geom.unit(geom.apply_dir(m, port["direction"]))
    return out


def joined(a, b, tol_mm=0.5, tol_deg=1.0):
    """Are two placed ports joined? Returns (ok, reasons).

    They must face each other on one axis. A male end may sit inside the female one by
    up to the thread's make-up length (NPT L2, threads.max_engagement_mm) plus tol_mm;
    other pairs must touch within tol_mm.
    """
    reasons = []
    ad, bd = geom.unit(a["direction"]), geom.unit(b["direction"])
    c = geom.dot(ad, bd)
    ang = math.degrees(math.acos(max(-1.0, min(1.0, -c))))
    if ang > tol_deg:
        reasons.append(f"axes {ang:.1f} deg off")
    off_axis = geom.line_distance(b["point"], a["point"], ad)
    if off_axis > tol_mm:
        reasons.append(f"ends {off_axis:.2f} mm off axis")
    # how far b's end has gone past a's end face, into a (positive = overlap)
    overlap = -geom.dot(geom.sub(b["point"], a["point"]), ad)
    genders = {a.get("gender"), b.get("gender")}
    allowed = (
        max_engagement_mm(a.get("size") or b.get("size")) if genders == {"male", "female"} else 0.0
    ) + tol_mm
    if overlap < -tol_mm:
        reasons.append(f"ends {-overlap:.2f} mm apart")
    elif overlap > allowed:
        reasons.append(f"ends overlap {overlap:.2f} mm (more than the thread allows)")
    return (not reasons, reasons)


def snap(fixed, moving, **kw):
    """Check the thread rules, then the transform. Returns dict(ok, reasons, transform)."""
    chk = can_join(fixed, moving)
    m = snap_transform(fixed, moving, **kw)
    return {"ok": bool(chk), "reasons": list(chk.reasons), "transform": m}
