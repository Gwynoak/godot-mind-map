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


## Group move (v0.8.1): store new positions for several nodes in one action.
## [param items]: {node: Node, path: String, value: Vector2}.
func move_nodes(scene_root: Node, scene_key: String, items: Array[Dictionary]) -> void:
	if items.is_empty():
		return
	_undo.create_action("Mind Map: Move %d nodes" % items.size(), UndoRedo.MERGE_DISABLE, scene_root)
	for it: Dictionary in items:
		var path: String = it["path"]
		_undo.add_do_method(_store, "set_override", scene_key, path, it["value"])
		_undo.add_undo_method(_store, "set_override", scene_key, path, _store.get_override(scene_key, path))
	_undo.commit_action()


## Group reparent (v0.8.1): move [param nodes] (tree order) under
## [param new_parent] as one block starting at child index [param pos], in one
## action. Nodes that change parent get unique names and lose their own manual
## position; nodes already under [param new_parent] are just reordered.
func reparent_nodes(scene_root: Node, scene_key: String, nodes: Array[Node], paths: PackedStringArray,
		new_parent: Node, pos: int) -> void:
	var old_parents: Array[Node] = []
	var old_indices := PackedInt32Array()
	var old_names := PackedStringArray()
	var new_names := PackedStringArray()
	var reserved: Dictionary = {}
	for m: Node in nodes:
		old_parents.append(m.get_parent())
		old_indices.append(m.get_index())
		old_names.append(String(m.name))
		var nn: String = String(m.name)
		if m.get_parent() != new_parent:
			nn = SceneModel.unique_child_name(new_parent, nn, m, reserved)
		reserved[nn] = true
		new_names.append(nn)
	_undo.create_action("Mind Map: Reparent %d nodes under %s" % [nodes.size(), new_parent.name],
			UndoRedo.MERGE_DISABLE, scene_root)
	for k: int in nodes.size():
		if old_parents[k] != new_parent:
			_undo.add_do_method(_store, "set_override", scene_key, paths[k], null)
	_undo.add_do_method(self, "_do_block", new_parent, nodes, new_names, pos)
	_undo.add_undo_method(self, "_undo_block", nodes, old_parents, old_indices, old_names)
	for k: int in nodes.size():
		if old_parents[k] != new_parent:
			_undo.add_undo_method(_store, "set_override", scene_key, paths[k],
					_store.get_override(scene_key, paths[k]))
	_undo.commit_action()


func _do_block(dest: Node, members: Array[Node], names: PackedStringArray, pos: int) -> void:
	SceneModel.move_block(dest, members, names, pos)


func _undo_block(members: Array[Node], parents: Array[Node], indices: PackedInt32Array,
		names: PackedStringArray) -> void:
	SceneModel.restore_block(members, parents, indices, names)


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


# --- Structure: add, rename, duplicate, delete (v0.6.3) -------------------

## Layout key of [param node] ("." = the root), as SceneModel.path_key.
static func key_of(scene_root: Node, node: Node) -> String:
	return "." if node == scene_root else String(scene_root.get_path_to(node))


## Add [param node] (new, not in the tree, already named) as the last child of
## [param parent], owned by the edited scene. [param verb] names the action.
func add_node(scene_root: Node, parent: Node, node: Node, verb: String) -> void:
	var one: Array[Node] = [node]
	add_nodes(scene_root, parent, one, verb)


## Add several new nodes (already uniquely named) as the last children of
## [param parent], in order, in one undo step.
func add_nodes(scene_root: Node, parent: Node, nodes: Array[Node], verb: String) -> void:
	if nodes.is_empty():
		return
	var label: String = "Mind Map: %s %s" % [verb, nodes[0].name]
	if nodes.size() > 1:
		label = "Mind Map: %s %d nodes" % [verb, nodes.size()]
	_undo.create_action(label, UndoRedo.MERGE_DISABLE, scene_root)
	for node: Node in nodes:
		_undo.add_do_method(parent, "add_child", node, true)
		_undo.add_do_method(node, "set_owner", scene_root)
		_undo.add_do_reference(node)
		_undo.add_undo_method(parent, "remove_child", node)
	_undo.commit_action()


## Rename [param node] to [param new_name] (already valid and free). The
## layout follows through the plugin's path remapping.
func rename_node(scene_root: Node, node: Node, new_name: String) -> void:
	var old_name: String = String(node.name)
	if new_name == old_name:
		return
	_undo.create_action("Mind Map: Rename %s to %s" % [old_name, new_name], UndoRedo.MERGE_DISABLE, scene_root)
	_undo.add_do_property(node, "name", new_name)
	_undo.add_undo_property(node, "name", old_name)
	_undo.commit_action()


## Duplicate each of [param originals] (owned, top-level, in tree order) next
## to itself; copies carry the original branch's layout. Returns the copies.
func duplicate_nodes(scene_root: Node, scene_key: String, originals: Array[Node]) -> Array[Node]:
	var copies: Array[Node] = []
	if originals.is_empty():
		return copies
	var label: String = "Mind Map: Duplicate %s" % originals[0].name
	if originals.size() > 1:
		label = "Mind Map: Duplicate %d nodes" % originals.size()
	_undo.create_action(label, UndoRedo.MERGE_DISABLE, scene_root)
	var reserved: Dictionary = {}   # parent id -> {name: true}
	# Last first, so earlier insert positions stay valid.
	for k: int in range(originals.size() - 1, -1, -1):
		var orig: Node = originals[k]
		var parent: Node = orig.get_parent()
		var taken: Dictionary = reserved.get(parent.get_instance_id(), {})
		var copy: Node = orig.duplicate()
		copy.name = SceneModel.unique_child_name(parent, String(orig.name), null, taken)
		taken[String(copy.name)] = true
		reserved[parent.get_instance_id()] = taken
		var owned: Array[Node] = owned_pairs(scene_root, orig, copy)
		var data: Dictionary = _store.branch_data(scene_key, key_of(scene_root, orig))
		var copy_key: String = key_of(scene_root, parent)
		copy_key = String(copy.name) if copy_key == "." else copy_key + "/" + String(copy.name)
		_undo.add_do_method(parent, "add_child", copy, true)
		_undo.add_do_method(parent, "move_child", copy, orig.get_index() + 1)
		_undo.add_do_method(copy, "set_owner", scene_root)
		for d: Node in owned:
			_undo.add_do_method(d, "set_owner", scene_root)
		_undo.add_do_method(_store, "put_branch", scene_key, copy_key, data)
		_undo.add_do_reference(copy)
		_undo.add_undo_method(_store, "remove_branch", scene_key, copy_key)
		_undo.add_undo_method(parent, "remove_child", copy)
		copies.push_front(copy)
	_undo.commit_action()
	return copies


## Nodes inside [param copy] (not the copy itself) whose counterpart in
## [param orig] is owned by [param scene_root]: they must be owned by it too.
static func owned_pairs(scene_root: Node, orig: Node, copy: Node) -> Array[Node]:
	var out: Array[Node] = []
	var stack: Array[Node] = [copy]
	while not stack.is_empty():
		var d: Node = stack.pop_back()
		for c: Node in d.get_children(true):
			stack.append(c)
		if d == copy:
			continue
		var twin: Node = orig.get_node_or_null(copy.get_path_to(d))
		if twin != null and twin.owner == scene_root:
			out.append(d)
	return out


## Delete [param doomed] (owned, top-level, in tree order) with their
## branches and layout; one undo brings everything back in place.
func delete_nodes(scene_root: Node, scene_key: String, doomed: Array[Node]) -> void:
	if doomed.is_empty():
		return
	var label: String = "Mind Map: Delete %s" % doomed[0].name
	if doomed.size() > 1:
		label = "Mind Map: Delete %d nodes" % doomed.size()
	_undo.create_action(label, UndoRedo.MERGE_DISABLE, scene_root)
	for n: Node in doomed:
		var key: String = key_of(scene_root, n)
		_undo.add_do_method(_store, "remove_branch", scene_key, key)
		_undo.add_do_method(n.get_parent(), "remove_child", n)
	# Undo in tree order, so each node goes back to its old index.
	for n: Node in doomed:
		var parent: Node = n.get_parent()
		_undo.add_undo_method(parent, "add_child", n, true)
		_undo.add_undo_method(parent, "move_child", n, n.get_index())
		var stack: Array[Node] = [n]
		while not stack.is_empty():
			var d: Node = stack.pop_back()
			if d.owner == scene_root:
				_undo.add_undo_method(d, "set_owner", scene_root)
			for c: Node in d.get_children(true):
				stack.append(c)
		var key: String = key_of(scene_root, n)
		_undo.add_undo_method(_store, "put_branch", scene_key, key, _store.branch_data(scene_key, key))
		_undo.add_undo_reference(n)
	_undo.commit_action()


# --- Signals (v0.7.1) --------------------------------------------------------

## Connect [param source]'s [param signal_name] to [param method_name] on
## [param target], saved with the scene (CONNECT_PERSIST is always added).
func connect_signal(scene_root: Node, source: Node, signal_name: String, target: Node,
		method_name: String, flags: int) -> void:
	var callable := Callable(target, method_name)
	_undo.create_action("Mind Map: Connect %s.%s → %s.%s()" % [source.name, signal_name, target.name, method_name],
			UndoRedo.MERGE_DISABLE, scene_root)
	_undo.add_do_method(source, "connect", signal_name, callable, flags | Object.CONNECT_PERSIST)
	_undo.add_undo_method(source, "disconnect", signal_name, callable)
	_undo.commit_action()


## Remove a saved connection (undo restores it with its flags).
func disconnect_signal(scene_root: Node, source: Node, signal_name: String, target: Node,
		method_name: String, flags: int) -> void:
	var callable := Callable(target, method_name)
	_undo.create_action("Mind Map: Disconnect %s.%s → %s.%s()" % [source.name, signal_name, target.name, method_name],
			UndoRedo.MERGE_DISABLE, scene_root)
	_undo.add_do_method(source, "disconnect", signal_name, callable)
	_undo.add_undo_method(source, "connect", signal_name, callable, flags | Object.CONNECT_PERSIST)
	_undo.commit_action()


## Swap one saved connection for another between the same two nodes, in one
## undo step (Edit Connection).
func replace_connection(scene_root: Node, source: Node, target: Node, old_signal: String,
		old_method: String, old_flags: int, new_signal: String, new_method: String, new_flags: int) -> void:
	var old_call := Callable(target, old_method)
	var new_call := Callable(target, new_method)
	_undo.create_action("Mind Map: Edit %s.%s → %s.%s()" % [source.name, new_signal, target.name, new_method],
			UndoRedo.MERGE_DISABLE, scene_root)
	_undo.add_do_method(source, "disconnect", old_signal, old_call)
	_undo.add_do_method(source, "connect", new_signal, new_call, new_flags | Object.CONNECT_PERSIST)
	_undo.add_undo_method(source, "disconnect", new_signal, new_call)
	_undo.add_undo_method(source, "connect", old_signal, old_call, old_flags | Object.CONNECT_PERSIST)
	_undo.commit_action()


## Disconnect several connections ({source, signal, target, method, flags}
## dictionaries) in one undo step.
func disconnect_many(scene_root: Node, items: Array[Dictionary]) -> void:
	if items.is_empty():
		return
	_undo.create_action("Mind Map: Disconnect %d connections" % items.size(), UndoRedo.MERGE_DISABLE, scene_root)
	for it: Dictionary in items:
		var source: Node = it["source"]
		var callable := Callable(it["target"] as Node, String(it["method"]))
		_undo.add_do_method(source, "disconnect", String(it["signal"]), callable)
		_undo.add_undo_method(source, "connect", String(it["signal"]), callable,
				int(it["flags"]) | Object.CONNECT_PERSIST)
	_undo.commit_action()


# --- Scripts (v0.7.4) --------------------------------------------------------

## Attach [param script] to [param node] (replacing any script it has).
func attach_script(scene_root: Node, node: Node, script: Script) -> void:
	var old: Variant = node.get_script()
	_undo.create_action("Mind Map: Attach Script to %s" % node.name, UndoRedo.MERGE_DISABLE, scene_root)
	_undo.add_do_method(node, "set_script", script)
	_undo.add_undo_method(node, "set_script", old)
	_undo.commit_action()


## Remove [param node]'s script (undo puts it back).
func detach_script(scene_root: Node, node: Node) -> void:
	var old: Variant = node.get_script()
	_undo.create_action("Mind Map: Detach Script from %s" % node.name, UndoRedo.MERGE_DISABLE, scene_root)
	_undo.add_do_method(node, "set_script", null)
	_undo.add_undo_method(node, "set_script", old)
	_undo.commit_action()
