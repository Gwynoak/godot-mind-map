extends "res://tests/test_base.gd"
## Scene model: which nodes are shown, and in what order.

const SceneModel := preload("res://addons/godot_mind_map/core/scene_model.gd")


func _add(parent: Node, node_name: String, owner_node: Node) -> Node:
	var n := Node.new()
	n.name = node_name
	parent.add_child(n)
	if owner_node != null:
		n.owner = owner_node
	return n


func test_builds_owned_tree_in_child_order() -> void:
	var root := Node.new()
	root.name = "Root"
	var a: Node = _add(root, "A", root)
	_add(root, "B", root)
	_add(a, "A1", root)
	_add(a, "A2", root)
	var model := SceneModel.new()
	model.build(root)
	check(model.size() == 5, "5 nodes shown (got %d)" % model.size())
	check(model.nodes[0] == root, "root is index 0")
	var names := PackedStringArray()
	for i: int in model.children[0]:
		names.append(String(model.nodes[i].name))
	check(names == PackedStringArray(["A", "B"]), "root children in order (got %s)" % names)
	check(model.children[model.index_of(a)].size() == 2, "A has 2 children")
	root.free()


func test_skips_unowned_nodes() -> void:
	var root := Node.new()
	_add(root, "Owned", root)
	_add(root, "Helper", null)
	var model := SceneModel.new()
	model.build(root)
	check(model.size() == 2, "unowned helper node hidden (got %d)" % model.size())
	root.free()


func test_instance_internals_hidden_unless_editable() -> void:
	var root := Node.new()
	var inst: Node = _add(root, "Instance", root)
	inst.scene_file_path = "res://samples/small.tscn"
	_add(inst, "Inner", inst)
	var model := SceneModel.new()
	model.build(root)
	check(model.size() == 2, "instance internals hidden (got %d)" % model.size())
	check(model.is_instance[1] == 1, "instance flagged")
	check(model.is_instance[0] == 0, "root never flagged as instance")
	root.set_editable_instance(inst, true)
	model.build(root)
	check(model.size() == 3, "editable children shown (got %d)" % model.size())
	root.free()


func test_null_root() -> void:
	var model := SceneModel.new()
	model.build(null)
	check(model.size() == 0, "null root gives empty model")


func test_state_detects_editable_and_script_changes() -> void:
	var root := Node.new()
	var inst: Node = _add(root, "Instance", root)
	inst.scene_file_path = "res://samples/small.tscn"
	var plain: Node = _add(root, "Plain", root)
	var model := SceneModel.new()
	model.build(root)
	check(model.current_state() == model.state_at_build, "no change right after build")
	root.set_editable_instance(inst, true)
	check(model.current_state() != model.state_at_build, "Editable Children toggle detected")
	model.build(root)
	check(model.current_state() == model.state_at_build, "rebuild resets the state")
	plain.set_script(load("res://samples/sample_script.gd"))
	check(model.current_state() != model.state_at_build, "script attach detected")
	root.free()
