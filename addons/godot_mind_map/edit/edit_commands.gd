@tool
extends RefCounted
## The only place that changes the edited scene or the layout store.
## Every change is one EditorUndoRedoManager action in the scene's history,
## so a single Ctrl+Z restores both the scene and the map.

const LayoutStore := preload("../core/layout_store.gd")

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


## Clear every manual position in a scene (undoable).
func reset_layout(scene_root: Node, scene_key: String) -> void:
	var old: Dictionary = _store.get_scene(scene_key)
	if old.is_empty():
		return
	_undo.create_action("Mind Map: Reset layout", UndoRedo.MERGE_DISABLE, scene_root)
	_undo.add_do_method(_store, "set_scene", scene_key, {})
	_undo.add_undo_method(_store, "set_scene", scene_key, old)
	_undo.commit_action()
