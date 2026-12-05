"""Pipe thread sizes and the rules for joining two ends.

Sizes are matched by diameter in mm. NPT (ASME B1.20.1) and BSP (ISO 228 / ISO 7, as on
DIN EN 10242 malleable fittings) share nominal sizes and are within half a millimetre of
each other, so geometry alone cannot tell them apart: the thread family has to come from
the part's data (its maker or its name), not from the model.
"""

from dataclasses import dataclass

# nominal: (NPT outside diameter mm, NPT threads per inch, BSP major diameter mm, BSP TPI)
SIZES = {
    "1/8": (10.287, 27, 9.728, 28),
    "1/4": (13.716, 18, 13.157, 19),
    "3/8": (17.145, 18, 16.662, 19),
    "1/2": (21.336, 14, 20.955, 14),
    "3/4": (26.670, 14, 26.441, 14),
    "1": (33.401, 11.5, 33.249, 11),
    "1-1/4": (42.164, 11.5, 41.910, 11),
    "1-1/2": (48.260, 11.5, 47.803, 11),
    "2": (60.325, 11.5, 59.614, 11),
    "2-1/2": (73.025, 8, 75.184, 11),
    "3": (88.900, 8, 87.884, 11),
}


# NPT effective thread length L2 (ASME B1.20.1), inches: how far a male end can sit inside
# a female one when made up tight. BSP (ISO 7) is close enough for the joint check.
ENGAGEMENT_IN = {
    "1/8": 0.2639,
    "1/4": 0.4018,
    "3/8": 0.4078,
    "1/2": 0.5337,
    "3/4": 0.5457,
    "1": 0.6828,
    "1-1/4": 0.7068,
    "1-1/2": 0.7235,
    "2": 0.7565,
    "2-1/2": 1.1375,
    "3": 1.2000,
}


def max_engagement_mm(size):
    return ENGAGEMENT_IN.get(size, 0.75) * 25.4


@dataclass(frozen=True)
class SizeMatch:
    nominal: str
    family: str  # "NPT" or "BSP"
    surface: (
        str  # "major" (thread outside diameter) or "minor" (root, as a tapped hole is often drawn)
    )
    error_mm: float


def _minor(major: float, tpi: float) -> float:
    pitch = 25.4 / tpi
    return major - 1.6 * pitch  # thread depth about 0.8 x pitch on each side


def match_diameter(d: float, family: str = "NPT", tol: float = 0.45, allow_minor: bool = False):
    """Nearest nominal size for a diameter, or None. Minor diameters only for holes."""
    best = None
    for nominal, (npt_od, npt_tpi, bsp_od, bsp_tpi) in SIZES.items():
        od, tpi = (npt_od, npt_tpi) if family == "NPT" else (bsp_od, bsp_tpi)
        cands = [("major", od)]
        if allow_minor:
            cands.append(("minor", _minor(od, tpi)))
        for surface, ref in cands:
            err = abs(d - ref)
            if err <= tol and (best is None or err < best.error_mm):
                best = SizeMatch(nominal, family, surface, round(err, 3))
    return best


@dataclass(frozen=True)
class Check:
    ok: bool
    reasons: tuple

    def __bool__(self):
        return self.ok


def can_join(a: dict, b: dict) -> Check:
    """Two ports join when the size and thread family match and one is male, one female.

    A port is a dict with at least: size, family, gender ("male" | "female").
    """
    reasons = []
    if a.get("size") != b.get("size"):
        reasons.append(f"size {a.get('size')} vs {b.get('size')}")
    if a.get("family") != b.get("family"):
        reasons.append(f"thread {a.get('family')} vs {b.get('family')}")
    genders = {a.get("gender"), b.get("gender")}
    if genders != {"male", "female"}:
        reasons.append(f"{a.get('gender')} into {b.get('gender')}")
    return Check(not reasons, tuple(reasons))
