extends "res://tests/test_base.gd"
## v0.4: mapping the editor selection onto the (filtered) map.

const SceneModel := preload("res://addons/godot_mind_map/core/scene_model.gd")


func _add(parent: Node, node_name: String, owner_node: Node) -> Node:
	var n := Node.new()
	n.name = node_name
	parent.add_child(n)
	n.owner = owner_node
	return n


func test_selected_shown_node_is_marked() -> void:
	var root := Node.new()
	var a: Node = _add(root, "A", root)
	_add(root, "B", root)
	var model := SceneModel.new()
	model.build(root)
	var sel: Array[Node] = [a]
	var marks: Dictionary = model.selection_marks(sel)
	check(int(marks.get(model.index_of(a), 0)) == 1, "A marked selected")
	check(marks.size() == 1, "only A marked")
	root.free()


func test_hidden_selection_marks_collapsed_ancestor() -> void:
	var root := Node.new()
	var a: Node = _add(root, "A", root)
	var a1: Node = _add(a, "A1", root)
	var a1x: Node = _add(a1, "A1x", root)
	var full := SceneModel.new()
	full.build(root)
	var vis := SceneModel.new()
	vis.build_filtered(full, {full.index_of(a): true})
	var sel: Array[Node] = [a1x]
	var marks: Dictionary = vis.selection_marks(sel)
	check(int(marks.get(vis.index_of(a), 0)) == 2, "collapsed A marked as holding the selection")
	root.free()


func test_shown_selection_wins_over_hidden_mark() -> void:
	var root := Node.new()
	var a: Node = _add(root, "A", root)
	var a1: Node = _add(a, "A1", root)
	var full := SceneModel.new()
	full.build(root)
	var vis := SceneModel.new()
	vis.build_filtered(full, {full.index_of(a): true})
	var sel: Array[Node] = [a1, a]
	var marks: Dictionary = vis.selection_marks(sel)
	check(int(marks.get(vis.index_of(a), 0)) == 1, "A itself selected stays 1")
	root.free()


func test_nodes_outside_the_scene_are_ignored() -> void:
	var root := Node.new()
	_add(root, "A", root)
	var other := Node.new()
	var model := SceneModel.new()
	model.build(root)
	var sel: Array[Node] = [other]
	check(model.selection_marks(sel).is_empty(), "foreign node ignored")
	other.free()
	root.free()
