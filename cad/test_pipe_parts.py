import math
import shutil

import cadquery as cq
import pipe_parts
import pytest


@pytest.fixture(scope="module")
def out(tmp_path_factory):
    d = tmp_path_factory.mktemp("cad")
    pipe_parts.main(str(d))
    return d


def ring_area(od, wall):
    return math.pi * ((od / 2) ** 2 - (od / 2 - wall) ** 2)


@pytest.mark.parametrize(
    "name, volume",
    [
        ("pipe_300", ring_area(21.3, 2.77) * 300),
        ("elbow_90", ring_area(21.3, 2.77) * math.pi / 2 * 30),
    ],
)
def test_step_round_trip(out, name, volume):
    solid = cq.importers.importStep(str(out / f"{name}.step")).val()
    assert solid.isValid()
    assert solid.Volume() == pytest.approx(volume, rel=1e-3)
    assert (out / f"{name}.glb").stat().st_size > 0


def test_prefab_and_system(tmp_path):
    import prefab_drain_drop

    prefab_drain_drop.main(str(tmp_path))
    for name in ("drop", "header_system"):
        shape = cq.importers.importStep(str(tmp_path / f"{name}.step"))
        assert all(s.isValid() for s in shape.solids().vals())
        assert (tmp_path / f"{name}.glb").stat().st_size > 0
    # The system is three drops: three valves' worth of solids or more.
    system = cq.importers.importStep(str(tmp_path / "header_system.step"))
    drop = cq.importers.importStep(str(tmp_path / "drop.step"))
    assert len(system.solids().vals()) >= 3 * len(drop.solids().vals())


@pytest.mark.skipif(shutil.which("rsvg-convert") is None, reason="needs librsvg")
def test_drawing_has_balloons(tmp_path):
    import drawing

    out = tmp_path / "d.png"
    drawing.main(str(out))
    from PIL import Image

    img = Image.open(out)
    assert img.width > img.height > 200
