# Roadmap

Where this is going. No dates: each step ships when it is solid.

## 0.1.x (now)

- Parts with ports, and a joint check (size, thread, male into female).
- Assemblies (prefabs) that multiply: one drop, many drops on a header.
- Quick estimate: placed units + run length + corners + a safety margin.
- Projects that price into a quote. Money in exact decimals.
- Screens in egui (desktop and browser), a Godot 3D view, CadQuery examples.

## Toward 0.2

- **Builder core:** thread sizes, port snapping, joint checks with thread
  make-up, the floor datum and the drawing balloon layout are in `builder/`. Next: finding ports on
  STEP geometry, thread-taper ports, near-miss checks, seating, prefab and
  system files, linked copies, a builder MCP server.
- **Two packaged forms:** a viewer to look at a build, and the builder app to
  make one. Everything needed ships inside the package.
- **Simple 3D controls** in every 3D box (see the [design book](design/README.md)).
- **Install with Homebrew.**

## Later

- Detailed mode: maker CAD (STEP) in, plain pane views with auto view
  choice, close-ups and phantom context, and a parts list out.
- Views for the people around a job: owner, installer, customer.
