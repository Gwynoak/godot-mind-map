extends "res://tests/test_base.gd"
## v0.2.2: Zones mode placement, zone lookup, fan rotation, store rotations.
## v0.8: free placement inside zones.

const LayoutEngine := preload("res://addons/godot_mind_map/core/layout_engine.gd")
const LayoutStore := preload("res://addons/godot_mind_map/core/layout_store.gd")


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


func test_zones_without_changes_match_auto_layout() -> void:
	var kids: Array[PackedInt32Array] = _two_level()
	var layout: Dictionary = LayoutEngine.compute(kids)
	var auto: PackedVector2Array = layout["positions"]
	LayoutEngine.place(layout, kids, {}, {}, true)
	var zoned: PackedVector2Array = layout["positions"]
	for i: int in auto.size():
		check(auto[i].distance_to(zoned[i]) < 0.001, "node %d same in Zones mode" % i)


func test_rotation_turns_the_fan() -> void:
	var kids: Array[PackedInt32Array] = _fan(4)
	var layout: Dictionary = LayoutEngine.compute(kids)
	var before: PackedVector2Array = layout["positions"]
	LayoutEngine.place(layout, kids, {}, {0: PI * 0.5}, true)
	var after: PackedVector2Array = layout["positions"]
	for i: int in range(1, 5):
		check(after[i].distance_to(before[i].rotated(PI * 0.5)) < 0.01, "child %d turned 90°" % i)


func test_rotation_ignored_in_free_mode() -> void:
	var kids: Array[PackedInt32Array] = _fan(4)
	var layout: Dictionary = LayoutEngine.compute(kids)
	var before: PackedVector2Array = layout["positions"]
	LayoutEngine.place(layout, kids, {}, {0: PI * 0.5}, false)
	var after: PackedVector2Array = layout["positions"]
	check(after[1].distance_to(before[1]) < 0.001, "Free mode ignores fan rotation")


func test_zone_index_follows_rotation() -> void:
	var kids: Array[PackedInt32Array] = _fan(4)
	var layout: Dictionary = LayoutEngine.compute(kids)
	var p: PackedVector2Array = layout["positions"]
	var order: PackedInt32Array = kids[0]
	check(LayoutEngine.zone_index_at(layout, 0, order, 0.0, p[3]) == 2, "child 3 is in zone 3")
	check(LayoutEngine.zone_index_at(layout, 0, order, 0.0, p[1]) == 0, "child 1 is in zone 1")
	# Turn the fan 90°: the point where child 3 was now falls in zone 2.
	check(LayoutEngine.zone_index_at(layout, 0, order, PI * 0.5, p[3]) == 1,
			"after turning 90°, old child-3 spot is zone 2")


func test_points_behind_a_fan_go_to_an_end_zone() -> void:
	var kids: Array[PackedInt32Array] = _two_level()
	var layout: Dictionary = LayoutEngine.compute(kids)
	var p: PackedVector2Array = layout["positions"]
	var behind: Vector2 = p[1] + (p[0] - p[1]).normalized() * 30.0
	var idx: int = LayoutEngine.zone_index_at(layout, 1, kids[1], 0.0, behind)
	check(idx == 0 or idx == 2, "behind the fan maps to zone 1 or 3 (got %d)" % idx)


func test_zone_centers_follow_new_order() -> void:
	var kids: Array[PackedInt32Array] = _fan(4)
	var layout: Dictionary = LayoutEngine.compute(kids)
	var sectors: PackedFloat32Array = layout["sectors"]
	var order := PackedInt32Array([2, 1, 3, 4])
	var centers: Dictionary = LayoutEngine.zone_centers(layout, 0, order)
	check_near(float(centers[2]), -PI + sectors[2] * 0.5, "child 2 takes the first zone")
	var last: float = -INF
	for c: int in order:
		check(float(centers[c]) > last, "zone centres increase in the new order")
		last = float(centers[c])
	var bounds: PackedFloat32Array = LayoutEngine.zone_bounds(layout, 0, order)
	check(bounds.size() == 5, "N + 1 bounds")
	check_near(bounds[4] - bounds[0], TAU, "root zones cover the full circle")


func test_zones_mode_uses_only_override_distance() -> void:
	var kids: Array[PackedInt32Array] = _fan(4)
	var layout: Dictionary = LayoutEngine.compute(kids)
	var auto_dir: Vector2 = (layout["positions"] as PackedVector2Array)[1].normalized()
	LayoutEngine.place(layout, kids, {1: Vector2(2.0, 200.0)}, {}, true)
	var pos: Vector2 = (layout["positions"] as PackedVector2Array)[1]
	check_near(pos.length(), 200.0, "distance from the override", 0.01)
	check(pos.normalized().distance_to(auto_dir) < 0.001, "angle stays at the zone centre")


func test_store_rotations() -> void:
	var store := LayoutStore.new()
	store.set_rotation("s", ".", 1.25)
	check(store.get_rotation("s", ".") == 1.25, "rotation stored")
	check(store.get_rotations("s").size() == 1, "one rotation")
	store.set_rotation("s", ".", null)
	check(typeof(store.get_rotation("s", ".")) == TYPE_NIL, "null clears the rotation")
	store.set_rotations("s", {"A": 0.5})
	check(store.get_rotations("s").has("A"), "set_rotations replaces the scene")


## v0.8: free placement keeps stored angles inside their zones.
func test_free_zone_angles() -> void:
	check(is_equal_approx(LayoutEngine.clamp_in_zone(0.0, 1.0, 0.5), 0.5), "inside stays")
	check(is_equal_approx(LayoutEngine.clamp_in_zone(0.0, 1.0, 0.95), 1.0 - LayoutEngine.FREE_ZONE_INSET), "past the end clamps to the inset")
	check(is_equal_approx(LayoutEngine.clamp_in_zone(0.0, 1.0, -0.3), LayoutEngine.FREE_ZONE_INSET), "before the start clamps")
	check(is_equal_approx(LayoutEngine.clamp_in_zone(2.8, 3.4, -3.0), 2.8 + (3.4 - 2.8) * 0.5 + wrapf(-3.0 - 3.1, -PI, PI)), "wraps across ±PI")



func test_free_placement_uses_stored_angle_inside_zone() -> void:
	var kids: Array[PackedInt32Array] = _fan(4)
	var layout: Dictionary = LayoutEngine.compute(kids)
	var bounds: PackedFloat32Array = LayoutEngine.zone_bounds(layout, 0, kids[0])
	var inside: float = bounds[0] + (bounds[1] - bounds[0]) * 0.3
	var base: float = LayoutEngine.START_ANGLE
	LayoutEngine.place(layout, kids, {1: Vector2(inside, 150.0)}, {}, true, {}, true)
	var pos: Vector2 = (layout["positions"] as PackedVector2Array)[1]
	check_near(wrapf(pos.angle() - (base + inside), -PI, PI), 0.0, "keeps the dropped angle", 0.001)
	check_near(pos.length(), 150.0, "and the distance", 0.01)
	LayoutEngine.place(layout, kids, {1: Vector2(bounds[2], 150.0)}, {}, true, {}, true)
	var clamped: float = wrapf((layout["positions"] as PackedVector2Array)[1].angle() - base, -PI, PI)
	check(clamped <= bounds[1] - (bounds[1] - bounds[0]) * LayoutEngine.FREE_ZONE_INSET + 0.001,
			"an angle in the next zone is held inside its own zone")
	var others: Vector2 = (layout["positions"] as PackedVector2Array)[2]
	LayoutEngine.place(layout, kids, {1: Vector2(inside, 150.0)}, {}, true, {}, false)
	check((layout["positions"] as PackedVector2Array)[2].distance_to(others) < 0.001, "siblings without overrides don't move")
