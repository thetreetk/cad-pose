# CAD-pose design book (public edition)

This is where CAD-pose's look and behaviour is headed. It is a living document, so expect changes. The rule behind it is simple: every screen should feel like part of one product, not a pile of features.

## Principles

0. **One sculpture (conceptual integrity).** Good ideas arrive faster than they can be fitted together, and the job is to make them one design. "It is better to have a system omit certain anomalous features and improvements, but to reflect one set of design ideas" (Fred Brooks, *The Mythical Man-Month*). That gives two working rules:
   - **Parity.** A pattern added on one screen or for one audience gets matched on its counterparts.
   - **Trim for balance.** If the other side can't take it yet, the extra waits for a later release.
1. **The model is the hero.** The 2D/3D space gets the most room on any screen that has one, and panels stay out of its way.
2. **Proven parts, assembled.** Borrow patterns people already know from established CAD and design tools, and reuse maintained open-source code before writing new code.
3. **One path per task.** There is one way to do each thing, with keyboard shortcuts for power users, and no duplicate buttons.
4. **Decisions, not options.** Pick good defaults instead of adding settings. Settings hold real choices, not looks.
5. **Glanceable in the field.** Phone views are read on site, so they use big figures, high contrast, thumb-size buttons and an obvious current step.
6. **Plain words.** Labels are short, verb first and in sentence case. Use the trade's own words and avoid jargon.
7. **Accent means act.** The accent color marks the one primary action, the selected thing or the active tab, once per view.
8. **The model shows the truth.** In 2D/3D, parts are colored by their real material (galvanized gray, brass, bronze, copper) under even light. Status colors (ok, warn, bad) appear only in panels and lists, always with a word or icon beside them.

## Simple 3D controls (every 3D box)

Many people who look at a model have never used CAD. Every 3D box therefore gets plain on-screen buttons. Mouse and touch gestures still work for people who know them.

- **One small bar,** placed bottom-left in the 3D box, always in this order: **Play · Rotate · Move · Zoom + · Zoom − · Reset view.**
- **Play** turns the model one full, slow turn (about 10 s, steady speed) and then stops on its own. While it turns, the button reads Pause. A tap, drag or zoom stops it. It never loops and never starts by itself.
- **Rotate and Move are modes.** The lit button says what a one-finger or left-mouse drag does, and Rotate is the default. Zoom + and Zoom − each zoom one step around the center.
- **Reset view** flies back to the model's **showpiece angle**, a camera position saved per model to show it at its best. Only an admin can save it. If none is saved, Reset falls back to Fit.
- **Fit (F)** frames everything. It is a keyboard and editor action, so it is not on the public bar.
- **Icon plus a word** on phones and public views. The editor shows icons only, with tooltips.
- **Sizes:** buttons are 44 px on phones and 36 px in the app. They are real `<button>`s with labels and can be reached by keyboard.
- **Icons (Phosphor):**
  - Play / Pause
  - ArrowsClockwise (Rotate)
  - HandGrabbing (Move)
  - MagnifyingGlassPlus / MagnifyingGlassMinus (Zoom)
  - House (Reset)
  - CornersOut (Fit)
- **The 2D drawing box** gets the same bar without Play and Rotate.
- **Implementation:** use the viewer's own camera API (model-viewer on the web, Godot in the editor) rather than writing a new control system.

## Motion: polished, not playful

Motion confirms an action or shows a change of state. It never decorates, it never loops on its own except while something is waiting, and it never delays the work.

- **Small bounce.** Things that land (a part snapping to a port, a tab pill sliding) get one soft overshoot of about 4–6%, using `cubic-bezier(.34,1.3,.64,1)`. Everything else uses plain `ease-out`.
- **Fast.**
  - 120 ms for hovers and presses.
  - 200 ms for panels and pop-ups.
  - 300–400 ms for camera moves, with no bounce on the camera.
  - Nothing runs longer than 500 ms, apart from the Play turn.
- **Never:** confetti, shaking, spinning logos, parallax, sounds, or bounce on text or numbers.
- **Reduce motion:** respect the system setting by using instant changes or static labels.

## Tokens

The tokens are neutral, in light and dark themes. Light is the default. Every text pair passes 4.5:1 contrast (WCAG 2.2 AA).

| Token | Light | Dark | Use |
|---|---|---|---|
| ground | #e9e9ee | #161618 | page background |
| card | #ffffff | #222226 | cards, menus |
| field | #f4f4f7 | #2c2c31 | inputs |
| line | #e2e2e8 | #3a3a40 | borders |
| line-strong | #d6d6dc | #4a4a52 | control borders |
| ink | #1d1d1f | #f2f2f4 | text |
| ink-dim | #5c5c63 | #a8a8b0 | secondary text |
| accent | #3b5bdb | #7c9cff | the one primary action, the active tab |
| ink-on-accent | #ffffff | #161618 | text on accent |
| link | #0a66c2 | #78a9ff | links |
| ok / warn / bad | #1a7f4b / #9a6700 / #c41e2a | #42be65 / #f1c21b / #ff6b6b | status, always with a word |
| viewport | #202226 | #202226 | 2D/3D space; the same in both themes so materials read the same |

The accent here is a neutral placeholder. Each install can theme it.

**Type.** All text uses the system font stack. Part numbers, quantities and other columns use the `ui-monospace` stack so they line up.

| Step | Size / line height |
|---|---|
| heading | 22 / 28 |
| body | 15 / 22 |
| button | 14 |
| small | 12 |
| section title | 12 bold, uppercase, ink-dim |
| mono | 13 |
| phone body | 17 |
| phone big figure | 32 bold |

**Spacing** steps are 4, 8, 12, 14 and 24.

**Radius** steps are 8 (controls), 12 (menus), 14 (cards) and 99 (pills).

**Sizes:**
- Control height is 32 in the app and 46 on phones.
- Touch targets are at least 44.

## The 2D face (install drawings)

Plain black-and-white hidden-line views, one per sheet, sized by the picture's width W.
The numbers live in `builder/cadpose_builder/balloons.py`.

- **Frame:** padded by 0.18 of the drawing's largest extent, aspect 1.6 : 1, with at
  least 0.11 W of room above and below for balloons. The bottom 0.08 of the height is the
  footer band; the lower-left 0.22 W x 0.14 H corner holds the scale bar.
- **Balloons:** one per bill-of-materials number, radius 0.016 W, bold number. At least
  1.2 radii between balloons and 0.5 radii clear of model lines; never inside a part's
  outline.
- **Leaders:** steep first (straight up, then 10 degree steps out to about 60 degrees),
  above the part before below, 0.10 to 0.18 W long (then 0.20 to 0.24 W). Arrowheads at
  least 0.02 W apart. A leader never crosses another leader, passes through a balloon,
  runs along a model line or crosses another numbered part.
- **Close-ups:** a part smaller than 0.0125 W on a whole-build sheet, or one that fits
  nowhere, goes to a close-up of at most 4 parts. Neighbours it joins are drawn as thin
  gray phantom lines (#9a9aa0) up to 25 mm from the joint.
- **Scale bar:** the shortest whole-inch bar at least 40 px long; the sheet states a
  standard scale (2:1, 1:1, 1:2, 1:5, ...).

## Layout

- **App:** one top menu bar on every screen. Content sits in cards on the ground color. Tables are dense, with numbers right-aligned in mono.
- **Editor:** a big 2D/3D space, a tool rail, a build tree, a parts panel and dockable panels.
- **Phone views:** a single column on phones and two columns on wide screens. The 2D and 3D share one swappable space. Tabs sit at the bottom as pills. PDFs open in a pop-up rather than a new tab.

## Audiences and parity

CAD-pose serves three audiences that look at the same build. A pattern that one of them gets is matched for the others where it makes sense.

| Audience | Sees | Key pattern |
|---|---|---|
| **Owner / builder** | The full editor and every detail | Dense, keyboard-first |
| **Installer** | Parts list, 2D drawing with numbered balloons, files, equipment list | Big figures, works on site |
| **Customer** | 3D build, scope, summary | View only, the simplest bar |

## Borrowed parts

Use what someone has already spent years perfecting. Every part listed here is open source, so check its license and recent activity before you adopt it, and flag anything copyleft.

| Need | Use | License |
|---|---|---|
| egui widgets, panels, CAD-view patterns | storytold Craft apps' source (`craft-ui`, `craft-fonts`) | MIT / Apache-2.0 (keep attribution; ArtCraft marks are trademarks) |
| Icons (app and web, one set) | Phosphor (`egui-phosphor`, `@phosphor-icons/web`) | MIT |
| Dockable panels | egui_dock | MIT |
| Large tables | egui_extras TableBuilder / egui_table | MIT / Apache-2.0 |
| 3D on the web | model-viewer | Apache-2.0 |
| 3D in the editor | Godot 4 (+ Gizmo3D) | MIT |
| PDF pop-up | pdf.js | Apache-2.0 |
| Calendar | EventCalendar (vkurko/calendar) | MIT |
| Maps | Link out to the device's Maps app | n/a |
| Optional font | IBM Plex Sans + Plex Mono | OFL |
