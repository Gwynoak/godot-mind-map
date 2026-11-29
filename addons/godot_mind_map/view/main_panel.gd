@tool
extends VBoxContainer
## Main-screen panel: a small toolbar above the map canvas.
## Remembers the view (pan/zoom) per scene for this editor session, and turns
## canvas drops into undoable EditCommands.

signal refresh_requested
## The user clicked a node on the map. [param additive]: Ctrl/Shift held.
signal select_requested(node: Node, additive: bool)
## The user clicked empty space on the map.
signal clear_selection_requested

const SceneModel := preload("../core/scene_model.gd")
const LayoutEngine := preload("../core/layout_engine.gd")
const LayoutStore := preload("../core/layout_store.gd")
const EditCommands := preload("../edit/edit_commands.gd")
const MapCanvas := preload("map_canvas.gd")
const MapStyle := preload("map_style.gd")

var _canvas: MapCanvas
var _status: Label
var _style: MapStyle
## The full scene model (from the plugin) and the visible one (collapsed
## branches removed) that the canvas draws.
var _full: SceneModel = null
var _model: SceneModel = null
var _scene_key: String = ""
var _views: Dictionary = {}
## Nodes currently selected in the editor (Scene dock / map).
var _selected_nodes: Array[Node] = []
## Last selection marks (map index -> 1 or 2), for Focus.
var _marks: Dictionary = {}
var _store: LayoutStore = null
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
	var focus_btn := Button.new()
	focus_btn.text = "Focus Selected"
	focus_btn.tooltip_text = "Glide the map to the selected node(s) (zoom is kept)"
	focus_btn.flat = true
	focus_btn.pressed.connect(_on_focus_pressed)
	bar.add_child(focus_btn)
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
	var expand_btn := Button.new()
	expand_btn.text = "Expand All"
	expand_btn.tooltip_text = "Open every collapsed node"
	expand_btn.flat = true
	expand_btn.pressed.connect(_on_expand_all_pressed)
	bar.add_child(expand_btn)
	var collapse_btn := Button.new()
	collapse_btn.text = "Collapse All"
	collapse_btn.tooltip_text = "Fold every node with children (except the root)"
	collapse_btn.flat = true
	collapse_btn.pressed.connect(_on_collapse_all_pressed)
	bar.add_child(collapse_btn)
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
	_canvas.collapse_toggled.connect(_on_collapse_toggled)
	_canvas.node_clicked.connect(_on_node_clicked)
	_canvas.reparent_preview.connect(_on_reparent_preview)
	_canvas.node_reparented.connect(_on_node_reparented)
	_canvas.reparent_mode_changed.connect(_on_reparent_mode_changed)
	_canvas.empty_clicked.connect(_on_empty_clicked)
	add_child(_canvas)


func setup(store: LayoutStore, commands: EditCommands) -> void:
	_store = store
	_commands = commands


func apply_theme(theme: Theme) -> void:
	_style.load_from_theme(theme)
	_canvas.queue_redraw()


## Show [param full] (the whole scene, already built), minus collapsed
## branches. Restores the scene's last view, or frames it.
func show_model(full: SceneModel, scene_key: String) -> void:
	if scene_key != _scene_key and _scene_key != "":
		_views[_scene_key] = _canvas.get_view()
	var is_new_scene: bool = scene_key != _scene_key
	_scene_key = scene_key
	_full = full
	var model := SceneModel.new()
	model.build_filtered(full, _collapsed_set(full, scene_key))
	_model = model
	var layout: Dictionary = LayoutEngine.compute(model.children)
	_canvas.set_data(model, layout, _overrides_for(model, scene_key), _rotations_for(model, scene_key),
			_style, not is_new_scene)
	_apply_selection()
	if is_new_scene:
		if _views.has(scene_key):
			_canvas.set_view(_views[scene_key])
		else:
			_canvas.frame_all()
	_update_status(-1)


## Use [param view] for [param scene_key] the next time it is shown (from the
## sidecar). Ignored if the scene already has a view this session.
func seed_view(scene_key: String, view: Dictionary) -> void:
	if not view.has("offset") or _views.has(scene_key) or scene_key == _scene_key:
		return
	_views[scene_key] = view


## The open scene was saved under a new key: carry its view over.
func rename_scene_key(old_key: String, new_key: String) -> void:
	if old_key == new_key:
		return
	if _scene_key == old_key:
		_scene_key = new_key
	elif _views.has(old_key):
		_views[new_key] = _views[old_key]


## The current view of [param scene_key] (live for the open scene).
func view_for(scene_key: String) -> Dictionary:
	if scene_key == _scene_key and _scene_key != "":
		return _canvas.get_view()
	return _views.get(scene_key, {})


func show_empty(message: String) -> void:
	if _scene_key != "":
		_views[_scene_key] = _canvas.get_view()
	_scene_key = ""
	_full = null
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
		if _model.is_collapsed[hovered] == 1:
			extra += "  ·  collapsed (%d hidden)" % _model.hidden_count[hovered]
		_status.text = "%s (%s)  ·  %s%s" % [node.name, node.get_class(), path, extra]
	else:
		_status.text = "%s  ·  %d nodes  ·  %s  ·  drag empty space to pan, wheel to zoom, F to frame" % [
				_model.root.name, _model.size(), _mode_hint()]


func _mode_hint() -> String:
	return "drag a child into a numbered zone to reorder, hold R while dragging to reparent, drag the 1 on a parent to turn its fan"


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


## The editor's selection changed: highlight it on the map.
func set_selection(nodes: Array[Node]) -> void:
	_selected_nodes = nodes
	_apply_selection()


## Map the selected nodes to map indices (see SceneModel.selection_marks).
func _apply_selection() -> void:
	var out: Dictionary = {}
	if _model != null:
		out = _model.selection_marks(_selected_nodes)
	_marks = out
	_canvas.set_selection(out)


func _on_node_clicked(index: int, additive: bool) -> void:
	if _model == null or index < 0 or index >= _model.size():
		return
	var item: Variant = _model.nodes[index]
	if is_instance_valid(item):
		select_requested.emit(item as Node, additive)


func _on_empty_clicked() -> void:
	clear_selection_requested.emit()


## Default collapse: an instance whose Editable Children are on starts folded.
func _default_collapsed(full: SceneModel, i: int) -> bool:
	if i == 0 or full.children[i].is_empty() or full.is_instance[i] != 1:
		return false
	var item: Variant = full.nodes[i]
	return is_instance_valid(item) and full.root.is_editable_instance(item as Node)


## Full-model indices of the nodes that are collapsed right now.
func _collapsed_set(full: SceneModel, scene_key: String) -> Dictionary:
	var out: Dictionary = {}
	for i: int in range(1, full.size()):
		if full.children[i].is_empty():
			continue
		var collapsed: bool = _default_collapsed(full, i)
		if _store != null:
			var choice: Variant = _store.get_collapsed(scene_key, full.path_key(i))
			if typeof(choice) == TYPE_BOOL:
				collapsed = choice
		if collapsed:
			out[i] = true
	return out


func _on_collapse_toggled(index: int) -> void:
	if _model == null or _store == null or index <= 0:
		return
	var collapse: bool = _model.is_collapsed[index] == 0
	_store.set_collapsed(_scene_key, _model.path_key(index), collapse)


func _set_all_collapsed(collapse: bool) -> void:
	if _full == null or _store == null or _scene_key == "":
		return
	var data: Dictionary = {}
	for i: int in range(1, _full.size()):
		if not _full.children[i].is_empty():
			data[_full.path_key(i)] = collapse
	_store.set_collapse_scene(_scene_key, data)


func _on_expand_all_pressed() -> void:
	_set_all_collapsed(false)


func _on_collapse_all_pressed() -> void:
	_set_all_collapsed(true)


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
	return "zone"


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


func _on_reparent_preview(index: int, target: int, slot: int) -> void:
	if _model == null:
		return
	var item: Variant = _model.nodes[index]
	if not is_instance_valid(item):
		return
	var node_name: String = String((item as Node).name)
	if target < 0:
		_status.text = "Reparent mode: move %s into a dashed range  ·  release outside to cancel  ·  Esc cancels" % node_name
		return
	var dest: Variant = _model.nodes[target]
	if not is_instance_valid(dest):
		return
	var own_parent: bool = _sibling_list(index) == _model.children[target]
	var count: int = _model.children[target].size()
	if not own_parent:
		count += 1
	var verb: String = "reorder" if own_parent else "place"
	_status.text = "Release to %s %s under %s as child %d of %d  ·  Esc cancels" % [
			verb, node_name, (dest as Node).name, slot + 1, count]


func _on_node_reparented(index: int, target: int, slot: int) -> void:
	if _model == null or _commands == null or not _model.can_reparent(index, target):
		return
	var node: Node = _model.nodes[index]
	var dest: Node = _model.nodes[target]
	var others: Array[Node] = []
	for c: int in _model.children[target]:
		if c != index:
			others.append(_model.nodes[c])
	_commands.reparent_node(_model.root, _scene_key, node, _model.path_key(index), dest,
			SceneModel.insert_index_for(others, slot))


func _on_reparent_mode_changed(on: bool) -> void:
	if on:
		_status.text = "Reparent mode (R held): drag a node into a dashed range, its angle picks the slot"
	else:
		_update_status(-1)


func _on_drag_cancelled() -> void:
	_update_status(-1)


func _sibling_list(index: int) -> PackedInt32Array:
	var parents: PackedInt32Array = LayoutEngine.parents_of(_model.children)
	return _model.children[parents[index]]


func _on_reset_pressed() -> void:
	if _model != null and _commands != null and _scene_key != "":
		_commands.reset_layout(_model.root, _scene_key)


func _on_focus_pressed() -> void:
	var targets: Array[int] = []
	for k: Variant in _marks:
		targets.append(int(k))
	if not _canvas.focus_on(targets):
		_status.text = "Nothing selected to focus on: select a node in the Scene dock or on the map"


func _on_frame_pressed() -> void:
	_canvas.frame_all()


func _on_refresh_pressed() -> void:
	refresh_requested.emit()
