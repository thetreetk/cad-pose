"""Joint check: two ports can be joined when size and thread match and the
genders pair up (male into female, or two plain ends such as press or weld)."""

from dataclasses import dataclass


@dataclass(frozen=True)
class Port:
    name: str
    size: str
    thread: str
    gender: str  # male | female | none


def problems(a: Port, b: Port) -> list[str]:
    """Every reason `a` cannot join `b`. Empty list means the joint is good."""
    found = []
    if a.size != b.size:
        found.append(f"size differs: {a.size} vs {b.size}")
    if a.thread != b.thread:
        found.append(f"thread differs: {a.thread} vs {b.thread}")
    pair = {a.gender, b.gender}
    if pair != {"male", "female"} and pair != {"none"}:
        found.append(f"genders do not pair: {a.gender} with {b.gender}")
    return found
