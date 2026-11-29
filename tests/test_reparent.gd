extends "res://tests/test_base.gd"
## v0.6: reparent rules, unique names, layout key remapping, scene key moves.
## v0.6.1: equal slots, insert index for a chosen slot.

const SceneModel := preload("res://addons/godot_mind_map/core/scene_model.gd")
const LayoutStore := preload("res://addons/godot_mind_map/core/layout_store.gd")
const SidecarStore := preload("res://addons/godot_mind_map/core/sidecar_store.gd")
const LayoutEngine := preload("res://addons/godot_mind_map/core/layout_engine.gd")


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


func test_reparent_rules() -> void:
	var root: Node = _scene()
	var m := SceneModel.new()
	m.build(root)
	var a: int = m.index_of(root.get_node("A"))
	var a1: int = m.index_of(root.get_node("A/A1"))
	var b: int = m.index_of(root.get_node("B"))
	var inst: int = m.index_of(root.get_node("Inst"))
	var inner: int = m.index_of(root.get_node("Inst/Inner"))
	check(m.can_reparent(a1, b), "A1 can move under B")
	check(m.can_reparent(a1, 0), "A1 can move under the root")
	check(m.can_reparent(b, inst), "B can move under an instance root")
	check(not m.can_reparent(a, a1), "A can't move into its own child")
	check(not m.can_reparent(a1, a), "A1 under its current parent is not a reparent")
	check(not m.can_reparent(a1, a1), "not onto itself")
	check(not m.can_reparent(0, b), "the root can't move")
	check(not m.can_reparent(inner, b), "instance insides can't be moved out")
	check(not m.can_reparent(b, inner), "can't drop into instance insides")
	root.free()


func test_unique_child_name() -> void:
	var root := Node.new()
	var p: Node = _add(root, "P", root)
	var sprite: Node = _add(p, "Sprite", root)
	check(SceneModel.unique_child_name(p, "Other") == "Other", "free name kept")
	check(SceneModel.unique_child_name(p, "Sprite") == "Sprite2", "clash gets 2")
	check(SceneModel.unique_child_name(p, "Sprite", sprite) == "Sprite", "the moving node itself doesn't clash")
	_add(p, "Sprite2", root)
	check(SceneModel.unique_child_name(p, "Sprite") == "Sprite3", "skips taken numbers")
	check(SceneModel.unique_child_name(p, "Sprite2") == "Sprite3", "numbered names count up")
	root.free()


func test_remap_keys_moves_and_swaps() -> void:
	var store := LayoutStore.new()
	store.set_override("s", "A/A1", Vector2(0.1, 50.0))
	store.set_override("s", "B", Vector2(0.2, 60.0))
	store.set_override("s", "C", Vector2(0.3, 70.0))
	store.set_collapsed("s", "A/A1", true)
	store.set_rotation("s", "A/A1", 1.0)
	store.remap_keys("s", {"A/A1": "B/A1", "B": "C", "C": "B"})
	check(store.get_override("s", "B/A1") == Vector2(0.1, 50.0), "moved distance")
	check(store.get_collapsed("s", "B/A1") == true, "moved collapse")
	check(store.get_rotation("s", "B/A1") == 1.0, "moved rotation")
	check(typeof(store.get_override("s", "A/A1")) == TYPE_NIL, "old key gone")
	check(store.get_override("s", "C") == Vector2(0.2, 60.0) and store.get_override("s", "B") == Vector2(0.3, 70.0),
			"swap handled")


func test_remap_skips_missing_sources() -> void:
	var store := LayoutStore.new()
	store.set_override("s", "Old", Vector2(0.5, 99.0))
	store.remap_keys("s", {"New": "Old"})
	check(store.get_override("s", "Old") == Vector2(0.5, 99.0), "destination untouched when source has nothing")


func test_move_and_forget_scene() -> void:
	var store := LayoutStore.new()
	store.set_collapsed("res://a.tscn", "X", true)
	store.mark_loaded("res://a.tscn")
	store.move_scene("res://a.tscn", "res://b.tscn")
	check(store.get_collapsed("res://b.tscn", "X") == true, "data follows the moved scene")
	check(not store.is_loaded("res://a.tscn") and store.is_loaded("res://b.tscn"), "loaded flag moves")
	store.forget_scene("res://b.tscn")
	check(not store.scene_keys().has("res://b.tscn"), "forgotten")


func test_scene_file_check() -> void:
	check(SidecarStore.is_scene_file("res://x.tscn") and SidecarStore.is_scene_file("res://x.scn"), "scenes")
	check(not SidecarStore.is_scene_file("res://x.gd"), "scripts aren't scenes")


## v0.6.1: slot picked by angle in an equal split of the fan.
func test_equal_slot() -> void:
	# Fan centred on 0 rad, 90 degrees wide, 3 slots of 30 degrees.
	var span: float = PI * 0.5
	check(LayoutEngine.equal_slot(0.0, span, 3, deg_to_rad(-40.0)) == 0, "start of fan -> slot 0")
	check(LayoutEngine.equal_slot(0.0, span, 3, 0.0) == 1, "middle -> slot 1")
	check(LayoutEngine.equal_slot(0.0, span, 3, deg_to_rad(40.0)) == 2, "end -> slot 2")
	check(LayoutEngine.equal_slot(0.0, span, 3, deg_to_rad(170.0)) == 2, "past the end clamps")
	check(LayoutEngine.equal_slot(0.0, span, 3, deg_to_rad(-170.0)) == 0, "before the start clamps")
	check(LayoutEngine.equal_slot(TAU - 0.1, span, 3, 0.1) == 1, "wraps across 0 rad")
	check(LayoutEngine.equal_slot(1.0, span, 1, 3.0) == 0, "one slot is always 0")


## v0.6.1: joining a new parent at a chosen slot.
func test_insert_index_for() -> void:
	var root: Node = _scene()
	var a: Node = root.get_node("A")
	var b: Node = root.get_node("B")
	var others: Array[Node] = [root.get_node("A/A1"), root.get_node("A/A2")]
	var none: Array[Node] = []
	check(SceneModel.insert_index_for(none, 0) == -1, "no siblings -> stays last")
	check(SceneModel.insert_index_for(others, -1) == -1, "no slot -> stays last")
	for slot: int in 3:
		b.reparent(a, false)
		var idx: int = SceneModel.insert_index_for(others, slot)
		if idx >= 0:
			a.move_child(b, idx)
		check(b.get_index() == slot, "slot %d -> child %d (got %d)" % [slot, slot, b.get_index()])
		b.reparent(root, false)
	root.free()
