@tool
extends Control
## Draws the mind map and handles pan, zoom and hover.
##
## Map objects are drawn shapes with manual hit testing (no child Controls).
## World space = layout coordinates; screen = _offset + world * _zoom.
## v0.1 is read-only: left or middle drag pans, the wheel zooms, F frames all.

signal hovered_changed(index: int)

const SceneModel := preload("../core/scene_model.gd")
const MapStyle := preload("map_style.gd")

const ZOOM_MIN: float = 0.02
const ZOOM_MAX: float = 8.0
const ZOOM_STEP: float = 1.1
const FRAME_MARGIN: float = 0.9
const LABEL_MIN_PX: float = 7.0
const LABEL_MAX_PX: int = 40
const ICON_MIN_PX: float = 6.0
const BADGE_MIN_PX: float = 14.0
const LABEL_BOX_PX: float = 400.0

var _model: SceneModel = null
var _positions := PackedVector2Array()
var _radii := PackedFloat32Array()
var _parents := PackedInt32Array()
var _style: MapStyle = null
var _offset := Vector2.ZERO
var _zoom: float = 1.0
var _hovered: int = -1
var _panning: bool = false
var _frame_pending: bool = false


func _init() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _frame_pending:
		frame_all()


func set_data(model: SceneModel, layout: Dictionary, style: MapStyle) -> void:
	_model = model
	_style = style
	_positions = layout.get("positions", PackedVector2Array())
	_radii = layout.get("radii", PackedFloat32Array())
	_parents = layout.get("parents", PackedInt32Array())
	_set_hovered(-1)
	queue_redraw()


func clear() -> void:
	_model = null
	_positions = PackedVector2Array()
	_radii = PackedFloat32Array()
	_parents = PackedInt32Array()
	_set_hovered(-1)
	queue_redraw()


func get_view() -> Dictionary:
	return {"offset": _offset, "zoom": _zoom}


func set_view(view: Dictionary) -> void:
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
	for i: int in range(_positions.size() - 1, -1, -1):
		if world.distance_to(_positions[i]) <= _radii[i]:
			return i
	return -1


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(mb.position, ZOOM_STEP)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(mb.position, 1.0 / ZOOM_STEP)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = mb.pressed
			if mb.pressed:
				grab_focus()
			accept_event()
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _panning:
			_offset += mm.relative
			queue_redraw()
		else:
			_set_hovered(hit_test(mm.position))
	elif event is InputEventKey:
		var key: InputEventKey = event
		if key.pressed and not key.echo and key.keycode == KEY_F:
			frame_all()
			accept_event()


func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	var world: Vector2 = to_world(screen_pos)
	_zoom = clampf(_zoom * factor, ZOOM_MIN, ZOOM_MAX)
	_offset = screen_pos - world * _zoom
	queue_redraw()


func _set_hovered(index: int) -> void:
	if index == _hovered:
		return
	_hovered = index
	hovered_changed.emit(index)
	queue_redraw()


func _draw() -> void:
	if _style == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), _style.background)
	if _model == null or _positions.is_empty():
		return
	var n: int = _positions.size()
	var view := Rect2(Vector2.ZERO, size)

	# Hierarchy links first, so node discs cover their ends.
	for i: int in range(1, n):
		var p: int = _parents[i]
		var a: Vector2 = to_screen(_positions[p])
		var b: Vector2 = to_screen(_positions[i])
		var seg := Rect2(a, Vector2.ZERO).expand(b)
		if not view.intersects(seg.grow(4.0)):
			continue
		var width: float = maxf(1.0, _radii[i] * 0.12 * _zoom)
		draw_line(a, b, _style.link_color, width, true)

	# Nodes.
	for i: int in n:
		var center: Vector2 = to_screen(_positions[i])
		var r: float = _radii[i] * _zoom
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
		if i == _hovered:
			outline = _style.hover_outline
		draw_circle(center, maxf(r, 1.5), _style.node_fill, true, -1.0, true)
		if r >= 3.0:
			var segments: int = clampi(int(r * 0.8), 12, 64)
			var ow: float = maxf(1.0, r * 0.08)
			if i == 0 or i == _hovered:
				ow *= 1.6
			draw_arc(center, r, 0.0, TAU, segments, outline, ow, true)
		_draw_icon(node, center, r)
		_draw_badges(i, node, center, r)
		_draw_label(node, center, i)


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


func _draw_label(node: Node, center: Vector2, i: int) -> void:
	var world_px: float = clampf(_radii[i] * 0.42, 6.0, 20.0)
	var px: float = world_px * _zoom
	if px < LABEL_MIN_PX or _style.font == null:
		return
	var font_size: int = mini(int(px), LABEL_MAX_PX)
	var r: float = _radii[i] * _zoom
	var baseline := Vector2(center.x - LABEL_BOX_PX * 0.5, center.y + r + float(font_size) * 1.15)
	draw_string(_style.font, baseline, String(node.name), HORIZONTAL_ALIGNMENT_CENTER,
			LABEL_BOX_PX, font_size, _style.label_color)
