"""Money and quantities as Decimal. Never float."""

from decimal import ROUND_HALF_UP, Decimal

CENT = Decimal("0.01")


def dec(value: str | int | Decimal) -> Decimal:
    """Read a stored number. Floats are refused so binary rounding never creeps in."""
    if isinstance(value, float):
        raise TypeError("use str or Decimal for money, not float")
    return Decimal(value)


def cents(value: Decimal) -> Decimal:
    """Round to the cent, half up, the way a person does it on paper."""
    return value.quantize(CENT, rounding=ROUND_HALF_UP)
