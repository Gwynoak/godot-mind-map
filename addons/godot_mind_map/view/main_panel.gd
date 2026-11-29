@tool
extends VBoxContainer
## Main-screen panel: a small toolbar above the map canvas.
## Remembers the view (pan/zoom) per scene for this editor session, and turns
## canvas drops into undoable EditCommands.

signal refresh_requested

const SceneModel := preload("../core/scene_model.gd")
const LayoutEngine := preload("../core/layout_engine.gd")
const LayoutStore := preload("../core/layout_store.gd")
const EditCommands := preload("../edit/edit_commands.gd")
const MapCanvas := preload("map_canvas.gd")
const MapStyle := preload("map_style.gd")

var _canvas: MapCanvas
var _status: Label
var _style: MapStyle
var _model: SceneModel = null
var _scene_key: String = ""
var _views: Dictionary = {}
var _store: LayoutStore = null
var _mode_btn: OptionButton
var _numbers_btn: CheckBox
var _commands: EditCommands = null


func _init() -> void:
	name = "MindMapPanel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_style = MapStyle.new()

	var bar := HBoxContainer.new()
	add_child(bar)
	var frame_btn := Button.new()
	frame_btn.text = "Frame All"
	frame_btn.tooltip_text = "Fit the whole map in view (F)"
	frame_btn.flat = true
	frame_btn.pressed.connect(_on_frame_pressed)
	bar.add_child(frame_btn)
	var refresh_btn := Button.new()
	refresh_btn.text = "Refresh"
	refresh_btn.tooltip_text = "Rebuild the map from the scene"
	refresh_btn.flat = true
	refresh_btn.pressed.connect(_on_refresh_pressed)
	bar.add_child(refresh_btn)
	var reset_btn := Button.new()
	reset_btn.text = "Reset Layout"
	reset_btn.tooltip_text = "Put every node back in its automatic position (undoable)"
	reset_btn.flat = true
	reset_btn.pressed.connect(_on_reset_pressed)
	bar.add_child(reset_btn)
	bar.add_child(VSeparator.new())
	_mode_btn = OptionButton.new()
	_mode_btn.add_item("Zones", 0)
	_mode_btn.add_item("Free", 1)
	_mode_btn.tooltip_text = "Ordering mode (experiment):\nZones: drag a child into a numbered zone; siblings re-flow; hover a parent and drag its \"1\" to turn the fan.\nFree: nodes stay where dropped; dropping past a sibling reorders it."
	_mode_btn.item_selected.connect(_on_mode_selected)
	bar.add_child(_mode_btn)
	_numbers_btn = CheckBox.new()
	_numbers_btn.text = "Numbers"
	_numbers_btn.tooltip_text = "Show each child's order number on its link"
	_numbers_btn.button_pressed = true
	_numbers_btn.toggled.connect(_on_numbers_toggled)
	bar.add_child(_numbers_btn)
	bar.add_child(VSeparator.new())
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	bar.add_child(_status)

	_canvas = MapCanvas.new()
	_canvas.hovered_changed.connect(_on_hovered_changed)
	_canvas.drag_preview.connect(_on_drag_preview)
	_canvas.node_dropped.connect(_on_node_dropped)
	_canvas.drag_cancelled.connect(_on_drag_cancelled)
	_canvas.rotate_preview.connect(_on_rotate_preview)
	_canvas.fan_rotated.connect(_on_fan_rotated)
	add_child(_canvas)


func setup(store: LayoutStore, commands: EditCommands) -> void:
	_store = store
	_commands = commands


func apply_theme(theme: Theme) -> void:
	_style.load_from_theme(theme)
	_canvas.queue_redraw()


## Show [param model] (already built). Restores the scene's last view, or frames it.
func show_model(model: SceneModel, scene_key: String) -> void:
	if scene_key != _scene_key and _scene_key != "":
		_views[_scene_key] = _canvas.get_view()
	var is_new_scene: bool = scene_key != _scene_key
	_scene_key = scene_key
	_model = model
	var layout: Dictionary = LayoutEngine.compute(model.children)
	_canvas.set_data(model, layout, _overrides_for(model, scene_key), _rotations_for(model, scene_key), _style)
	if is_new_scene:
		if _views.has(scene_key):
			_canvas.set_view(_views[scene_key])
		else:
			_canvas.frame_all()
	_update_status(-1)


func show_empty(message: String) -> void:
	if _scene_key != "":
		_views[_scene_key] = _canvas.get_view()
	_scene_key = ""
	_model = null
	_canvas.clear()
	_status.text = message


func _update_status(hovered: int) -> void:
	if _model == null or _model.size() == 0:
		return
	if hovered >= 0 and hovered < _model.size() and is_instance_valid(_model.nodes[hovered]):
		var node: Node = _model.nodes[hovered]
		var path: String = "." if hovered == 0 else String(_model.root.get_path_to(node))
		var extra: String = ""
		if _model.is_instance[hovered] == 1:
			extra += "  ·  instance of " + node.scene_file_path.get_file()
		if _model.has_script[hovered] == 1:
			var node_script: Script = node.get_script()
			extra += "  ·  script " + node_script.resource_path.get_file()
		_status.text = "%s (%s)  ·  %s%s" % [node.name, node.get_class(), path, extra]
	else:
		_status.text = "%s  ·  %d nodes  ·  %s  ·  drag empty space to pan, wheel to zoom, F to frame" % [
				_model.root.name, _model.size(), _mode_hint()]


func _mode_hint() -> String:
	if _canvas.zones_mode:
		return "Zones: drag a child into a numbered zone, hover a parent and drag its 1 to turn the fan"
	return "Free: drag a node anywhere, past a sibling to reorder"


func _on_hovered_changed(index: int) -> void:
	_update_status(index)


## Store overrides (by node path) -> canvas overrides (by model index).
func _overrides_for(model: SceneModel, scene_key: String) -> Dictionary:
	var out: Dictionary = {}
	if _store == null:
		return out
	var by_path: Dictionary = _store.get_scene(scene_key)
	if by_path.is_empty():
		return out
	for i: int in range(1, model.size()):
		var key: String = model.path_key(i)
		if by_path.has(key):
			out[i] = by_path[key]
	return out


## Store fan rotations (by parent path) -> canvas rotations (by model index).
func _rotations_for(model: SceneModel, scene_key: String) -> Dictionary:
	var out: Dictionary = {}
	if _store == null:
		return out
	var by_path: Dictionary = _store.get_rotations(scene_key)
	if by_path.is_empty():
		return out
	for i: int in model.size():
		var key: String = model.path_key(i)
		if by_path.has(key):
			out[i] = by_path[key]
	return out


func _on_mode_selected(item: int) -> void:
	_canvas.set_modes(item == 0, _numbers_btn.button_pressed)
	_update_status(-1)


func _on_numbers_toggled(on: bool) -> void:
	_canvas.set_modes(_mode_btn.selected == 0, on)


func _on_rotate_preview(index: int, fan_rotation: float) -> void:
	if _model == null or not is_instance_valid(_model.nodes[index]):
		return
	var node: Node = _model.nodes[index]
	_status.text = "Turning the fan of %s  ·  %d°  ·  release to keep, Esc cancels" % [
			node.name, roundi(rad_to_deg(fan_rotation))]


func _on_fan_rotated(index: int, fan_rotation: float) -> void:
	if _model == null or _commands == null or not is_instance_valid(_model.nodes[index]):
		return
	var node: Node = _model.nodes[index]
	_commands.rotate_fan(_model.root, _scene_key, node, _model.path_key(index), fan_rotation)


func _on_drag_preview(index: int, order_index: int) -> void:
	if _model == null or not is_instance_valid(_model.nodes[index]):
		return
	var node: Node = _model.nodes[index]
	var siblings: PackedInt32Array = _sibling_list(index)
	var current: int = siblings.find(index)
	var count: int = siblings.size()
	if not _model.can_reorder(index):
		_status.text = "Moving %s  ·  order can't change (inside an instanced scene)" % node.name
	elif order_index == current:
		_status.text = "Moving %s  ·  stays %s %d of %d  ·  Esc cancels" % [
				node.name, _slot_word(), current + 1, count]
	else:
		_status.text = "Moving %s  ·  release to reorder: %s %d → %d of %d  ·  Esc cancels" % [
				node.name, _slot_word(), current + 1, order_index + 1, count]


func _slot_word() -> String:
	return "zone" if _canvas.zones_mode else "position"


func _on_node_dropped(index: int, value: Vector2, order_index: int) -> void:
	if _model == null or _commands == null:
		return
	var item: Variant = _model.nodes[index]
	if not is_instance_valid(item):
		return
	var node: Node = item
	var new_index: int = node.get_index()
	var siblings: PackedInt32Array = _sibling_list(index)
	if _model.can_reorder(index) and order_index >= 0 and order_index != siblings.find(index):
		var others: Array[Node] = []
		for s: int in siblings:
			if s != index:
				others.append(_model.nodes[s])
		new_index = SceneModel.godot_index_for(node, others, order_index)
	_commands.move_node(_model.root, _scene_key, node, _model.path_key(index), value, new_index)


func _on_drag_cancelled() -> void:
	_update_status(-1)


func _sibling_list(index: int) -> PackedInt32Array:
	var parents: PackedInt32Array = LayoutEngine.parents_of(_model.children)
	return _model.children[parents[index]]


func _on_reset_pressed() -> void:
	if _model != null and _commands != null and _scene_key != "":
		_commands.reset_layout(_model.root, _scene_key)


func _on_frame_pressed() -> void:
	_canvas.frame_all()


func _on_refresh_pressed() -> void:
	refresh_requested.emit()
