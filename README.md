# cad-pose

A skeleton for a pipe builder that prices what you draw: place equipment,
connect it with parts that check their own joints, and get a priced list out
of the model.

Early and small on purpose. Every piece builds, is tested, and is easy to
replace. Work in progress: see the [roadmap](docs/roadmap.md) and the
[design book](docs/design/README.md).

<p>
  <img src="docs/img/system.png" alt="Three drain drops snapped onto one header, in the 3D view" width="72%">
  <img src="docs/img/prefab.png" alt="One drain drop prefab: tee, riser, ball valve, elbow" width="18%">
</p>

A prefab (one drain drop, right) multiplied and snapped onto a header (left),
made by `cad/prefab_drain_drop.py` and shown in the Godot viewer.

<p>
  <img src="docs/img/drawing.png" alt="2D install drawing of the header with numbered balloons" width="90%">
</p>

The same build as a 2D install drawing (`cad/drawing.py`): 1 tee, 2 riser,
3 ball valve, 4 elbow, 5 header pipe.

<p>
  <img src="docs/img/estimate.png" alt="Quick estimate screen" width="48%">
</p>

The quick estimate screen. Demo parts and made-up prices.

| Folder | What | Stack |
| --- | --- | --- |
| `backend/` | Parts, assemblies, joint check, pricing, projects, HTTP API | Python 3.12, FastAPI, SQLite |
| `builder/` | Ports, thread checks, snapping, floor datum, drawing balloon layout | Python 3.12, numpy |
| `screens/` | The app screens, desktop or browser | Rust, egui, WebAssembly |
| `viewer/` | 3D view of glTF models made from CAD | Godot 4.7 |
| `cad/` | Example parts as STEP + GLB | CadQuery |

How the pieces fit: [docs/architecture.md](docs/architecture.md).
The ideas behind it: [docs/concepts.md](docs/concepts.md).
How it should look and feel: [docs/design/README.md](docs/design/README.md).

## Run it

With Homebrew (macOS or Linux):

```sh
brew tap thetreetk/cad-pose https://github.com/thetreetk/cad-pose
brew install cad-pose
cadpose serve          # http://127.0.0.1:8000, demo data in ~/.cadpose
```

From source:

```sh
cd backend
uv venv && uv pip install -e '.[dev]'
.venv/bin/cadpose serve
```

API docs at http://127.0.0.1:8000/docs. For the screens, in another shell:
`cd screens && cargo run` (desktop) or `trunk serve` (browser, port 8080).

Or everything in one container: `docker compose up --build`, then open
http://localhost:8000.

## Tests

```sh
cd backend && .venv/bin/pytest
cd screens && cargo test
cd cad && pip install -r requirements.txt && pytest
```

## License

Dual licensed under [MIT](LICENSE-MIT) or [Apache-2.0](LICENSE-APACHE), at
your option. Contributions are accepted under the same terms.
