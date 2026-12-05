# Architecture

```
 Browser or desktop                      Server (headless)
 ┌──────────────────────────┐   HTTP    ┌──────────────────────────┐
 │ screens  (egui)          │ ────────▶ │ backend  (FastAPI)       │
 │ viewer   (Godot, glTF)   │           │  joints   port matching  │
 └──────────────────────────┘           │  pricing  pure functions │
                                        │  db       SQLite file    │
 cad/ (CadQuery) ──▶ STEP + GLB         └──────────────────────────┘
```

## Rules the code keeps

- **CAD is the truth.** Geometry comes from STEP files. The viewer shows
  glTF made from them and never edits it.
- **Money is Decimal.** Stored as text, computed as `Decimal`, rounded half
  up once per line. Floats are refused.
- **Screens never price.** They show what the API returns.
- **Pricing is pure.** `pricing.py` takes plain values and returns plain
  values, so it is tested without a database.
- **A new database is never written over.** `cadpose.seed` refuses an
  existing file.

## Data

`backend/cadpose/data/schema.sql` is the whole model:

- `parts` have `ports` (size, thread, gender). Two ports join when size and
  thread match and one is male, the other female (or both plain ends).
- `assemblies` are repeatable units made of parts, with labor hours. They
  multiply and snap like prefabs.
- `price_rules` give a markup per part category.
- `projects` hold lines (an assembly or a part, with a quantity) and price
  into a quote.

`demo.json` is made-up example data.

## Quick estimate

Before detailed CAD: count of each assembly + run length x rate + corners x
price, then a safety margin %. `POST /api/estimate`.
