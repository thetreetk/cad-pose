from decimal import Decimal as D

import pytest

from cadpose.money import cents, dec
from cadpose.pricing import Estimate, Line, price, quick_estimate, unit_sell


def test_cents_round_half_up():
    assert cents(D("1.005")) == D("1.01")
    assert cents(D("1.004")) == D("1.00")


def test_dec_refuses_float():
    with pytest.raises(TypeError):
        dec(0.1)


def test_unit_sell():
    assert unit_sell(D("10.00"), D("0.30")) == D("13.00")
    with pytest.raises(ValueError):
        unit_sell(D("10"), D("-0.1"))


def test_price_rounds_each_line_then_adds():
    lines = [Line("A", "a", "x", D("3"), D("0.335")), Line("B", "b", "y", D("1"), D("5"))]
    out = price(lines, {"x": D("0")}, D("1.5"), D("100"))
    assert [ln["amount"] for ln in out.lines] == ["1.02", "5.00"]
    assert out.parts == D("6.02")
    assert out.labor == D("150.00")
    assert out.total == D("156.02")


def test_quick_estimate():
    e = Estimate(
        units=D("100.00"),
        run_length=D("20"),
        run_rate=D("9.50"),
        corners=3,
        corner_price=D("6.00"),
        margin=D("0.10"),
    )
    out = quick_estimate(e)
    assert out == {
        "units": "100.00",
        "run": "190.00",
        "corners": "18.00",
        "subtotal": "308.00",
        "margin": "30.80",
        "total": "338.80",
    }


def test_quick_estimate_refuses_negative():
    with pytest.raises(ValueError):
        quick_estimate(Estimate(D("0"), D("-1"), D("1"), 0, D("0"), D("0")))


def test_quick_estimate_with_nothing_placed_shows_cents():
    out = quick_estimate(Estimate(D("0"), D("0"), D("1"), 0, D("1"), D("0")))
    assert out["units"] == "0.00"
    assert out["total"] == "0.00"
