import math

import numpy as np

from cadpose_builder import balloons as bl


def test_balloons_follow_the_rules():
    fr = (0, 0, 160, 100)  # frame; W = 160
    lines = np.array(
        [[x, 50.0] for x in np.linspace(20, 140, 400)]
        + [[80.0, y] for y in np.linspace(20, 80, 200)]
    )
    cands = [
        (1, [[40, 50]], False),
        (2, [[42, 50], [70, 50]], False),
        (3, [[80, 30]], True),
        (4, [[120, 50]], False),
        (4, [[121, 50]], False),
    ]
    placed = bl.place_balloons(cands, fr, lines)
    assert [b["number"] for b in placed] == [1, 2, 3, 4]  # one balloon per number
    r = placed[0]["r"]
    for i, a in enumerate(placed):
        assert fr[0] < a["at"][0] < fr[2]
        assert fr[1] + bl.FOOTER_BAND_H * 100 + r <= a["at"][1] < fr[3]  # off the footer band
        assert np.min(np.hypot(*(lines - a["at"]).T)) >= (1 + bl.LINE_CLEAR_R) * r - 1e-9
        dx, dy = a["at"][0] - a["anchor"][0], a["at"][1] - a["anchor"][1]
        assert abs(dy) >= abs(dx) * math.tan(math.radians(59))  # steep: 60 degrees or more
        for b in placed[i + 1 :]:
            assert math.dist(a["at"], b["at"]) >= (2 + bl.BALLOON_GAP_R) * r
            assert math.dist(a["anchor"], b["anchor"]) >= bl.ARROW_APART_W * 160
            assert not bl._segments_cross(a["anchor"], a["at"], b["anchor"], b["at"])
    by = {b["number"]: b for b in placed}
    assert by[2]["anchor"] == [70, 50]  # slid along its part, away from 1's arrowhead
    assert by[1]["at"][1] > 50 and by[3]["hidden"]


def test_leader_avoids_another_part():
    placed = bl.place_balloons(
        [(5, [[80, 50]], False)],
        (0, 0, 160, 100),
        None,
        owner_at=lambda p: np.where(np.asarray(p)[:, 1] > 55, 6, -1),
    )
    assert placed[0]["at"][1] < 50  # part 6 sits above part 5, so 5's leader goes down


def test_part_that_fits_nowhere_goes_to_a_close_up():
    left_out = []
    # Model lines everywhere: no spot is clear of them.
    xs, ys = np.meshgrid(np.arange(0, 161, 1.0), np.arange(0, 101, 1.0))
    crowded = np.column_stack([xs.ravel(), ys.ravel()])
    assert (
        bl.place_balloons([(1, [[80, 50]], False)], (0, 0, 160, 100), crowded, left_out=left_out)
        == []
    )
    assert left_out == [1]


def test_frame_and_scale_bar():
    x0, y0, x1, y1 = bl.frame_rect((0, 0, 100, 20))
    assert (x1 - x0) / (y1 - y0) >= bl.STYLE["aspect"] - 1e-9
    assert y1 - y0 >= (20 + 2 * bl.BALLOON_ROOM_W * (x1 - x0)) / (1 - bl.FOOTER_BAND_H) - 1e-6
    assert bl.scale_bar(1.0) == (1, 25.4)
    assert bl.scale_bar(0.1, px_per_mm=4)[0] == 4
    assert bl._scale_text(0.5) == "1:2" and bl._scale_text(2) == "2:1"
