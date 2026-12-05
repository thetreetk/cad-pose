"""Price math. Pure functions: no database, no I/O, easy to test.

Sell price of a part is cost * (1 + markup), markup set per category.
Rounding happens once per line, then lines add up.
"""

from dataclasses import dataclass, field
from decimal import Decimal

from .money import cents, dec


@dataclass(frozen=True)
class Line:
    sku: str
    name: str
    category: str
    qty: Decimal
    cost: Decimal


@dataclass
class Priced:
    lines: list[dict] = field(default_factory=list)
    parts: Decimal = Decimal("0")
    labor: Decimal = Decimal("0")

    @property
    def total(self) -> Decimal:
        return self.parts + self.labor

    def as_dict(self) -> dict:
        return {
            "lines": self.lines,
            "parts": str(self.parts),
            "labor": str(self.labor),
            "total": str(self.total),
        }


def unit_sell(cost: Decimal, markup: Decimal) -> Decimal:
    if markup < 0:
        raise ValueError("markup cannot be negative")
    return cents(cost * (1 + markup))


def price(
    lines: list[Line],
    markups: dict[str, Decimal],
    labor_hours: Decimal = Decimal("0"),
    labor_rate: Decimal = Decimal("0"),
) -> Priced:
    out = Priced()
    for line in lines:
        each = unit_sell(line.cost, markups.get(line.category, Decimal("0")))
        amount = cents(each * line.qty)
        out.lines.append(
            {
                "sku": line.sku,
                "name": line.name,
                "qty": str(line.qty),
                "each": str(each),
                "amount": str(amount),
            }
        )
        out.parts += amount
    out.labor = cents(labor_hours * labor_rate)
    return out


@dataclass(frozen=True)
class Estimate:
    """Quick estimate: place units, let the run fill in, add a safety margin."""

    units: Decimal  # sum of assembly sell prices already priced
    run_length: Decimal  # length of the connecting run
    run_rate: Decimal  # sell price per unit length, fittings included
    corners: int
    corner_price: Decimal
    margin: Decimal  # fraction, e.g. "0.10"


def quick_estimate(e: Estimate) -> dict:
    if e.margin < 0 or e.corners < 0 or e.run_length < 0:
        raise ValueError("inputs cannot be negative")
    run = cents(e.run_length * e.run_rate)
    corners = cents(dec(e.corners) * e.corner_price)
    units = cents(e.units)
    subtotal = units + run + corners
    margin = cents(subtotal * e.margin)
    return {
        "units": str(units),
        "run": str(run),
        "corners": str(corners),
        "subtotal": str(subtotal),
        "margin": str(margin),
        "total": str(subtotal + margin),
    }
