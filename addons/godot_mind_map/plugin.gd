@tool
extends EditorPlugin
## Godot Mind Map: adds a "Mind Map" main-screen tab showing the edited scene
## as a radial mind map: zones ordering, collapse/expand, selection sync.
##
## Wiring: editor signals mark the map dirty; it is rebuilt at most once per
## frame, and only while the tab is visible.

const MainPanel := preload("view/main_panel.gd")
const SceneModel := preload("core/scene_model.gd")
const LayoutStore := preload("core/layout_store.gd")
const EditCommands := preload("edit/edit_commands.gd")
const SidecarStore := preload("core/sidecar_store.gd")

var _panel: MainPanel = null
var _model: SceneModel = null
var _store: LayoutStore = null
var _commands: EditCommands = null
var _root: Node = null
var _visible: bool = false
var _dirty: bool = false
var _watched: Array[Node] = []
var _poll_timer: Timer = null
var _autosave_timer: Timer = null
# Scene keys with layout changes not yet written to their sidecar.
var _autosave_pending: Dictionary = {}
# Scene key of the last map shown ("unsaved:<id>" for never-saved scenes).
var _last_key: String = ""
# Node path of every shown node at the last rebuild (instance id -> path), so
# layout keys can follow renames and reparents from anywhere.
var _known_paths: Dictionary = {}
var _known_key: String = ""

## How often to check for changes that send no editor signal
## (Editable Children toggled, script attached or removed).
const POLL_SECONDS: float = 0.5
## Quiet time after the last layout change before the sidecar is written.
## Store changes only happen on drop/turn/collapse/undo, never mid-drag, and
## this is longer than the ~0.25 s glide, so nodes have landed by then.
const AUTOSAVE_SECONDS: float = 1.0


func _enter_tree() -> void:
	_model = SceneModel.new()
	_store = LayoutStore.new()
	_store.changed.connect(_mark_dirty)
	_store.changed.connect(_on_layout_changed)
	_commands = EditCommands.new(get_undo_redo(), _store)
	_panel = MainPanel.new()
	_panel.setup(_store, _commands)
	_panel.apply_theme(EditorInterface.get_editor_theme())
	_panel.refresh_requested.connect(_rebuild)
	_panel.select_requested.connect(_on_select_requested)
	_panel.clear_selection_requested.connect(_on_clear_selection_requested)
	EditorInterface.get_editor_main_screen().add_child(_panel)
	_panel.hide()

	scene_changed.connect(_on_scene_changed)
	scene_saved.connect(_on_scene_saved)
	var tree: SceneTree = get_tree()
	tree.node_added.connect(_on_tree_node_event)
	tree.node_removed.connect(_on_tree_node_event)
	tree.node_renamed.connect(_on_tree_node_event)
	EditorInterface.get_base_control().theme_changed.connect(_on_editor_theme_changed)
	EditorInterface.get_selection().selection_changed.connect(_on_selection_changed)
	var fs_dock: FileSystemDock = EditorInterface.get_file_system_dock()
	fs_dock.files_moved.connect(_on_files_moved)
	fs_dock.folder_moved.connect(_on_folder_moved)
	fs_dock.file_removed.connect(_on_file_removed)
	_poll_timer = Timer.new()
	_poll_timer.wait_time = POLL_SECONDS
	_poll_timer.timeout.connect(_on_poll)
	add_child(_poll_timer)
	_autosave_timer = Timer.new()
	_autosave_timer.one_shot = true
	_autosave_timer.wait_time = AUTOSAVE_SECONDS
	_autosave_timer.timeout.connect(_on_autosave_timeout)
	add_child(_autosave_timer)
	_root = EditorInterface.get_edited_scene_root()


func _exit_tree() -> void:
	if scene_changed.is_connected(_on_scene_changed):
		scene_changed.disconnect(_on_scene_changed)
	if scene_saved.is_connected(_on_scene_saved):
		scene_saved.disconnect(_on_scene_saved)
	var tree: SceneTree = get_tree()
	if tree.node_added.is_connected(_on_tree_node_event):
		tree.node_added.disconnect(_on_tree_node_event)
	if tree.node_removed.is_connected(_on_tree_node_event):
		tree.node_removed.disconnect(_on_tree_node_event)
	if tree.node_renamed.is_connected(_on_tree_node_event):
		tree.node_renamed.disconnect(_on_tree_node_event)
	var selection: EditorSelection = EditorInterface.get_selection()
	if selection.selection_changed.is_connected(_on_selection_changed):
		selection.selection_changed.disconnect(_on_selection_changed)
	var fs_dock: FileSystemDock = EditorInterface.get_file_system_dock()
	if fs_dock.files_moved.is_connected(_on_files_moved):
		fs_dock.files_moved.disconnect(_on_files_moved)
	if fs_dock.folder_moved.is_connected(_on_folder_moved):
		fs_dock.folder_moved.disconnect(_on_folder_moved)
	if fs_dock.file_removed.is_connected(_on_file_removed):
		fs_dock.file_removed.disconnect(_on_file_removed)
	var base: Control = EditorInterface.get_base_control()
	if base.theme_changed.is_connected(_on_editor_theme_changed):
		base.theme_changed.disconnect(_on_editor_theme_changed)
	_unwatch_all()
	if _poll_timer != null:
		_poll_timer.queue_free()
		_poll_timer = null
	if _autosave_timer != null:
		_flush_autosave()
		_autosave_timer.queue_free()
		_autosave_timer = null
	if _panel != null:
		_panel.queue_free()
		_panel = null
	if _store != null and _store.changed.is_connected(_mark_dirty):
		_store.changed.disconnect(_mark_dirty)
	if _store != null and _store.changed.is_connected(_on_layout_changed):
		_store.changed.disconnect(_on_layout_changed)
	_model = null
	_store = null
	_commands = null
	_root = null


func _has_main_screen() -> bool:
	return true


## While the Mind Map tab is showing, claim nodes so that selecting one (in
## the Scene dock or on the map) doesn't switch the editor to 2D/3D. On any
## other tab the editor behaves as usual.
func _handles(object: Object) -> bool:
	return _visible and object is Node


func _edit(_object: Object) -> void:
	pass


func _get_plugin_name() -> String:
	return "Mind Map"


func _get_plugin_icon() -> Texture2D:
	var theme: Theme = EditorInterface.get_editor_theme()
	for icon_name: String in ["GraphEdit", "Tree", "Node"]:
		if theme.has_icon(icon_name, "EditorIcons"):
			return theme.get_icon(icon_name, "EditorIcons")
	return null


func _make_visible(visible: bool) -> void:
	_visible = visible
	if _panel == null:
		return
	_panel.visible = visible
	if visible:
		_mark_dirty()
		if _poll_timer != null:
			_poll_timer.start()
	elif _poll_timer != null:
		_poll_timer.stop()


## Editor theme changed (e.g. dark/light switch): restyle the map.
func _on_editor_theme_changed() -> void:
	if _panel != null:
		_panel.apply_theme(EditorInterface.get_editor_theme())


func _on_scene_changed(scene_root: Node) -> void:
	_root = scene_root
	_mark_dirty()


# --- Sidecar (saved layout) ------------------------------------------------

## First time a saved scene is shown: read its sidecar into the store.
func _load_sidecar(scene_key: String) -> void:
	if not scene_key.begins_with("res://") or _store.is_loaded(scene_key):
		return
	var data: Dictionary = SidecarStore.from_json(SidecarStore.load_text(scene_key))
	if data.is_empty():
		_store.mark_loaded(scene_key)
		return
	_store.import_scene(scene_key, data)
	_panel.seed_view(scene_key, data.get("view", {}))


## Write (or remove) the sidecar for one saved scene.
func _save_sidecar(scene_key: String) -> void:
	if not scene_key.begins_with("res://") or not _store.is_loaded(scene_key):
		return
	var raw: Dictionary = _store.export_scene(scene_key)
	if not SidecarStore.has_content(raw):
		SidecarStore.remove(scene_key)
		return
	var text: String = SidecarStore.to_json(raw, _panel.view_for(scene_key),
			SidecarStore.scene_uid_text(scene_key))
	var err: Error = SidecarStore.save_text(scene_key, text)
	if err != OK:
		push_warning("Godot Mind Map: could not save %s (error %d)" % [SidecarStore.path_for(scene_key), err])


## The layout of the shown scene changed (drop, turn, collapse, undo, reset):
## save it after a short quiet period, so bursts of changes write once.
func _on_layout_changed() -> void:
	if _last_key == "" or _autosave_timer == null:
		return
	_autosave_pending[_last_key] = true
	_autosave_timer.start()


func _on_autosave_timeout() -> void:
	_flush_autosave()


func _flush_autosave() -> void:
	if _store == null or _panel == null:
		_autosave_pending.clear()
		return
	for key: Variant in _autosave_pending:
		_save_sidecar(str(key))
	_autosave_pending.clear()


## Layout keys follow node renames and reparents (Scene dock, map, undo):
## compare each node's path with the last rebuild and move changed keys.
func _remap_paths(scene_key: String) -> void:
	var fresh: Dictionary = {}
	var mapping: Dictionary = {}
	var same_scene: bool = scene_key == _known_key
	for i: int in _model.size():
		var item: Variant = _model.nodes[i]
		if not is_instance_valid(item):
			continue
		var id: int = (item as Object).get_instance_id()
		var path: String = _model.path_key(i)
		fresh[id] = path
		if same_scene and _known_paths.has(id) and String(_known_paths[id]) != path:
			mapping[_known_paths[id]] = path
	_known_paths = fresh
	_known_key = scene_key
	if not mapping.is_empty():
		_store.remap_keys(scene_key, mapping)


## A scene file moved/renamed in the FileSystem dock: its layout goes with it.
func _on_files_moved(old_file: String, new_file: String) -> void:
	if _store == null or not SidecarStore.is_scene_file(old_file):
		return
	_flush_autosave()
	var err: Error = SidecarStore.move(old_file, new_file)
	if err != OK:
		push_warning("Godot Mind Map: could not move the layout of %s (error %d)" % [old_file, err])
	_rename_scene_key(old_file, new_file)


## A folder moved/renamed: move its sidecar folder and every scene key in it.
func _on_folder_moved(old_folder: String, new_folder: String) -> void:
	if _store == null:
		return
	var old_dir: String = old_folder if old_folder.ends_with("/") else old_folder + "/"
	var new_dir: String = new_folder if new_folder.ends_with("/") else new_folder + "/"
	_flush_autosave()
	var err: Error = SidecarStore.move_folder(old_dir, new_dir)
	if err != OK:
		push_warning("Godot Mind Map: could not move layouts in %s (error %d)" % [old_folder, err])
	for key: String in _store.scene_keys():
		if key.begins_with(old_dir):
			_rename_scene_key(key, new_dir + key.substr(old_dir.length()))


## A scene file was deleted: delete its layout too.
func _on_file_removed(file: String) -> void:
	if _store == null or not SidecarStore.is_scene_file(file):
		return
	_autosave_pending.erase(file)
	_store.forget_scene(file)
	SidecarStore.remove(file)


func _rename_scene_key(old_key: String, new_key: String) -> void:
	_store.move_scene(old_key, new_key)
	_panel.rename_scene_key(old_key, new_key)
	if _autosave_pending.has(old_key):
		_autosave_pending.erase(old_key)
		_autosave_pending[new_key] = true
	if _last_key == old_key:
		_last_key = new_key
	if _known_key == old_key:
		_known_key = new_key


## A scene was saved (Ctrl+S): save its map layout next to it.
func _on_scene_saved(filepath: String) -> void:
	if _store == null or _panel == null:
		return
	# First save of a new scene, or Save Scene As: move the layout to the
	# new path before writing it.
	if _root != null and is_instance_valid(_root) and _root.scene_file_path == filepath \
			and _last_key != "" and _last_key != filepath:
		_store.rename_scene(_last_key, filepath)
		_panel.rename_scene_key(_last_key, filepath)
		_last_key = filepath
	_save_sidecar(filepath)


## Save All / editor closing: save every scene's map layout.
func _save_external_data() -> void:
	if _store == null or _panel == null:
		return
	for key: String in _store.scene_keys():
		_save_sidecar(key)


func _on_selection_changed() -> void:
	if _panel != null:
		_panel.set_selection(EditorInterface.get_selection().get_selected_nodes())


func _on_select_requested(node: Node, additive: bool) -> void:
	var selection: EditorSelection = EditorInterface.get_selection()
	if additive:
		if selection.get_selected_nodes().has(node):
			selection.remove_node(node)
		else:
			selection.add_node(node)
		return
	selection.clear()
	selection.add_node(node)
	# Show it in the Inspector, like a click in the Scene dock.
	EditorInterface.edit_node(node)


func _on_clear_selection_requested() -> void:
	EditorInterface.get_selection().clear()


func _on_tree_node_event(node: Node) -> void:
	if _is_in_edited_scene(node):
		_mark_dirty()


func _on_child_order_changed() -> void:
	_mark_dirty()


func _on_poll() -> void:
	if not _visible or _dirty or _model == null or _model.size() == 0:
		return
	if not is_instance_valid(_model.root):
		return
	if _model.current_state() != _model.state_at_build:
		_mark_dirty()
	elif _model.collect_connections().hash() != _model.connections_at_build:
		# Signals connected/disconnected (Node dock, map, undo): no editor signal for it.
		_mark_dirty()


func _is_in_edited_scene(node: Node) -> bool:
	if _root == null or not is_instance_valid(_root):
		return false
	return node == _root or _root.is_ancestor_of(node)


func _mark_dirty() -> void:
	if _dirty:
		return
	_dirty = true
	_flush.call_deferred()


func _flush() -> void:
	_dirty = false
	if _visible:
		_rebuild()


func _rebuild() -> void:
	if _panel == null:
		return
	_root = EditorInterface.get_edited_scene_root()
	if _root == null:
		_unwatch_all()
		_panel.show_empty("Open a scene to see its mind map.")
		return
	_model.build(_root)
	_rewatch()
	var key: String = _root.scene_file_path
	if key == "":
		key = "unsaved:%d" % _root.get_instance_id()
	_load_sidecar(key)
	_remap_paths(key)
	_last_key = key
	_panel.show_model(_model, key)
	_panel.set_selection(EditorInterface.get_selection().get_selected_nodes())


## Watch child order on every shown node (moves in the Scene dock don't add or
## remove nodes, so the tree-wide signals miss them).
func _rewatch() -> void:
	_unwatch_all()
	for node: Node in _model.nodes:
		if not node.child_order_changed.is_connected(_on_child_order_changed):
			node.child_order_changed.connect(_on_child_order_changed)
		_watched.append(node)


func _unwatch_all() -> void:
	# Untyped loop: a watched node may already be freed.
	for item: Variant in _watched:
		if not is_instance_valid(item):
			continue
		var node: Node = item
		if node.child_order_changed.is_connected(_on_child_order_changed):
			node.child_order_changed.disconnect(_on_child_order_changed)
	_watched.clear()
