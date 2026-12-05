# Testing

Manual checklists per version, run on Windows with the latest stable Godot 4.7.x (standard build).
Report results per item number (pass / fail + what you saw, and any red text from the Output panel).

## Automated tests (every version)
From the repo folder:

```
Godot_v4.7.x-stable_win64_console.exe --headless --path . --script res://tests/run_tests.gd
```

The last line should read `N tests, N passed, 0 failed` (v0.1: 13, v0.2: 20, v0.2.1: 21, v0.2.2: 29, v0.2.3: 31, v0.3: 36, v0.3.1: 36, v0.4: 40, v0.5: 47, v0.5.1: 48, v0.6: 54, v0.6.1: 56, v0.6.2: 56, v0.6.3: 61, v0.6.4: 61, v0.6.5: 61, v0.6.6: 61, v0.7: 65, v0.7.1: 69, v0.7.2: 69, v0.7.3: 69, v0.7.4: 70, v0.8: 72, v0.8.1: 75, v0.8.2: 77, v0.8.3: 78, v0.8.4: 81, v0.9: 84, v0.9.1: 85, v0.9.2: 84 tests — the unused cursor-image test was removed).

---

## v0.9.2: remembered settings + ↻ cursor badge (current)

Setup: `samples/small.tscn`, Mind Map tab.

1. **Tests:** 84 tests, 84 passed (one fewer: the custom-cursor image test was removed with that code).
2. **Signals remembered:** turn *Signals* off, restart the editor (or disable/enable the plugin): it's still off. Turn it back on: remembered too.
3. **Labels / Free Placement:** still remembered as before.
4. **Connect options remembered:** hold C and connect two nodes with *Deferred* and *One Shot* ticked and *Go to method* unticked. Start another connection: the same three choices are pre-set. Restart the editor: still pre-set.
5. **Edit keeps its own flags:** right-click an arrow → *Edit Connection…*: Deferred / One Shot show that connection's flags (not the remembered ones). Saving an edit doesn't change the remembered Deferred / One Shot; *Go to method* is remembered from either.
6. **↻ badge:** hover a parent's ↻ handle: the normal arrow cursor stays, with a small ↻ badge beside it. It follows the mouse while turning the fan (even away from the handle) and disappears on release, Esc, or leaving the handle. No "?" cursor anywhere.
7. **"…" hand:** hovering a connection "…" button still shows the hand cursor.

---

## v0.9.1: keyboard navigation

Setup: `samples/small.tscn`, then `large.tscn`. Click empty space on the map first so it has keyboard focus.

1. **Tests:** 85 tests, 85 passed.
2. **Start:** with nothing selected, press any arrow: the root is selected (green; Scene dock and Inspector follow).
3. **Down / Up:** ↓ goes to the first child; ↑ back to the parent. ↓ again returns to the child you came up from (not always the first).
4. **Left / Right:** ← / → step through siblings in order (1, 2, 3…), wrapping from last to first and back. At the root they do nothing.
5. **Leaves / collapsed:** ↓ on a leaf or a collapsed node does nothing.
6. **Space:** collapses / expands the current node; navigation carries on from it afterwards.
7. **Home:** jumps to the root.
8. **Status line:** after each move, the status line shows the node's details (as when hovering).
9. **Follows off-screen:** in `large.tscn`, zoom in and navigate towards the edge: the view glides (pan only, same zoom) to keep the node in view; moves that stay on screen don't pan.
10. **Shift+F:** focuses (glides and zooms) to the selection, like the toolbar button; **F** still frames all.
11. **Multi-selection:** with several nodes selected (Ctrl+click), an arrow moves from the most recently navigated one (or the first) and leaves only the new node selected.
12. **No interference:** arrows/Space don't act while renaming (F2 box), while dragging, or when the map doesn't have focus (e.g. typing in the Inspector).

---

## v0.9: scaling floor + semantic zoom

Setup: `samples/large.tscn` (300 nodes), then `small.tscn`. Mind Map tab.

1. **Tests:** 84 tests, 84 passed.
2. **Far out (Frame All on `large.tscn`):** small nodes are coloured **dots** (root accent, instances warning colour, normal ones outline grey); nothing disappears completely — every node is at least a small dot.
3. **Branch names far out:** the root and nodes that have children still show a readable name (~10 px) where there's room; leaves don't. No two labels overlap.
4. **Zoom in gradually:** dots become discs with icons, then badges (script/instance) and leaf labels appear. No popping of the layout itself, only of detail.
5. **Label priority:** in a dense fan, hover a node whose label was hidden: its label appears (others give way). Selected nodes' labels also win.
6. **Selection far out:** select a node (Scene dock) while zoomed out: its dot turns green and its label shows.
7. **Collapsed far out:** collapse a branch, zoom out: its dot has a ring.
8. **Clicking tiny nodes:** at far zoom, clicking a dot selects it (the hit area is at least the dot you see); dragging it works.
9. **Normal zoom unchanged:** on `small.tscn` at a normal zoom, nodes look as before; labels sit under their nodes and are drawn above other nodes and links.
10. **Performance:** pan/zoom on `large.tscn` stays smooth (no worse than v0.8.4).

---

## v0.8.4: connection labels + "…" table, ↻ cursor

Setup: `samples/small.tscn`, Mind Map tab, *Signals* on. Toolbar: new *Labels* toggle (off by default).

1. **Tests:** 81 tests, 81 passed.
2. **Labels on:** turn *Labels* on: `Player → Level` shows its name (e.g. `…_signal → _on_player_…()`) along the arrow, upright (never upside down), on a dark backing. The Player self loop and `Enemy1 → Player` are labelled too if there's room.
3. **"…" for several:** the `Pause → Level` arrow (2 connections) shows a **"… ×2"** button instead of text (and no separate ×2).
4. **"…" when too short:** zoom out (or drag `Pause` close to `Level`) until a single-connection label no longer fits: it turns into a "…" button; very short arrows show nothing.
5. **Table:** click "… ×2": a *Connections: Pause → Level (2)* window lists From · Signal · To · Method · Options (Deferred / One Shot or —). Hovering the button highlights it and shows a hand cursor; the toolbar lists the connections.
6. **Table actions:** select a row: *Go to Method* (or double-click) opens the script at the function; *Edit Connection…* opens the edit dialog; *Disconnect* removes it (Ctrl+Z restores); *Disconnect All (2)* removes both in one undo step. The window closes after an action.
7. **Inherited rows:** in `mixed.tscn` (instance connections, if any), view-only rows are greyed; Edit/Disconnect are disabled for them.
8. **Fade / hover:** with a node selected, labels on unrelated arrows fade with their arrows.
9. **Off / remembered:** turn *Labels* off: back to plain arrows with "×2". Restart the editor: the toggle state is remembered (per project).
10. **↻ cursor:** hover a parent's ↻ handle: the mouse cursor becomes a circular-arrow (↻) icon, not the 4-arrow move cursor. It stays ↻ while turning the fan, even away from the handle, and returns to the normal arrow after release, when leaving the handle, or after Esc.
11. **Cursor cleanup:** while the ↻ cursor shows, alt-tab away and back, or switch to the 2D tab: the normal cursor is back everywhere in the editor (e.g. hovering the Help/? items shows the usual cursor).

---

## v0.8.3: polish fixes from the v0.8.2 test

Setup: `samples/small.tscn` and `samples/large.tscn`, Mind Map tab.

1. **Tests:** 78 tests, 78 passed.
2. **Focus zoom is gentler:** in `large.tscn`, Frame All (F), select a deep node, *Focus Selected*: it zooms in about half as far as v0.8.2; the node, its children and its immediate neighbours (parent, nearby siblings) are visible.
3. **Focus glide feel:** the glide starts slowly, speeds up, and settles softly. Short hops are quick (~⅓ s); a long trip across `large.tscn` takes longer (up to ~1 s) but moves faster in the middle.
4. **Focus never zooms out / interrupt:** as in v0.8.2 items 5 and 7.
5. **R hides the parent link:** drag a node and hold R (or hold R first): its link to its parent (and that link's number) disappears, so the branch floats freely. Release R mid-drag: the link comes back. Same for every member of a group R-drag.
6. **After reparent / cancel:** when the node lands under a new parent, or the R-drag is cancelled, the links draw normally again.
7. **Numbers follow link length:** drag a child slowly towards its parent (plain drag): its number shrinks steadily all the way in, not only at the end. Drag it back out: it grows back to full size at its normal distance, and stays capped farther out.
8. **Untouched links:** numbers on links at their normal length look as in v0.8.2 (size tied to the parent, scales with zoom).

---

## v0.8.2: visual polish

Setup: `samples/small.tscn` and `samples/large.tscn`, Mind Map tab.

1. **Tests:** 77 tests, 77 passed.
2. **Rotation icon:** hover a parent with children (e.g. `Player`): the handle shows a circular arrow (↻) instead of "1". Hovering the handle itself brightens it, shows a drag cursor, and the status line says "↻ Drag to turn the fan of Player…".
3. **Turning unchanged:** drag the ↻ handle: the fan turns as before; release keeps it; Esc cancels; Ctrl+Z undoes.
4. **Focus zooms in (single node):** in `large.tscn`, Frame All (F), select a deep node (Scene dock or map), press *Focus Selected*: the view glides **and zooms** so the node and its children fill roughly half the view; pan and zoom move together smoothly.
5. **Never zooms out:** zoom in very close on any node, select another nearby, press *Focus Selected*: it pans but doesn't zoom out.
6. **Several selected:** select two distant nodes, press *Focus Selected*: both end up in view (zooms in only if they fit closer than now).
7. **Interrupt:** press *Focus Selected* and scroll or pan mid-glide: the glide stops where you took over.
8. **Hidden selection:** select a node inside a collapsed branch: Focus goes to the collapsed ancestor (as before), now zoomed in.
9. **Link numbers, long links:** order numbers on long links stay a readable size tied to the parent (root's children: larger; deep, small parents: smaller). They no longer grow with the child's size.
10. **Link numbers, short links:** drag a child (distance) very close to its parent: its number shrinks to fit between the two circles, then disappears when they touch.
11. **Zoom:** zoom in/out: numbers scale with the zoom and hide when too small, as before.
12. **Drag preview:** while dragging a child into another zone, the pending number still shows highlighted.

---

## v0.8.1: group move / reparent

Setup: `samples/small.tscn`, Mind Map tab. Select several nodes with Ctrl+click on the map (or in the Scene dock), then drag one of the **selected** nodes.

1. **Tests:** 75 tests, 75 passed.
2. **Single drag unchanged:** with one node selected (or dragging an unselected node), dragging behaves as in v0.8 (zones, reorder).
3. **Group pull:** select `Sprite`, `Collision`, `Camera` (under `Player`). Drag `Sprite` towards `Player`: all three move closer together, outlines white; no zone ring; status says "Moving 3 nodes together". Release: they keep the new distance; the order (numbers) doesn't change.
4. **Different parents:** select `Camera` and `Score`. Drag `Camera` outward: `Score` also moves outward from `UI` by the same amount.
5. **Free Placement on:** repeat 3 with the toggle on and drag sideways: each member also shifts sideways, staying inside its own zone. Off: they stay at their zone centres (only the distance changes).
6. **Undo:** one Ctrl+Z puts the whole group back.
7. **Group reparent:** select `Score` and `Pause`, hold **R** and drag `Score` into `Player`'s range: both move together in formation, ghost chains run from `Player` to each, the slot ring counts both (status "Release to place 2 nodes under Player…"). Release: both become children of `Player`, side by side at the chosen slot, in their old order.
8. **Undo reparent:** one Ctrl+Z puts both back under `UI` in their original order and names.
9. **Name clash:** select `Enemy1/Sprite` and `Enemy2/Sprite`, R-drag into `Player` (which has a `Sprite`): they arrive as `Sprite2` and `Sprite3`. Ctrl+Z restores the names.
10. **Own parent = reorder:** select `Sprite` and `Collision`, R-drag into `Player`'s own range and pick the last slot: they move to the end as a block (`Camera` first).
11. **Invalid targets:** with a group selected, R-drag: no gravity circle on any member, on anything inside a member's branch, or inside an instance; releasing outside every range cancels (glides back).
12. **Selected parent + child:** select `Player` and its `Camera`; drag `Player`: only `Player` counts (its branch moves with it anyway; status shows a single-node move).
13. **Esc / alt-tab:** Esc or leaving the editor mid group drag cancels; everything glides back.

---

## v0.8: free placement inside zones

Setup: `samples/small.tscn`, Mind Map tab. Toolbar: new *Free Placement* toggle (off by default).

1. **Tests:** 72 tests, 72 passed.
2. **Off = as before:** drag `Camera` a little sideways inside its zone and drop: it glides back to the zone centre (distance kept).
3. **On:** turn *Free Placement* on (toolbar says so). Drag `Camera` sideways inside its zone and drop: it stays where dropped. The zone ring still shows while dragging; the link number doesn't change.
4. **Edges:** drag it towards the edge of its zone and drop: it stops a little short of the edge (doesn't touch the neighbouring zone).
5. **Reorder still works:** drag it well into another zone and drop: the order changes (numbers update, siblings re-flow) and it stays where dropped inside its new zone.
6. **Siblings keep their spots:** place two siblings off-centre, then drag a third: the placed ones stay inside their (moving) zones instead of jumping to the centres; after the drop they keep their spots.
7. **Toggle with placed nodes:** turn it off: placed nodes glide to their zone centres. Turn it back on: they glide back to where you placed them.
8. **Subtree:** a placed node's children move with it.
9. **Fan turn:** drag a parent's "1" handle: its children turn together, placed ones keep their offset inside their zones.
10. **Undo / Reset:** Ctrl+Z undoes a placement (glides back). *Reset Layout* clears placements (centres again).
11. **Saved:** with placements made, save and reopen the editor: the toggle is still on (remembered for this project only, not committed to Git), and placements are where you left them (sidecar).
12. **R and C unaffected:** R-drag reparent and C-drag connect behave as before; a reparent dropped into its own parent's range (reorder) stays where dropped when the toggle is on.

---

## v0.7.4: scripts from the map

Setup: `samples/small.tscn`, Mind Map tab. `Level` and `Player` have scripts (badge at the top right of their circles); `Score` has none.

1. **Tests:** 70 tests, 70 passed.
2. **Badge click:** click the script badge on `Player`: the editor switches to the Script tab with `sample_script.gd`. Back on the map, nothing was dragged or reselected.
3. **Badge vs node:** click the middle of `Player`: it selects as before (no script opened). Drag from the badge: nothing drags (a badge click is just a click).
4. **Menu, has script:** right-click `Player`: after Delete there's *Open Script* and *Detach Script*. *Open Script* opens it like the badge.
5. **Detach:** *Detach Script* on `Player`: the badge disappears right away; toolbar confirms. Ctrl+Z: script and badge back. (Its arrows stay.)
6. **Menu, no script:** right-click `Score`: *Attach Script…*. Godot's *Attach Node Script* dialog opens with *Inherits* = `Label` and path `res://samples/score.gd`.
7. **Create:** press Create: `score.gd` is created, attached to `Score` (badge appears), and the Script tab opens it. Ctrl+Z on the map detaches it (the file stays on disk, as in Godot).
8. **Load existing:** *Attach Script…* on another node without one and pick an existing script in the dialog (Load): it's attached.
9. **Built-in:** attach with *Built-in Script* ticked: works; the status says a built-in script; saving the scene keeps it.
10. **Not allowed:** inside an editable instance (e.g. `mixed.tscn` → `LevelA` insides), Attach/Detach are greyed; *Open Script* still works for nodes that have one.
11. **Connect still works:** hold C and drag from a badge: it starts a connect drag (C wins over the badge).

---

## v0.7.3: edit connections from the arrows

Setup: `samples/small.tscn` (fresh from Git, with its 5 connections), Mind Map tab.

1. **Tests:** 69 tests, 69 passed.
2. **Menu, one connection:** right-click the `Enemy1 → Player` arrow. A menu shows a greyed title `Enemy1.mouse_entered → Player._on_enemy_near()`, then *Go to Method*, *Edit Connection…*, *Disconnect*. Right-clicking a node still shows the node menu.
3. **Go to Method:** choose it: the Script tab opens `sample_script.gd` at `_on_enemy_near`.
4. **Disconnect:** right-click the arrow → *Disconnect*: the arrow disappears right away; toolbar confirms. Ctrl+Z: back (Node dock shows it again). Ctrl+Shift+Z: gone again. Undo once more to restore it.
5. **Several on one arrow:** right-click the `Pause → Level ×2` arrow: one submenu per connection (`Pause.pressed → …`, `Pause.button_down → …`) each with the three actions, then *Disconnect All (2)*. Disconnect All removes both in one undo step.
6. **Edit:** right-click `Player → Level` → *Edit Connection…*: the dialog is titled *Edit Connection*, button *Save*, with `input_event` selected and `_on_player_input` filled in. The line says "No changes yet" and Save is greyed.
7. **Edit options only:** tick *Deferred*: line says "Saves the new options", Save enabled. Save: Node dock shows the connection as deferred. Ctrl+Z restores it as before.
8. **Edit method:** edit again, type a new method name `_on_player_input_new`: the stub note appears; Save. The arrow stays, hover shows the new method, the stub is in the script. One Ctrl+Z puts the old connection back (the stub stays, as with connecting).
9. **Edit signal:** edit `Enemy1 → Player`, pick `mouse_exited` instead: saved as `Enemy1.mouse_exited → Player._on_enemy_near()`.
10. **Self loop:** right-click the loop on `Player`: same menu for `Player.mouse_entered → Player._on_mouse_entered()`.
11. **Inherited:** in `mixed.tscn` with `LevelA` editable and expanded, right-click a dashed arrow inside it: *Go to Method* works; *Edit* and *Disconnect* are greyed (hover: saved in an instanced scene).
12. **Collapsed:** collapse `Enemies`, right-click the dashed `Enemies → Player` arrow: the menu names the real `Enemy1…` connection and Disconnect works.
13. **Engine method:** connect something to an engine method (e.g. `Score` `resized` → `Pause` `hide` via *Pick…*), then *Go to Method* on it: the toolbar explains it isn't in a script; nothing opens.

---

## v0.7.2: Connect dialog fixes

Fixes from the v0.7.1 test. v0.7.1 items still apply.

1. **Tests:** 69 tests, 69 passed.
2. **No typing on open:** hold C, drag `Score` → `Level`, release and keep holding C a moment. The filter box stays empty (no "cccc"); the Cancel button has focus.
3. **Reason shown:** with no signal picked, the bottom of the dialog shows an orange ⚠ line "Pick a signal of Score." Hover the greyed Connect button: same text as a tooltip.
4. **Each reason:** try a duplicate (`Pause` `pressed` → `Level` `_on_pause_pressed`) → ⚠ "Already connected…"; a new method on `Score` (no script) → ⚠ "Score has no script…"; an invalid name like `1abc` → ⚠ "Enter a valid method name." A valid choice turns the line green ✔ ("Uses the existing method…" / "…a stub will be added…").
5. **Go to method:** tick *Go to method after connecting*, connect `Score` `resized` → `Level` with a new name. The editor switches to the Script tab with `sample_script.gd` open at the new function. Repeat with an existing method: it opens at that one.
6. **Back to normal:** return to the Mind Map tab: no stray connect mode (a plain click selects, a drag reorders).

---

## v0.7.1: connect signals by dragging (hold C)

Setup: `samples/small.tscn`, Mind Map tab. Close `sample_script.gd` in the Script editor for items 2–7 (item 8 covers the open case).

1. **Tests:** 69 tests, 69 passed.
2. **Gesture:** click the map, hold **C**: the toolbar says Connect mode. Press on `Pause`, drag: a violet arrow follows the mouse with a ring on `Pause`. Over another node it snaps to it with a ring there. Release on empty space: nothing happens.
3. **Dialog:** hold C, drag `Score` → `Level`, release. *Connect a Signal* opens: "From Score → to Level"; signals grouped `Label`, `Control`, `CanvasItem`, `Node`, `Object` with argument types; filter box works.
4. **Default name:** pick `resized()`: the method fills in `_on_score_resized`; the note says a stub will be added to `sample_script.gd`. Connect.
5. **Result:** a `Score → Level` arrow appears right away; toolbar: "Connected Score.resized → Level._on_score_resized() · added … to sample_script.gd". Open `sample_script.gd`: the new function is at the end with two blank lines before it, tab-indented, `-> void`, `pass # Replace with function body.`
6. **Args typed:** connect `Player`'s `input_event` to `Level` with a new name `_on_player_input_2`: the stub is `func _on_player_input_2(viewport: Node, event: InputEvent, shape_idx: int) -> void:`.
7. **Existing method:** connect `Pause` `toggled` → `Level`, press *Pick…*, choose `_on_pause_pressed`: note says it uses the existing method; nothing is added to the script.
8. **Script open in the editor:** open `sample_script.gd` in the Script editor, come back to the map, connect `Score` `visibility_changed` → `Level` with a new method. The view flicks to Script and back; the stub is in the open script (tab shows unsaved). Save it.
9. **Rules:** connect into `Score` (no script) with a new name: Connect is greyed, note says to attach a script or pick a method. Pick an existing engine method (e.g. `hide`) instead: allowed. Re-connecting the same signal + method: greyed "Already connected".
10. **Self connection:** hold C, drag `Player` onto itself: dialog opens; default name follows `_on_{signal_name}`. Connect: a loop appears.
11. **Options:** connect with Deferred + One Shot; check in the Node dock that the connection has those flags.
12. **Undo:** Ctrl+Z removes the last connection (arrow gone within ~0.5 s); Ctrl+Shift+Z brings it back. (A created stub stays in the script, as with Godot's own dialog.)
13. **Go to method:** tick *Go to method after connecting*, connect: the Script editor opens at the function.
14. **Cancel paths:** Esc mid-drag cancels it. Release C mid-drag: the drag continues until mouse release. Alt-tab mid-drag: drag cancelled. Esc / Cancel in the dialog: nothing connected.
15. **Save/reload:** save the scene, Scene → Reload Saved Scene: new connections are still there (arrows shown).

---

## v0.7: signal connections drawn on the map

Read-only this version; connecting by drag is v0.7.1. `samples/small.tscn` now has 5 saved connections (if you saved changes to `small.tscn` during earlier tests, discard them before pulling, or Git will refuse).
Setup: `samples/small.tscn`, Mind Map tab.

1. **Tests:** 65 tests, 65 passed.
2. **Arrows:** violet curved arrows: `Pause → Level` (with **×2**), `Player → Level`, `Enemy1 → Player`, and a small loop on `Player` (connected to itself). Arrowheads point at the target; arrows start and stop at the node edges.
3. **Both directions bow apart:** in the Node dock (Signals tab), select `Level`, connect its `ready` signal to `Player`, method `_on_mouse_entered` (already in the sample script). Within ~0.5 s a `Level → Player` arrow appears, bowing the other way from `Player → Level`.
4. **Hover:** hover the `Pause → Level` arrow: it thickens and the toolbar lists `Pause.pressed → Level._on_pause_pressed()  |  Pause.button_down → Level._on_pause_pressed()`.
5. **Live update:** disconnect one of those two in the Node dock: within ~0.5 s the ×2 goes away. Ctrl+Z brings it back.
6. **Collapse:** collapse `Enemies`: the `Enemy1 → Player` arrow now starts at `Enemies`, dashed; hover says an end is inside a collapsed branch. Expand: solid again from `Enemy1`.
7. **Selection focus:** select `Player`: arrows not touching `Player` fade; select nothing: all full strength.
8. **Toggle:** *Signals* toolbar button off: arrows gone (no hover); on: back.
9. **Glide:** drag a node with arrows: arrows follow smoothly; on drop they glide with the nodes.
10. **Instances:** open `mixed.tscn`, turn on Editable Children for `LevelA`, expand it: its internal connections show **dashed** (they belong to `small.tscn`); hover says "from an instanced scene".
11. **Performance:** `large.tscn` (no connections) is as smooth as before.

---

## v0.6.6: Instantiate uses Godot's Quick Open again, with Godot's error popups

Setup: `samples/small.tscn` open, Mind Map tab.

1. **Tests:** 61 tests, 61 passed.
2. **Same dialog as the Scene dock:** right-click `UI` on the map → *Instantiate Child Scene…*. Godot's Quick Open ("Instantiate Scene" / scene search) opens, listing the samples, same as the Scene dock's own.
3. **Instantiate:** pick `deep.tscn`. It appears under `UI` (instance badge, last zone, selected). One Ctrl+Z removes it.
4. **Recursion popup:** pick `small.tscn` (the open scene). A popup says *Cannot instantiate the scene 'res://samples/small.tscn' because the current scene exists within one of its nodes.* Nothing is added.
5. **Nested recursion:** pick `mixed.tscn` (it contains `small.tscn`). Same popup, nothing added. Compare with the Scene dock doing the same: same message.
6. **Cancel:** open Quick Open and press Esc: nothing changes.

---

## v0.6.5: sample scenes get UIDs

The sample `.tscn` files had no `uid=` in their header, so Godot's own Quick Open lists (including the Scene dock's *Instantiate Child Scene*) skipped them. Each sample now has a UID, and `mixed.tscn` references its instanced scenes by UID too. No plugin code changed apart from the version.

1. **Tests:** 61 tests, 61 passed.
2. **Godot's own dialog:** after pulling, click into the editor so it rescans. Scene dock → right-click a node → *Instantiate Child Scene*: the samples are listed now. (If not, Project → Reload Current Project.)
3. **Map menu:** right-click a node on the map → *Instantiate Child Scene…*. Note what happens: (a) a file dialog titled "Instantiate Child Scene under …" opens, (b) nothing opens, or (c) it opens but is empty. Report which, plus any red text in the Output panel.
4. **Then:** run the v0.6.4 items 3–7 if the dialog opened.
5. **No new warnings:** opening `mixed.tscn` gives no UID mismatch warnings in Output.

---

## v0.6.4: Instantiate Child Scene uses a file dialog

Fixes v0.6.3 item 6: Godot's Quick Open only lists files that have a UID, and the sample scenes have none, so the list was empty.

1. **Tests:** 61 tests, 61 passed.
2. **Dialog:** right-click `UI` → *Instantiate Child Scene…*. A file dialog titled "Instantiate Child Scene under UI" opens, showing project folders and scene files (`.tscn`, `.scn`, `.res`).
3. **One scene:** pick `samples/mixed.tscn`, Open. It appears under `UI` as an instance, in the last zone, selected. One Ctrl+Z removes it.
4. **Several:** open it again, Ctrl/Shift-select `deep.tscn` and `wide.tscn`, Open. Both appear under the node, both selected; one Ctrl+Z removes both. Picking the same scene twice gives unique names (`Name`, `Name2`).
5. **Cycle:** pick `small.tscn` while editing `small.tscn`: nothing added; the toolbar says it would contain this scene. Pick it together with a valid scene: the valid one is added, the toolbar names the skipped one.
6. **Cancel:** open the dialog and cancel: nothing changes; a later *Add Child Node…* still targets the right parent.
7. **Remembers folder:** the dialog reopens in the last folder used.

---

## v0.6.3: right-click menu: add, instantiate, rename, duplicate, delete

Setup: `samples/small.tscn`, Mind Map tab. After each change, check the Scene dock matches and Ctrl+Z / Ctrl+Shift+Z undo/redo it in one step (Edit menu shows "Mind Map: …").

1. **Tests:** 61 tests, 61 passed.
2. **Menu:** right-click `Player`. It becomes selected (green) and a menu shows *Add Child Node…*, *Instantiate Child Scene…*, *Rename (F2)*, *Duplicate (Ctrl+D)*, *Delete (Del)*.
3. **Add child:** *Add Child Node…* opens Godot's Create Node dialog. Pick `Marker2D`. It appears as `Player`'s last child, grows out into the last zone, and is selected. Add another: it's named `Marker2D2`.
4. **Add a script class:** if the project has a `class_name` script extending a Node type, pick it in the dialog: the node gets that script and is named after the class. (Skip if none.)
5. **Empty space:** right-click empty map space: *Add Child Node…* adds under the root (`Level`); Rename/Duplicate/Delete are greyed out or act on the root only where allowed (Rename works, Duplicate/Delete greyed).
6. **Instantiate:** *Instantiate Child Scene…* on `UI` opens Quick Open for scenes. Pick `samples/mixed.tscn`. It appears under `UI` as an instance (instance badge). Try instantiating `small.tscn` into itself: the toolbar refuses ("the scene would contain itself") and nothing changes.
7. **Rename inline:** select `Camera`, press F2 (or menu *Rename*). A box opens under the node with the name selected. Type `MainCamera`, Enter: renamed in the Scene dock. Esc cancels; clicking elsewhere commits. Rename `Enemy1/Sprite` to `Sprite` again → nothing happens; renaming `Enemy2` to `Enemy1` becomes `Enemy3` (unique).
8. **Rename keeps layout:** move a node further out, rename it: its distance stays.
9. **Duplicate:** select `Enemy1`, Ctrl+D. `Enemy3` (or the next free name) appears right after it with its `Sprite`, both owned by the scene (they save with it), and is selected. Its distance/collapse match the original.
10. **Multi:** Ctrl+click `Score` and `Pause`, right-click one of them: the menu says *Duplicate 2 Nodes* / *Delete 2 Nodes*. Duplicate: both copied next to their originals in one undo step.
11. **Delete:** select `Enemies`, press Delete. The whole branch goes. Ctrl+Z brings it back in the same place in the order, with its layout (distances, collapse) and still owned (save, reopen: it's there).
12. **Delete multi:** select `Sprite` (under Player) and `Player`, Delete: only `Player` is deleted (its child goes with it); one undo restores both.
13. **Not allowed:** right-click a node inside an editable instance (e.g. in `mixed.tscn`'s insides): add/rename/duplicate/delete are greyed out. The root can't be duplicated or deleted.
14. **Shortcuts only on the map:** with the map focused Delete/F2/Ctrl+D act on the selection; clicking in the Scene dock and pressing Delete still uses Godot's own (with its confirmation).
15. **Save:** save the scene and reload it (Scene → Reload Saved Scene): added, renamed, duplicated and deleted nodes are as you left them; the sidecar has no entries for deleted nodes.

---

## v0.6.2: focus-loss fix + faster reparent mode

Fixes v0.6.1 item 15 and the lag in big scenes. v0.6.1 items 2–14 still apply.

1. **Tests:** 56 tests, 56 passed.
2. **Focus loss mid R-drag:** start an R-drag, alt-tab away, release R and the mouse, come back. The node has glided back to where it was, no circles, nothing changed.
3. **Focus loss, R only:** hold R (circles showing), alt-tab, release R, come back. No circles.
4. **Focus loss mid plain drag:** start a normal drag, alt-tab, release, come back. The node glides back; no stuck drag.
5. **Release outside the editor:** start a drag, move the mouse off the editor window, release there, move back in. The drag is cancelled (node glides back).
6. **Speed, large scene:** open `samples/large.tscn`, Frame All, R-drag a node with a big branch across the map. It should feel about as smooth as a plain drag.
7. **Speed, zoomed in:** zoom in so circles are big, R-drag around. Still smooth.
8. **Circles look:** circles are thinner, non-antialiased dashes now; the active one is still brighter and thicker.

---

## v0.6.1: hold R to reparent, gravity ranges, slot choice

Replaces v0.6's hover-to-reparent. Items 6, 7 and 9–15 of v0.6 still apply (use R-drag where they say drag onto).
Setup: `samples/small.tscn`, Mind Map tab.

1. **Tests:** 56 tests, 56 passed.
2. **Plain drag never reparents:** drag `Camera` over `UI` and any sibling, then release. It only reorders among `Player`'s children; no glow, no ghost link.
3. **Sibling into sibling:** hold R and drag `Enemy1` onto `Enemy2`'s range, release. `Enemy1` becomes a child of `Enemy2` (this failed in v0.6).
4. **Gravity circles:** hold R with nothing dragged (click the map first so it has focus). Faint dashed circles appear round every node; bigger nodes have bigger circles. Release R: they disappear.
5. **Free move:** hold R and drag a node with siblings. Its siblings don't move; no zone ring round the old parent; its old link fades. Its own branch follows it.
6. **Only valid targets:** while R-dragging, circles show only where it can go: not on itself, its own branch, or instance insides.
7. **Slot ring:** enter `UI`'s range. `UI` glows, a dashed ghost link joins it, and a ring of numbered slots (one more than `UI`'s children) appears with the hovered slot highlighted. Circle round `UI`: the highlight follows the angle. The toolbar reads "Release to place Camera under UI as child k of n".
8. **Place at a slot:** release on slot 1. In the Scene dock `Camera` is now `UI`'s first child; the map shows it in zone 1. Repeat for a middle slot and the last slot.
9. **Own parent = reorder:** R-drag `Camera` within `Player`'s range and release on another slot. It reorders (toolbar says "reorder"), parent unchanged.
10. **Cancel outside:** R-drag a node into empty space (outside every circle) and release. Nothing changes; it glides back. Esc while R-dragging also cancels.
11. **Overlap:** where two circles overlap, the node it's deeper into (closer relative to its range) wins.
12. **Toggle mid-drag:** start a plain drag, press R: switches to free move with circles. Release R mid-drag: back to zone reorder with siblings re-flowing.
13. **R held first:** hold R, then press and drag a node: reparent mode is on from the start.
14. **Undo/redo:** Ctrl+Z after a slot placement restores the old parent and order; Ctrl+Shift+Z puts it back at the same slot.
15. **Focus loss:** hold R, alt-tab away, release R, come back. Reparent mode is off (no circles).

---

## v0.6: reparent by drag + layouts that survive renames and moves

Setup: `samples/small.tscn`, Mind Map tab.

1. **Tests:** 54 tests, 54 passed.
2. **Ghost chain:** drag `Camera` and hold it over `UI` for a moment. `UI` gets a white glow, a dashed line joins `UI` to `Camera`, the old link to `Player` fades, `Player`'s zone ring disappears, and the toolbar says "release to reparent under UI".
3. **No flicker:** sweep `Camera` quickly across several nodes without stopping. Nothing arms until it rests on one (~0.15 s).
4. **Reparent:** release over `UI`. In the Scene dock `Camera` is now the last child of `UI`; on the map it glides into `UI`'s fan as its last zone.
5. **Back out:** move off a target before releasing. The glow and chain disappear and it's a normal zone drop again.
6. **Undo/redo:** Ctrl+Z puts `Camera` back under `Player` at its old position in the order; Ctrl+Shift+Z redoes. Edit menu: "Mind Map: Reparent Camera under UI".
7. **Name clash:** drag `Enemy1/Sprite` onto `Enemy2` (which has its own `Sprite`). It arrives as `Sprite2`. Undo restores the name and place.
8. **Not allowed:** a node can't be dropped onto itself, its own parent (that's a normal zone drop), anything inside its own branch, or into instance insides; no glow appears there. The root can't be dragged.
9. **Transforms kept:** in a 2D scene, reparent a Sprite2D under a moved/rotated Node2D. In the 2D view it stays where it was on screen (like the Scene dock).
10. **Subtree layout follows:** give `Enemy1` a custom distance and collapse it, then reparent `Enemies` under `UI`. `Enemy1` keeps its distance and stays collapsed.
11. **Rename in the Scene dock:** move a node further out on the map, then rename it in the Scene dock. It keeps its distance (and collapse state). The sidecar updates with the new name after ~1 s.
12. **Reparent in the Scene dock:** drag a node with a custom distance onto another parent in the Scene dock. Its layout follows.
13. **Move the scene file:** in the FileSystem dock, move `small.tscn` into a new folder (or rename it). Its sidecar moves to match under `.mindmap/`, and the map layout is unchanged. Move it back afterwards.
14. **Move a folder:** rename the `samples` folder. All sidecars move with it. Rename it back.
15. **Delete a scene:** duplicate `small.tscn`, give the copy a layout (move a node), then delete the copy in the FileSystem dock. Its sidecar is deleted too.

---

## v0.5.1: auto-save + Focus Selected

Setup: `samples/small.tscn`, Mind Map tab. Keep `.mindmap/samples/small.tscn.json` open in a text editor that reloads on change (or watch `git status`).

1. **Tests:** 48 tests, 48 passed.
2. **Saves after a drop, not during:** drag `Player` around for a few seconds without releasing. The file doesn't change. Release: about a second after it lands, the file updates (without Ctrl+S).
3. **Burst = one save:** make three quick changes (move a node, turn a fan, collapse a node) within a second of each other. The file is written once, about a second after the last change.
4. **Undo/redo and Reset Layout:** each also auto-saves about a second later.
5. **Pan/zoom alone don't save:** pan and zoom around. The file doesn't change. The next layout change (or Ctrl+S) saves the new view along with it.
6. **Back to auto:** *Reset Layout* + *Expand All*. About a second later the file is deleted.
7. **Focus Selected:** select `Enemy2` in the Scene dock, pan far away, click *Focus Selected*. The map glides back so `Enemy2` is centred; zoom stays the same.
8. **Focus several:** Ctrl+click `Camera` and `Score`, then *Focus Selected*. The map centres on the group.
9. **Focus a hidden node:** collapse `Enemies`, select `Enemy1` in the Scene dock, *Focus Selected*. The map centres on `Enemies` (green halo).
10. **Nothing selected:** clear the selection, *Focus Selected*. The toolbar says there's nothing to focus on; the map doesn't move.
11. **Interrupt:** start a Focus glide and immediately scroll or drag. The glide stops and your input wins.

---

## v0.5: saved layout (sidecar files)

Each scene's map layout is now saved to `res://.mindmap/<scene path>.json` whenever the scene is saved.
The folder doesn't show in Godot's FileSystem dock (dot-folders are hidden); look in your file explorer or `git status`.

1. **Tests:** 47 tests, 47 passed.
2. **Save:** open `samples/small.tscn`. On the map: move `Player` further out, turn the root fan with its "1" handle, collapse `Enemies`, and pan/zoom a bit. Press Ctrl+S. `.mindmap/samples/small.tscn.json` now exists.
3. **File contents:** open the file in a text editor. It shows `nodes` (Player's angle/distance), `fans` (the root "." rotation), `collapsed` (Enemies: true), `view`, and `scene_uid`. Keys are sorted; numbers are rounded.
4. **Reload:** close and reopen the Godot project (or close the scene tab and reopen it). The Mind Map shows the same layout, the same collapse, and the same pan/zoom.
5. **No churn:** save again without changing anything. The file isn't rewritten (`git status` shows no new change after the first commit of it).
6. **Collapse-only changes:** collapse/expand something (this doesn't mark the scene modified), then *Scene → Save All Scenes* (or make any edit and Ctrl+S). The collapse choice is saved.
7. **Back to auto:** *Reset Layout*, *Expand All*, then save. The sidecar file is deleted (nothing left worth saving).
8. **New scene:** create a new scene with a few nodes, arrange it on the map, then save it as `samples/new_test.tscn`. Its sidecar appears and keeps the layout. (Delete both files afterwards.)
9. **Save As:** open `small.tscn`, *Scene → Save Scene As* `samples/small_copy.tscn`. The copy gets its own sidecar with the same layout; `small.tscn.json` is untouched. (Delete the copy afterwards.)
10. **Untouched scenes:** saving a scene you never opened on the Mind Map doesn't create a sidecar.
11. **Hand-broken file:** put garbage in a sidecar and reopen the scene. The map just uses the automatic layout (no errors), and the next save writes a clean file.
12. **Feel:** is saving on scene save right, or should it save as soon as the layout changes?

Known limits: renaming a node (or moving the scene file in the FileSystem dock) loses that node's / scene's saved layout for now (FB-027).

---

## v0.4: selection sync

Setup: `samples/small.tscn`, Mind Map tab open.

1. **Tests:** 40 tests, 40 passed.
2. **Scene dock → map:** click `Enemy1` in the Scene dock. On the map it turns green (tinted fill + thick green outline), and **the editor stays on the Mind Map tab** (it doesn't jump to 2D).
3. **Multi-select:** Ctrl+click `Camera` in the Scene dock as well. Both are green.
4. **Hidden selection:** collapse `Enemies`, then select `Enemy1` in the Scene dock. `Enemies` gets a green halo (the selection is inside it). Expand it: `Enemy1` itself is green.
5. **Map → editor:** click `UI` on the map (no drag). It's selected in the Scene dock and shown in the Inspector, and it's green on the map.
6. **Click the root:** click `Level` on the map: it's selected.
7. **Ctrl+click on the map:** Ctrl+click `Player`: it's added to the selection. Ctrl+click it again: removed.
8. **Click empty space:** a still click on empty space clears the selection. A drag on empty space only pans (selection kept).
9. **Drag doesn't select:** dragging a node into another zone doesn't change the selection.
10. **Other tabs unchanged:** switch to the 2D tab and click a node in the Scene dock. 2D works as normal (gizmos, selection box). Back on the Mind Map tab, that node is green.
11. **Instance insides:** in `mixed.tscn`, turn on Editable Children for `LevelA`, expand it, select one of its inner nodes, then collapse `LevelA` again. `LevelA` shows a green halo.
12. **Feel:** is green readable on your theme? Should the map pan to a node selected in the Scene dock when it's off-screen?

---

## v0.3.1: collapse look polish

Setup: `samples/small.tscn`, Mind Map tab.

1. **Tests:** 36 tests, 36 passed.
2. **No stacked disc:** collapse `Enemies`. There's no second disc behind it any more; instead a soft accent halo ring sits just outside its circle.
3. **Pill on top:** the "+2" pill sits straight above `Enemies`, clear of its name label underneath.
4. **Hover "−" on top too:** hover `Player`: the "−" pill appears above it.
5. **Clear of the "1" handle:** hover `Enemies` (expanded) and turn its fan with the "1" handle until the handle points straight up. The "−" pill moves to the top-right instead of sitting on the handle.
6. **Zoomed out:** the halo still marks collapsed nodes when the pill is too small to show.

---

## v0.3: collapse / expand

New: a collapse button on every node with children, "+N" pills on collapsed nodes, and *Expand All* / *Collapse All* in the toolbar.
Setup: `samples/small.tscn`, Mind Map tab.

1. **Tests:** 36 tests, 36 passed.
2. **Button on hover:** hover `Enemies`. A small "−" pill appears at the end of its fan (the opposite end from its "1" handle). Hover `Player`: same. Hover a leaf (`Sprite`): no button. The root never gets one.
3. **Collapse:** click `Enemies`' "−". Its children disappear, `Enemies` gets a stacked "folded" look and an accent "+2" pill, and the rest of the map glides into the freed space.
4. **Expand:** click the "+2". `Enemy1` and `Enemy2` grow out of `Enemies` and glide into place.
5. **Hover info:** hovering a collapsed node shows "collapsed (N hidden)" in the toolbar.
6. **Collapse All / Expand All:** *Collapse All* folds every node with children except the root. *Expand All* opens everything.
7. **Editable Children default:** in `mixed.tscn`, turn on Editable Children for `LevelA`. Within about half a second `LevelA` shows a "+3" pill (collapsed by default) instead of spilling its insides. Click it to expand.
8. **Choice remembered:** collapse `Spawner`, switch to another scene tab and back. It's still collapsed (for this editor session).
9. **Not in undo:** collapsing/expanding doesn't add Ctrl+Z steps and doesn't mark the scene as modified (*).
10. **Reset Layout leaves collapse alone:** collapse something, *Reset Layout*. Positions reset; the node stays collapsed.
11. **Drag with collapse:** drag a collapsed node into another zone. It reorders normally; its pill follows it.
12. **Large scene:** in `large.tscn`, *Collapse All*, then expand a few branches. Everything stays smooth.
13. **Feel:** pill size/placement OK? Should collapsed nodes show the direct child count (now) or the total hidden?

---

## v0.2.3: zones only, always-on numbers, graceful float

The toolbar no longer has *Zones/Free* or *Numbers*: zones and numbers are simply how the map works now.
Setup: `samples/small.tscn`, Mind Map tab.

1. **Tests:** 31 tests, 31 passed.
2. **Toolbar:** shows *Frame All · Refresh · Reset Layout* and the status line only. Numbers are on every link.
3. **Float on drop:** drag `Player` into zone 3 and release. It glides quickly (about a quarter second) into the centre of its zone instead of snapping, and its subtree glides with it.
4. **Float while re-flowing:** while dragging, `Enemies` and `UI` glide to their new places rather than jumping. The dragged node itself stays glued to the mouse.
5. **Float on cancel:** drag, then press Esc. Everything glides back.
6. **Float on undo/redo:** Ctrl+Z / Ctrl+Shift+Z after a reorder: the nodes glide between orders.
7. **Float on Scene dock reorder:** move a node up or down in the Scene dock. The map glides to the new order.
8. **Float on Reset Layout:** turn a fan and move a few nodes, then *Reset Layout*. Everything glides home.
9. **Fan turning stays direct:** dragging a "1" handle turns the fan exactly with the mouse (no lag).
10. **No float on scene switch:** switching scene tabs shows the other map straight away (no flying nodes).
11. **Large scene:** in `large.tscn`, reorder a root child. The re-flow glides smoothly and the editor stays responsive.
12. **Feel:** is the float speed right (faster/slower)?

---

## v0.2.2: ordering experiment, numbered links + order zones

New toolbar controls: **Zones / Free** (ordering mode, starts on Zones) and **Numbers** (on).
Setup: `samples/small.tscn`, Mind Map tab.

1. **Tests:** 29 tests, 29 passed.
2. **Numbers:** each link shows a small numbered pill (1, 2, 3…) matching the Scene-dock order under that parent. Untick *Numbers*: they disappear.
3. **Zone ring:** in Zones mode, start dragging `Player`. A ring of numbered wedges (1, 2, 3) appears around `Level`, with the zone under the mouse highlighted.
4. **Live re-flow:** keep dragging `Player` into zone 3. `Enemies` and `UI` slide into their new places while you drag, and the link numbers update. The toolbar says "release to reorder: zone 1 → 3 of 3".
5. **Snap on release:** release. `Player` snaps to the centre of zone 3 (keeping roughly the distance you dropped it at), and the Scene dock shows it last.
6. **Turn the fan:** hover `Level`. A small accent "1" handle appears at 12 o'clock just outside it. Drag the handle round: the whole fan turns, and the toolbar shows the angle. Release: it stays. Ctrl+Z turns it back.
7. **Rotate a nested fan:** hover `Enemies` (2 children): its "1" handle sits at the start of its forward fan. Turn it. Only Enemies' children move.
8. **Order after rotation:** with the root fan turned, drag a child into zone 1. It becomes the first child in the Scene dock, wherever zone 1 now sits.
9. **Free mode:** switch to *Free*. The map behaves exactly like v0.2 (stay-where-dropped, reorder past a sibling); fan rotations are ignored and the "1" handle doesn't show. Switch back to *Zones*: the rotations come back.
10. **Undo:** Ctrl+Z / Ctrl+Shift+Z step through moves, reorders and fan turns one at a time. Edit menu labels: "Mind Map: Reorder …", "Mind Map: Move …", "Mind Map: Rotate fan of …".
11. **Reset Layout:** clears manual distances **and** fan rotations. Ctrl+Z restores both.
12. **Esc:** press Esc during a zone drag or a fan turn. Everything jumps back.
13. **Instance insides:** in `mixed.tscn` (Editable Children on `LevelA`), drag an inner node: the zones show, but nothing re-flows, and on release it returns to its own zone.
14. **Wide fan:** `wide.tscn`, drag a child of the root. 45 zones show; numbers are readable when zoomed in.
15. **Comparison:** which reads the order best: numbers alone, zones alone, or both? Keep Zones, Free, or a mix? Anything to change (zone width, when zones show, handle placement)?

---

## v0.2.1: live refresh for Editable Children + scripts, strict typing

1. **Tests:** 21 tests, 21 passed.
2. **No warnings:** open the project. Output shows no errors and no "untyped declaration" warnings (these now count as errors, so the plugin would fail to load if any slipped through).
3. **Editable Children:** in `mixed.tscn` with the Mind Map tab open, right-click `LevelA` in the Scene dock → Editable Children. Within about half a second its insides appear on the map without touching anything. Turn it off again: they disappear.
4. **Script badge:** attach a script to any node with no badge (Scene dock → Attach Script). The script badge appears within about half a second. Detach it: the badge goes.
5. **Idle cost:** leave the Mind Map tab open on `large.tscn` for a minute. The editor stays smooth (the check only runs while the tab is visible).

---

## v0.2: drag, tethered subtrees, reorder

Setup: open the project, then open `samples/small.tscn` and the **Mind Map** tab.

1. **Tests:** 20 tests, 20 passed.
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
2. Tests: 13 tests, 13 passed.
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
