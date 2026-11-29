# Testing

Manual checklists per version, run on Windows with the latest stable Godot 4.7.x (standard build).
Report results per item number (pass / fail + what you saw, and any red text from the Output panel).

## Automated tests (every version)
From the repo folder:

```
Godot_v4.7.x-stable_win64_console.exe --headless --path . --script res://tests/run_tests.gd
```

The last line should read `N tests, N passed, 0 failed` (v0.1: 14 tests, v0.2: 21 tests, v0.2.1: 22 tests).

---

## v0.2.1: live refresh for Editable Children + scripts, strict typing (current)

1. **Tests:** 22 tests, 22 passed.
2. **No warnings:** open the project. Output shows no errors and no "untyped declaration" warnings (these now count as errors, so the plugin would fail to load if any slipped through).
3. **Editable Children:** in `mixed.tscn` with the Mind Map tab open, right-click `LevelA` in the Scene dock → Editable Children. Within about half a second its insides appear on the map without touching anything. Turn it off again: they disappear.
4. **Script badge:** attach a script to any node with no badge (Scene dock → Attach Script). The script badge appears within about half a second. Detach it: the badge goes.
5. **Idle cost:** leave the Mind Map tab open on `large.tscn` for a minute. The editor stays smooth (the check only runs while the tab is visible).

---

## v0.2: drag, tethered subtrees, reorder

Setup: open the project, then open `samples/small.tscn` and the **Mind Map** tab.

1. **Tests:** 21 tests, 21 passed.
2. **Drag a node:** left-drag `Enemies`. It follows the mouse, and `Enemy1`/`Enemy2` and their sprites move with it as one piece.
3. **Swing a subtree:** drag `Enemies` round to the other side of the root. Its children rotate with it and stay in the same clockwise order.
4. **Stays where dropped:** release `Enemies` without passing a sibling. It stays where you dropped it and the Scene dock order doesn't change. The toolbar showed "order unchanged" while dragging.
5. **Reorder:** drag `Player` clockwise past `Enemies` and release. While dragging, the toolbar shows "release to reorder: 1 → 2 of 3". After release, the Scene dock shows `Enemies` above `Player`.
6. **Wrap at 12 o'clock:** drag `UI` (last) just clockwise of 12 o'clock. It becomes the root's first child in the Scene dock.
7. **Nested reorder:** drag `Enemy2` past `Enemy1`. Their order under `Enemies` swaps in the Scene dock.
8. **Undo/redo:** press Ctrl+Z after steps 5–7. Each press undoes one move (position and order together), and Ctrl+Shift+Z redoes it. The Edit menu shows "Mind Map: Reorder …" / "Mind Map: Move …".
9. **Esc cancels:** start dragging, press Esc before releasing. The node jumps back and nothing changes.
10. **Panning still works:** left-drag empty space or the root to pan. Middle-drag pans anywhere.
11. **Reset Layout:** click *Reset Layout*. Every node goes back to its automatic place, and Scene dock order is kept. Ctrl+Z brings the manual positions back.
12. **Scene dock → map:** reorder in the Scene dock. The map updates, and manually placed nodes keep their spots.
13. **Instance insides:** in `mixed.tscn`, turn on Editable Children for `LevelA`, then drag one of its inner nodes past a sibling. It moves, but the toolbar says its order can't change, and the Scene dock order stays the same.
14. **Clicking without dragging:** a short click on a node does nothing (selection comes in v0.3).
15. **Feel notes:** how does reordering feel? Note anything you'd change, for example whether siblings should slide aside live while dragging (FB-008).

Known limits in v0.2: manual positions last for this editor session only (saved to file in v0.4). Renaming a node forgets its manual position. Dropped nodes can overlap their neighbours.

---

## v0.1: read-only map

1. Open `project.godot`. There should be no errors or warnings in Output, and a **Mind Map** tab should appear beside 2D/3D/Script.
2. Tests: 14 tests, 14 passed.
3. `small.tscn`: root in the centre; Player, Enemies and UI fan clockwise from 12 o'clock in Scene-dock order. Icons show, and Level and Player have a script badge.
4. Reorder a node in the Scene dock. The map updates so its clockwise order matches.
5. Add, rename and delete a node, then Ctrl+Z. The map follows each change.
6. `deep.tscn`: the chain stays readable, and deep nodes stop shrinking at a minimum size.
7. `wide.tscn`: 45 children with no overlaps. Note how it feels.
8. `large.tscn`: pan/zoom stays smooth, and Frame All (or F) fits everything.
9. `mixed.tscn`: instances have a coloured outline and badge. Turn on Editable Children for one, and its insides appear.
10. Switch scene tabs. Each scene keeps its own pan/zoom, and hovering shows info in the toolbar.
11. Switch the editor theme (dark/light). The map recolours.
12. Disable and re-enable the plugin. The tab disappears and returns with no errors.
