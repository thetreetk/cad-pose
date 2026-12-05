# Roadmap

Where this is going. No dates: each step ships when it is solid.

## 0.1.x (now)

- Parts with ports, and a joint check (size, thread, male into female).
- Assemblies (prefabs) that multiply: one drop, many drops on a header.
- Quick estimate: placed units + run length + corners + a safety margin.
- Projects that price into a quote. Money in exact decimals.
- Screens in egui (desktop and browser), a Godot 3D view, CadQuery examples.

## Toward 0.2

- **Builder core:** port snapping, thread-taper aware joints and near-miss
  warnings, seating parts on a floor datum, prefab and system files.
- **Two packaged forms:** a viewer to look at a build, and the builder app to
  make one. Everything needed ships inside the package.
- **Simple 3D controls** in every 3D box (see the [design book](design/README.md)).
- **Install with Homebrew.**

## Later

- Detailed mode: real maker CAD (STEP) in, a 2D drawing with numbered
  balloons and a parts list out.
- Views for the people around a job: owner, installer, customer.
