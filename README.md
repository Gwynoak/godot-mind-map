# Godot Mind Map

A Godot editor plugin that shows the edited scene as a **radial mind map** in its own main-screen tab (beside 2D, 3D and Script).

> **Status: v0.6.** The map mirrors the current scene. Drag a child into one of its parent's numbered zones to reorder it; its subtree follows, and everything glides into place. Selection, Inspector access and signal connections arrive in later versions. See `TESTING.md` for the test checklists.

## Requirements
- Latest stable Godot 4 (developed against **4.7.x**). Older versions are not supported.
- Standard build (no .NET needed). The plugin is pure GDScript.

## Try it
1. Clone this repo and open `project.godot` in Godot.
2. The plugin is already enabled (Project → Project Settings → Plugins → *Godot Mind Map*).
3. Open a scene from `samples/` and click the **Mind Map** tab at the top of the editor.

| Control | Action |
|---|---|
| Left-drag a node | A ring of numbered zones appears round its parent; siblings re-flow live; on release it glides into its zone (undoable). Its distance from the parent is kept |
| Hold **R** (before or during a drag) | Reparent mode: dashed gravity circles appear round every node the dragged one can join (bigger node, bigger range). The node moves freely; siblings stay put |
| R-drag into a range | The target glows, a ghost link joins them and a numbered slot ring shows; the angle picks the slot. Release to place it there (undoable; keeps its transform). Inside its own parent's range it's a reorder. Release outside every range to cancel |
| Right-click a node | Menu: *Add Child Node…* (Godot's Create Node dialog), *Instantiate Child Scene…* (Godot's Quick Open), *Rename*, *Duplicate*, *Delete*. Right-click empty space to add under the root. All undoable |
| **F2** / **Ctrl+D** / **Delete** | Rename the selected node inline / duplicate / delete the selection (map focused) |
| Hover a parent, drag its **↻** handle | Turn the parent's fan, so zone 1 starts elsewhere (undoable) |
| Link numbers | Every link shows the child's order (1, 2, 3…) |
| Hover a node with children, click its **−** | Collapse it: its branch folds away and it shows a **+N** pill |
| Click a **+N** pill | Expand the node again (children grow back out) |
| *Focus Selected* | Glide and zoom the map to the selected node(s) (a single node with its children), keeping neighbours in view; eases in and out; never zooms out |
| *Expand All* / *Collapse All* | Open everything / fold every node with children except the root |
| Violet arrows | Saved signal connections, source → target (curved; "×N" when one pair has several; a loop for a node connected to itself; dashed when inherited from an instanced scene or an end is inside a collapsed branch). Hover one to list them in the toolbar. *Signals* toolbar toggle hides them (remembered per project); selecting a node dims unrelated arrows. The Connect dialog remembers Deferred / One Shot / Go to method per project |
| Hold **C**, drag from one node to another | Connect a signal: a live violet arrow follows the mouse; release on the receiver to open *Connect a Signal* (pick the signal, the method — existing via *Pick…* or a new one that gets a stub — Deferred / One Shot). Undoable |
| Right-click a violet arrow | *Go to Method*, *Edit Connection…* (same dialog: change signal, method or options), *Disconnect*; a submenu per connection when the arrow has several, plus *Disconnect All*. Undoable; inherited connections can only be viewed |
| Click a node's script badge (top right) | Opens its script in the Script tab. Right-click a node: *Open Script*, *Attach Script…* (Godot's dialog), *Detach Script* (undoable) |
| *Labels* (toolbar toggle) | Show each connection's name (`signal → method()`) along its arrow. Arrows with several connections, or too short for the text, show a **"…"** button: click it for a table of that arrow's connections (Go to Method, Edit, Disconnect, Disconnect All). Remembered per project |
| *Free Placement* (toolbar toggle) | On: a dropped node stays where you drop it inside its zone (kept a little away from the zone edges); the order never changes. Off: it glides to the zone centre. Remembered per project |
| Drag a **selected** node while several are selected | Group move (v0.8.1): they all move together, keeping parents and order (pull them closer to / further from their parents). Hold **R** to reparent them all into one node's range, side by side at the chosen slot. One undo step |
| Click a node | Select it (Scene dock + Inspector follow). Ctrl/Shift+click adds or removes it |
| Click empty space | Clear the selection |
| Select in the Scene dock | The node turns **green** on the map (a collapsed node holding it gets a green halo) |
| Esc while dragging | Cancel the drag |
| Left-drag empty space / the root, or middle-drag | Pan |
| Mouse wheel | Zoom (towards the cursor) |
| **F** / *Frame All* | Fit the whole map |
| **Shift+F** | *Focus Selected* |
| **↑ / ↓ / ← / →** (map focused) | Keyboard navigation (v0.9.1): parent / child (the last one you came up from) / previous / next sibling, wrapping round. Selects the node (Inspector follows) and pans if it's near the edge |
| **Home** | Select the root |
| **Space** | Collapse / expand the current node |
| *Reset Layout* | Put every node back in its automatic place and clear fan rotations (undoable) |
| Hover | Shows the node's name, type, path, instance and script in the toolbar |

## How the map reads
- The root sits in the middle. Its children fan clockwise starting at 12 o'clock.
- Every other node fans its children forward from the link it hangs on.
- Child order is shown by the numbers on the links and by the zones (zone 1, 2, 3… clockwise from the ↻ rotation handle).
- Children are at most 75% of their parent's size and shrink further in crowded fans.
- Outline colours: accent = scene root, warning colour = instanced scene. Badges show scripts and instances.
- Collapsed nodes get a soft halo and carry a **+N** pill. Instances with Editable Children start collapsed.
- **Detail follows zoom** (v0.9): far out, nodes become coloured dots (accent = root, warning = instance, green = selected); closer, icon discs; close up, badges and every label. Labels never overlap: hovered, selected, the root and bigger branches win, and branch heads keep a readable name even far out.

## Saved layout
Each scene's map layout (manual distances, fan turns, collapsed nodes, pan/zoom) is saved about a second after each layout change (drop, fan turn, collapse, undo) and whenever the scene is saved, to
`res://.mindmap/<scene path>.json`. Godot ignores the dot-folder; commit it to git to share layouts. The files are sorted
and rounded so diffs stay small. Delete a file to return that scene to the automatic layout. Layouts follow node renames and reparents
(from the map or the Scene dock) and scene files/folders moved, renamed or deleted in the FileSystem dock.

## Use in your own project
Copy `addons/godot_mind_map/` into your project's `addons/` folder and enable it under Project Settings → Plugins.

## Tests
Headless unit tests for the layout engine and scene model:

```
godot --headless --path . --script res://tests/run_tests.gd
```

On Windows, use the console executable, for example `Godot_v4.7.2-stable_win64_console.exe`.

## Layout
```
addons/godot_mind_map/
  plugin.gd            EditorPlugin: main-screen tab and editor wiring
  core/scene_model.gd  read-only snapshot of the edited scene tree
  core/layout_engine.gd pure radial ("balloon") layout + ordering math
  core/layout_store.gd distances, fan turns, collapse (per scene, in memory)
  core/sidecar_store.gd save/load the layout as res://.mindmap/<scene>.json
  edit/edit_commands.gd every scene/layout change, through undo/redo
  view/main_panel.gd   toolbar + canvas
  view/map_canvas.gd   drawing, pan/zoom, hit testing
  view/map_style.gd    editor-theme colours, fonts and icons
samples/               test scenes (small, deep, wide, large, mixed)
tests/                 headless test runner + suites
```

## License
MIT, see [LICENSE](LICENSE). A copy ships inside `addons/godot_mind_map/` so it travels with the addon when you copy that folder into your project.
