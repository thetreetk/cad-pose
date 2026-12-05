# Concepts

The ideas the code is built on. Ahead of the code on purpose: this page says
where things are going; the code catches up in small, tested steps.

## Logic first, models optional

Every rule (fits, joints, which way is down, what to order) is plain logic on
exact geometry. Nothing depends on a machine-learning model. A model may offer
a suggestion, and a person confirms it.

## CAD is the truth

Geometry comes from STEP files, read with their exact cylinders and planes.
Views (glTF, drawings) are made from it and never edit it. A part's placement
is stored as a transform; the part itself never changes.

## Ports

A port is where something connects: a flat end face on a pipe-like cylinder.

- **Male** if the outside matches a thread's outside diameter, **female** if
  the bore matches its major or root diameter. Size comes from the diameter.
- A tapered thread section marks a port even where there is no flat end.
- Thread family (NPT, BSP, ...) comes from the part's data, not the shape:
  NPT and BSP sizes sit within half a millimetre of each other.

## Joints

Two ports join when size and thread family match, one is male and one female,
they face each other on one axis, and the male end sits inside the female by
no more than the thread's make-up length (NPT L2). A **near miss** (close but
off axis, apart or too deep) is a failed joint, never two open ports.
Failures are listed as problems; they never stop the build.

## Prefabs and systems

- **Prefab** (segment, spool): a piped-up unit saved as its own versioned file
  with its parts, ports, joints, open ports and bill of materials. A saved
  version is never overwritten.
- **System**: instances of prefab files, each with a transform, plus the
  connections between their ports. A copy is **linked**: fix the prefab once
  and every copy follows. Snapping carries one port onto another, face to face.
- **Bill of materials roles:** `part` (you order it), `equipment` (it is
  there or bought separately), `scene` (context such as walls and floors, never
  ordered).

## Which way is down (gravity datum)

- Each prefab lists the faces it could stand on, biggest first. Level faces in
  one plane merge into one footprint: four feet are one choice.
- A curved face it could rest on (a tank shell, a pipe) is **rolling** and
  needs a stop (saddle, cradle, chocks) before it can be picked.
- Picking a face stores a transform that puts that face on the floor, Z up.
- **Recommended pick**, in order: same-shape family, then feet (small flat
  pads spread apart), then where a drop most often comes to rest, then the
  biggest flat side; round faces last.
- Equipment is **upright**; loose fittings are **free**. A system flags an
  upright prefab that is tilted or upside down, and a drain port that does not
  point down.
- Locating a part follows the **3-2-1 principle**: three points fix a plane,
  two a line in it, one a point on that line.

## 2D install drawings

Each prefab or portion gets a plain hidden-line view (front, side, top or an
iso, picked automatically by what shows the parts best), with one numbered
balloon per bill-of-materials line and a 1-inch scale bar. Parts too small to
read go to close-ups, with the parts they join drawn as phantom lines. Balloon
placement is pure rules, listed in the design book's "2D face".

## Same-shape families

The same box on four legs comes in a thousand sizes. Each prefab gets a
size- and rotation-free shape fingerprint; a floor pick made once applies to
the whole family. A part that does not match well enough is never forced.

## References

- D. J. Kriegman, *Let them fall where they may: capture regions of curved
  objects and polyhedra*, IJRR 1997.
- M. Moll and M. A. Erdmann, *Manipulation of pose distributions*, 2000.
- R. C. Brost and K. Y. Goldberg, *A complete algorithm for designing planar
  fixtures using modular components*, IEEE T-RA 1996.
- R. Osada et al., *Shape distributions*, ACM TOG 2002.
- ASME B1.20.1 (NPT), ISO 7 / ISO 228 (BSP), DIN EN 10242 (malleable fittings).
