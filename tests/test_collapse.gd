extends "res://tests/test_base.gd"
## v0.3: filtered (collapsed) model and collapse state in the store.

const SceneModel := preload("res://addons/godot_mind_map/core/scene_model.gd")
const LayoutStore := preload("res://addons/godot_mind_map/core/layout_store.gd")
const LayoutEngine := preload("res://addons/godot_mind_map/core/layout_engine.gd")


func _add(parent: Node, node_name: String, owner_node: Node) -> Node:
	var n := Node.new()
	n.name = node_name
	parent.add_child(n)
	n.owner = owner_node
	return n


## Root -> A -> [A1 -> [A1x], A2], Root -> B
func _tree() -> Node:
	var root := Node.new()
	root.name = "Root"
	var a: Node = _add(root, "A", root)
	var a1: Node = _add(a, "A1", root)
	_add(a1, "A1x", root)
	_add(a, "A2", root)
	_add(root, "B", root)
	return root


func test_filtered_without_collapse_matches_full() -> void:
	var root: Node = _tree()
	var full := SceneModel.new()
	full.build(root)
	var vis := SceneModel.new()
	vis.build_filtered(full, {})
	check(vis.size() == full.size(), "same size (%d vs %d)" % [vis.size(), full.size()])
	check(vis.children == full.children, "same children")
	check(vis.is_collapsed.count(1) == 0, "nothing collapsed")
	root.free()


func test_collapse_hides_descendants() -> void:
	var root: Node = _tree()
	var full := SceneModel.new()
	full.build(root)
	var a: int = full.index_of(root.get_node("A"))
	var vis := SceneModel.new()
	vis.build_filtered(full, {a: true})
	check(vis.size() == 3, "Root, A, B left (got %d)" % vis.size())
	var va: int = vis.index_of(root.get_node("A"))
	check(vis.is_collapsed[va] == 1, "A marked collapsed")
	check(vis.hidden_count[va] == 2, "A hides 2 direct children (got %d)" % vis.hidden_count[va])
	check(vis.children[va].is_empty(), "A has no visible children")
	check(vis.has_any_children(va), "A still counts as having children")
	check(vis.source_index[va] == a, "source index points back to the full model")
	check(vis.index_of(root.get_node("A/A1")) == -1, "A1 hidden")
	root.free()


func test_nested_collapse_and_layout() -> void:
	var root: Node = _tree()
	var full := SceneModel.new()
	full.build(root)
	var a1: int = full.index_of(root.get_node("A/A1"))
	var vis := SceneModel.new()
	vis.build_filtered(full, {a1: true})
	check(vis.size() == 5, "only A1x hidden (got %d)" % vis.size())
	# The visible tree lays out like any other tree.
	var layout: Dictionary = LayoutEngine.compute(vis.children)
	check((layout["positions"] as PackedVector2Array).size() == vis.size(), "layout covers the visible nodes")
	root.free()


func test_collapsing_a_leaf_does_nothing() -> void:
	var root: Node = _tree()
	var full := SceneModel.new()
	full.build(root)
	var b: int = full.index_of(root.get_node("B"))
	var vis := SceneModel.new()
	vis.build_filtered(full, {b: true})
	check(vis.size() == full.size(), "leaf collapse ignored")
	check(vis.is_collapsed[vis.index_of(root.get_node("B"))] == 0, "leaf not marked collapsed")
	root.free()


func test_store_collapse_state() -> void:
	var store := LayoutStore.new()
	check(typeof(store.get_collapsed("s", "A")) == TYPE_NIL, "no choice yet = default")
	store.set_collapsed("s", "A", true)
	check(store.get_collapsed("s", "A") == true, "collapsed stored")
	store.set_collapsed("s", "A", false)
	check(store.get_collapsed("s", "A") == false, "expanded stored (overrides a default)")
	store.set_collapse_scene("s", {"A": true, "B": true})
	check(store.get_collapsed("s", "B") == true, "set_collapse_scene replaces")
