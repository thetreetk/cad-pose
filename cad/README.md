# cad

`prefab_drain_drop.py` builds a prefab (one drain drop) and a system (three
of them on a header) from those parts, as STEP and GLB.

`drawing.py` draws a hidden-line front view of it with numbered balloons
(needs `rsvg-convert` from librsvg).

`pipe_parts.py` makes a straight pipe and a 90° elbow with CadQuery and saves
each as STEP (for CAD) and GLB (for the viewer). `pytest` re-reads the STEP
files and checks their volume.

CadQuery depends on OpenCASCADE (LGPL-2.1 with an exception). It is only
installed to run these scripts; nothing from it is copied into this repo.
