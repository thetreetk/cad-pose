"""Builder core tests on synthetic shapes: no CAD kernel needed."""

import math

import pytest

from cadpose_builder import datum, geom, threads
from cadpose_builder.snap import joined, place_port, snap, snap_transform


def box(name, lo, hi):
    """A snapshot body: an axis-aligned box with six planar faces."""
    x0, y0, z0 = lo
    x1, y1, z1 = hi
    pos = [[x, y, z] for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]
    faces = []
    for axis, side, n in (
        (0, 0, [-1, 0, 0]),
        (0, 1, [1, 0, 0]),
        (1, 0, [0, -1, 0]),
        (1, 1, [0, 1, 0]),
        (2, 0, [0, 0, -1]),
        (2, 1, [0, 0, 1]),
    ):
        quad = [c for c in range(8) if ((c >> (2 - axis)) & 1) == side]
        faces.append(
            {
                "name": f"F:{axis}{side}",
                "surface": {"type": "plane", "point": pos[quad[0]], "normal": n},
                "triangles": [[quad[0], quad[1], quad[3]], [quad[0], quad[3], quad[2]]],
            }
        )
    return {"name": name, "positions": pos, "faces": faces}


def test_thread_sizes():
    assert threads.match_diameter(26.67).nominal == "3/4"
    assert threads.match_diameter(21.336).nominal == "1/2"
    assert threads.match_diameter(26.441, "BSP").nominal == "3/4"
    assert threads.match_diameter(30.0) is None
    male = {"size": "3/4", "family": "NPT", "gender": "male"}
    assert threads.can_join(male, dict(male, gender="female"))
    bad = threads.can_join(male, dict(male, family="BSP"))
    assert not bad and len(bad.reasons) == 2


def test_tapped_hole_matches_on_minor_diameter():
    minor = threads._minor(21.336, 14)
    assert threads.match_diameter(minor) is None
    hit = threads.match_diameter(minor, allow_minor=True)
    assert hit.nominal == "1/2" and hit.surface == "minor"


def test_joint_allows_thread_engagement():
    f = {"point": [0, 0, 0], "direction": [0, 0, 1], "gender": "female", "size": "1/2"}
    m = {"point": [0, 0, -8], "direction": [0, 0, -1], "gender": "male", "size": "1/2"}
    assert joined(f, m)[0]  # 8 mm of make-up is inside NPT L2 for 1/2 in.
    assert not joined(f, dict(m, point=[0, 0, -20]))[0]
    assert "apart" in joined(f, dict(m, point=[0, 0, 3]))[1][0]
    assert not joined(dict(f, gender="male"), m)[0]  # male-male must touch, not overlap
    assert any("off axis" in r for r in joined(f, dict(m, point=[2, 0, -8]))[1])


def test_snap_brings_ports_face_to_face():
    fixed = {
        "point": [100, 0, 0],
        "direction": [1, 0, 0],
        "size": "1/2",
        "family": "NPT",
        "gender": "female",
    }
    moving = {
        "point": [0, 0, 50],
        "direction": [0, 0, 1],
        "size": "1/2",
        "family": "NPT",
        "gender": "male",
    }
    out = snap(fixed, moving)
    assert out["ok"] and out["reasons"] == []
    placed = place_port(moving, out["transform"])
    assert placed["point"] == pytest.approx([100, 0, 0], abs=1e-9)
    assert placed["direction"] == pytest.approx([-1, 0, 0], abs=1e-9)
    assert joined(fixed, placed)[0]
    # With thread make-up the male end goes in, and the joint still checks out.
    deep = place_port(moving, snap_transform(fixed, moving, engagement_mm=10))
    assert deep["point"][0] == pytest.approx(90)
    assert joined(fixed, deep)[0]


def test_snap_reports_thread_problems_but_still_places():
    a = {"point": [0, 0, 0], "direction": [0, 0, 1], "size": "1/2", "family": "NPT"}
    b = dict(a, size="3/4")
    out = snap(dict(a, gender="female"), dict(b, gender="female"))
    assert not out["ok"] and len(out["reasons"]) == 2
    assert len(out["transform"]) == 4


def test_rotation_between_opposite_vectors():
    m = geom.rotation_between([0, 0, 1], [0, 0, -1])
    assert geom.apply_dir(m, [0, 0, 1]) == pytest.approx([0, 0, -1], abs=1e-12)
    m = geom.axis_angle([0, 0, 1], math.pi / 2)
    assert geom.apply_dir(m, [1, 0, 0]) == pytest.approx([0, 1, 0], abs=1e-12)


def test_four_feet_are_one_footprint_and_ground_transform():
    body = [box("frame", (0, 0, 50), (400, 300, 60))]
    for i, (x, y) in enumerate(((0, 0), (380, 0), (0, 280), (380, 280))):
        body.append(box(f"foot{i}", (x, y, 0), (x + 20, y + 20, 50)))
    sup = datum.support_faces({"bodies": body})
    top = sup[0]
    assert top["kind"] == "flat" and top["label"] == "top"  # 400 x 300 top beats 4 feet
    bottom = next(s for s in sup if s["label"] == "bottom")
    assert len(bottom["faces"]) == 4 and bottom["area_mm2"] == pytest.approx(4 * 400)
    # Stand it on its top (upside down): that face must land on z = 0.
    m = datum.ground_transform(top)
    zs = [geom.apply(m, p)[2] for b in body for p in b["positions"]]
    assert min(zs) == pytest.approx(0, abs=1e-6)
    assert geom.apply_dir(m, top["normal"])[2] == pytest.approx(-1)


def test_rolling_face_needs_a_stop():
    rolling = {
        "id": "S1",
        "kind": "rolling",
        "normal": [0, 0, -1],
        "offset_mm": 0,
        "area_mm2": 1,
        "faces": [],
        "label": "round side (rolls)",
    }
    with pytest.raises(ValueError, match="stop"):
        datum.floor_datum(rolling)
    assert datum.floor_datum(rolling, stop="saddle")["up"] == [0, 0, 1]
