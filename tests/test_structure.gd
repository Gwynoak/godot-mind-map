extends "res://tests/test_base.gd"
## v0.6.3: add/rename/duplicate/delete helpers: rules, top-level filter,
## reserved names, dependency paths, branch layout data.

const SceneModel := preload("res://addons/godot_mind_map/core/scene_model.gd")
const LayoutStore := preload("res://addons/godot_mind_map/core/layout_store.gd")


func _add(parent: Node, node_name: String, owner_node: Node) -> Node:
	var n := Node.new()
	n.name = node_name
	parent.add_child(n)
	n.owner = owner_node
	return n


## Root -> A -> [A1, A2], Root -> B, Root -> Inst(instance) -> Inner
func _scene() -> Node:
	var root := Node.new()
	root.name = "Root"
	var a: Node = _add(root, "A", root)
	_add(a, "A1", root)
	_add(a, "A2", root)
	_add(root, "B", root)
	var inst: Node = _add(root, "Inst", root)
	inst.scene_file_path = "res://samples/small.tscn"
	_add(inst, "Inner", inst)
	root.set_editable_instance(inst, true)
	return root


func test_add_and_rename_rules() -> void:
	var root: Node = _scene()
	var m := SceneModel.new()
	m.build(root)
	check(m.can_add_child(0), "root takes children")
	check(m.can_add_child(m.index_of(root.get_node("A/A1"))), "owned node takes children")
	check(m.can_add_child(m.index_of(root.get_node("Inst"))), "instance root takes children")
	check(not m.can_add_child(m.index_of(root.get_node("Inst/Inner"))), "instance insides don't")
	check(m.can_rename(0), "root can be renamed")
	check(not m.can_rename(m.index_of(root.get_node("Inst/Inner"))), "instance insides can't")
	check(not m.can_add_child(-1) and not m.can_add_child(99), "out of range")
	root.free()


func test_editable_top_level() -> void:
	var root: Node = _scene()
	var a: Node = root.get_node("A")
	var a1: Node = root.get_node("A/A1")
	var b: Node = root.get_node("B")
	var inner: Node = root.get_node("Inst/Inner")
	var picked: Array[Node] = [b, a1, a, root, inner]
	var got: Array[Node] = SceneModel.editable_top_level(root, picked)
	check(got.size() == 2, "root, instance insides and covered children dropped (got %d)" % got.size())
	check(got.size() == 2 and got[0] == a and got[1] == b, "tree order: A before B")
	var dup_pick: Array[Node] = [b, b]
	check(SceneModel.editable_top_level(root, dup_pick).size() == 1, "no duplicates")
	root.free()


func test_unique_name_with_reserved() -> void:
	var root := Node.new()
	_add(root, "Sprite", root)
	var reserved: Dictionary = {"Sprite2": true}
	check(SceneModel.unique_child_name(root, "Sprite", null, reserved) == "Sprite3", "skips reserved names")
	check(SceneModel.unique_child_name(root, "Sprite2", null, reserved) == "Sprite3", "reserved base counts up")
	check(SceneModel.unique_child_name(root, "Other", null, reserved) == "Other", "free name kept")
	root.free()


func test_dependency_path() -> void:
	check(SceneModel.dependency_path("uid://abc::PackedScene::res://a/b.tscn") == "res://a/b.tscn", "uid form")
	check(SceneModel.dependency_path("uid://abc::::res://a/b.tscn") == "res://a/b.tscn", "empty type")
	check(SceneModel.dependency_path("res://plain.png") == "res://plain.png", "plain path")
	check(not SceneModel.would_cycle("res://samples/small.tscn", ""), "unsaved scene: no cycle")
	check(SceneModel.would_cycle("res://x.tscn", "res://x.tscn"), "itself is a cycle")


func test_branch_data_round_trip() -> void:
	var store := LayoutStore.new()
	store.set_override("s", "A", Vector2(0.1, 50.0))
	store.set_override("s", "A/A1", Vector2(0.2, 60.0))
	store.set_override("s", "AB", Vector2(0.3, 70.0))
	store.set_rotation("s", "A", 1.5)
	store.set_collapsed("s", "A/A1", true)
	var data: Dictionary = store.branch_data("s", "A")
	check((data["overrides"] as Dictionary).size() == 2, "A and A/A1, not AB")
	check((data["overrides"] as Dictionary).get("/A1") == Vector2(0.2, 60.0), "keys are suffixes")
	store.remove_branch("s", "A")
	check(typeof(store.get_override("s", "A")) == TYPE_NIL and typeof(store.get_override("s", "A/A1")) == TYPE_NIL,
			"branch removed")
	check(store.get_override("s", "AB") == Vector2(0.3, 70.0), "lookalike path kept")
	check(typeof(store.get_rotation("s", "A")) == TYPE_NIL and typeof(store.get_collapsed("s", "A/A1")) == TYPE_NIL,
			"rotation and collapse removed too")
	store.put_branch("s", "B/A2", data)
	check(store.get_override("s", "B/A2") == Vector2(0.1, 50.0), "copied under a new path")
	check(store.get_override("s", "B/A2/A1") == Vector2(0.2, 60.0), "child copied")
	check(store.get_rotation("s", "B/A2") == 1.5 and store.get_collapsed("s", "B/A2/A1") == true, "all kinds copied")
