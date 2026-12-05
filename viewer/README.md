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
- R hops into the nearest pipe with the pipes and fittings see-through. Nothing moves on its
  own: hold W to walk the pipe forward, S to walk back (Shift hurries). Each fitting or
  valve the pipe passes is a stop: a card names it (DIN EN 10242 fittings are
  decoded, e.g. "1-1/2" 90° elbow"), with the pipe size and air zone. N / B jump to the next /
  previous stop. Where the pipe splits (a tee, or the end of a run) the screen lists the
  branches and where they lead; keep walking to stay on your line or press 1-3 to take one.
  J jumps out beside the pipe, T picks the next run, M shows or hides the map, Q quits.
- The map in the corner shows the model from above, every pipe run in its zone colour,
  and a red dot for you.
- Pipe runs come from the model itself: pipes, nipples and fittings (anything longer than
  2 cm and under 15 cm across) are chained end to end when their ends are within 22 cm.
  Runs shorter than 0.15 m (or 40% of a small model) are dropped, and tanks or vessels are never pipes. Condensate lines (water)
  stay in the model but are not ridden: parts named drain, hose or condensate, or thinner
  than `--min-pipe-mm` (default 15 mm), are left out of the pipe runs.
- `--list-parts` prints every part's node name, mesh name and card label, then each run's stops.
- E shows the part number when the model has one (`07_item7_ELBOW-050:1` reads `ELBOW-050`).
- On a fresh checkout run `godot --headless --path viewer --import` once, so the character loads.
- A zones file colours the air by where it is. The first box that holds a point wins.
  A see-through pane marks each place a pipe crosses into a new zone, and the helper
  bulb at your shoulder takes the colour of the pipe next to you:

```json
{"zones": [
  {"name": "Raw air · hot, wet, oily", "color": "#e1251b", "min": [-3, -1, -3], "max": [3, 4, 3],
   "scfm": 100, "psig": 100, "T_F": 160}
]}
```

`scfm`, `psig` and `T_F` are optional. With them the ride shows how fast the air rushes past:
free air squeezed by the pressure, grown by the heat, through the pipe's Sch 40 bore (picked
from the CAD outside diameter). Riding eases in and out: hold W or S and you speed up gently.

You walk as a real-size person so the CAD reads at true scale: an average US man
(175.4 cm, 5'9") by default, an average US woman (161.3 cm, 5'4") or a generic person;
heights are CDC NHANES 2015-2018 adult averages. G switches (or `--avatar=0|1|2`).
The man and woman are Quaternius' Universal Base Characters with the Universal Animation
Library (both CC0, `characters/quaternius/`), dressed in coveralls and boots by
`characters/workwear.gdshader`. The generic person is "Mannequiny" by GDQuest and
contributors, CC BY 4.0 (`characters/mannequiny/`). Kenney's CC0 character is kept in
`characters/kenney/` as a fallback.
