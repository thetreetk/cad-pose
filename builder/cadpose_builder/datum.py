"""Floor datum: which face a part stands on (pick the ground-facing face).

On import the builder lists the faces a prefab could stand on ("5 faces, which one?"):
flat faces on the outside of the part, with level faces in the same plane merged into one
footprint (four feet are one choice). A curved face it could rest on (a tank shell, a
pipe) is listed as "rolling": it needs a stop (saddle, cradle or chocks) before it counts.
No tip-over check: a light part may hang on its own.

Input is a mesh snapshot: {"bodies": [{"name", "positions": [[x, y, z]...], "faces":
[{"name", "surface": {"type": "plane", "point", "normal"} | {"type": "cylinder",
"origin", "axis", "radius"}, "triangles": [[i, j, k]...]}]}]}, units mm, Z up.

The choice is saved as a transform only (the geometry never changes): `up` is the
opposite of the chosen face's normal, and `ground_transform` turns the part so that face
lies on the floor (z = 0, Z up). Heading (north) is per job site, set on placement.
"""

import math

from . import geom


def _tri_area(pos, t):
    a, b, c = pos[t[0]], pos[t[1]], pos[t[2]]
    return 0.5 * geom.norm(geom.cross(geom.sub(b, a), geom.sub(c, a)))


def _all_points(snapshot):
    return [p for b in snapshot["bodies"] for p in b["positions"]]


def support_faces(snapshot, tol_mm=0.5, min_area_mm2=1.0, roll_samples=24):
    """Faces the whole prefab could stand on, biggest footprint first.

    Returns [{"id": "S1", "kind": "flat"|"rolling", "normal": down direction (outward
    normal of the face), "offset_mm", "area_mm2", "faces": [body:face...], "label"}].
    """
    pts = _all_points(snapshot)
    if not pts:
        return []
    cache = {}

    def extent(d):
        """Furthest reach of the whole prefab along d (cached: many faces share directions)."""
        key = (round(d[0], 4), round(d[1], 4), round(d[2], 4))
        if key not in cache:
            cache[key] = max(p[0] * d[0] + p[1] * d[1] + p[2] * d[2] for p in pts)
        return cache[key]

    groups = {}
    rolling = []
    for body in snapshot["bodies"]:
        pos = body["positions"]
        for f in body["faces"]:
            s = f["surface"]
            tris = f.get("triangles", [])
            if not tris:
                continue
            if s.get("type") == "plane":
                n = geom.unit(s["normal"])
                d = geom.dot(s["point"], n)
                if extent(n) > d + tol_mm:
                    continue  # something sticks out past this face: not on the outside
                key = (round(n[0], 3), round(n[1], 3), round(n[2], 3), round(d / max(tol_mm, 1e-6)))
                g = groups.setdefault(
                    key, {"normal": n, "offset_mm": d, "area_mm2": 0.0, "faces": []}
                )
                g["area_mm2"] += sum(_tri_area(pos, t) for t in tris)
                g["faces"].append(f"{body['name']}:{f['name']}")
            elif s.get("type") == "cylinder":
                a = geom.unit(s["axis"])
                helper = [1.0, 0.0, 0.0] if abs(a[0]) < 0.9 else [0.0, 1.0, 0.0]
                u = geom.unit(geom.cross(a, helper))
                v = geom.cross(a, u)
                fverts = [pos[i] for t in tris for i in t]
                touching = []
                for k in range(roll_samples):
                    ang = 2 * math.pi * k / roll_samples
                    dvec = geom.add(geom.mul(u, math.cos(ang)), geom.mul(v, math.sin(ang)))
                    if max(geom.dot(p, dvec) for p in fverts) >= extent(dvec) - tol_mm:
                        touching.append(dvec)
                if len(touching) >= 2:  # it can roll across at least two neighbouring directions
                    down = (
                        geom.unit([sum(t[i] for t in touching) for i in range(3)])
                        if len(touching) < roll_samples
                        else touching[0]
                    )
                    rolling.append(
                        {
                            "normal": down,
                            "offset_mm": extent(down),
                            "area_mm2": sum(_tri_area(pos, t) for t in tris),
                            "axis": a,
                            "faces": [f"{body['name']}:{f['name']}"],
                        }
                    )
    flats = [g for g in groups.values() if g["area_mm2"] >= min_area_mm2]
    flats.sort(key=lambda g: -g["area_mm2"])
    out = []
    for g in flats:
        out.append({"kind": "flat", **g})
    for r in sorted(rolling, key=lambda r: -r["area_mm2"]):
        out.append({"kind": "rolling", **r})
    for i, c in enumerate(out, start=1):
        c["id"] = f"S{i}"
        c["normal"] = [round(x, 6) for x in c["normal"]]
        c["area_mm2"] = round(c["area_mm2"], 1)
        c["offset_mm"] = round(c["offset_mm"], 3)
        c["label"] = _label(c["normal"]) if c["kind"] == "flat" else "round side (rolls)"
    return out


def _label(n):
    """Plain words for a face direction in the CAD frame (Z up, -Y front)."""
    words = {
        (0, 0, -1): "bottom",
        (0, 0, 1): "top",
        (0, -1, 0): "front",
        (0, 1, 0): "back",
        (-1, 0, 0): "left",
        (1, 0, 0): "right",
    }
    best = max(words, key=lambda w: geom.dot(list(w), n))
    return words[best] if geom.dot(list(best), n) > 0.98 else f"slanted, mostly {words[best]}"


def ground_transform(support):
    """Turn the part so this support faces down (-Z) and sits on z = 0."""
    rot = geom.rotation_between(support["normal"], [0.0, 0.0, -1.0])
    # after turning, the support plane is at z = -offset
    return geom.matmul(geom.translation([0.0, 0.0, support["offset_mm"]]), rot)


STOPS = ("saddle", "cradle", "chocks")


def floor_datum(support, stop=None, front=None):
    """The datum fields for a chosen support face."""
    if support["kind"] == "rolling" and stop not in STOPS:
        raise ValueError(
            f"{support['id']} is a rolling face: give a stop ({', '.join(STOPS)}); "
            "it can't just roll away"
        )
    up = [-x for x in support["normal"]]
    return {
        "up": up,
        "floor": {
            k: support[k]
            for k in ("id", "kind", "normal", "offset_mm", "area_mm2", "faces", "label")
        },
        "stop": stop,
        "ground_transform": ground_transform(support),
        **({"front": [float(x) for x in front]} if front else {}),
    }
