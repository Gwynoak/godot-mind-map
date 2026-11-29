extends "res://tests/test_base.gd"
## v0.2: manual positions, tethered subtrees, drop ordering, reorder index, store.

const LayoutEngine := preload("res://addons/godot_mind_map/core/layout_engine.gd")
const SceneModel := preload("res://addons/godot_mind_map/core/scene_model.gd")
const LayoutStore := preload("res://addons/godot_mind_map/core/layout_store.gd")

var _changed_count: int = 0


func _fan(count: int) -> Array[PackedInt32Array]:
	var root := PackedInt32Array()
	for i: int in count:
		root.append(i + 1)
	var kids: Array[PackedInt32Array] = [root]
	for i: int in count:
		kids.append(PackedInt32Array())
	return kids


## Root -> A(1) -> [A1(3), A2(4), A3(5)], root -> B(2).
func _two_level() -> Array[PackedInt32Array]:
	return [
		PackedInt32Array([1, 2]),
		PackedInt32Array([3, 4, 5]),
		PackedInt32Array(),
		PackedInt32Array(),
		PackedInt32Array(),
		PackedInt32Array(),
	]


func test_place_without_overrides_matches_compute() -> void:
	var kids: Array[PackedInt32Array] = _two_level()
	var layout: Dictionary = LayoutEngine.compute(kids)
	var before: PackedVector2Array = layout["positions"]
	LayoutEngine.place(layout, kids, {})
	var after: PackedVector2Array = layout["positions"]
	for i: int in before.size():
		check(before[i].distance_to(after[i]) < 0.001, "node %d unchanged by place()" % i)


func test_local_polar_round_trip() -> void:
	var kids: Array[PackedInt32Array] = _two_level()
	var layout: Dictionary = LayoutEngine.compute(kids)
	var target := Vector2(-150.0, 90.0)
	var value: Vector2 = LayoutEngine.local_polar(1, layout, target)
	LayoutEngine.place(layout, kids, {1: value})
	var pos: Vector2 = (layout["positions"] as PackedVector2Array)[1]
	check(pos.distance_to(target) < 0.01, "override puts node at the target (got %s)" % pos)


func test_subtree_is_tethered_and_keeps_order() -> void:
	var kids: Array[PackedInt32Array] = _two_level()
	var layout: Dictionary = LayoutEngine.compute(kids)
	var p0: PackedVector2Array = layout["positions"]
	var d_before: float = p0[1].distance_to(p0[4])
	# Swing A to the opposite side of the root.
	var value: Vector2 = LayoutEngine.local_polar(1, layout, -p0[1] * 1.5)
	LayoutEngine.place(layout, kids, {1: value})
	var p1: PackedVector2Array = layout["positions"]
	check(p1[1].distance_to(p0[1]) > 10.0, "A moved")
	check_near(p1[1].distance_to(p1[4]), d_before, "A2 stays the same distance from A", 0.01)
	var parents: PackedInt32Array = layout["parents"]
	var order: PackedInt32Array = LayoutEngine.child_order(1, parents, kids, p1)
	check(order == kids[1], "A's children keep their order after swinging (got %s)" % order)


func test_drop_past_sibling_changes_order() -> void:
	var kids: Array[PackedInt32Array] = _fan(4)
	var layout: Dictionary = LayoutEngine.compute(kids)
	var p: PackedVector2Array = layout["positions"]
	# Drop child 1 between children 3 and 4 (same distance from the root).
	var between: Vector2 = (p[3] + p[4]).normalized() * p[3].length()
	var value: Vector2 = LayoutEngine.local_polar(1, layout, between)
	LayoutEngine.place(layout, kids, {1: value})
	var parents: PackedInt32Array = layout["parents"]
	var idx: int = LayoutEngine.drop_order_index(1, parents, kids, layout["positions"])
	check(idx == 2, "child 1 lands third (index 2), got %d" % idx)


func test_drop_wraps_at_twelve_oclock() -> void:
	var kids: Array[PackedInt32Array] = _fan(4)
	var layout: Dictionary = LayoutEngine.compute(kids)
	var p: PackedVector2Array = layout["positions"]
	# Drop the last child just clockwise of 12 o'clock (before child 1).
	var r: float = p[4].length()
	var just_after_twelve: Vector2 = Vector2.from_angle(LayoutEngine.START_ANGLE + 0.05) * r
	var value: Vector2 = LayoutEngine.local_polar(4, layout, just_after_twelve)
	LayoutEngine.place(layout, kids, {4: value})
	var parents: PackedInt32Array = layout["parents"]
	var idx: int = LayoutEngine.drop_order_index(4, parents, kids, layout["positions"])
	check(idx == 0, "last child becomes first, got %d" % idx)


func test_godot_index_skips_hidden_siblings() -> void:
	var parent := Node.new()
	var names: Array[String] = ["A", "H", "B", "C"]
	var made: Array[Node] = []
	for n: String in names:
		var child := Node.new()
		child.name = n
		parent.add_child(child)
		made.append(child)
	var a: Node = made[0]
	var b: Node = made[2]
	var c: Node = made[3]
	# Move A between B and C.
	var others: Array[Node] = [b, c]
	var target: int = SceneModel.godot_index_for(a, others, 1)
	parent.move_child(a, target)
	check(a.get_index() > b.get_index() and a.get_index() < c.get_index(), "A between B and C")
	check(made[1].get_index() == 0, "hidden H keeps its place at the front")
	# Move C to the front of the shown siblings (A is now after B).
	var others2: Array[Node] = [b, a]
	parent.move_child(c, SceneModel.godot_index_for(c, others2, 0))
	check(c.get_index() < b.get_index(), "C before B")
	# Move B after the last shown sibling.
	var others3: Array[Node] = [c, a]
	parent.move_child(b, SceneModel.godot_index_for(b, others3, 2))
	check(b.get_index() > a.get_index(), "B after A")
	parent.free()


func test_layout_store() -> void:
	var store := LayoutStore.new()
	store.changed.connect(_on_store_changed)
	store.set_override("s", "A", Vector2(1.0, 50.0))
	check(store.get_override("s", "A") == Vector2(1.0, 50.0), "override stored")
	check(typeof(store.get_override("s", "B")) == TYPE_NIL, "missing override is null")
	var copy: Dictionary = store.get_scene("s")
	copy["X"] = Vector2.ONE
	check(typeof(store.get_override("s", "X")) == TYPE_NIL, "get_scene returns a copy")
	store.set_override("s", "A", null)
	check(store.get_scene("s").is_empty(), "null clears the override")
	store.set_scene("s", {"A": Vector2(0.5, 10.0)})
	check(store.get_scene("s").size() == 1, "set_scene replaces the scene")
	check(_changed_count == 3, "changed emitted on every write (got %d)" % _changed_count)


func _on_store_changed() -> void:
	_changed_count += 1
