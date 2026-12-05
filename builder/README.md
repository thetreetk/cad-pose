# builder

The builder core, standard-library Python (numpy for the drawing layout). The first pieces of the
[concepts](../docs/concepts.md) in code:

| Module | What |
| --- | --- |
| `threads.py` | NPT and BSP sizes by diameter, thread make-up length, the join rule |
| `snap.py` | Transform that brings one port face to face with another; joint check with make-up and near misses |
| `datum.py` | Faces a part can stand on, rolling faces that need a stop, the transform onto the floor |
| `balloons.py` | Balloon layout for 2D drawings: the design book's "2D face" rules (needs numpy) |
| `geom.py` | Small vector and 4x4 transform helpers |

```sh
cd builder
uv venv && uv pip install -e '.[dev]'
.venv/bin/pytest
```
