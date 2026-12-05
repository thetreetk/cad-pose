"""2D install drawing: a hidden-line front view of an assembly with numbered balloons.

    python drawing.py OUT.png

Front view looks along +Y: drawing right is model +X, drawing up is model +Z.
Needs `rsvg-convert` (librsvg) to turn CadQuery's SVG into pixels, and Pillow.
"""

import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import cadquery as cq
from PIL import Image, ImageDraw, ImageFont, ImageOps

# CadQuery's SVG exporter puts model +X up for a -Y projection; turning the shape
# 90 degrees about Y first gives the usual front view (X right, Z up).
_TO_FRONT = ((0, 0, 0), (0, 1, 0), 90)


def front_view(shape: cq.Shape, width: int = 1600) -> Image.Image:
    """Black-on-white front view, cropped to the drawing."""
    if not shutil.which("rsvg-convert"):
        raise RuntimeError("rsvg-convert not found (install librsvg)")
    with tempfile.TemporaryDirectory() as tmp:
        svg, png = Path(tmp, "v.svg"), Path(tmp, "v.png")
        opt = {
            "projectionDir": (0, -1, 0),
            "showHidden": False,
            "showAxes": False,
            "width": width,
            "height": width,
            "marginLeft": 10,
            "marginTop": 10,
            "strokeWidth": -1,
        }
        cq.exporters.export(shape.rotate(*_TO_FRONT), str(svg), opt=opt)
        subprocess.run(["rsvg-convert", "-b", "white", "-o", str(png), str(svg)], check=True)
        img = Image.open(png).convert("RGB")
    box = ImageOps.invert(img).getbbox()
    return img.crop(box)


def with_balloons(
    shape: cq.Shape, balloons: list[tuple[str, tuple, tuple]], pad: int = 90
) -> Image.Image:
    """Front view plus balloons. Each balloon: (label, part point xyz, offset in px)."""
    view = front_view(shape)
    bb = shape.BoundingBox()
    sx = view.width / (bb.xmax - bb.xmin)
    sz = view.height / (bb.zmax - bb.zmin)
    out = Image.new("RGB", (view.width + 2 * pad, view.height + 2 * pad), "white")
    out.paste(view, (pad, pad))
    d = ImageDraw.Draw(out)
    try:
        font = ImageFont.truetype("DejaVuSans-Bold.ttf", 22)
    except OSError:
        font = ImageFont.load_default()
    r = 20
    for label, (x, _, z), (dx, dy) in balloons:
        px = pad + (x - bb.xmin) * sx
        py = pad + (bb.zmax - z) * sz
        cx, cy = px + dx, py + dy
        d.line([(cx, cy), (px, py)], fill="black", width=2)
        d.ellipse([px - 4, py - 4, px + 4, py + 4], fill="black")
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill="white", outline="black", width=2)
        d.text((cx, cy), label, fill="black", font=font, anchor="mm")
    return out


def main(out: str) -> None:
    import prefab_drain_drop as p

    shape = p.header_system().toCompound()
    x0 = 150.0 + p.TEE / 2  # first drop's centre on the header
    z_valve = -p.TEE / 2 - p.RISER - p.VALVE / 2
    balloons = [
        ("1", (x0, 0, 0), (-60, -60)),  # tee
        ("2", (x0, 0, -p.TEE / 2 - p.RISER / 2), (-80, 0)),  # riser
        ("3", (x0, 0, z_valve), (-80, 40)),  # ball valve
        ("4", (x0 - p.BEND, 0, z_valve - p.VALVE / 2 - p.TAIL - p.BEND), (-60, 50)),  # elbow
        ("5", (x0 + p.SPACING / 2, 0, 0), (0, -70)),  # header pipe
    ]
    with_balloons(shape, balloons).save(out)
    print(f"wrote {out}")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: python drawing.py OUT.png")
    main(sys.argv[1])
