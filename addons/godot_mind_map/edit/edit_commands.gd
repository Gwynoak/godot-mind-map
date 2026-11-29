@tool
extends RefCounted
## The only place that changes the edited scene or the layout store.
## Every change is one EditorUndoRedoManager action in the scene's history,
## so a single Ctrl+Z restores both the scene and the map.

const LayoutStore := preload("../core/layout_store.gd")
const SceneModel := preload("../core/scene_model.gd")

var _undo: EditorUndoRedoManager
var _store: LayoutStore


func _init(undo: EditorUndoRedoManager, store: LayoutStore) -> void:
	_undo = undo
	_store = store


## Move a node on the map: store its new position and, when
## [param new_index] differs from its current child index, reorder it.
func move_node(scene_root: Node, scene_key: String, node: Node, path: String,
		new_value: Vector2, new_index: int) -> void:
	var old_value: Variant = _store.get_override(scene_key, path)
	var old_index: int = node.get_index()
	var reorder: bool = new_index != old_index
	var label: String = "Mind Map: Reorder %s" % node.name if reorder else "Mind Map: Move %s" % node.name
	_undo.create_action(label, UndoRedo.MERGE_DISABLE, scene_root)
	if reorder:
		var parent: Node = node.get_parent()
		_undo.add_do_method(parent, "move_child", node, new_index)
		_undo.add_undo_method(parent, "move_child", node, old_index)
	_undo.add_do_method(_store, "set_override", scene_key, path, new_value)
	_undo.add_undo_method(_store, "set_override", scene_key, path, old_value)
	_undo.commit_action()


## Make [param node] a child of [param new_parent], at Godot child index
## [param new_index] (-1 = last child, i.e. the last zone). Keeps its global transform, like the Scene dock.
## The node's own manual distance is cleared (it starts fresh in the new fan);
## distances of its subtree follow it through the plugin's path remapping.
func reparent_node(scene_root: Node, scene_key: String, node: Node, old_path: String,
		new_parent: Node, new_index: int = -1) -> void:
	var old_parent: Node = node.get_parent()
	var old_index: int = node.get_index()
	var old_name: String = String(node.name)
	var new_name: String = SceneModel.unique_child_name(new_parent, old_name, node)
	var old_value: Variant = _store.get_override(scene_key, old_path)
	_undo.create_action("Mind Map: Reparent %s under %s" % [old_name, new_parent.name],
			UndoRedo.MERGE_DISABLE, scene_root)
	_undo.add_do_method(_store, "set_override", scene_key, old_path, null)
	if new_name != old_name:
		_undo.add_do_property(node, "name", new_name)
	_undo.add_do_method(node, "reparent", new_parent, true)
	if new_index >= 0:
		_undo.add_do_method(new_parent, "move_child", node, new_index)
	_undo.add_undo_method(node, "reparent", old_parent, true)
	if new_name != old_name:
		_undo.add_undo_property(node, "name", old_name)
	_undo.add_undo_method(old_parent, "move_child", node, old_index)
	_undo.add_undo_method(_store, "set_override", scene_key, old_path, old_value)
	_undo.commit_action()


## Turn a parent's fan of zones so its first zone starts elsewhere (undoable).
func rotate_fan(scene_root: Node, scene_key: String, node: Node, path: String, new_rotation: float) -> void:
	var old_value: Variant = _store.get_rotation(scene_key, path)
	_undo.create_action("Mind Map: Rotate fan of %s" % node.name, UndoRedo.MERGE_DISABLE, scene_root)
	_undo.add_do_method(_store, "set_rotation", scene_key, path, new_rotation)
	_undo.add_undo_method(_store, "set_rotation", scene_key, path, old_value)
	_undo.commit_action()


## Clear every manual position and fan rotation in a scene (undoable).
func reset_layout(scene_root: Node, scene_key: String) -> void:
	var old: Dictionary = _store.get_scene(scene_key)
	var old_rot: Dictionary = _store.get_rotations(scene_key)
	if old.is_empty() and old_rot.is_empty():
		return
	_undo.create_action("Mind Map: Reset layout", UndoRedo.MERGE_DISABLE, scene_root)
	_undo.add_do_method(_store, "set_scene", scene_key, {})
	_undo.add_do_method(_store, "set_rotations", scene_key, {})
	_undo.add_undo_method(_store, "set_scene", scene_key, old)
	_undo.add_undo_method(_store, "set_rotations", scene_key, old_rot)
	_undo.commit_action()
