@tool
extends Control
## Draws the mind map and handles pan, zoom, hover, dragging and fan rotation.
##
## Map objects are drawn shapes with manual hit testing (no child Controls).
## World space = layout coordinates; screen = _offset + world * _zoom.
##
## Ordering uses zones: while a child is dragged, its parent shows a ring of
## numbered zones; the siblings re-flow live, and on release the child settles
## into the centre of its zone. Hovering a parent shows a ↻ rotation handle that turns
## the fan. Every link shows the child's order (1, 2, 3...).
##
## Positions never jump: what is drawn (_display) glides towards the layout
## targets (_positions) with a quick ease-out, so drops, re-flows, undo and
## Scene-dock changes all float into place.
##
## Left-drag a node to move it; left-drag empty space or the root, or
## middle-drag anywhere, to pan. Wheel zooms, F frames all, Esc cancels a drag.

signal hovered_changed(index: int)
## While dragging: where the node would land among its siblings.
signal drag_preview(index: int, order_index: int)
## Drag released: new override value and sibling order position.
signal node_dropped(index: int, value: Vector2, order_index: int)
signal drag_cancelled
## While turning a fan: the parent and its rotation so far.
signal rotate_preview(index: int, fan_rotation: float)
## Fan rotation released.
signal fan_rotated(index: int, fan_rotation: float)
## The collapse/expand button of a node was clicked.
signal collapse_toggled(index: int)
## Reparent mode: the dragged node is in [param target]'s range and would
## become its child at [param slot] (-1 / -1 = not in any range).
signal reparent_preview(index: int, target: int, slot: int)
## Reparent mode: released in [param target]'s range at [param slot].
signal node_reparented(index: int, target: int, slot: int)
## R held / released.
signal reparent_mode_changed(on: bool)
## A node was clicked (pressed and released without dragging).
## [param additive]: Ctrl or Shift was held.
signal node_clicked(index: int, additive: bool)
## Empty space was clicked (not dragged).
signal empty_clicked
## Right-click on the map: [param index] = node under the mouse, or -1.
signal context_requested(index: int, screen_pos: Vector2)
## An edit shortcut on the map: "delete" (Delete), "rename" (F2) or
## "duplicate" (Ctrl+D).
signal shortcut_pressed(action: String)
## The mouse is over signal link [param link] (-1 = none); see link_items().
signal link_hovered(link: int)
## The script badge of node [param index] was clicked (v0.7.4).
signal script_badge_clicked(index: int)
## Right-click on signal link [param link] (v0.7.3).
signal link_context_requested(link: int, screen_pos: Vector2)
## Connect mode (hold C): released a connect drag from [param from] on [param to].
signal connect_requested(from: int, to: int)
## C held / released.
signal connect_mode_changed(on: bool)
## v0.8.2: the mouse moved onto (index) or off (-1) a fan's rotation handle.
signal handle_hovered(index: int)
## v0.8.4: the "…" button on an arrow was clicked: show its connection table.
signal link_table_requested(link: int, screen_pos: Vector2)
## v0.8.1: a group drag (no R) ended: map index -> new override value.
signal group_moved(values: Dictionary)
## v0.8.1: a group R-drag was released in [param target]'s range at [param slot].
signal group_reparented(members: PackedInt32Array, target: int, slot: int)
## v0.9.1: keyboard navigation moved to [param index] (already asked to select it).
signal nav_moved(index: int)
## v0.9.1: Shift+F pressed: focus the selection.
signal focus_requested

const SceneModel := preload("../core/scene_model.gd")
const LayoutEngine := preload("../core/layout_engine.gd")
const MapStyle := preload("map_style.gd")
const MethodStub := preload("../core/method_stub.gd")

const ZOOM_MIN: float = 0.02
## How close (screen px) the mouse must be to a signal link to hover it.
const LINK_HIT_PX: float = 6.0
const ZOOM_MAX: float = 8.0
const ZOOM_STEP: float = 1.1
const FRAME_MARGIN: float = 0.9
const LABEL_MIN_PX: float = 7.0
const LABEL_MAX_PX: int = 40
const ICON_MIN_PX: float = 6.0
const BADGE_MIN_PX: float = 14.0
const LABEL_BOX_PX: float = 400.0
const DRAG_THRESHOLD_PX: float = 4.0
const PARENT_CLEARANCE: float = 4.0
const HANDLE_RADIUS_PX: float = 10.0
const HANDLE_GAP_PX: float = 14.0
const HANDLE_KEEP_PX: float = 40.0
const ZONE_ARC_STEP: float = 0.08
const COLLAPSE_RADIUS_PX: float = 9.0
const COLLAPSE_GAP_PX: float = 12.0
## If the ↻ rotation handle is within this angle of straight up, the pill shifts.
const PILL_AVOID_ANGLE: float = 0.55
const PILL_AVOID_SHIFT: float = 0.95
## Settling speed (1/s): higher = faster. ~14 settles in about a quarter second.
const SETTLE_RATE: float = 14.0
## Close enough to stop animating (world units).
const SETTLE_EPSILON: float = 0.25
## Gravity range (reparent mode) = radius * GRAVITY_SCALE + GRAVITY_PAD.
const GRAVITY_SCALE: float = 2.4
const GRAVITY_PAD: float = 18.0
## Focus Selected (v0.8.2): the selection fills about this share of the view,
## and v0.8.3 halves that zoom-in so the neighbours stay in view.
const FOCUS_FILL: float = 0.45
const FOCUS_STRENGTH: float = 0.5
## Focus glide (v0.8.3): ease-in-out over a time that grows with the trip.
const FOCUS_MIN_TIME: float = 0.35
const FOCUS_MAX_TIME: float = 1.2
## Link order numbers (v0.8.2): biggest size as a share of the parent's
## radius, and the share of the gap between the circles a pill may take.
const NUMBER_PARENT_SHARE: float = 0.4
const NUMBER_GAP_SHARE: float = 0.6
const NUMBER_FLOOR_PX: float = 5.0
## Connection labels (v0.8.4): no label on arrows shorter than this on screen;
## text must fit in this share of the arrow's length, else a "…" button.
const LABEL_MIN_CURVE_PX: float = 24.0
const LABEL_FIT_SHARE: float = 0.8
enum LabelMode { NONE, TEXT, MORE }
## Semantic zoom (v0.9): how much of a node is drawn, by its on-screen radius.
enum Detail { DOT, ICON, FULL }
## Keyboard navigation (v0.9.1).
enum Nav { UP, DOWN, LEFT, RIGHT }
const NAV_KEEP_IN_PX: float = 60.0   # pan when the target is closer than this to the edge
const DOT_BELOW_PX: float = 5.0        # smaller than this: a coloured dot only
const FULL_FROM_PX: float = 12.0       # from this: badges and every label
const NODE_FLOOR_PX: float = 2.5       # never drawn (or clickable) smaller than this
const LANDMARK_LABEL_PX: float = 10.0  # branch heads keep at least this label size
const LABEL_PAD_PX: float = 3.0        # spacing kept between labels
const LABEL_GRID_PX: float = 96.0      # cell size of the label overlap grid

enum Gesture { NONE, PAN, NODE_PRESS, NODE_DRAG, ROTATE, CONNECT }

var _model: SceneModel = null
var _layout: Dictionary = {}
var _children: Array[PackedInt32Array] = []
var _overrides: Dictionary = {}
var _rotations: Dictionary = {}
var _positions := PackedVector2Array()
var _display := PackedVector2Array()
# Instance id of the node drawn at each index (the model object is rebuilt in
# place, so it can't tell us what was drawn before).
var _display_ids := PackedInt64Array()
var _animating: bool = false
var _radii := PackedFloat32Array()
var _parents := PackedInt32Array()
var _style: MapStyle = null
var _offset := Vector2.ZERO
var _zoom: float = 1.0
var _hovered: int = -1
# Signal cross-links (v0.7): one entry per (from, to) pair of shown nodes:
# { "from", "to", "items": Array[Dictionary] (model connections),
#   "dashed": bool (inherited from an instance, or rolled up into a
#   collapsed node) }.
var _show_signals: bool = true
var _links: Array[Dictionary] = []
var _hovered_link: int = -1
# Free placement (v0.8): drops keep their angle inside the zone.
var _free_placement: bool = false
# Connect mode (v0.7.1): C held; while dragging, the node under the mouse
# (-1 = none) and the mouse position.
var _connect_mode: bool = false
var _connect_target: int = -1
var _connect_pos := Vector2.ZERO
var _frame_pending: bool = false

var _gesture: Gesture = Gesture.NONE
var _press_index: int = -1
var _press_pos := Vector2.ZERO
var _grab_offset := Vector2.ZERO
var _drag_value := Vector2.ZERO
var _drag_order: int = -1
var _drag_start_order := PackedInt32Array()
# Parent whose ↻ rotation handle (and collapse button) is shown on hover, or -1.
var _handle_owner: int = -1
var _rotate_start_angle: float = 0.0
var _rotate_start_value: float = 0.0
var _rotate_value: float = 0.0
# Click detection: what the left press landed on (-1 = empty) and modifiers.
var _click_target: int = -1
var _click_additive: bool = false
var _click_moved: bool = false
# Selection highlight: index -> 1 (selected) or 2 (selection hidden inside
# this collapsed node).
var _selected: Dictionary = {}
# Reparent mode (R held): the node whose range the dragged node is in, the
# slot it would take there, and the last drag position (for mode switches).
var _reparent_mode: bool = false
var _reparent_target: int = -1
var _reparent_slot: int = -1
var _last_drag_pos := Vector2.ZERO
# Reparent mode: 1 where node j can receive the dragged node (built once per
# drag/mode switch; can_reparent walks the scene tree, too slow per frame).
var _receivers := PackedByteArray()
# v0.8.1 group drag: top-level selected nodes moving together (leader = _press_index).
var _group := PackedInt32Array()
var _group_start: Dictionary = {}     # index -> (relative angle, distance) at drag start
var _group_world: Dictionary = {}     # index -> world position at drag start
var _group_values: Dictionary = {}    # index -> override value being previewed
# Smooth pan (Focus): target offset while gliding.
var _pan_target := Vector2.ZERO
var _pan_animating: bool = false
# Focus glide (v0.8.2): world point to centre and zoom to reach.
var _focus_center := Vector2.ZERO
var _focus_zoom: float = 1.0
var _focus_from_center := Vector2.ZERO
var _focus_from_zoom: float = 1.0
var _focus_time: float = 0.0
var _focus_duration: float = 0.5
var _on_handle: int = -1
var _subtree := PackedInt32Array()   # v0.9: shown descendants + hidden count, per node
var _nav_current_id: int = 0         # v0.9.1: instance id of the node the arrows move from
var _nav_last_child: Dictionary = {} # parent instance id -> child instance id (Down returns there)
# v0.8.4: connection labels, "…" buttons (rebuilt each draw) and the ↻ cursor.
var _show_labels: bool = false
var _label_buttons: Array[Dictionary] = []   # {link, center, radius}
var _hovered_button: int = -1                 # link index of the hovered "…"


func _init() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	set_process(false)


## One settling step from [param from] towards [param to] (frame-rate
## independent exponential ease-out; never overshoots).
static func settle(from: Vector2, to: Vector2, rate: float, delta: float) -> Vector2:
	return from.lerp(to, 1.0 - exp(-rate * delta))


func _process(delta: float) -> void:
	var busy: bool = false
	if _pan_animating:
		# Ease in and out: starts gently, speeds up on long trips, settles softly.
		# Centre glides in world space, zoom in log space, on the same curve.
		_focus_time += delta
		var u: float = clampf(_focus_time / _focus_duration, 0.0, 1.0)
		var e: float = ease_in_out(u)
		var center: Vector2 = _focus_from_center.lerp(_focus_center, e)
		_zoom = exp(lerpf(log(_focus_from_zoom), log(_focus_zoom), e))
		_offset = size * 0.5 - center * _zoom
		if u >= 1.0:
			_pan_animating = false
		else:
			busy = true
		queue_redraw()
	if _animating and _display.size() == _positions.size():
		var moving: bool = false
		var eps2: float = SETTLE_EPSILON * SETTLE_EPSILON
		for i: int in _display.size():
			var target: Vector2 = _positions[i]
			if _display[i].distance_squared_to(target) > eps2:
				_display[i] = settle(_display[i], target, SETTLE_RATE, delta)
				moving = true
			else:
				_display[i] = target
		if _gesture == Gesture.NODE_DRAG:
			_snap_subtree(_press_index)
		queue_redraw()
		if moving:
			busy = true
		else:
			_animating = false
	else:
		_animating = false
	if not busy:
		set_process(false)


## Glide the view so [param indices] (map indices) are centred and zoomed
## in to fill part of the view (a single node counts with its children).
## Never zooms out. Returns false when there is nothing to focus on.
func focus_on(indices: Array[int]) -> bool:
	if indices.is_empty() or _display.is_empty():
		return false
	var box := Rect2()
	var first: bool = true
	var shown: Array[int] = []
	for i: int in indices:
		if i >= 0 and i < _display.size():
			shown.append(i)
	var members: Array[int] = shown.duplicate()
	if shown.size() == 1:
		for c: int in _children[shown[0]]:
			members.append(c)
	for i: int in members:
		var r: float = _radii[i]
		var node_box := Rect2(_positions[i] - Vector2(r, r), Vector2(r, r) * 2.0)
		box = node_box if first else box.merge(node_box)
		first = false
	if first:
		return false
	# Half the v0.8.2 zoom-in: the box fills ~22% of the view, so neighbours show.
	_focus_zoom = focus_zoom(size, _zoom, box, FOCUS_FILL * FOCUS_STRENGTH, ZOOM_MAX)
	_glide_to(box.get_center(), _focus_zoom)
	return true


## Zoom at which [param world_box] fills [param fill] of [param view_size]
## (its tighter side), never below [param current] and never above [param max_zoom].
static func focus_zoom(view_size: Vector2, current: float, world_box: Rect2, fill: float,
		max_zoom: float) -> float:
	var w: float = maxf(world_box.size.x, 1.0)
	var h: float = maxf(world_box.size.y, 1.0)
	var fit: float = minf(view_size.x * fill / w, view_size.y * fill / h)
	return clampf(maxf(current, fit), current, maxf(max_zoom, current))


## Smooth ease-in-out (0..1 -> 0..1): slow start, fast middle, soft landing.
static func ease_in_out(u: float) -> float:
	var x: float = clampf(u, 0.0, 1.0)
	return x * x * x * (x * (x * 6.0 - 15.0) + 10.0)


## Focus glide time (s): longer for longer trips ([param trip_px] on screen)
## and bigger zoom changes ([param zoom_ratio]), between the min and max.
static func focus_duration(trip_px: float, zoom_ratio: float) -> float:
	var steps: float = log(1.0 + maxf(trip_px, 0.0) / 300.0) / log(2.0)
	steps += absf(log(maxf(zoom_ratio, 0.0001))) / log(2.0) * 0.5
	return clampf(FOCUS_MIN_TIME + 0.2 * steps, FOCUS_MIN_TIME, FOCUS_MAX_TIME)


## Font size (px) of a link's order number (v0.8.3). Full size is a share of
## the parent's radius; it scales with the link: [param gap] (world gap between
## the two circles) over [param ref_gap] (the auto-layout gap), so pulling a
## child closer shrinks it smoothly and pushing it back grows it again, up to
## the full size. It also never takes more than a share of the gap. × zoom.
static func link_number_px(parent_radius: float, gap: float, ref_gap: float, zoom: float) -> float:
	var full: float = clampf(parent_radius * NUMBER_PARENT_SHARE, 6.0, 20.0)
	var g: float = maxf(gap, 0.0)
	var ratio: float = clampf(g / maxf(ref_gap, 1.0), 0.0, 1.0)
	return minf(full * ratio, g * NUMBER_GAP_SHARE) * zoom


## Gap between child [param c] and its parent in the auto layout (world units).
func _auto_gap(c: int) -> float:
	var dist: PackedFloat32Array = _layout.get("distances", PackedFloat32Array())
	if c >= dist.size():
		return 1.0
	return dist[c] - _radii[_parents[c]] - _radii[c]


## View offset that puts the centre of [param world_box] in the middle of a
## view of [param view_size] at [param zoom].
static func focus_offset(view_size: Vector2, zoom: float, world_box: Rect2) -> Vector2:
	return view_size * 0.5 - world_box.get_center() * zoom


func _stop_pan_animation() -> void:
	_pan_animating = false


func _start_settle() -> void:
	if _display.size() != _positions.size():
		_display = _positions.duplicate()
	_animating = true
	set_process(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _frame_pending:
		frame_all()
	elif what == NOTIFICATION_MOUSE_EXIT:
		if _gesture != Gesture.ROTATE:
			_on_handle = -1
			_hovered_button = -1
			_refresh_cursor()
	elif what == NOTIFICATION_EXIT_TREE or (what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		_on_handle = -1
		_hovered_button = -1
		mouse_default_cursor_shape = Control.CURSOR_ARROW
	elif what == NOTIFICATION_FOCUS_EXIT or what == NOTIFICATION_APPLICATION_FOCUS_OUT \
			or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_on_focus_lost()


## Key and mouse releases made while the editor is in the background never
## arrive: drop any gesture in progress (it glides back) and leave reparent mode.
func _on_focus_lost() -> void:
	if _gesture == Gesture.NODE_DRAG or _gesture == Gesture.ROTATE:
		_cancel_gesture()
	elif _gesture != Gesture.NONE:
		_end_gesture()
	_set_reparent_mode(false)
	_set_connect_mode(false)


## Highlight [param selected]: index -> 1 (selected node) or 2 (a selected
## node is hidden inside this collapsed node).
func set_selection(selected: Dictionary) -> void:
	_selected = selected
	queue_redraw()


## [param overrides]: node index -> Vector2(relative angle, distance); only
## the distance is used. [param rotations]: parent index -> fan rotation.
## With [param animate], nodes glide from where they were drawn to their new
## places (matched by node, so reorders animate correctly).
func set_data(model: SceneModel, layout: Dictionary, overrides: Dictionary, rotations: Dictionary,
		style: MapStyle, animate: bool = true) -> void:
	var previous: Dictionary = {}
	if animate and _display.size() == _display_ids.size():
		for i: int in _display.size():
			previous[_display_ids[i]] = _display[i]
	_end_gesture()
	_model = model
	_style = style
	_layout = layout
	_children = model.children
	_overrides = overrides
	_rotations = rotations
	_radii = _layout.get("radii", PackedFloat32Array())
	_parents = _layout.get("parents", PackedInt32Array())
	_subtree = subtree_sizes(_parents, model.hidden_count)
	_place()
	_display = _positions.duplicate()
	_display_ids = PackedInt64Array()
	_display_ids.resize(_display.size())
	for i: int in _display.size():
		var item: Variant = model.nodes[i]
		_display_ids[i] = (item as Object).get_instance_id() if is_instance_valid(item) else 0
	if animate and not previous.is_empty():
		for i: int in _display.size():
			var id: int = _display_ids[i]
			if id != 0 and previous.has(id):
				_display[i] = previous[id]
			elif i > 0:
				# New on the map (expanded, added, undone): grow out of the
				# parent. Parents always have lower indices, so theirs is set.
				_display[i] = _display[_parents[i]]
		_start_settle()
	if _handle_owner >= _positions.size():
		_handle_owner = -1
	_set_hovered(-1)
	_build_links()
	queue_redraw()


func clear() -> void:
	_end_gesture()
	_model = null
	_layout = {}
	_children = []
	_overrides = {}
	_rotations = {}
	_positions = PackedVector2Array()
	_display = PackedVector2Array()
	_display_ids = PackedInt64Array()
	_animating = false
	set_process(false)
	_radii = PackedFloat32Array()
	_parents = PackedInt32Array()
	_handle_owner = -1
	_set_hovered(-1)
	queue_redraw()


func get_view() -> Dictionary:
	return {"offset": _offset, "zoom": _zoom}


func set_view(view: Dictionary) -> void:
	_stop_pan_animation()
	_offset = view.get("offset", Vector2.ZERO)
	_zoom = clampf(float(view.get("zoom", 1.0)), ZOOM_MIN, ZOOM_MAX)
	_frame_pending = false
	queue_redraw()


## Fit the whole map in view.
func frame_all() -> void:
	if size.x < 2.0 or size.y < 2.0 or _positions.is_empty():
		_frame_pending = true
		return
	_frame_pending = false
	_stop_pan_animation()
	var bounds := Rect2(_positions[0], Vector2.ZERO)
	for i: int in _positions.size():
		var r: float = _radii[i]
		bounds = bounds.merge(Rect2(_positions[i] - Vector2(r, r), Vector2(r, r) * 2.0))
	var fit: Vector2 = size / bounds.size.max(Vector2.ONE)
	_zoom = clampf(minf(fit.x, fit.y) * FRAME_MARGIN, ZOOM_MIN, 2.0)
	_offset = size * 0.5 - bounds.get_center() * _zoom
	queue_redraw()


func to_screen(world: Vector2) -> Vector2:
	return _offset + world * _zoom


func to_world(screen: Vector2) -> Vector2:
	return (screen - _offset) / _zoom


## Index of the map object under [param screen_pos], or -1.
func hit_test(screen_pos: Vector2) -> int:
	var world: Vector2 = to_world(screen_pos)
	for i: int in range(_display.size() - 1, -1, -1):
		if world.distance_to(_display[i]) <= maxf(_radii[i], NODE_FLOOR_PX / _zoom):
			return i
	return -1


# --- Placement ------------------------------------------------------------

func _place(extra_overrides: Dictionary = {}, extra_rotations: Dictionary = {},
		rel_overrides: Dictionary = {}) -> void:
	var ov: Dictionary = _overrides
	if not extra_overrides.is_empty():
		ov = _overrides.duplicate()
		ov.merge(extra_overrides, true)
	var rot: Dictionary = _rotations
	if not extra_rotations.is_empty():
		rot = _rotations.duplicate()
		rot.merge(extra_rotations, true)
	LayoutEngine.place(_layout, _children, ov, rot, true, rel_overrides, _free_placement)
	_positions = _layout.get("positions", PackedVector2Array())


func _rotation_of(index: int) -> float:
	if _gesture == Gesture.ROTATE and index == _press_index:
		return _rotate_value
	return float(_rotations.get(index, 0.0))


## Screen position of the ↻ rotation handle of [param index]'s fan (start of zone 1).
func _handle_screen_pos(index: int) -> Vector2:
	var angles: PackedFloat32Array = _layout["angles"]
	var base: float = LayoutEngine.base_angle(index, _parents, angles) + _rotation_of(index)
	var start: float = base - LayoutEngine.fan_span(index, _parents) * 0.5
	var r: float = _radii[index] * _zoom + HANDLE_GAP_PX
	return to_screen(_display[index]) + Vector2.from_angle(start) * r


func _has_fan(index: int) -> bool:
	return index >= 0 and index < _children.size() and _children[index].size() >= 2


## True when [param index] gets a collapse/expand button (not the root).
func _has_button(index: int) -> bool:
	return index > 0 and _model != null and index < _model.size() and _model.has_any_children(index)


## Screen position of the collapse/expand pill: straight above the node, so
## it never covers the name label underneath. If the node's ↻ rotation handle points
## up too, the pill moves to the top-right to stay clear of it.
func _button_screen_pos(index: int) -> Vector2:
	var up: float = -PI * 0.5
	var at_angle: float = up
	if _has_fan(index):
		var angles: PackedFloat32Array = _layout["angles"]
		var base: float = LayoutEngine.base_angle(index, _parents, angles) + _rotation_of(index)
		var handle: float = base - LayoutEngine.fan_span(index, _parents) * 0.5
		if absf(wrapf(handle - up, -PI, PI)) < PILL_AVOID_ANGLE:
			at_angle = up + PILL_AVOID_SHIFT
	var r: float = _radii[index] * _zoom + COLLAPSE_GAP_PX
	return to_screen(_display[index]) + Vector2.from_angle(at_angle) * r


## Node whose collapse button is under [param pos], or -1. Collapsed nodes
## always show their button; others only while hovered.
func _button_hit(pos: Vector2) -> int:
	if _model == null:
		return -1
	if _has_button(_handle_owner) and pos.distance_to(_button_screen_pos(_handle_owner)) <= COLLAPSE_RADIUS_PX:
		return _handle_owner
	for i: int in range(1, _display.size()):
		if _model.is_collapsed[i] == 1 and _radii[i] * _zoom >= COLLAPSE_RADIUS_PX * 0.6:
			if pos.distance_to(_button_screen_pos(i)) <= COLLAPSE_RADIUS_PX * 1.4:
				return i
	return -1


## Node whose script badge (top-right of the circle) is under [param pos], or -1.
func _script_badge_hit(pos: Vector2) -> int:
	if _model == null:
		return -1
	for i: int in range(_display.size() - 1, -1, -1):
		if _model.has_script[i] != 1:
			continue
		var r: float = _radii[i] * _zoom
		if r < BADGE_MIN_PX:
			continue
		var s: float = clampf(r * 0.45, 10.0, 24.0)
		var p: Vector2 = to_screen(_display[i]) + Vector2(r * 0.75, -r * 0.75)
		if pos.distance_to(p) <= s * 0.65 + 2.0:
			return i
	return -1


# --- Input ----------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(mb.position, ZOOM_STEP)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(mb.position, 1.0 / ZOOM_STEP)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				grab_focus()
				_click_additive = mb.ctrl_pressed or mb.shift_pressed or mb.meta_pressed
				_on_left_press(mb.position)
			else:
				_on_left_release()
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed and _gesture == Gesture.NONE and _model != null:
				grab_focus()
				var node_hit: int = hit_test(mb.position)
				var link_hit: int = link_hit_test(mb.position) if node_hit < 0 else -1
				if link_hit >= 0:
					link_context_requested.emit(link_hit, mb.position)
				else:
					context_requested.emit(node_hit, mb.position)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			if mb.pressed:
				grab_focus()
				if _gesture == Gesture.NONE:
					_gesture = Gesture.PAN
			elif _gesture == Gesture.PAN:
				_gesture = Gesture.NONE
			accept_event()
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _missed_release(mm):
			return
		match _gesture:
			Gesture.PAN:
				_stop_pan_animation()
				_offset += mm.relative
				if mm.position.distance_to(_press_pos) >= DRAG_THRESHOLD_PX:
					_click_moved = true
				queue_redraw()
			Gesture.NODE_PRESS:
				if mm.position.distance_to(_press_pos) >= DRAG_THRESHOLD_PX:
					_start_drag()
					_update_drag(mm.position)
			Gesture.NODE_DRAG:
				_update_drag(mm.position)
			Gesture.ROTATE:
				_update_rotate(mm.position)
			Gesture.CONNECT:
				_update_connect(mm.position)
			_:
				_update_hover(mm.position)
	elif event is InputEventKey:
		var key: InputEventKey = event
		if key.pressed and not key.echo and key.keycode == KEY_F:
			if key.shift_pressed:
				focus_requested.emit()
			else:
				frame_all()
			accept_event()
		elif key.pressed and _gesture == Gesture.NONE and _nav_key(key):
			accept_event()
		elif key.keycode == KEY_R and not key.echo:
			_set_reparent_mode(key.pressed)
			accept_event()
		elif key.keycode == KEY_C and not key.echo and not key.is_command_or_control_pressed():
			_set_connect_mode(key.pressed)
			accept_event()
		elif key.pressed and not key.echo and _gesture == Gesture.NONE and _edit_shortcut(key) != "":
			shortcut_pressed.emit(_edit_shortcut(key))
			accept_event()
		elif key.pressed and key.keycode == KEY_ESCAPE:
			if _gesture == Gesture.NODE_DRAG or _gesture == Gesture.ROTATE:
				_cancel_gesture()
				accept_event()
			elif _gesture == Gesture.CONNECT:
				_end_gesture()
				queue_redraw()
				accept_event()


## Safety net for releases lost elsewhere (focus changes the notifications
## didn't catch): no button held means the gesture is over; R no longer held
## means reparent mode is over. Returns true when a gesture was dropped.
func _missed_release(mm: InputEventMouseMotion) -> bool:
	if _reparent_mode and not Input.is_key_pressed(KEY_R):
		_set_reparent_mode(false)
	if _connect_mode and not Input.is_key_pressed(KEY_C):
		_set_connect_mode(false)
	var left: bool = (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
	match _gesture:
		Gesture.CONNECT:
			if not left:
				_end_gesture()
				return true
		Gesture.NODE_DRAG, Gesture.ROTATE:
			if not left:
				_cancel_gesture()
				return true
		Gesture.NODE_PRESS:
			if not left:
				_end_gesture()
				return true
		Gesture.PAN:
			if mm.button_mask == 0:
				_end_gesture()
				return true
	return false


# --- Keyboard navigation (v0.9.1) --------------------------------------------

## Arrow keys, Home and Space on the focused map. Returns true when handled.
func _nav_key(key: InputEventKey) -> bool:
	if _model == null or _positions.is_empty() or key.is_command_or_control_pressed() or key.alt_pressed:
		return false
	var dir: int = -1
	match key.keycode:
		KEY_UP:
			dir = Nav.UP
		KEY_DOWN:
			dir = Nav.DOWN
		KEY_LEFT:
			dir = Nav.LEFT
		KEY_RIGHT:
			dir = Nav.RIGHT
		KEY_HOME:
			if not key.echo:
				_nav_go(0)
			return true
		KEY_SPACE:
			if not key.echo:
				var cur: int = _nav_from()
				if cur > 0 and (_model.is_collapsed[cur] == 1 or not _children[cur].is_empty()):
					collapse_toggled.emit(cur)
			return true
		_:
			return false
	var from: int = _nav_from()
	if from < 0:
		_nav_go(0)
		return true
	var remembered: int = -1
	if dir == Nav.DOWN:
		var want: int = int(_nav_last_child.get(_display_ids[from], 0))
		if want != 0:
			remembered = _display_ids.find(want)
	var to: int = nav_target(_parents, _children, from, dir, remembered)
	if to < 0:
		return true   # nowhere to go (root has no parent, leaf has no shown children)
	if dir == Nav.UP:
		_nav_last_child[_display_ids[to]] = _display_ids[from]
	_nav_go(to)
	return true


## Node the arrows start from: the last one navigated to while it's still
## selected, else the first selected (or the shown node hiding a selection).
func _nav_from() -> int:
	var cur: int = _display_ids.find(_nav_current_id) if _nav_current_id != 0 else -1
	if cur >= 0 and cur < _positions.size() and int(_selected.get(cur, 0)) == 1:
		return cur
	var best: int = -1
	for k: Variant in _selected:
		var i: int = int(k)
		if i >= 0 and i < _positions.size() and (best < 0 or int(_selected[k]) < int(_selected.get(best, 3)) \
				or (int(_selected[k]) == int(_selected[best]) and i < best)):
			best = i
	return best


func _nav_go(index: int) -> void:
	_nav_current_id = _display_ids[index] if index < _display_ids.size() else 0
	node_clicked.emit(index, false)
	nav_moved.emit(index)
	ensure_visible(index)


## Where an arrow key goes from [param current]: Up = parent, Down = a child
## ([param remembered] if it's one, else the first), Left/Right = previous/next
## sibling, wrapping round. -1 when there's nowhere to go.
static func nav_target(parents: PackedInt32Array, children: Array, current: int, dir: int,
		remembered: int = -1) -> int:
	if current < 0 or current >= parents.size():
		return -1
	match dir:
		Nav.UP:
			return parents[current] if current > 0 else -1
		Nav.DOWN:
			var kids: PackedInt32Array = children[current]
			if kids.is_empty():
				return -1
			return remembered if kids.has(remembered) else kids[0]
		Nav.LEFT, Nav.RIGHT:
			if current == 0:
				return -1
			var sibs: PackedInt32Array = children[parents[current]]
			var k: int = sibs.find(current)
			if k < 0 or sibs.size() < 2:
				return -1
			var step: int = -1 if dir == Nav.LEFT else 1
			return sibs[posmod(k + step, sibs.size())]
	return -1


## Glide the view (pan only) so node [param index] is comfortably inside it.
func ensure_visible(index: int) -> void:
	if index < 0 or index >= _positions.size():
		return
	var inner := Rect2(Vector2.ZERO, size).grow(-NAV_KEEP_IN_PX)
	if inner.has_area() and inner.has_point(to_screen(_positions[index])):
		return
	_glide_to(_positions[index], _zoom)


## Ease the view to centre [param center] (world) at [param zoom].
func _glide_to(center: Vector2, zoom: float) -> void:
	_focus_from_zoom = _zoom
	_focus_from_center = (size * 0.5 - _offset) / _zoom
	_focus_center = center
	_focus_zoom = zoom
	_pan_target = size * 0.5 - center * zoom
	var trip_px: float = _focus_from_center.distance_to(_focus_center) * _zoom
	_focus_duration = focus_duration(trip_px, _focus_zoom / _focus_from_zoom)
	_focus_time = 0.0
	_pan_animating = true
	set_process(true)


func _edit_shortcut(key: InputEventKey) -> String:
	if key.keycode == KEY_DELETE:
		return "delete"
	if key.keycode == KEY_F2:
		return "rename"
	if key.keycode == KEY_D and key.is_command_or_control_pressed():
		return "duplicate"
	return ""


## Screen point just under node [param index] (where its label starts).
func label_anchor(index: int) -> Vector2:
	if index < 0 or index >= _display.size():
		return size * 0.5
	return to_screen(_display[index]) + Vector2(0.0, _radii[index] * _zoom + 2.0)


func _on_left_press(pos: Vector2) -> void:
	if _model == null:
		return
	# Collapse/expand buttons, then the ↻ rotation handle, win over what's under them.
	var button: int = _button_hit(pos)
	if button > 0:
		_gesture = Gesture.NONE
		collapse_toggled.emit(button)
		return
	var badge: int = _script_badge_hit(pos)
	if badge >= 0 and not (_connect_mode or Input.is_key_pressed(KEY_C)):
		_gesture = Gesture.NONE
		script_badge_clicked.emit(badge)
		return
	var table_link: int = _label_button_at(pos)
	if table_link >= 0 and not (_connect_mode or Input.is_key_pressed(KEY_C)):
		_gesture = Gesture.NONE
		link_table_requested.emit(table_link, pos)
		return
	if _has_fan(_handle_owner) and pos.distance_to(_handle_screen_pos(_handle_owner)) <= HANDLE_RADIUS_PX:
		_gesture = Gesture.ROTATE
		_press_index = _handle_owner
		var center: Vector2 = to_screen(_display[_handle_owner])
		_rotate_start_angle = (pos - center).angle()
		_rotate_start_value = float(_rotations.get(_handle_owner, 0.0))
		_rotate_value = _rotate_start_value
		_refresh_cursor()
		return
	var hit: int = hit_test(pos)
	_click_target = hit
	_click_moved = false
	_press_pos = pos
	if hit >= 0 and (_connect_mode or Input.is_key_pressed(KEY_C)):
		# Connect drag: from this node to whichever node it's released on.
		_gesture = Gesture.CONNECT
		_press_index = hit
		_set_hovered_link(-1)
		_update_connect(pos)
		return
	if hit > 0:
		_gesture = Gesture.NODE_PRESS
		_press_index = hit
		_grab_offset = to_world(pos) - _display[hit]
	else:
		# Empty space or the root: pan, but a still click still selects.
		_gesture = Gesture.PAN


func _on_left_release() -> void:
	match _gesture:
		Gesture.NODE_DRAG:
			_finish_drag()
		Gesture.ROTATE:
			_finish_rotate()
		Gesture.CONNECT:
			var from: int = _press_index
			var to: int = _connect_target
			_end_gesture()
			if to >= 0:
				connect_requested.emit(from, to)
		Gesture.NODE_PRESS:
			var clicked: int = _press_index
			_end_gesture()
			node_clicked.emit(clicked, _click_additive)
		Gesture.PAN:
			var target: int = _click_target
			var moved: bool = _click_moved
			_end_gesture()
			if not moved:
				if target >= 0:
					node_clicked.emit(target, _click_additive)
				elif not _click_additive:
					empty_clicked.emit()
		_:
			_end_gesture()


func _update_hover(pos: Vector2) -> void:
	var hit: int = hit_test(pos)
	_set_hovered(hit)
	var button: int = _label_button_at(pos) if hit < 0 else -1
	if button != _hovered_button:
		_hovered_button = button
		queue_redraw()
	_set_hovered_link(button if button >= 0 else (link_hit_test(pos) if hit < 0 else -1))
	var owner_before: int = _handle_owner
	if _has_fan(hit) or _has_button(hit):
		_handle_owner = hit
	elif _handle_owner >= 0:
		var center: Vector2 = to_screen(_display[_handle_owner])
		var keep: float = _radii[_handle_owner] * _zoom + HANDLE_GAP_PX + HANDLE_KEEP_PX
		if pos.distance_to(center) > keep:
			_handle_owner = -1
	if _handle_owner != owner_before:
		queue_redraw()
	var on: int = -1
	if _has_fan(_handle_owner) and pos.distance_to(_handle_screen_pos(_handle_owner)) <= HANDLE_RADIUS_PX:
		on = _handle_owner
	if on != _on_handle:
		_on_handle = on
		handle_hovered.emit(on)
		queue_redraw()
	_refresh_cursor()   # also redraws, so the ↻ badge follows the mouse


# --- Cursor (v0.8.4) ---------------------------------------------------------

## Cursor: a hand over a "…" button, else the normal arrow. v0.9.2: over the
## rotation handle or while turning, a small ↻ badge is drawn next to the
## arrow on the map itself (Godot's custom cursor showed the Help "?" in the
## editor, FB-061), so no editor-wide cursor is ever changed.
func _refresh_cursor() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _hovered_button >= 0 else Control.CURSOR_ARROW
	if _on_handle >= 0 or _gesture == Gesture.ROTATE:
		queue_redraw()


## The ↻ badge beside the mouse pointer (v0.9.2).
func _draw_rotate_cursor_badge() -> void:
	if not (_on_handle >= 0 or _gesture == Gesture.ROTATE):
		return
	var at: Vector2 = get_local_mouse_position() + Vector2(18.0, 18.0)
	var r: float = 9.0 * get_theme_default_base_scale()
	draw_circle(at, r + 1.5, _style.background, true, -1.0, true)
	draw_circle(at, r, _style.root_outline, true, -1.0, true)
	_draw_rotate_glyph(at, r * 0.55, _style.background)


func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	_stop_pan_animation()
	var world: Vector2 = to_world(screen_pos)
	_zoom = clampf(_zoom * factor, ZOOM_MIN, ZOOM_MAX)
	_offset = screen_pos - world * _zoom
	queue_redraw()


# --- Free placement (v0.8) -------------------------------------------------

## Turn free placement on/off; nodes glide to their new places.
func set_free_placement(on: bool) -> void:
	if on == _free_placement:
		return
	_free_placement = on
	if _model != null:
		_place()
		_start_settle()
	queue_redraw()


func is_free_placement() -> bool:
	return _free_placement


# --- Connect mode (v0.7.1) -------------------------------------------------

func _set_connect_mode(on: bool) -> void:
	if on == _connect_mode:
		return
	_connect_mode = on
	# A connect drag already under way carries on until the mouse is released.
	connect_mode_changed.emit(on)
	queue_redraw()


func _update_connect(pos: Vector2) -> void:
	_connect_pos = pos
	_connect_target = hit_test(pos)
	queue_redraw()


## Live arrow from the source to the mouse (or the node under it), with a
## ring on the source and the target.
func _draw_connect_preview() -> void:
	var a: int = _press_index
	if a < 0 or a >= _display.size():
		return
	var col: Color = _style.signal_color
	var src: Vector2 = to_screen(_display[a])
	var ra: float = _radii[a] * _zoom
	draw_arc(src, ra + 4.0, 0.0, TAU, 48, col, 2.0, true)
	var pts := PackedVector2Array()
	if _connect_target == a:
		pts = LayoutEngine.self_loop(src, ra)
	elif _connect_target >= 0:
		var dst: Vector2 = to_screen(_display[_connect_target])
		var rb: float = _radii[_connect_target] * _zoom
		draw_arc(dst, rb + 4.0, 0.0, TAU, 48, col, 2.0, true)
		pts = LayoutEngine.link_curve(src, dst, ra + 2.0, rb + 3.0)
	else:
		pts = LayoutEngine.link_curve(src, _connect_pos, ra + 2.0, 0.0)
	if pts.size() < 2:
		return
	draw_polyline(pts, col, 2.5, true)
	var tip: Vector2 = pts[pts.size() - 1]
	var dir: Vector2 = (tip - pts[pts.size() - 2]).normalized()
	var left: Vector2 = tip - dir * 9.0 + dir.orthogonal() * 5.0
	var right: Vector2 = tip - dir * 9.0 - dir.orthogonal() * 5.0
	draw_colored_polygon(PackedVector2Array([tip, left, right]), col)


# --- Signal cross-links (v0.7) ---------------------------------------------

## Show or hide the signal links.
func set_show_signals(on: bool) -> void:
	_show_signals = on
	if not on:
		_set_hovered_link(-1)
	queue_redraw()


## The model connections drawn as link [param link].
func link_items(link: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if link >= 0 and link < _links.size():
		out.assign(_links[link]["items"])
	return out


func link_ends(link: int) -> Vector2i:
	if link < 0 or link >= _links.size():
		return Vector2i(-1, -1)
	return Vector2i(int(_links[link]["from"]), int(_links[link]["to"]))


func _build_links() -> void:
	_links = []
	_hovered_link = -1
	if _model == null:
		return
	var by_pair: Dictionary = {}
	for conn: Dictionary in _model.connections:
		var key := Vector2i(int(conn["from"]), int(conn["to"]))
		if not by_pair.has(key):
			by_pair[key] = _links.size()
			_links.append({"from": key.x, "to": key.y, "items": [], "dashed": false})
		var link: Dictionary = _links[int(by_pair[key])]
		(link["items"] as Array).append(conn)
		if not bool(conn["owned"]) or bool(conn["hidden"]):
			link["dashed"] = true


## Screen-space points of link [param k].
func _link_points(k: int) -> PackedVector2Array:
	var a: int = int(_links[k]["from"])
	var b: int = int(_links[k]["to"])
	if a == b:
		return LayoutEngine.self_loop(to_screen(_display[a]), _radii[a] * _zoom)
	return LayoutEngine.link_curve(to_screen(_display[a]), to_screen(_display[b]),
			_radii[a] * _zoom + 2.0, _radii[b] * _zoom + 3.0)


## Link under [param pos] (within a few pixels of its curve), or -1.
func link_hit_test(pos: Vector2) -> int:
	if not _show_signals or _gesture != Gesture.NONE:
		return -1
	var best: int = -1
	var best_d: float = LINK_HIT_PX
	for k: int in _links.size():
		var pts: PackedVector2Array = _link_points(k)
		if pts.size() < 2:
			continue
		var d: float = LayoutEngine.distance_to_polyline(pos, pts)
		if d <= best_d:
			best = k
			best_d = d
	return best


func _set_hovered_link(k: int) -> void:
	if k == _hovered_link:
		return
	_hovered_link = k
	link_hovered.emit(k)
	queue_redraw()


## Show/hide connection names along the arrows (v0.8.4).
func set_show_labels(on: bool) -> void:
	_show_labels = on
	_hovered_button = -1
	queue_redraw()


## Length of a polyline (screen px).
static func polyline_length(pts: PackedVector2Array) -> float:
	var total: float = 0.0
	for k: int in range(1, pts.size()):
		total += pts[k - 1].distance_to(pts[k])
	return total


## How to label an arrow of [param curve_len] px carrying [param count]
## connections whose single label is [param text_w] px wide.
static func label_mode(text_w: float, curve_len: float, count: int) -> LabelMode:
	if curve_len < LABEL_MIN_CURVE_PX:
		return LabelMode.NONE
	if count > 1 or text_w > curve_len * LABEL_FIT_SHARE:
		return LabelMode.MORE
	return LabelMode.TEXT


## Link whose "…" button is under [param pos] (from the last draw), or -1.
func _label_button_at(pos: Vector2) -> int:
	if not _show_labels or not _show_signals or _gesture != Gesture.NONE:
		return -1
	for b: Dictionary in _label_buttons:
		if pos.distance_to(Vector2(b["center"])) <= float(b["radius"]) + 2.0:
			return int(b["link"])
	return -1


## Name of arrow [param k] along its curve, or a "…" button (v0.8.4).
func _draw_link_label(k: int, pts: PackedVector2Array, col: Color, font_size: int) -> void:
	var items: Array = _links[k]["items"]
	var count: int = items.size()
	var first: Dictionary = items[0]
	var text: String = MethodStub.connection_text(String(first["signal"]), String(first["method"]))
	var text_w: float = _style.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var mode: LabelMode = label_mode(text_w, polyline_length(pts), count)
	if mode == LabelMode.NONE:
		return
	var mid_i: int = pts.size() >> 1
	var mid: Vector2 = pts[mid_i]
	var bg: Color = _style.background
	bg.a = 0.88 * col.a / maxf(_style.signal_color.a, 0.01)
	var h: float = float(font_size) * 1.4
	var text_col: Color = _style.label_color.lerp(_style.signal_color, 0.35)
	text_col.a = col.a
	if mode == LabelMode.TEXT:
		var tangent: Vector2 = pts[mini(mid_i + 1, pts.size() - 1)] - pts[maxi(mid_i - 1, 0)]
		var ang: float = tangent.angle()
		if ang > PI * 0.5 or ang < -PI * 0.5:
			ang += PI   # never upside down
		draw_set_transform(mid, ang)
		draw_rect(Rect2(-text_w * 0.5 - 4.0, -h * 0.5, text_w + 8.0, h), bg)
		draw_string(_style.font, Vector2(-text_w * 0.5, float(font_size) * 0.35), text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, text_col)
		draw_set_transform_matrix(Transform2D.IDENTITY)
		return
	# "…" button (with the count when several connections share the arrow).
	var more: String = "…" if count == 1 else "… ×%d" % count
	var w: float = _style.font.get_string_size(more, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 10.0
	w = maxf(w, h)
	var fill: Color = bg
	var ring: Color = col
	if k == _hovered_button:
		fill = _style.signal_color
		fill.a = 0.35
		ring.a = 1.0
	var rect := Rect2(mid - Vector2(w, h) * 0.5, Vector2(w, h))
	draw_rect(Rect2(rect.position + Vector2(h * 0.5, 0.0), Vector2(maxf(w - h, 0.0), h)), fill)
	draw_circle(rect.position + Vector2(h * 0.5, h * 0.5), h * 0.5, fill, true, -1.0, true)
	draw_circle(rect.end - Vector2(h * 0.5, h * 0.5), h * 0.5, fill, true, -1.0, true)
	draw_arc(rect.position + Vector2(h * 0.5, h * 0.5), h * 0.5, PI * 0.5, PI * 1.5, 12, ring, 1.0, true)
	draw_arc(rect.end - Vector2(h * 0.5, h * 0.5), h * 0.5, -PI * 0.5, PI * 0.5, 12, ring, 1.0, true)
	draw_line(rect.position + Vector2(h * 0.5, 0.0), Vector2(rect.end.x - h * 0.5, rect.position.y), ring, 1.0, true)
	draw_line(Vector2(rect.position.x + h * 0.5, rect.end.y), rect.end - Vector2(h * 0.5, 0.0), ring, 1.0, true)
	draw_string(_style.font, Vector2(rect.position.x, mid.y + float(font_size) * 0.35), more,
			HORIZONTAL_ALIGNMENT_CENTER, w, font_size, text_col)
	_label_buttons.append({"link": k, "center": mid, "radius": maxf(w, h) * 0.5})


func _draw_signal_links(view: Rect2) -> void:
	var any_selected: bool = not _selected.is_empty()
	var font_size: int = clampi(int(11.0 * clampf(_zoom, 0.7, 1.5)), 9, 16)
	for k: int in _links.size():
		var pts: PackedVector2Array = _link_points(k)
		if pts.size() < 2:
			continue
		var bounds := Rect2(pts[0], Vector2.ZERO)
		for p: Vector2 in pts:
			bounds = bounds.expand(p)
		if not view.intersects(bounds.grow(8.0)):
			continue
		var a: int = int(_links[k]["from"])
		var b: int = int(_links[k]["to"])
		var col: Color = _style.signal_color
		var width: float = 1.5
		if k == _hovered_link:
			width = 3.0
		elif any_selected and not _selected.has(a) and not _selected.has(b):
			col.a = 0.22
		if bool(_links[k]["dashed"]):
			var dashes := PackedVector2Array()
			for s: int in range(1, pts.size()):
				if s % 2 == 1:
					dashes.append(pts[s - 1])
					dashes.append(pts[s])
			draw_multiline(dashes, col, width)
		else:
			draw_polyline(pts, col, width, true)
		# Arrowhead at the target.
		var tip: Vector2 = pts[pts.size() - 1]
		var dir: Vector2 = (tip - pts[pts.size() - 2]).normalized()
		var size_px: float = 6.0 + width
		var left: Vector2 = tip - dir * size_px + dir.orthogonal() * size_px * 0.55
		var right: Vector2 = tip - dir * size_px - dir.orthogonal() * size_px * 0.55
		draw_colored_polygon(PackedVector2Array([tip, left, right]), col)
		if _show_labels and _style.font != null:
			_draw_link_label(k, pts, col, font_size)
			continue
		# "×n" when several connections share this pair.
		var count: int = (_links[k]["items"] as Array).size()
		if count > 1 and _style.font != null:
			var mid: Vector2 = pts[pts.size() >> 1]
			draw_string(_style.font, mid + Vector2(-20.0, -4.0), "×%d" % count,
					HORIZONTAL_ALIGNMENT_CENTER, 40.0, font_size, col)


func _set_hovered(index: int) -> void:
	if index == _hovered:
		return
	_hovered = index
	hovered_changed.emit(index)
	queue_redraw()


# --- Drag -----------------------------------------------------------------

func _start_drag() -> void:
	_gesture = Gesture.NODE_DRAG
	_drag_order = -1
	_drag_start_order = _children[_parents[_press_index]].duplicate()
	_last_drag_pos = _press_pos
	_build_group()
	# R may have been pressed before the canvas had focus.
	if not _reparent_mode and Input.is_key_pressed(KEY_R):
		_reparent_mode = true
		reparent_mode_changed.emit(true)


func _update_drag(screen_pos: Vector2) -> void:
	_last_drag_pos = screen_pos
	var i: int = _press_index
	var p: int = _parents[i]
	var target: Vector2 = to_world(screen_pos) - _grab_offset
	var value: Vector2 = LayoutEngine.local_polar(i, _layout, target)
	var rot: float = _rotation_of(p)
	value.x = wrapf(value.x - rot, -PI, PI)
	if not _group.is_empty():
		_update_group_drag(screen_pos, value)
		return
	if _reparent_mode:
		# Free move: only the dragged branch follows the mouse; siblings stay.
		_place({i: value}, {}, {i: value.x})
		_snap_subtree(i)
		_start_settle()
		_drag_value = value
		_update_gravity(i)
		queue_redraw()
		return
	if _reparent_target >= 0:
		_set_reparent_target(i, -1, -1)
	value.y = maxf(value.y, _radii[p] + _radii[i] + PARENT_CLEARANCE)
	var order: int = _drag_start_order.find(i)
	if _model.can_reorder(i):
		order = LayoutEngine.zone_index_at(_layout, p, _drag_start_order, rot, to_world(screen_pos))
	# Siblings re-flow (gliding) into the order the drop would create; the
	# dragged node and its subtree follow the mouse directly.
	var preview_order: PackedInt32Array = _order_with(i, order)
	var rel: Dictionary = LayoutEngine.zone_centers(_layout, p, preview_order)
	if _free_placement:
		rel = LayoutEngine.free_zone_angles(_layout, p, preview_order, _overrides)
	rel[i] = value.x
	_place({i: value}, {}, rel)
	_snap_subtree(i)
	_start_settle()
	_drag_value = value
	if order != _drag_order:
		_drag_order = order
		drag_preview.emit(i, order)
	queue_redraw()


# --- Group drag (v0.8.1) --------------------------------------------------

## Pressed node is selected and at least one other selected node moves with
## it: remember the group (top level only) and where each member started.
func _build_group() -> void:
	_group = PackedInt32Array()
	_group_start = {}
	_group_world = {}
	_group_values = {}
	if int(_selected.get(_press_index, 0)) != 1:
		return
	var picked := PackedInt32Array()
	for k: Variant in _selected:
		if int(_selected[k]) == 1:
			picked.append(int(k))
	var top: PackedInt32Array = SceneModel.group_top_level(picked, _parents)
	if top.size() < 2 or not top.has(_press_index):
		return
	_group = top
	for m: int in _group:
		_group_world[m] = _positions[m]
		var v: Vector2 = LayoutEngine.local_polar(m, _layout, _positions[m])
		v.x = wrapf(v.x - _rotation_of(_parents[m]), -PI, PI)
		_group_start[m] = v


## Members of the group being dragged (empty when dragging one node).
func drag_group() -> PackedInt32Array:
	return _group


## Group drag. Without R: every member keeps its parent and order, and gets
## the leader's change in distance (and, with Free Placement, in angle, kept
## inside its own zone). With R: the whole group follows the mouse in
## formation, and the leader's position picks the range and slot.
func _update_group_drag(screen_pos: Vector2, value: Vector2) -> void:
	var i: int = _press_index
	var extra: Dictionary = {}
	var rel: Dictionary = {}
	if _reparent_mode:
		var delta: Vector2 = to_world(screen_pos) - _grab_offset - Vector2(_group_world[i])
		for m: int in _group:
			var v: Vector2 = LayoutEngine.local_polar(m, _layout, Vector2(_group_world[m]) + delta)
			v.x = wrapf(v.x - _rotation_of(_parents[m]), -PI, PI)
			extra[m] = v
			rel[m] = v.x
	else:
		if _reparent_target >= 0:
			_set_reparent_target(i, -1, -1)
		var lead: Vector2 = _group_start[i]
		var d_dist: float = value.y - lead.y
		var d_ang: float = wrapf(value.x - lead.x, -PI, PI)
		for m: int in _group:
			var st: Vector2 = _group_start[m]
			var pm: int = _parents[m]
			var v := Vector2(st.x, maxf(st.y + d_dist, _radii[pm] + _radii[m] + PARENT_CLEARANCE))
			if _free_placement:
				v.x = LayoutEngine.clamp_to_zone(_layout, pm, _children[pm], m, wrapf(st.x + d_ang, -PI, PI))
				rel[m] = v.x
			extra[m] = v
	_place(extra, {}, rel)
	for m: int in _group:
		_snap_subtree(m)
	_start_settle()
	_group_values = extra
	_drag_value = value
	if _reparent_mode:
		_update_gravity(i)
	elif _drag_order != -2:
		_drag_order = -2
		drag_preview.emit(i, -2)
	queue_redraw()


## Sibling order at drag start with [param index] moved to slot [param slot].
func _order_with(index: int, slot: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for c: int in _drag_start_order:
		if c != index:
			out.append(c)
	out.insert(clampi(slot, 0, out.size()), index)
	return out


# --- Reparent mode (hold R) -----------------------------------------------

## Gravity range of node [param j] (world units): bigger node, bigger range.
func gravity_radius(j: int) -> float:
	return _radii[j] * GRAVITY_SCALE + GRAVITY_PAD


## True when [param j] can receive the dragged node [param i] in reparent
## mode: any allowed new parent, or its current parent (that's a reorder).
func _can_receive(i: int, j: int) -> bool:
	if j == _parents[i]:
		return _model.can_reorder(i)
	return _model.can_reparent(i, j)


func _build_receivers(i: int) -> void:
	var n: int = _display.size()
	_receivers.resize(n)
	_receivers.fill(0)
	var movers: PackedInt32Array = _group if not _group.is_empty() else PackedInt32Array([i])
	for m: int in movers:
		if not _model.can_reorder(m):
			return
	# Everything in a dragged branch is out; the rest only needs the owner check.
	var banned := PackedByteArray()
	banned.resize(n)
	var stack := movers.duplicate()
	while not stack.is_empty():
		var v: int = stack[stack.size() - 1]
		stack.remove_at(stack.size() - 1)
		banned[v] = 1
		for c: int in _children[v]:
			stack.append(c)
	for j: int in n:
		if banned[j] != 0:
			continue
		var ok: bool = true
		for m: int in movers:
			if not _can_receive(m, j):
				ok = false
				break
		if ok:
			_receivers[j] = 1


func _is_receiver(j: int) -> bool:
	return j < _receivers.size() and _receivers[j] == 1


## Find the node whose gravity range holds the dragged node's centre (the one
## it's deepest into) and the slot its angle picks; announce changes.
func _update_gravity(i: int) -> void:
	var at: Vector2 = _positions[i]
	var best: int = -1
	var best_depth: float = INF
	if _receivers.size() != _display.size():
		_build_receivers(i)
	for j: int in _display.size():
		if _receivers[j] == 0:
			continue
		var g: float = gravity_radius(j)
		var depth: float = at.distance_to(_display[j]) / g
		if depth <= 1.0 and depth < best_depth:
			best = j
			best_depth = depth
	var slot: int = -1
	if best >= 0:
		slot = _gravity_slot(best, i, at)
	if best != _reparent_target or slot != _reparent_slot:
		_set_reparent_target(i, best, slot)


## Children of [param target] that the dragged node would join (without it).
func _slot_siblings(target: int, i: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for c: int in _children[target]:
		if c != i and not _group.has(c):
			out.append(c)
	return out


## Slot (0-based) picked by the angle of [param at] around [param target]:
## the target's fan is split into equal slots, one more than its children.
func _gravity_slot(target: int, i: int, at: Vector2) -> int:
	var count: int = _slot_siblings(target, i).size() + 1
	var angles: PackedFloat32Array = _layout["angles"]
	var base: float = LayoutEngine.base_angle(target, _parents, angles) + _rotation_of(target)
	var span: float = LayoutEngine.fan_span(target, _parents)
	return LayoutEngine.equal_slot(base, span, count, (at - _display[target]).angle())


func _set_reparent_target(i: int, target: int, slot: int) -> void:
	_reparent_target = target
	_reparent_slot = slot
	reparent_preview.emit(i, target, slot)
	queue_redraw()


## R pressed/released: switch modes, even in the middle of a drag.
func _set_reparent_mode(on: bool) -> void:
	if on == _reparent_mode:
		return
	_reparent_mode = on
	if _gesture == Gesture.NODE_DRAG:
		_drag_order = -1
		if not on and _reparent_target >= 0:
			_set_reparent_target(_press_index, -1, -1)
		_update_drag(_last_drag_pos)
	reparent_mode_changed.emit(on)
	queue_redraw()


func _finish_drag() -> void:
	var i: int = _press_index
	if not _group.is_empty():
		var members: PackedInt32Array = _group
		if _reparent_mode:
			var target: int = _reparent_target
			var slot: int = _reparent_slot
			if target < 0:
				_cancel_gesture()
				return
			_end_gesture()
			group_reparented.emit(members, target, slot)
			return
		var values: Dictionary = _group_values
		_end_gesture()
		group_moved.emit(values)
		return
	if _reparent_mode:
		var target: int = _reparent_target
		var slot: int = _reparent_slot
		if target < 0:
			# Released outside every range: nothing changes, it glides back.
			_cancel_gesture()
			return
		if target == _parents[i]:
			# Its own parent: a plain reorder into the chosen slot.
			var keep: Vector2 = _drag_value
			keep.y = maxf(keep.y, _radii[target] + _radii[i] + PARENT_CLEARANCE)
			if _free_placement:
				keep.x = LayoutEngine.clamp_to_zone(_layout, target, _order_with(i, slot), i, keep.x)
			else:
				var c: Dictionary = LayoutEngine.zone_centers(_layout, target, _order_with(i, slot))
				keep.x = float(c.get(i, keep.x))
			_end_gesture()
			node_dropped.emit(i, keep, slot)
			return
		_end_gesture()
		node_reparented.emit(i, target, slot)
		return
	var value: Vector2 = _drag_value
	var order: int = _drag_order
	# Store the zone centre as the angle; the node then glides into its zone.
	var p: int = _parents[i]
	if _free_placement:
		# Stay where dropped, kept inside the zone it was dropped in.
		value.x = LayoutEngine.clamp_to_zone(_layout, p, _order_with(i, order), i, value.x)
	else:
		var centers: Dictionary = LayoutEngine.zone_centers(_layout, p, _order_with(i, order))
		value.x = float(centers.get(i, value.x))
	_end_gesture()
	# The preview stays on screen until the rebuild from the committed action arrives.
	node_dropped.emit(i, value, order)


# --- Fan rotation ---------------------------------------------------------

func _update_rotate(screen_pos: Vector2) -> void:
	var p: int = _press_index
	var center: Vector2 = to_screen(_display[p])
	var delta: float = wrapf((screen_pos - center).angle() - _rotate_start_angle, -PI, PI)
	_rotate_value = wrapf(_rotate_start_value + delta, -PI, PI)
	_place({}, {p: _rotate_value})
	# The fan follows the handle directly.
	_snap_subtree(p)
	rotate_preview.emit(p, _rotate_value)
	queue_redraw()


func _finish_rotate() -> void:
	var p: int = _press_index
	var value: float = _rotate_value
	_end_gesture()
	fan_rotated.emit(p, value)


# --- Gesture helpers ------------------------------------------------------

func _cancel_gesture() -> void:
	_end_gesture()
	if _model != null:
		_place()
		_start_settle()
	drag_cancelled.emit()
	queue_redraw()


func _end_gesture() -> void:
	_reparent_target = -1
	_reparent_slot = -1
	_receivers = PackedByteArray()
	_connect_target = -1
	_gesture = Gesture.NONE
	_press_index = -1
	_drag_order = -1
	_drag_start_order = PackedInt32Array()
	_group = PackedInt32Array()
	_group_start = {}
	_group_world = {}
	_group_values = {}
	_on_handle = -1
	_refresh_cursor()


## Make [param index] and everything under it drawn exactly at its target.
func _snap_subtree(index: int) -> void:
	if _display.size() != _positions.size():
		_display = _positions.duplicate()
		return
	var stack := PackedInt32Array([index])
	while not stack.is_empty():
		var v: int = stack[stack.size() - 1]
		stack.remove_at(stack.size() - 1)
		_display[v] = _positions[v]
		for c: int in _children[v]:
			stack.append(c)


func _is_dragged(i: int) -> bool:
	return _gesture == Gesture.NODE_DRAG and (i == _press_index or _group.has(i))


# --- Drawing --------------------------------------------------------------

func _draw() -> void:
	_label_buttons.clear()
	if _style == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), _style.background)
	if _model == null or _positions.is_empty():
		return
	var n: int = _positions.size()
	var view := Rect2(Vector2.ZERO, size)

	if _reparent_mode:
		_draw_gravity_ranges()
	elif _gesture == Gesture.NODE_DRAG and _group.is_empty():
		_draw_zones(_parents[_press_index], _drag_start_order, _drag_order)
	elif _gesture == Gesture.ROTATE:
		_draw_zones(_press_index, _children[_press_index], -1)

	# Hierarchy links first, so node discs cover their ends.
	for i: int in range(1, n):
		var p: int = _parents[i]
		var a: Vector2 = to_screen(_display[p])
		var b: Vector2 = to_screen(_display[i])
		var seg := Rect2(a, Vector2.ZERO).expand(b)
		if not view.intersects(seg.grow(4.0)):
			continue
		var width: float = maxf(1.0, _radii[i] * 0.12 * _zoom)
		if _reparent_mode and _is_dragged(i):
			continue   # v0.8.3: hidden in reparent mode, so the branch floats freely
		draw_line(a, b, _style.link_color, width, true)

	if _show_signals and not _links.is_empty():
		_draw_signal_links(view)
	if _gesture == Gesture.CONNECT:
		_draw_connect_preview()

	# Nodes (v0.9: drawn by detail tier; labels collected, placed afterwards).
	var labels: Array[Dictionary] = []
	for i: int in n:
		var center: Vector2 = to_screen(_display[i])
		var r: float = maxf(_radii[i] * _zoom, NODE_FLOOR_PX)
		if not view.grow(r + LABEL_BOX_PX * 0.5).has_point(center):
			continue
		var item: Variant = _model.nodes[i]
		if not is_instance_valid(item):
			continue
		var node: Node = item
		var outline: Color = _style.node_outline
		if i == 0:
			outline = _style.root_outline
		elif _model.is_instance[i] == 1:
			outline = _style.instance_outline
		var emphasised: bool = i == _hovered or _is_dragged(i)
		if emphasised:
			outline = _style.hover_outline
		var sel: int = int(_selected.get(i, 0))
		if sel == 1:
			outline = _style.selected_color
		_collect_label(labels, i, node, center, r, sel, emphasised)
		if detail_tier(r) == Detail.DOT:
			# Far out: a dot in the node's outline colour (root, instance,
			# selected, hovered); collapsed or hiding a selection gets a ring.
			if not view.grow(r + 6.0).has_point(center):
				continue
			draw_circle(center, r, outline, true, -1.0, r > 3.0)
			if _model.is_collapsed[i] == 1 or sel == 2:
				var ring: Color = _style.selected_color if sel == 2 else _style.root_outline
				draw_arc(center, r + 2.0, 0.0, TAU, 12, ring, 1.5, true)
			continue
		if (_model.is_collapsed[i] == 1 or sel == 2) and r >= 3.0:
			# Collapsed: a soft accent halo just outside the disc (green when a
			# selected node is hidden inside).
			var halo: Color = _style.selected_color if sel == 2 else _style.root_outline
			halo.a = 0.6 if sel == 2 else 0.35
			draw_arc(center, r + maxf(3.0, r * 0.14), 0.0, TAU, clampi(int(r * 0.8), 16, 64), halo,
					maxf(3.0, r * 0.12), true)
		var fill: Color = _style.node_fill
		if sel == 1:
			fill = _style.node_fill.lerp(_style.selected_color, 0.35)
		draw_circle(center, r, fill, true, -1.0, true)
		var segments: int = clampi(int(r * 0.8), 12, 64)
		var ow: float = maxf(1.0, r * 0.08)
		if i == 0 or emphasised:
			ow *= 1.6
		if sel == 1:
			ow = maxf(2.5, r * 0.14)
		draw_arc(center, r, 0.0, TAU, segments, outline, ow, true)
		_draw_icon(node, center, r)
		if detail_tier(r) == Detail.FULL:
			_draw_badges(i, node, center, r)

	_draw_labels(labels)
	_draw_link_numbers(view)
	if _reparent_mode and _gesture == Gesture.NODE_DRAG and _reparent_target >= 0:
		_draw_slot_ring(_reparent_target, _press_index, _reparent_slot)
		_draw_reparent_preview(_reparent_target, _press_index)

	if _gesture != Gesture.NODE_DRAG and _has_fan(_handle_owner):
		_draw_handle(_handle_owner)
	_draw_collapse_buttons(view)
	_draw_rotate_cursor_badge()


## Numbered pills on each hierarchy link: the child's position among its
## siblings (1-based), in Scene-dock order, or the pending order while dragging.
func _draw_link_numbers(view: Rect2) -> void:
	if _style.font == null:
		return
	var preview_parent: int = -1
	var preview_order := PackedInt32Array()
	if _gesture == Gesture.NODE_DRAG and _drag_order >= 0:
		preview_parent = _parents[_press_index]
		preview_order = _order_with(_press_index, _drag_order)
	for p: int in _children.size():
		var kids: PackedInt32Array = preview_order if p == preview_parent else _children[p]
		for k: int in kids.size():
			var c: int = kids[k]
			if _reparent_mode and _is_dragged(c):
				continue   # its link is hidden while reparenting
			var a: Vector2 = to_screen(_display[p])
			var b: Vector2 = to_screen(_display[c])
			var dir: Vector2 = (b - a).normalized()
			var ra: float = _radii[p] * _zoom
			var rb: float = _radii[c] * _zoom
			var gap_world: float = _display[p].distance_to(_display[c]) - _radii[p] - _radii[c]
			var px: float = link_number_px(_radii[p], gap_world, _auto_gap(c), _zoom)
			if px < NUMBER_FLOOR_PX:
				continue
			var mid: Vector2 = (a + dir * ra + b - dir * rb) * 0.5
			if not view.has_point(mid):
				continue
			var font_size: int = mini(int(px), LABEL_MAX_PX)
			var text: String = str(k + 1)
			var pill_r: float = float(font_size) * 0.75
			var fill: Color = _style.root_outline if (p == preview_parent and c == _press_index) else _style.node_fill
			draw_circle(mid, pill_r, fill, true, -1.0, true)
			draw_arc(mid, pill_r, 0.0, TAU, 24, _style.node_outline, 1.0, true)
			var w: float = pill_r * 4.0
			var baseline := Vector2(mid.x - w * 0.5, mid.y + float(font_size) * 0.35)
			draw_string(_style.font, baseline, text, HORIZONTAL_ALIGNMENT_CENTER, w, font_size,
					_style.label_color)


## Ring of numbered zones around [param parent], laid out in [param order];
## zone [param highlight] (0-based) is drawn in the accent colour.
func _draw_zones(parent: int, order: PackedInt32Array, highlight: int) -> void:
	if order.size() < 1:
		return
	var angles: PackedFloat32Array = _layout["angles"]
	var base: float = LayoutEngine.base_angle(parent, _parents, angles) + _rotation_of(parent)
	var bounds: PackedFloat32Array = LayoutEngine.zone_bounds(_layout, parent, order)
	var center: Vector2 = to_screen(_display[parent])
	var inner: float = _radii[parent] * _zoom * 1.15
	var outer: float = inner
	for c: int in order:
		outer = maxf(outer, (to_screen(_display[c]) - center).length() + _radii[c] * _zoom)
	outer += 8.0
	for k: int in order.size():
		var a0: float = base + bounds[k]
		var a1: float = base + bounds[k + 1]
		var col: Color = _style.link_color
		col.a = 0.10 if k % 2 == 0 else 0.18
		if k == highlight:
			col = _style.root_outline
			col.a = 0.30
		_draw_wedge(center, inner, outer, a0, a1, col)
		var edge: Color = _style.link_color
		edge.a = 0.6
		draw_line(center + Vector2.from_angle(a0) * inner, center + Vector2.from_angle(a0) * outer, edge, 1.0, true)
		# Zone number just outside the parent's disc.
		if _style.font != null:
			var font_size: int = clampi(int(14.0 * clampf(_zoom, 0.6, 1.6)), 9, 22)
			var mid_a: float = (a0 + a1) * 0.5
			var at: Vector2 = center + Vector2.from_angle(mid_a) * (inner + float(font_size) * 1.1)
			draw_string(_style.font, at + Vector2(-20.0, float(font_size) * 0.35), str(k + 1),
					HORIZONTAL_ALIGNMENT_CENTER, 40.0, font_size, _style.label_color)
	var last: Color = _style.link_color
	last.a = 0.6
	var a_end: float = base + bounds[order.size()]
	draw_line(center + Vector2.from_angle(a_end) * inner, center + Vector2.from_angle(a_end) * outer, last, 1.0, true)


func _draw_wedge(center: Vector2, inner: float, outer: float, a0: float, a1: float, col: Color) -> void:
	var steps: int = maxi(2, int(absf(a1 - a0) / ZONE_ARC_STEP) + 1)
	var pts := PackedVector2Array()
	for s: int in steps + 1:
		pts.append(center + Vector2.from_angle(lerpf(a0, a1, float(s) / float(steps))) * outer)
	for s: int in range(steps, -1, -1):
		pts.append(center + Vector2.from_angle(lerpf(a0, a1, float(s) / float(steps))) * inner)
	draw_colored_polygon(pts, col)


## Reparent mode: a faint dashed gravity circle round every node the dragged
## node could join (every node when nothing is being dragged); the active one
## is brighter.
func _draw_gravity_ranges() -> void:
	var dragging: bool = _gesture == Gesture.NODE_DRAG
	if dragging and _receivers.size() != _display.size():
		_build_receivers(_press_index)
	var view := Rect2(Vector2.ZERO, size)
	# All faint circles go into one draw call: one call per dash was far too
	# slow on big scenes.
	var dashes := PackedVector2Array()
	for j: int in _display.size():
		if dragging and (_receivers[j] == 0 or j == _reparent_target):
			continue
		var c: Vector2 = to_screen(_display[j])
		var g: float = gravity_radius(j) * _zoom
		if g < 3.0 or not view.grow(g).has_point(c):
			continue
		_add_dashed_circle(dashes, c, g)
	if not dashes.is_empty():
		var col: Color = _style.hover_outline
		col.a = 0.18
		draw_multiline(dashes, col, 1.0)
	if dragging and _reparent_target >= 0:
		var active := PackedVector2Array()
		_add_dashed_circle(active, to_screen(_display[_reparent_target]),
				gravity_radius(_reparent_target) * _zoom)
		var hot: Color = _style.hover_outline
		hot.a = 0.7
		draw_multiline(active, hot, 2.0)


## Append a dashed circle to [param out] as line-segment pairs for draw_multiline.
func _add_dashed_circle(out: PackedVector2Array, center: Vector2, radius: float) -> void:
	var dashes: int = clampi(int(radius * TAU / 14.0), 8, 64)
	var step: float = TAU / float(dashes)
	for k: int in dashes:
		var a0: float = float(k) * step
		out.append(center + Vector2.from_angle(a0) * radius)
		out.append(center + Vector2.from_angle(a0 + step * 0.55) * radius)


## Reparent mode: the target's fan split into equal numbered slots (one more
## than its children); [param slot] is where the drop would land.
func _draw_slot_ring(target: int, dragged: int, slot: int) -> void:
	var count: int = _slot_siblings(target, dragged).size() + 1
	var angles: PackedFloat32Array = _layout["angles"]
	var base: float = LayoutEngine.base_angle(target, _parents, angles) + _rotation_of(target)
	var span: float = LayoutEngine.fan_span(target, _parents)
	var center: Vector2 = to_screen(_display[target])
	var inner: float = _radii[target] * _zoom * 1.15
	var outer: float = gravity_radius(target) * _zoom
	var width: float = span / float(count)
	for k: int in count:
		var a0: float = base - span * 0.5 + width * float(k)
		var a1: float = a0 + width
		var col: Color = _style.link_color
		col.a = 0.10 if k % 2 == 0 else 0.18
		if k == slot:
			col = _style.root_outline
			col.a = 0.35
		_draw_wedge(center, inner, outer, a0, a1, col)
		if _style.font != null:
			var font_size: int = clampi(int(14.0 * clampf(_zoom, 0.6, 1.6)), 9, 22)
			var mid_a: float = (a0 + a1) * 0.5
			var at: Vector2 = center + Vector2.from_angle(mid_a) * (inner + float(font_size) * 1.1)
			draw_string(_style.font, at + Vector2(-20.0, float(font_size) * 0.35), str(k + 1),
					HORIZONTAL_ALIGNMENT_CENTER, 40.0, font_size, _style.label_color)


## Drop-target aura and a dashed "ghost chain" from it to the dragged node.
func _draw_reparent_preview(target: int, dragged: int) -> void:
	var tc: Vector2 = to_screen(_display[target])
	var tr: float = _radii[target] * _zoom
	var glow: Color = _style.hover_outline
	glow.a = 0.25
	draw_arc(tc, tr + 9.0, 0.0, TAU, 48, glow, 10.0, true)
	glow.a = 0.85
	draw_arc(tc, tr + 5.0, 0.0, TAU, 48, glow, 3.0, true)
	var chain: Color = _style.hover_outline
	chain.a = 0.8
	var movers: PackedInt32Array = _group if not _group.is_empty() else PackedInt32Array([dragged])
	for m: int in movers:
		var dc: Vector2 = to_screen(_display[m])
		var dir: Vector2 = (dc - tc).normalized()
		var from: Vector2 = tc + dir * (tr + 5.0)
		var to: Vector2 = dc - dir * (_radii[m] * _zoom)
		draw_dashed_line(from, to, chain, 2.0, 8.0, true, true)


## "+N" pills on collapsed nodes (always), and a "−" on the hovered node.
func _draw_collapse_buttons(view: Rect2) -> void:
	if _style.font == null or _gesture == Gesture.NODE_DRAG:
		return
	for i: int in range(1, _display.size()):
		if _model.is_collapsed[i] != 1 or _radii[i] * _zoom < COLLAPSE_RADIUS_PX * 0.6:
			continue
		var at: Vector2 = _button_screen_pos(i)
		if view.has_point(at):
			_draw_pill(at, "+%d" % _model.hidden_count[i], _style.root_outline, _style.background)
	if _has_button(_handle_owner) and _model.is_collapsed[_handle_owner] == 0:
		_draw_pill(_button_screen_pos(_handle_owner), "−", _style.node_fill, _style.label_color)


func _draw_pill(at: Vector2, text: String, fill: Color, text_color: Color) -> void:
	var font_size: int = 12
	var w: float = maxf(COLLAPSE_RADIUS_PX * 2.0, _style.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 8.0)
	var h: float = COLLAPSE_RADIUS_PX * 2.0
	var rect := Rect2(at - Vector2(w, h) * 0.5, Vector2(w, h))
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = _style.node_outline
	box.set_border_width_all(1)
	box.set_corner_radius_all(int(h * 0.5))
	box.anti_aliasing = true
	draw_style_box(box, rect)
	draw_string(_style.font, Vector2(rect.position.x, at.y + float(font_size) * 0.36), text,
			HORIZONTAL_ALIGNMENT_CENTER, w, font_size, text_color)


## The rotation handle (v0.8.2: a circular arrow, was "1"): drag it round the
## parent to turn the fan of zones.
func _draw_handle(index: int) -> void:
	var at: Vector2 = _handle_screen_pos(index)
	var center: Vector2 = to_screen(_display[index])
	var guide: Color = _style.root_outline
	guide.a = 0.5
	draw_line(center, at, guide, 1.0, true)
	var fill: Color = _style.root_outline
	if _on_handle == index:
		fill = fill.lightened(0.25)
	draw_circle(at, HANDLE_RADIUS_PX, fill, true, -1.0, true)
	_draw_rotate_glyph(at, HANDLE_RADIUS_PX * 0.55, _style.background)


## A clockwise circular arrow (↻) of radius [param r] at [param at].
func _draw_rotate_glyph(at: Vector2, r: float, col: Color) -> void:
	var a0: float = deg_to_rad(-30.0)
	var a1: float = deg_to_rad(215.0)
	draw_arc(at, r, a0, a1, 20, col, 1.8, true)
	# Arrowhead at the end of the arc, pointing along the clockwise direction.
	var tip: Vector2 = at + Vector2.from_angle(a1) * r
	var tangent: Vector2 = Vector2.from_angle(a1 + PI * 0.5)
	var normal: Vector2 = Vector2.from_angle(a1)
	var head: float = r * 0.75
	var pts := PackedVector2Array([
		tip + tangent * head,
		tip - normal * head * 0.7,
		tip + normal * head * 0.7,
	])
	draw_colored_polygon(pts, col)


func _draw_icon(node: Node, center: Vector2, r: float) -> void:
	if r < ICON_MIN_PX:
		return
	var tex: Texture2D = _style.icon_for(node.get_class())
	if tex == null:
		return
	var s: float = r * 1.0
	draw_texture_rect(tex, Rect2(center - Vector2(s, s) * 0.5, Vector2(s, s)), false)


func _draw_badges(i: int, node: Node, center: Vector2, r: float) -> void:
	if r < BADGE_MIN_PX:
		return
	var s: float = clampf(r * 0.45, 10.0, 24.0)
	var d: float = r * 0.75
	if _model.has_script[i] == 1:
		var tex: Texture2D = _style.icon_for("Script")
		if tex != null:
			var p: Vector2 = center + Vector2(d, -d)
			draw_circle(p, s * 0.65, _style.node_fill, true, -1.0, true)
			draw_texture_rect(tex, Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), false)
	if _model.is_instance[i] == 1:
		var tex2: Texture2D = _style.icon_for("PackedScene")
		if tex2 != null:
			var p2: Vector2 = center + Vector2(-d, -d)
			draw_circle(p2, s * 0.65, _style.node_fill, true, -1.0, true)
			draw_texture_rect(tex2, Rect2(p2 - Vector2(s, s) * 0.5, Vector2(s, s)), false)


# --- Semantic zoom (v0.9) -------------------------------------------------------

## Detail tier for a node drawn [param r_px] pixels in radius.
static func detail_tier(r_px: float) -> Detail:
	if r_px < DOT_BELOW_PX:
		return Detail.DOT
	if r_px < FULL_FROM_PX:
		return Detail.ICON
	return Detail.FULL


## Label font size (px) for a node of world radius [param radius] at
## [param zoom]; 0 = no label. Ordinary labels shrink with zoom and vanish
## below LABEL_MIN_PX; landmark labels (root, branch heads, selected,
## hovered) keep at least LANDMARK_LABEL_PX so the map stays readable far out.
static func label_px(radius: float, zoom: float, landmark: bool) -> float:
	var px: float = clampf(radius * 0.42, 6.0, 20.0) * zoom
	if landmark:
		return maxf(px, LANDMARK_LABEL_PX)
	return px if px >= LABEL_MIN_PX else 0.0


## Per node: 1 + shown descendants + nodes hidden in it ([param hidden]).
## Parents always have lower indices than their children.
static func subtree_sizes(parents: PackedInt32Array, hidden: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(parents.size())
	for i: int in parents.size():
		out[i] = 1 + (hidden[i] if i < hidden.size() else 0)
	for i: int in range(parents.size() - 1, 0, -1):
		if parents[i] >= 0:
			out[parents[i]] += out[i]
	return out


## Greedy label placement: visit [param rects] in [param order] (most
## important first) and keep each that doesn't overlap one already kept.
## A coarse grid keeps it fast on big scenes. Returns 1 per kept rect.
static func place_labels(rects: Array[Rect2], order: PackedInt32Array, cell: float) -> PackedByteArray:
	var kept := PackedByteArray()
	kept.resize(rects.size())
	var grid: Dictionary = {}
	for k: int in order:
		var r: Rect2 = rects[k]
		var x0: int = floori(r.position.x / cell)
		var x1: int = floori(r.end.x / cell)
		var y0: int = floori(r.position.y / cell)
		var y1: int = floori(r.end.y / cell)
		var clash: bool = false
		for gx: int in range(x0, x1 + 1):
			for gy: int in range(y0, y1 + 1):
				for other: int in grid.get(Vector2i(gx, gy), []):
					if rects[other].intersects(r):
						clash = true
						break
				if clash:
					break
			if clash:
				break
		if clash:
			continue
		kept[k] = 1
		for gx: int in range(x0, x1 + 1):
			for gy: int in range(y0, y1 + 1):
				var key := Vector2i(gx, gy)
				if not grid.has(key):
					grid[key] = []
				(grid[key] as Array).append(k)
	return kept


## Queue node [param i]'s name label (drawn later by _draw_labels).
func _collect_label(out: Array[Dictionary], i: int, node: Node, center: Vector2, r: float,
		sel: int, emphasised: bool) -> void:
	if _style.font == null:
		return
	var landmark: bool = i == 0 or emphasised or sel != 0 or _model.is_collapsed[i] == 1 \
			or (i < _children.size() and not _children[i].is_empty())
	var px: float = label_px(_radii[i], _zoom, landmark)
	if px <= 0.0:
		return
	var font_size: int = mini(int(px), LABEL_MAX_PX)
	var text: String = String(node.name)
	var w: float = minf(_style.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x, LABEL_BOX_PX)
	var top: float = center.y + r + float(font_size) * 0.25
	var rect := Rect2(center.x - w * 0.5, top, w, float(font_size) * 1.15).grow(LABEL_PAD_PX * 0.5)
	# Priority: hovered/dragged, selected, root, then bigger branches, then bigger nodes.
	var rank: float = float(_subtree[i]) if i < _subtree.size() else 1.0
	rank += _radii[i] * 0.001
	if i == 0:
		rank += 1.0e6
	if sel != 0:
		rank += 2.0e6
	if emphasised:
		rank += 3.0e6
	out.append({"rect": rect, "rank": rank, "text": text, "size": font_size,
			"baseline": Vector2(center.x - LABEL_BOX_PX * 0.5, center.y + r + float(font_size) * 1.15)})


## Draw the queued labels, most important first, skipping any that would
## overlap one already drawn (FB-025).
func _draw_labels(labels: Array[Dictionary]) -> void:
	if labels.is_empty():
		return
	var rects: Array[Rect2] = []
	var ranks: Array[float] = []
	for l: Dictionary in labels:
		rects.append(l["rect"])
		ranks.append(float(l["rank"]))
	var order: Array[int] = []
	for k: int in labels.size():
		order.append(k)
	order.sort_custom(func(a: int, b: int) -> bool: return ranks[a] > ranks[b])
	var kept: PackedByteArray = place_labels(rects, PackedInt32Array(order), LABEL_GRID_PX)
	for k: int in labels.size():
		if kept[k] == 1:
			var l: Dictionary = labels[k]
			draw_string(_style.font, Vector2(l["baseline"]), String(l["text"]), HORIZONTAL_ALIGNMENT_CENTER,
					LABEL_BOX_PX, int(l["size"]), _style.label_color)
