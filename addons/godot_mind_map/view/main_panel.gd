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
const MethodStub := preload("../core/method_stub.gd")
const ConnectDialog := preload("connect_dialog.gd")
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
## Right-click menu, the node it was opened on, and the parent waiting for a
## Create Node / Quick Open choice.
var _menu: PopupMenu
var _menu_node: Node = null
var _pending_parent: Node = null
var _alert_dialog: AcceptDialog = null
## Connect-drag popup (v0.7.1) and the two nodes it's for.
var _connect_dialog: ConnectDialog = null
var _connect_source: Node = null
var _connect_target: Node = null
## Arrow right-click menu (v0.7.3) and the connections it offers, by index.
var _link_menu: PopupMenu
var _link_menu_items: Array[Dictionary] = []
## Connection table (v0.8.4): opened from an arrow's "…" button.
var _table_dialog: AcceptDialog = null
var _table_tree: Tree = null
var _table_items: Array[Dictionary] = []
var _table_go: Button = null
var _table_edit: Button = null
var _table_disconnect: Button = null
var _table_all: Button = null
## Godot's script-create dialog (v0.7.4) and the node it attaches to.
var _script_dialog: ScriptCreateDialog = null
var _script_target: Node = null
## Inline rename box and the node being renamed.
var _rename_edit: LineEdit
var _rename_node: Node = null

enum MenuId { ADD_CHILD, INSTANTIATE, RENAME, DUPLICATE, DELETE, OPEN_SCRIPT, ATTACH_SCRIPT, DETACH_SCRIPT }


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
	focus_btn.tooltip_text = "Glide and zoom the map to the selected node(s); a single node is shown with its children (Shift+F)"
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
	var signals_btn := Button.new()
	signals_btn.text = "Signals"
	signals_btn.tooltip_text = "Show saved signal connections as arrows (source → target)"
	signals_btn.flat = true
	signals_btn.toggle_mode = true
	signals_btn.button_pressed = bool(EditorInterface.get_editor_settings().get_project_metadata(
			"godot_mind_map", "signals", true))
	signals_btn.toggled.connect(_on_signals_toggled)
	bar.add_child(signals_btn)
	var labels_btn := Button.new()
	labels_btn.text = "Labels"
	labels_btn.tooltip_text = "Show each connection's name (signal → method()) along its arrow.\nArrows with several connections, or too short for the text, get a \"…\" button that opens a table"
	labels_btn.flat = true
	labels_btn.toggle_mode = true
	labels_btn.button_pressed = bool(EditorInterface.get_editor_settings().get_project_metadata(
			"godot_mind_map", "labels", false))
	labels_btn.toggled.connect(_on_labels_toggled)
	bar.add_child(labels_btn)
	var free_btn := Button.new()
	free_btn.text = "Free Placement"
	free_btn.tooltip_text = "On: a dropped node stays where you drop it inside its zone (order never changes).\nOff: it glides to the zone centre."
	free_btn.flat = true
	free_btn.toggle_mode = true
	var saved: Variant = EditorInterface.get_editor_settings().get_project_metadata("godot_mind_map", "free_placement", false)
	free_btn.button_pressed = bool(saved)
	free_btn.toggled.connect(_on_free_placement_toggled)
	bar.add_child(free_btn)
	bar.add_child(VSeparator.new())
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	bar.add_child(_status)

	_canvas = MapCanvas.new()
	_canvas.set_free_placement(free_btn.button_pressed)
	_canvas.set_show_labels(labels_btn.button_pressed)
	_canvas.set_show_signals(signals_btn.button_pressed)
	_canvas.hovered_changed.connect(_on_hovered_changed)
	_canvas.handle_hovered.connect(_on_handle_hovered)
	_canvas.link_table_requested.connect(_on_link_table_requested)
	_canvas.drag_preview.connect(_on_drag_preview)
	_canvas.node_dropped.connect(_on_node_dropped)
	_canvas.drag_cancelled.connect(_on_drag_cancelled)
	_canvas.rotate_preview.connect(_on_rotate_preview)
	_canvas.fan_rotated.connect(_on_fan_rotated)
	_canvas.collapse_toggled.connect(_on_collapse_toggled)
	_canvas.node_clicked.connect(_on_node_clicked)
	_canvas.reparent_preview.connect(_on_reparent_preview)
	_canvas.node_reparented.connect(_on_node_reparented)
	_canvas.group_moved.connect(_on_group_moved)
	_canvas.group_reparented.connect(_on_group_reparented)
	_canvas.reparent_mode_changed.connect(_on_reparent_mode_changed)
	_canvas.empty_clicked.connect(_on_empty_clicked)
	_canvas.context_requested.connect(_on_context_requested)
	_canvas.shortcut_pressed.connect(_on_shortcut_pressed)
	_canvas.nav_moved.connect(_update_status)
	_canvas.focus_requested.connect(_on_focus_pressed)
	_canvas.link_hovered.connect(_on_link_hovered)
	_canvas.connect_requested.connect(_on_connect_requested)
	_canvas.connect_mode_changed.connect(_on_connect_mode_changed)
	_canvas.link_context_requested.connect(_on_link_context_requested)
	_canvas.script_badge_clicked.connect(_on_script_badge_clicked)
	_link_menu = PopupMenu.new()
	_link_menu.id_pressed.connect(_on_link_menu_id)
	add_child(_link_menu)
	_menu = PopupMenu.new()
	_menu.id_pressed.connect(_on_menu_id)
	add_child(_menu)
	_rename_edit = LineEdit.new()
	_rename_edit.visible = false
	_rename_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rename_edit.custom_minimum_size = Vector2(180.0, 0.0)
	_rename_edit.text_submitted.connect(_on_rename_submitted)
	_rename_edit.focus_exited.connect(_on_rename_focus_exited)
	_rename_edit.gui_input.connect(_on_rename_input)
	_canvas.add_child(_rename_edit)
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
	if _rename_edit.visible and (is_new_scene or not is_instance_valid(_rename_node)):
		_finish_rename(false)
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


# --- Right-click menu and edit shortcuts (v0.6.3) -------------------------

func _on_context_requested(index: int, screen_pos: Vector2) -> void:
	if _model == null or _commands == null:
		return
	var at: int = index if index >= 0 else 0
	var item: Variant = _model.nodes[at]
	if not is_instance_valid(item):
		return
	var node: Node = item
	# Like the Scene dock: right-clicking outside the selection selects it.
	if index >= 0 and not _selected_nodes.has(node):
		select_requested.emit(node, false)
	_menu_node = node
	var picked: Array[Node] = _action_nodes(node)
	var many: bool = picked.size() > 1
	_menu.clear()
	_menu.add_item("Add Child Node…", MenuId.ADD_CHILD)
	_menu.add_item("Instantiate Child Scene…", MenuId.INSTANTIATE)
	_menu.add_separator()
	_menu.add_item("Rename", MenuId.RENAME, KEY_F2)
	_menu.add_item("Duplicate %d Nodes" % picked.size() if many else "Duplicate", MenuId.DUPLICATE,
			(KEY_MASK_CMD_OR_CTRL | KEY_D) as Key)
	_menu.add_item("Delete %d Nodes" % picked.size() if many else "Delete", MenuId.DELETE, KEY_DELETE)
	_menu.add_separator()
	var has_script: bool = node.get_script() != null
	if has_script:
		_menu.add_item("Open Script", MenuId.OPEN_SCRIPT)
		_menu.add_item("Detach Script", MenuId.DETACH_SCRIPT)
		_menu.set_item_disabled(_menu.get_item_index(MenuId.DETACH_SCRIPT), not _model.can_rename(at))
	else:
		_menu.add_item("Attach Script…", MenuId.ATTACH_SCRIPT)
		_menu.set_item_disabled(_menu.get_item_index(MenuId.ATTACH_SCRIPT), not _model.can_rename(at))
	var can_add: bool = _model.can_add_child(at)
	_menu.set_item_disabled(_menu.get_item_index(MenuId.ADD_CHILD), not can_add)
	_menu.set_item_disabled(_menu.get_item_index(MenuId.INSTANTIATE), not can_add)
	_menu.set_item_disabled(_menu.get_item_index(MenuId.RENAME), not _model.can_rename(at))
	_menu.set_item_disabled(_menu.get_item_index(MenuId.DUPLICATE), picked.is_empty())
	_menu.set_item_disabled(_menu.get_item_index(MenuId.DELETE), picked.is_empty())
	_menu.reset_size()
	_menu.position = Vector2i(_canvas.get_screen_position() + screen_pos)
	_menu.popup()


## Nodes a Duplicate/Delete on [param node] applies to: the whole editable
## selection when [param node] is part of it, else just [param node].
func _action_nodes(node: Node) -> Array[Node]:
	var picked: Array[Node] = [node]
	if _selected_nodes.has(node):
		picked = _selected_nodes.duplicate()
	return SceneModel.editable_top_level(_model.root, picked)


func _on_menu_id(id: int) -> void:
	if _model == null or not is_instance_valid(_menu_node):
		return
	var target: Node = _menu_node
	match id:
		MenuId.ADD_CHILD:
			_add_child_to(target)
		MenuId.INSTANTIATE:
			_instantiate_under(target)
		MenuId.RENAME:
			_begin_rename(target)
		MenuId.DUPLICATE:
			_duplicate(_action_nodes(target))
		MenuId.DELETE:
			_delete(_action_nodes(target))
		MenuId.OPEN_SCRIPT:
			_open_script(target)
		MenuId.ATTACH_SCRIPT:
			_attach_script_to(target)
		MenuId.DETACH_SCRIPT:
			_detach_script(target)


## Delete / F2 / Ctrl+D on the map act on the editor selection.
func _on_shortcut_pressed(action: String) -> void:
	if _model == null or _commands == null:
		return
	var picked: Array[Node] = SceneModel.editable_top_level(_model.root, _selected_nodes)
	match action:
		"delete":
			_delete(picked)
		"duplicate":
			_duplicate(picked)
		"rename":
			if _selected_nodes.size() == 1 and is_instance_valid(_selected_nodes[0]):
				_begin_rename(_selected_nodes[0])


func _in_scene(node: Node) -> bool:
	return _model != null and is_instance_valid(node) and node.is_inside_tree() \
			and (node == _model.root or _model.root.is_ancestor_of(node))


func _add_child_to(parent: Node) -> void:
	_pending_parent = parent
	EditorInterface.popup_create_dialog(_on_create_type_chosen, &"Node", "",
			"Add Child Node to %s" % parent.name)


func _on_create_type_chosen(type_name: String) -> void:
	var pending: Variant = _pending_parent
	_pending_parent = null
	if not is_instance_valid(pending):
		return
	var parent: Node = pending
	if type_name == "" or not _in_scene(parent):
		return
	var node: Node = _new_node_of(type_name)
	if node == null:
		_status.text = "Can't create a node of type %s" % type_name
		return
	node.name = SceneModel.unique_child_name(parent, String(node.name).validate_node_name())
	_commands.add_node(_model.root, parent, node, "Add")
	select_requested.emit(node, false)


## A new node for a Create Node choice: an engine class name, or the path of
## a script (its global class name, else its base type, names the node).
static func _new_node_of(type_name: String) -> Node:
	if ClassDB.class_exists(type_name):
		if not ClassDB.can_instantiate(type_name) or not ClassDB.is_parent_class(type_name, &"Node"):
			return null
		var made: Object = ClassDB.instantiate(type_name)
		var engine_node: Node = made as Node
		if engine_node != null:
			engine_node.name = type_name
		return engine_node
	if not ResourceLoader.exists(type_name):
		return null
	var script: Script = load(type_name) as Script
	if script == null:
		return null
	var base: StringName = script.get_instance_base_type()
	if not ClassDB.can_instantiate(base) or not ClassDB.is_parent_class(base, &"Node"):
		return null
	var node: Node = ClassDB.instantiate(base) as Node
	node.set_script(script)
	var global_name: String = String(script.get_global_name())
	node.name = global_name if global_name != "" else String(base)
	return node


## Godot's own Quick Open for scenes, like the Scene dock's Instantiate Child
## Scene. (It only lists files that have a UID.)
func _instantiate_under(parent: Node) -> void:
	_pending_parent = parent
	EditorInterface.popup_quick_open(_on_scene_chosen, [&"PackedScene"])


func _on_scene_chosen(path: String) -> void:
	var pending: Variant = _pending_parent
	_pending_parent = null
	if path == "" or not is_instance_valid(pending) or _model == null or _commands == null:
		return
	var parent: Node = pending
	if not _in_scene(parent):
		return
	# Same checks and messages as the Scene dock (SceneTreeDock::_perform_instantiate_scenes).
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		_alert("Error loading scene from %s" % path)
		return
	var node: Node = packed.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	if node == null:
		_alert("Error instantiating scene from %s" % path)
		return
	var edited_path: String = _model.root.scene_file_path
	if edited_path != "" and SceneModel.contains_scene(node, edited_path):
		node.free()
		_alert("Cannot instantiate the scene '%s' because the current scene exists within one of its nodes." % path)
		return
	node.scene_file_path = path
	node.name = SceneModel.unique_child_name(parent, String(node.name))
	_commands.add_node(_model.root, parent, node, "Instantiate")
	select_requested.emit(node, false)


## A modal message box, like the editor's own error popups.
func _alert(text: String) -> void:
	if _alert_dialog == null:
		_alert_dialog = AcceptDialog.new()
		add_child(_alert_dialog)
	_alert_dialog.dialog_text = text
	_alert_dialog.popup_centered.call_deferred()


func _duplicate(picked: Array[Node]) -> void:
	if picked.is_empty():
		return
	var copies: Array[Node] = _commands.duplicate_nodes(_model.root, _scene_key, picked)
	for k: int in copies.size():
		select_requested.emit(copies[k], k > 0)


func _delete(picked: Array[Node]) -> void:
	if picked.is_empty():
		return
	_commands.delete_nodes(_model.root, _scene_key, picked)


# Inline rename -------------------------------------------------------------

func _begin_rename(node: Node) -> void:
	var index: int = _model.index_of(node)
	if index < 0 or not _model.can_rename(index):
		_status.text = "Expand its parent to rename %s here (or use the Scene dock)" % node.name
		return
	_rename_node = node
	_rename_edit.text = String(node.name)
	_rename_edit.reset_size()
	var anchor: Vector2 = _canvas.label_anchor(index)
	_rename_edit.position = anchor - Vector2(_rename_edit.size.x * 0.5, 0.0)
	_rename_edit.visible = true
	_rename_edit.grab_focus()
	_rename_edit.select_all()


func _on_rename_submitted(_text: String) -> void:
	_finish_rename(true)


func _on_rename_focus_exited() -> void:
	_finish_rename(true)


func _on_rename_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and key.keycode == KEY_ESCAPE:
		_finish_rename(false)
		_rename_edit.accept_event()


func _finish_rename(commit: bool) -> void:
	var item: Variant = _rename_node
	_rename_node = null
	if not _rename_edit.visible:
		return
	_rename_edit.visible = false
	_canvas.grab_focus()
	if not commit or not is_instance_valid(item):
		return
	var node: Node = item
	if not _in_scene(node):
		return
	var wanted: String = _rename_edit.text.strip_edges().validate_node_name()
	if wanted == "" or wanted == String(node.name):
		return
	var final_name: String = wanted
	if node != _model.root:
		final_name = SceneModel.unique_child_name(node.get_parent(), wanted, node)
	_commands.rename_node(_model.root, node, final_name)


# --- Signal links (v0.7) ---------------------------------------------------

# Connect by drag (v0.7.1) ---------------------------------------------------

func _on_connect_mode_changed(on: bool) -> void:
	if on:
		_status.text = "Connect mode (C held): drag from the node that sends the signal to the node that receives it"
	else:
		_update_status(-1)


func _on_connect_requested(from: int, to: int) -> void:
	if _model == null or _commands == null:
		return
	var a: Variant = _model.nodes[from]
	var b: Variant = _model.nodes[to]
	if not is_instance_valid(a) or not is_instance_valid(b):
		return
	_connect_source = a
	_connect_target = b
	_ensure_connect_dialog()
	_connect_dialog.open_for(_connect_source, _connect_target)


func _ensure_connect_dialog() -> void:
	if _connect_dialog == null:
		_connect_dialog = ConnectDialog.new()
		_connect_dialog.connection_chosen.connect(_on_connection_chosen)
		add_child(_connect_dialog)


func _on_connection_chosen(signal_name: String, method_name: String, flags: int, go_to: bool) -> void:
	var a: Variant = _connect_source
	var b: Variant = _connect_target
	if not is_instance_valid(a) or not is_instance_valid(b) or not _in_scene(a) or not _in_scene(b):
		return
	var source: Node = a
	var target: Node = b
	var note: String = ""
	if not _connect_dialog.target_has_method(method_name):
		var sig: Dictionary = _connect_dialog.signal_info(signal_name)
		var params: String = MethodStub.params_text(sig.get("args", []))
		var added: String = _add_stub(target, method_name, params)
		if added == "":
			_alert("Couldn't add %s() to %s's script." % [method_name, target.name])
			return
		note = "  ·  added %s() to %s" % [method_name, added]
	var old: Dictionary = _connect_dialog.editing()
	if old.is_empty():
		_commands.connect_signal(_model.root, source, signal_name, target, method_name, flags)
		_status.text = "Connected %s.%s → %s.%s()%s" % [source.name, signal_name, target.name, method_name, note]
	else:
		_commands.replace_connection(_model.root, source, target, String(old["signal"]), String(old["method"]),
				int(old["flags"]), signal_name, method_name, flags)
		_status.text = "Updated %s.%s → %s.%s()%s" % [source.name, signal_name, target.name, method_name, note]
	refresh_requested.emit()
	if go_to:
		# After the dialog has closed, or the switch can be undone by its focus return.
		_go_to_method.call_deferred(target, method_name)


## Append a stub for [param method_name] to [param target]'s GDScript.
## If the script is open in the Script editor, the stub goes into its text
## (unsaved, like Godot's Connect dialog); otherwise into the file, which is
## saved. Returns where it went, or "" on failure.
func _add_stub(target: Node, method_name: String, params: String) -> String:
	var script: GDScript = target.get_script() as GDScript
	if script == null:
		return ""
	var label: String = script.resource_path.get_file() if script.resource_path != "" else "the built-in script"
	var editor: ScriptEditor = EditorInterface.get_script_editor()
	if editor.get_open_scripts().has(script):
		# Focus its tab so the current editor is that script, insert, come back.
		EditorInterface.edit_script(script)
		var current: ScriptEditorBase = editor.get_current_editor()
		var code: CodeEdit = null if current == null else current.get_base_editor() as CodeEdit
		EditorInterface.set_main_screen_editor("Mind Map")
		if code == null:
			return ""
		var last: int = code.get_line_count() - 1
		code.insert_text(MethodStub.stub_suffix(code.text, method_name, params), last, code.get_line(last).length())
		return label + " (unsaved, open in the Script editor)"
	script.source_code += MethodStub.stub_suffix(script.source_code, method_name, params)
	var path: String = script.resource_path
	if path != "" and not path.contains("::"):
		if ResourceSaver.save(script) != OK:
			return ""
	else:
		EditorInterface.mark_scene_as_unsaved()
	script.reload(true)
	return label


## Open the receiver's script at [param method_name].
func _go_to_method(target: Node, method_name: String) -> void:
	var script: Script = target.get_script() as Script
	if script == null:
		return
	var line: int = 1
	var lines: PackedStringArray = script.source_code.split("\n")
	for k: int in lines.size():
		if MethodStub.has_function(lines[k], method_name):
			line = k + 1
			break
	# edit_script() only opens the script in the Script editor; it doesn't
	# switch the main screen to it.
	EditorInterface.edit_script(script, line)
	EditorInterface.set_main_screen_editor("Script")


# Arrow menu (v0.7.3) ---------------------------------------------------------

enum LinkAction { GO_TO, EDIT, DISCONNECT }
const LINK_ACTIONS: int = 3
const LINK_DISCONNECT_ALL: int = 100000


## The real nodes of a model connection (rolled-up ends resolve to the real
## nodes through their instance ids), or [] when either is gone.
func _connection_nodes(conn: Dictionary) -> Array[Node]:
	var a: Object = instance_from_id(int(conn.get("from_id", 0)))
	var b: Object = instance_from_id(int(conn.get("to_id", 0)))
	var out: Array[Node] = []
	if a is Node and b is Node and _in_scene(a as Node) and _in_scene(b as Node):
		out.append(a as Node)
		out.append(b as Node)
	return out


func _connection_label(conn: Dictionary) -> String:
	return "%s.%s → %s.%s()" % [conn["from_name"], conn["signal"], conn["to_name"], conn["method"]]


func _on_link_context_requested(link: int, screen_pos: Vector2) -> void:
	_link_menu_items = _canvas.link_items(link)
	if _link_menu_items.is_empty() or _model == null:
		return
	for child: Node in _link_menu.get_children():
		_link_menu.remove_child(child)
		child.queue_free()
	_link_menu.clear()
	var many: bool = _link_menu_items.size() > 1
	for k: int in _link_menu_items.size():
		var conn: Dictionary = _link_menu_items[k]
		var target_menu: PopupMenu = _link_menu
		if many:
			target_menu = PopupMenu.new()
			target_menu.id_pressed.connect(_on_link_menu_id)
			_link_menu.add_submenu_node_item(_connection_label(conn), target_menu)
		else:
			_link_menu.add_item(_connection_label(conn))
			_link_menu.set_item_disabled(_link_menu.item_count - 1, true)
			_link_menu.add_separator()
		var base: int = k * LINK_ACTIONS
		target_menu.add_item("Go to Method", base + LinkAction.GO_TO)
		target_menu.add_item("Edit Connection…", base + LinkAction.EDIT)
		target_menu.add_item("Disconnect", base + LinkAction.DISCONNECT)
		var owned: bool = bool(conn["owned"])
		target_menu.set_item_disabled(target_menu.get_item_index(base + LinkAction.EDIT), not owned)
		target_menu.set_item_disabled(target_menu.get_item_index(base + LinkAction.DISCONNECT), not owned)
		if not owned:
			target_menu.set_item_tooltip(target_menu.get_item_index(base + LinkAction.DISCONNECT),
					"Saved in an instanced scene: edit it there")
	if many:
		_link_menu.add_separator()
		var owned_count: int = 0
		for conn: Dictionary in _link_menu_items:
			if bool(conn["owned"]):
				owned_count += 1
		_link_menu.add_item("Disconnect All (%d)" % owned_count, LINK_DISCONNECT_ALL)
		_link_menu.set_item_disabled(_link_menu.get_item_index(LINK_DISCONNECT_ALL), owned_count == 0)
	_link_menu.reset_size()
	_link_menu.position = Vector2i(_canvas.get_screen_position() + screen_pos)
	_link_menu.popup()


func _on_link_menu_id(id: int) -> void:
	if _model == null or _commands == null:
		return
	if id == LINK_DISCONNECT_ALL:
		var batch: Array[Dictionary] = []
		for conn: Dictionary in _link_menu_items:
			var ends: Array[Node] = _connection_nodes(conn)
			if bool(conn["owned"]) and ends.size() == 2:
				batch.append({"source": ends[0], "target": ends[1], "signal": conn["signal"],
						"method": conn["method"], "flags": conn["flags"]})
		_commands.disconnect_many(_model.root, batch)
		refresh_requested.emit()
		_status.text = "Disconnected %d connections" % batch.size()
		return
	@warning_ignore("integer_division")
	var k: int = id / LINK_ACTIONS
	if k < 0 or k >= _link_menu_items.size():
		return
	var conn: Dictionary = _link_menu_items[k]
	var ends: Array[Node] = _connection_nodes(conn)
	if ends.size() != 2:
		_status.text = "That connection's nodes are gone"
		return
	match id % LINK_ACTIONS:
		LinkAction.GO_TO:
			if ends[1].get_script() == null or not MethodStub.has_function(
					(ends[1].get_script() as Script).source_code, String(conn["method"])):
				_status.text = "%s() isn't in %s's script (an engine method or missing)" % [conn["method"], ends[1].name]
				return
			_go_to_method(ends[1], String(conn["method"]))
		LinkAction.EDIT:
			_connect_source = ends[0]
			_connect_target = ends[1]
			_ensure_connect_dialog()
			_connect_dialog.open_for(ends[0], ends[1],
					{"signal": conn["signal"], "method": conn["method"], "flags": conn["flags"]})
		LinkAction.DISCONNECT:
			_commands.disconnect_signal(_model.root, ends[0], String(conn["signal"]), ends[1],
					String(conn["method"]), int(conn["flags"]))
			refresh_requested.emit()
			_status.text = "Disconnected " + _connection_label(conn)


# Scripts (v0.7.4) -----------------------------------------------------------

func _on_script_badge_clicked(index: int) -> void:
	if _model == null or index < 0 or index >= _model.size():
		return
	var item: Variant = _model.nodes[index]
	if is_instance_valid(item):
		_open_script(item)


## Show [param node]'s script in the Script tab (like the Scene dock's script icon).
func _open_script(node: Node) -> void:
	var script: Script = node.get_script() as Script
	if script == null:
		_status.text = "%s has no script" % node.name
		return
	EditorInterface.edit_script(script)
	EditorInterface.set_main_screen_editor("Script")


## Godot's own "Attach Node Script" dialog, preset like the Scene dock's.
func _attach_script_to(node: Node) -> void:
	if _model == null or _commands == null:
		return
	_script_target = node
	if _script_dialog == null:
		_script_dialog = ScriptCreateDialog.new()
		_script_dialog.script_created.connect(_on_script_created)
		add_child(_script_dialog)
	var inherits: String = node.get_class()
	_script_dialog.config(inherits, MethodStub.default_script_path(_model.root.scene_file_path, String(node.name)))
	_script_dialog.popup_centered()


func _on_script_created(script: Script) -> void:
	var pending: Variant = _script_target
	_script_target = null
	if script == null or not is_instance_valid(pending) or not _in_scene(pending):
		return
	var node: Node = pending
	_commands.attach_script(_model.root, node, script)
	refresh_requested.emit()
	_status.text = "Attached %s to %s" % [script.resource_path.get_file() if script.resource_path != "" else "a built-in script", node.name]
	_open_script.call_deferred(node)


func _detach_script(node: Node) -> void:
	if _model == null or _commands == null or node.get_script() == null:
		return
	_commands.detach_script(_model.root, node)
	refresh_requested.emit()
	_status.text = "Detached the script from %s (Ctrl+Z to undo)" % node.name


## Free placement (v0.8): remembered per project (editor metadata, not in the repo).
func _on_free_placement_toggled(on: bool) -> void:
	_canvas.set_free_placement(on)
	EditorInterface.get_editor_settings().set_project_metadata("godot_mind_map", "free_placement", on)
	_status.text = "Free placement on: dropped nodes stay where you drop them inside their zone" if on \
			else "Free placement off: dropped nodes glide to their zone centre"


## Connection labels (v0.8.4): remembered per project, like Free Placement.
func _on_labels_toggled(on: bool) -> void:
	_canvas.set_show_labels(on)
	EditorInterface.get_editor_settings().set_project_metadata("godot_mind_map", "labels", on)
	_status.text = "Connection labels on: names along the arrows, \"…\" opens a table" if on \
			else "Connection labels off"


# Connection table (v0.8.4) ----------------------------------------------------

func _ensure_table_dialog() -> void:
	if _table_dialog != null:
		return
	_table_dialog = AcceptDialog.new()
	_table_dialog.ok_button_text = "Close"
	var box := VBoxContainer.new()
	_table_tree = Tree.new()
	_table_tree.columns = 5
	_table_tree.column_titles_visible = true
	_table_tree.hide_root = true
	_table_tree.select_mode = Tree.SELECT_ROW
	_table_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var titles: PackedStringArray = ["From", "Signal", "To", "Method", "Options"]
	for c: int in titles.size():
		_table_tree.set_column_title(c, titles[c])
		_table_tree.set_column_expand(c, true)
	_table_tree.item_selected.connect(_update_table_buttons)
	_table_tree.item_activated.connect(_on_table_action.bind(LinkAction.GO_TO))
	box.add_child(_table_tree)
	var row := HBoxContainer.new()
	_table_go = Button.new()
	_table_go.text = "Go to Method"
	_table_go.pressed.connect(_on_table_action.bind(LinkAction.GO_TO))
	row.add_child(_table_go)
	_table_edit = Button.new()
	_table_edit.text = "Edit Connection…"
	_table_edit.pressed.connect(_on_table_action.bind(LinkAction.EDIT))
	row.add_child(_table_edit)
	_table_disconnect = Button.new()
	_table_disconnect.text = "Disconnect"
	_table_disconnect.pressed.connect(_on_table_action.bind(LinkAction.DISCONNECT))
	row.add_child(_table_disconnect)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	_table_all = Button.new()
	_table_all.pressed.connect(_on_table_disconnect_all)
	row.add_child(_table_all)
	box.add_child(row)
	_table_dialog.add_child(box)
	add_child(_table_dialog)


func _on_link_table_requested(link: int, _screen_pos: Vector2) -> void:
	_table_items = _canvas.link_items(link)
	if _table_items.is_empty() or _model == null:
		return
	_ensure_table_dialog()
	_table_tree.clear()
	var root_item: TreeItem = _table_tree.create_item()
	var owned_count: int = 0
	for conn: Dictionary in _table_items:
		var item: TreeItem = _table_tree.create_item(root_item)
		item.set_text(0, String(conn["from_name"]))
		item.set_text(1, String(conn["signal"]))
		item.set_text(2, String(conn["to_name"]))
		item.set_text(3, String(conn["method"]) + "()")
		item.set_text(4, MethodStub.flags_text(int(conn["flags"])))
		if bool(conn["owned"]):
			owned_count += 1
		else:
			for c: int in 5:
				item.set_custom_color(c, get_theme_color("font_disabled_color", "Editor"))
				item.set_tooltip_text(c, "Saved in an instanced scene: view only (edit it there)")
	var first: Dictionary = _table_items[0]
	_table_dialog.title = "Connections: %s → %s (%d)" % [first["from_name"], first["to_name"], _table_items.size()]
	_table_all.text = "Disconnect All (%d)" % owned_count
	_table_all.disabled = owned_count == 0
	var first_row: TreeItem = root_item.get_first_child()
	if first_row != null:
		first_row.select(0)
	_update_table_buttons()
	_table_dialog.popup_centered(Vector2i(Vector2(620, 280) * EditorInterface.get_editor_scale()))


func _table_row() -> int:
	var sel: TreeItem = _table_tree.get_selected() if _table_tree != null else null
	return sel.get_index() if sel != null else -1


func _update_table_buttons() -> void:
	var k: int = _table_row()
	var valid: bool = k >= 0 and k < _table_items.size()
	var owned: bool = valid and bool(_table_items[k]["owned"])
	_table_go.disabled = not valid
	_table_edit.disabled = not owned
	_table_disconnect.disabled = not owned


## Run an arrow-menu action (v0.7.3) on the table's selected row.
func _on_table_action(action: int) -> void:
	var k: int = _table_row()
	if k < 0 or k >= _table_items.size():
		return
	if action != LinkAction.GO_TO and not bool(_table_items[k]["owned"]):
		return
	_link_menu_items = _table_items.duplicate()
	_table_dialog.hide()
	_on_link_menu_id(k * LINK_ACTIONS + action)


func _on_table_disconnect_all() -> void:
	_link_menu_items = _table_items.duplicate()
	_table_dialog.hide()
	_on_link_menu_id(LINK_DISCONNECT_ALL)


func _on_signals_toggled(on: bool) -> void:
	_canvas.set_show_signals(on)
	EditorInterface.get_editor_settings().set_project_metadata("godot_mind_map", "signals", on)


## Status line for a hovered signal link: every connection it stands for.
func _on_link_hovered(link: int) -> void:
	if link < 0 or _model == null:
		_update_status(-1)
		return
	var ends: Vector2i = _canvas.link_ends(link)
	var parts: PackedStringArray = []
	var note: String = ""
	for conn: Dictionary in _canvas.link_items(link):
		parts.append("%s.%s → %s.%s()" % [conn["from_name"], conn["signal"],
				conn["to_name"], conn["method"]])
		if not bool(conn["owned"]):
			note = "  ·  dashed: from an instanced scene"
		elif bool(conn["hidden"]):
			note = "  ·  dashed: an end is inside a collapsed branch"
	var head: String = "%d signal connections" % parts.size() if parts.size() > 1 else "Signal"
	if ends.x == ends.y and parts.size() > 0:
		head += " (to itself)"
	_status.text = "%s: %s%s" % [head, "  |  ".join(parts), note]


func _mode_hint() -> String:
	return "drag a child into a numbered zone to reorder, hold R while dragging to reparent, right-click nodes to add/rename/duplicate/delete, right-click arrows to edit/disconnect, hold C and drag to connect"


func _on_hovered_changed(index: int) -> void:
	_update_status(index)


## v0.8.2: hovering a fan's rotation handle explains it.
func _on_handle_hovered(index: int) -> void:
	if _model == null or index < 0 or index >= _model.size() or not is_instance_valid(_model.nodes[index]):
		_update_status(-1)
		return
	_status.text = "↻ Drag to turn the fan of %s (its children's zones turn together; order stays)" % \
			(_model.nodes[index] as Node).name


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
	if order_index == -2:
		_status.text = "Moving %d nodes together  ·  order stays  ·  hold R to reparent them all  ·  Esc cancels" % \
				_canvas.drag_group().size()
		return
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
	var members: PackedInt32Array = _canvas.drag_group()
	if not members.is_empty():
		node_name = "%d nodes" % members.size()
	if target < 0:
		_status.text = "Reparent mode: move %s into a dashed range  ·  release outside to cancel  ·  Esc cancels" % node_name
		return
	var dest: Variant = _model.nodes[target]
	if not is_instance_valid(dest):
		return
	if not members.is_empty():
		var stay: int = 0
		for c: int in _model.children[target]:
			if not members.has(c):
				stay += 1
		_status.text = "Release to place %s under %s from child %d (of %d)  ·  Esc cancels" % [
				node_name, (dest as Node).name, slot + 1, stay + members.size()]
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


## v0.8.1: a group drag (no R) was dropped: store every member's new position.
func _on_group_moved(values: Dictionary) -> void:
	if _model == null or _commands == null:
		return
	var items: Array[Dictionary] = []
	for k: Variant in values:
		var i: int = int(k)
		if i <= 0 or i >= _model.size() or not is_instance_valid(_model.nodes[i]):
			continue
		items.append({"node": _model.nodes[i], "path": _model.path_key(i), "value": values[k]})
	_commands.move_nodes(_model.root, _scene_key, items)


## v0.8.1: a group R-drag was released in a range: move them all as one block.
func _on_group_reparented(members: PackedInt32Array, target: int, slot: int) -> void:
	if _model == null or _commands == null or target < 0 or target >= _model.size():
		return
	var parents: PackedInt32Array = LayoutEngine.parents_of(_model.children)
	var nodes: Array[Node] = []
	var paths := PackedStringArray()
	for m: int in members:
		var ok: bool = _model.can_reorder(m) if parents[m] == target else _model.can_reparent(m, target)
		if not ok or not is_instance_valid(_model.nodes[m]):
			_status.text = "Can't move that group there"
			return
		nodes.append(_model.nodes[m])
		paths.append(_model.path_key(m))
	var dest: Node = _model.nodes[target]
	var others: Array[Node] = []
	for c: int in _model.children[target]:
		if not members.has(c):
			others.append(_model.nodes[c])
	var pos: int = SceneModel.block_insert_pos(dest.get_children(), nodes, others, slot)
	_commands.reparent_nodes(_model.root, _scene_key, nodes, paths, dest, pos)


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
