extends "res://tests/test_base.gd"
## v0.8.1: group move / reparent of a multi-selection.

const SceneModel := preload("res://addons/godot_mind_map/core/scene_model.gd")


func _node(parent: Node, node_name: String) -> Node:
	var n := Node.new()
	n.name = node_name
	if parent != null:
		parent.add_child(n)
	return n


func _names(parent: Node) -> String:
	var out := PackedStringArray()
	for c: Node in parent.get_children():
		out.append(String(c.name))
	return ",".join(out)


func test_group_top_level() -> void:
	# 0 -> 1 -> [2, 3], 0 -> 4 -> 5
	var parents := PackedInt32Array([-1, 0, 1, 1, 0, 4])
	var top: PackedInt32Array = SceneModel.group_top_level(PackedInt32Array([5, 2, 1, 0, 4]), parents)
	check(top == PackedInt32Array([1, 4]), "root and covered nodes dropped, tree order (got %s)" % str(top))
	top = SceneModel.group_top_level(PackedInt32Array([3, 2, 5]), parents)
	check(top == PackedInt32Array([2, 3, 5]), "unrelated nodes all kept, sorted (got %s)" % str(top))


func test_block_insert_pos() -> void:
	var dest: Node = _node(null, "Dest")
	var a: Node = _node(dest, "A")
	var hidden: Node = _node(dest, "Hidden")
	var b: Node = _node(dest, "B")
	var m: Node = _node(dest, "M")
	var kids: Array[Node] = []
	kids.assign(dest.get_children())
	var members: Array[Node] = [m]
	var others: Array[Node] = [a, b]
	var none: Array[Node] = []
	check(SceneModel.block_insert_pos(kids, members, others, 0) == 0, "slot 0 -> before A")
	check(SceneModel.block_insert_pos(kids, members, others, 1) == 2, "slot 1 -> before B (after hidden)")
	check(SceneModel.block_insert_pos(kids, members, others, 2) == 3, "slot 2 -> after B")
	check(SceneModel.block_insert_pos(kids, members, none, 0) == 3, "no shown siblings -> end")
	check(hidden.get_parent() == dest, "fixture intact")
	dest.free()


func test_move_and_restore_block() -> void:
	var root: Node = _node(null, "Root")
	var p1: Node = _node(root, "P1")
	var x: Node = _node(p1, "X")
	_node(p1, "Keep1")
	var y: Node = _node(p1, "Sprite")
	var dest: Node = _node(root, "Dest")
	_node(dest, "D0")
	var z: Node = _node(dest, "Z")
	_node(dest, "Sprite")
	_node(dest, "D2")
	var members: Array[Node] = [x, y, z]
	var old_parents: Array[Node] = [p1, p1, dest]
	var old_indices := PackedInt32Array([x.get_index(), y.get_index(), z.get_index()])
	var old_names := PackedStringArray(["X", "Sprite", "Z"])
	var names := PackedStringArray(["X", "Sprite2", "Z"])
	var kids: Array[Node] = []
	kids.assign(dest.get_children())
	# Shown others in Dest: D0, Sprite, D2; slot 1 = before "Sprite".
	var others: Array[Node] = [dest.get_child(0), dest.get_child(2), dest.get_child(3)]
	var pos: int = SceneModel.block_insert_pos(kids, members, others, 1)
	SceneModel.move_block(dest, members, names, pos)
	check(_names(dest) == "D0,X,Sprite2,Z,Sprite,D2", "block in order at the slot (got %s)" % _names(dest))
	check(_names(p1) == "Keep1", "old parent emptied of members (got %s)" % _names(p1))
	SceneModel.restore_block(members, old_parents, old_indices, old_names)
	check(_names(p1) == "X,Keep1,Sprite", "old parent restored (got %s)" % _names(p1))
	check(_names(dest) == "D0,Z,Sprite,D2", "dest restored (got %s)" % _names(dest))
	root.free()
