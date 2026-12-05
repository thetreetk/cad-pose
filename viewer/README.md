# viewer

Godot 4.7 project that loads one glTF/GLB at run time and frames it.

- Desktop: `godot --path viewer -- --model=path/to/part.glb`
- Web: export with the "Web" preset, then open `index.html?model=URL`.

Add `--screenshot=out.png` to save one frame and quit.

Drag to orbit, right-drag or shift-drag to pan, wheel to zoom.

## Walk mode

Walk through the model as a person, then hop into its pipes and ride them.

```sh
godot --path viewer res://walk.tscn -- --model=path/to/system.glb [--zones=zones.json] [--title="My system"]
```

- WASD walk, Shift run, click and move the mouse to look (Esc lets go), E names the part you look at.
- R hops into the nearest pipe and rides it with the pipes and fittings see-through.
  W rides forward (hold Shift to hurry), S rides back, Space stops and goes. Each fitting or
  valve the pipe passes is a stop: the ride pauses and names it (DIN EN 10242 fittings are
  decoded, e.g. "1-1/2" 90° elbow"), with the pipe size and air zone. N / B jump to the next /
  previous stop. At the end of a run, 1-3 switch into a pipe that branches off there.
  J jumps out beside the pipe, T picks the next run, M shows or hides the map, Q quits.
- The map in the corner shows the model from above, every pipe run in its zone colour,
  and a red dot for you.
- Pipe runs come from the model itself: straight, thin pieces (or meshes named tube/pipe)
  are chained end to end when their ends are within 22 mm. Condensate lines (water) stay in
  the model but are not ridden: anything named drain, hose or condensate, or thinner than
  `--min-pipe-mm` (default 25 mm), is left out of the pipe runs.
- A zones file colours the air by where it is. The first box that holds a point wins.
  A see-through pane marks each place a pipe crosses into a new zone, and the helper
  bulb at your shoulder takes the colour of the pipe next to you:

```json
{"zones": [
  {"name": "Raw air · hot, wet, oily", "color": "#e1251b", "min": [-3, -1, -3], "max": [3, 4, 3]}
]}
```

The walker is "Mannequiny" by GDQuest and contributors, CC BY 4.0
(`characters/mannequiny/`, via the Godot demo projects). Kenney's CC0 character is kept
in `characters/kenney/` as a fallback.
