"""Balloon layout for 2D install drawings: the design book's "2D face" rules as numbers.

Pure layout on paper coordinates (mm, y up): given each numbered part's anchor points,
the picture frame and points along the model lines, place one balloon per part with a
short, steep leader that crosses nothing. No CAD kernel needed; numpy only.
"""

import math

import numpy as np

STYLE = {  # the design book's "2D face": shares of the picture's width W
    "pad_share": 0.18,  # frame pad, of the drawing's largest extent
    "aspect": 1.6,  # frame W : H
    "line_share": 1 / 1070,  # model lines
    "balloon_share": 0.016,  # balloon radius
    "balloon_line_share": 0.0012,
    "number_share": 0.015,  # bold number height
    "leader_share": 0.00083,  # leader width (1 pt at 1600 px)
    "arrow_share": 0.005,  # arrowhead length and width
    "reach_share": 0.15,  # balloon distance from its part
    "gap_share": 0.006,  # least space between balloons
    "note_share": 0.011,  # scale bar, dimensions and footer text
    "image_px": 1600,  # the picture's width in px, for the 40 px scale bar rule
    "scale_bar_min_mm": 10.6,
    "font": "Helvetica, Arial, sans-serif",
}


BALLOON_ROOM_W = (
    0.11  # least room above and below the drawing (a 60 deg leader of 0.10 W + its balloon)
)


def frame_rect(box, style=STYLE):
    """The picture's frame round the drawing: padded by a share of its largest extent, with
    at least BALLOON_ROOM_W of room above and below for balloons, the footer band
    (FOOTER_BAND_H) added at the bottom, at the frame's aspect. W (its width) sizes
    everything else."""
    w, h = box[2] - box[0], box[3] - box[1]
    pad = style["pad_share"] * max(w, h)
    fw, fh = w + 2 * pad, h + 2 * pad
    fh /= 1 - FOOTER_BAND_H
    for _ in range(40):
        fw = max(fw, fh * style["aspect"])
        fh = max(fh, fw / style["aspect"])
        need = (h + 2 * BALLOON_ROOM_W * fw) / (1 - FOOTER_BAND_H)
        if fh >= need - 1e-9:
            break
        fh = need
    band = FOOTER_BAND_H * fh
    cx, cy = (box[0] + box[2]) / 2, (box[1] + box[3]) / 2 - band / 2
    return (cx - fw / 2, cy - fh / 2, cx + fw / 2, cy + fh / 2)


def _segments_cross(p1, p2, q1, q2):
    def orient(a, b, c):
        return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])

    d1, d2 = orient(q1, q2, p1), orient(q1, q2, p2)
    d3, d4 = orient(p1, p2, q1), orient(p1, p2, q2)
    return (d1 > 0) != (d2 > 0) and (d3 > 0) != (d4 > 0)


def _circle_hits_box(c, r, box):
    nx, ny = min(max(c[0], box[0]), box[2]), min(max(c[1], box[1]), box[3])
    return math.hypot(c[0] - nx, c[1] - ny) < r


def _segment_hits_rect(p, q, rect):
    """Does segment p-q pass through rect (x0, y0, x1, y1)?"""
    x0, y0, x1, y1 = rect
    if max(p[0], q[0]) < x0 or min(p[0], q[0]) > x1 or max(p[1], q[1]) < y0 or min(p[1], q[1]) > y1:
        return False
    if x0 <= p[0] <= x1 and y0 <= p[1] <= y1 or x0 <= q[0] <= x1 and y0 <= q[1] <= y1:
        return True
    corners = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    return any(_segments_cross(p, q, corners[i], corners[(i + 1) % 4]) for i in range(4))


def _seg_point_dist(p, q, c):
    p, q, c = np.asarray(p, float), np.asarray(q, float), np.asarray(c, float)
    d = q - p
    t = 0.0 if not d.any() else float(np.clip(np.dot(c - p, d) / np.dot(d, d), 0, 1))
    return float(np.hypot(*(p + t * d - c)))


def _circle_hits_rect(c, r, rect):
    return _circle_hits_box(c, r, rect)


# The design book's balloon rules, as numbers:
TIERS = [  # (steepest-first angles from level, leader lengths as shares of W, strict line rules)
    ([90, 80, 100, 70, 110, 62, 118], [0.10, 0.12, 0.14, 0.16, 0.18], True),
    ([90, 80, 100, 70, 110, 62, 118], [0.20, 0.24], True),
]
# Close-ups only, when even a wider frame fits nothing: the soft rules bend (logged).
RELAXED = [
    ([90, 80, 100, 70, 110, 60, 120, 50, 130, 45, 135], [0.10, 0.14, 0.18, 0.22, 0.26, 0.30], True)
]
CLOSE_UP_PARTS = 4  # part instances per close-up at most


BALLOON_GAP_R = 1.2  # least space between two balloons, in balloon radii
LINE_CLEAR_R = 0.5  # least space between a balloon and a model line, in radii
FOOTER_BAND_H = 0.08  # bottom share of the frame kept for the footer
SCALE_CORNER = (0.22, 0.14)  # lower-left corner kept for the scale bar (shares of W, H)
ARROW_APART_W = 0.02  # least space between two arrowheads, of W
SMALL_PART_W = 0.0125  # on a whole-prefab sheet, parts smaller than this go to a close-up


def place_balloons(
    cands,
    frame_box,
    lines=None,
    style=STYLE,
    owner_at=None,
    left_out=None,
    tiers=None,
    line_owners=None,
):
    """Balloons for [(number, [anchor, ...best first], hidden)] inside the picture frame
    (x0, y0, x1, y1), all in paper mm, y up. For each part, left to right: the first anchor
    at least ARROW_APART_W from every earlier arrowhead, then the shortest, steepest spot
    (straight up first, 10 degree steps out to 60 degrees; above the part, then below;
    leader 0.10-0.18 W) that keeps: inside the frame, off the footer band and the scale-bar
    corner, BALLOON_GAP_R from other balloons, LINE_CLEAR_R from model lines (`lines`: points
    along them), not inside a part's outline, its leader crossing no other leader and passing
    through no balloon, and not running along a model line. Then longer leaders, then
    and every rule holds for every balloon. A part that fits nowhere is added to `left_out`
    (a list: the sheet sends it to a close-up); with left_out None it is parked above the
    frame as a last resort (close-up sheets only). `owner_at`
    (paper points -> part number under each, 0 equipment, -1 nothing) keeps a leader from
    crossing another numbered part on its way (strict tiers). `line_owners` (an array, the
    numbered parts round each line point, 0 for none) keeps a leader, once out of its own
    part, off every other part's lines."""
    fx0, fy0, fx1, fy1 = frame_box
    W, H = fx1 - fx0, fy1 - fy0
    R = style["balloon_share"] * W
    L = np.asarray(lines if lines is not None else np.zeros((0, 2)), float).reshape(-1, 2)
    keep_free = [
        (fx0, fy0, fx1, fy0 + FOOTER_BAND_H * H),
        (fx0, fy0, fx0 + SCALE_CORNER[0] * W, fy0 + SCALE_CORNER[1] * H),
    ]
    placed = []

    def near(c, d):
        return len(L) and float(np.min(np.hypot(*(L - c).T))) < d

    def enclosed(c):  # rays in 8 directions mostly hit lines: inside an outline (a strainer's Y)
        if not len(L):
            return False
        d = L - c
        hits = 0
        for k in range(8):
            u = np.array([math.cos(k * math.pi / 4), math.sin(k * math.pi / 4)])
            along, perp = d @ u, np.abs(d @ np.array([-u[1], u[0]]))
            hits += bool(
                np.any((along > R) & (along < 0.12 * W) & (perp < max(0.0025 * W, 0.3 * R)))
            )
        return hits >= 5

    def hugs_line(a, c):  # most of the leader lies on a model line
        if not len(L):
            return False
        S = a + (c - a) * np.linspace(0, 1, 24)[4:-3, None]
        lo, hi = S.min(0) - R, S.max(0) + R
        M = L[np.all((L >= lo) & (L <= hi), axis=1)]
        if not len(M):
            return False
        d = np.min(np.hypot(S[:, None, 0] - M[None, :, 0], S[:, None, 1] - M[None, :, 1]), axis=1)
        return float(np.mean(d < 0.25 * R)) > 0.3

    def ok(a, c, strict):
        if not (fx0 + 1.3 * R < c[0] < fx1 - 1.3 * R and fy0 + 1.3 * R < c[1] < fy1 - 1.3 * R):
            return False
        if any(_circle_hits_rect(c, R, rc) for rc in keep_free):
            return False
        for b in placed:
            if (
                min(
                    _seg_point_dist(b["anchor"], b["at"], a),
                    _seg_point_dist(b["anchor"], b["at"], c),
                    _seg_point_dist(a, c, b["anchor"]),
                    _seg_point_dist(a, c, b["at"]),
                )
                < ARROW_APART_W * W
            ):
                return False  # leaders closer than 0.02 W anywhere (tips, runs side by side)
            if math.dist(c, b["at"]) < (2 + BALLOON_GAP_R) * R:
                return False
            if _segments_cross(a, c, b["anchor"], b["at"]):
                return False
            if (
                _seg_point_dist(a, c, b["at"]) < 1.2 * R
                or _seg_point_dist(b["anchor"], b["at"], c) < 1.2 * R
            ):
                return False
        if near(c, (1 + LINE_CLEAR_R) * R):
            return False
        if not strict:
            return True
        if owner_at is not None and n_now[0] is not None:
            S = a + (c - a) * np.linspace(0, 1, 60)[1:, None]  # from right by the tip
            o = np.asarray(owner_at(S))
            left_own = np.flatnonzero(o != n_now[0])
            if np.any((o > 0) & (o != n_now[0])) or (
                len(left_own) and np.any(o[left_own[0] :] == n_now[0])
            ):
                return False  # leader through another part
            if line_owners is not None and len(L) and len(left_own):
                other_pts = others_lines(n_now[0])
                T = S[min(left_own[0] + 2, len(S) - 1) :]
                lo, hi = T.min(0) - R, T.max(0) + R
                other_pts = other_pts[np.all((other_pts >= lo) & (other_pts <= hi), axis=1)]
                if (
                    len(other_pts)
                    and np.min(
                        np.hypot(
                            T[:, None, 0] - other_pts[None, :, 0],
                            T[:, None, 1] - other_pts[None, :, 1],
                        )
                    )
                    < 0.25 * R
                ):
                    return False  # leader over another part's lines
        return not (enclosed(c) or hugs_line(a, c))

    def spot_for(a, tier):
        angles, lengths, strict = tier
        for side in (1, -1):  # above first
            for share in lengths:
                for deg in angles:
                    t = math.radians(deg)
                    c = a + share * W * np.array([math.cos(t), side * math.sin(t)])
                    if ok(a, c, strict):
                        return c
        return None

    n_now = [None]
    cache = {}

    def others_lines(n):
        if n not in cache:
            lo_ = np.asarray(line_owners)
            cache[n] = L[np.any((lo_ > 0) & (lo_ != n), axis=1)]
        return cache[n]

    seen = set()
    todo = []
    for n, pts, hidden in cands:
        if n not in seen and pts:
            seen.add(n)
            todo.append((n, [np.asarray(p, float) for p in pts], hidden))
    for n, pts, hidden in sorted(
        todo, key=lambda t: t[1][0][0]
    ):  # left to right keeps leaders apart
        n_now[0] = n
        apart = [
            p for p in pts if all(math.dist(p, b["anchor"]) >= ARROW_APART_W * W for b in placed)
        ]
        if not apart and left_out is None:
            apart = pts
        got = None
        for tier in tiers or TIERS:
            for a in apart[:8]:
                c = spot_for(a, tier)
                if c is not None:
                    got = (a, c)
                    break
            if got:
                break
        if got is None and left_out is not None:
            left_out.append(n)
            continue
        if got is None:  # close-up sheet, nothing fits: straight above, past the frame (it grows)
            a = apart[0]
            got = (
                a,
                np.array(
                    [a[0], fy1 + 2 * R + 2.4 * R * sum(1 for b in placed if b.get("outside"))]
                ),
            )
        placed.append(
            {
                "number": n,
                "anchor": [float(v) for v in got[0]],
                "at": [float(v) for v in got[1]],
                "r": R,
                "hidden": hidden,
                "outside": got[1][1] > fy1,
            }
        )
    return sorted(placed, key=lambda b: b["number"])


def scale_bar(factor, px_per_mm=None, style=STYLE):
    """(inches, paper mm) of the shortest whole-inch bar at least 40 px long (or
    scale_bar_min_mm when the pixel size is not known)."""
    least = 40 / px_per_mm if px_per_mm else style["scale_bar_min_mm"]
    n = 1
    while n * 25.4 * factor < least:
        n += 1
    return n, n * 25.4 * factor


STANDARD_SCALES = [10, 5, 4, 2, 1, 1 / 2, 1 / 4, 1 / 5, 1 / 10, 1 / 20, 1 / 25, 1 / 50]


def _scale_text(f):
    return f"{round(f)}:1" if f >= 1 else f"1:{round(1 / f)}"


# Drafting phantom lines: the neighbouring parts a close-up of a portion joins, drawn thin
# and gray up to reach_mm from the joint.
PHANTOM = {"colour": "#9a9aa0", "weight": 0.5, "reach_mm": 25.0}
