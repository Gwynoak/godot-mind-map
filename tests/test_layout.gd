extends "res://tests/test_base.gd"
## Layout engine: sizes, ordering, overlap.

const LayoutEngine := preload("res://addons/godot_mind_map/core/layout_engine.gd")


## Random tree: n nodes, at most max_kids children per node.
func _random_tree(rng: RandomNumberGenerator, n: int, max_kids: int) -> Array[PackedInt32Array]:
	var kids: Array[PackedInt32Array] = [PackedInt32Array()]
	var open := PackedInt32Array([0])
	while kids.size() < n:
		var pick: int = rng.randi_range(0, open.size() - 1)
		var p: int = open[pick]
		if kids[p].size() >= max_kids:
			open.remove_at(pick)
			continue
		var c: int = kids.size()
		kids.append(PackedInt32Array())
		var list: PackedInt32Array = kids[p]
		list.append(c)
		kids[p] = list
		open.append(c)
	return kids


func _chain(depth: int) -> Array[PackedInt32Array]:
	var kids: Array[PackedInt32Array] = []
	for i: int in depth:
		kids.append(PackedInt32Array([i + 1]))
	kids.append(PackedInt32Array())
	return kids


func _fan(count: int) -> Array[PackedInt32Array]:
	var root := PackedInt32Array()
	for i: int in count:
		root.append(i + 1)
	var kids: Array[PackedInt32Array] = [root]
	for i: int in count:
		kids.append(PackedInt32Array())
	return kids


func _check_order(kids: Array[PackedInt32Array], layout: Dictionary, label: String) -> void:
	var parents: PackedInt32Array = layout["parents"]
	var positions: PackedVector2Array = layout["positions"]
	for i: int in kids.size():
		if kids[i].is_empty():
			continue
		var got: PackedInt32Array = LayoutEngine.child_order(i, parents, kids, positions)
		if got != kids[i]:
			check(false, "%s: node %d order %s, expected %s" % [label, i, got, kids[i]])
			return


func _check_no_overlap(layout: Dictionary, label: String) -> void:
	var positions: PackedVector2Array = layout["positions"]
	var radii: PackedFloat32Array = layout["radii"]
	for i: int in positions.size():
		for j: int in range(i + 1, positions.size()):
			if positions[i].distance_to(positions[j]) < radii[i] + radii[j] - 0.01:
				check(false, "%s: nodes %d and %d overlap" % [label, i, j])
				return


func test_empty_and_single() -> void:
	var empty: Array[PackedInt32Array] = []
	var layout: Dictionary = LayoutEngine.compute(empty)
	check((layout["positions"] as PackedVector2Array).is_empty(), "empty tree gives no positions")
	var single: Array[PackedInt32Array] = [PackedInt32Array()]
	layout = LayoutEngine.compute(single)
	check((layout["positions"] as PackedVector2Array)[0] == Vector2.ZERO, "root at origin")
	check_near((layout["radii"] as PackedFloat32Array)[0], LayoutEngine.ROOT_RADIUS, "root radius")


func test_child_at_most_75_percent() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var kids: Array[PackedInt32Array] = _random_tree(rng, 80, 4)
	var layout: Dictionary = LayoutEngine.compute(kids)
	var radii: PackedFloat32Array = layout["radii"]
	var parents: PackedInt32Array = layout["parents"]
	for i: int in range(1, kids.size()):
		var limit: float = maxf(LayoutEngine.MIN_RADIUS, radii[parents[i]] * LayoutEngine.CHILD_SCALE)
		check(radii[i] <= limit + 0.001, "node %d larger than 75%% of its parent" % i)


func test_crowded_fan_shrinks() -> void:
	var small: Dictionary = LayoutEngine.compute(_fan(3))
	var big: Dictionary = LayoutEngine.compute(_fan(20))
	var r_small: float = (small["radii"] as PackedFloat32Array)[1]
	var r_big: float = (big["radii"] as PackedFloat32Array)[1]
	check_near(r_small, LayoutEngine.ROOT_RADIUS * LayoutEngine.CHILD_SCALE, "3-child fan not shrunk")
	check(r_big < r_small, "20-child fan nodes smaller than 3-child fan nodes")


func test_min_radius_floor() -> void:
	var layout: Dictionary = LayoutEngine.compute(_chain(12))
	var radii: PackedFloat32Array = layout["radii"]
	check_near(radii[12], LayoutEngine.MIN_RADIUS, "deep node clamped to MIN_RADIUS")


func test_root_starts_at_twelve_oclock() -> void:
	var layout: Dictionary = LayoutEngine.compute(_fan(4))
	var positions: PackedVector2Array = layout["positions"]
	# First child is just clockwise of 12 o'clock: up (y < 0) and to the right (x > 0).
	check(positions[1].y < 0.0 and positions[1].x > 0.0, "first root child is upper-right of 12 o'clock")
	# Last child is just counter-clockwise of 12 o'clock: up and to the left.
	check(positions[4].y < 0.0 and positions[4].x < 0.0, "last root child is upper-left of 12 o'clock")


func test_layout_matches_child_order_random() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for n: int in [2, 5, 12, 40, 120]:
		for max_kids: int in [1, 2, 3, 6, 45]:
			for trial: int in 4:
				var kids: Array[PackedInt32Array] = _random_tree(rng, n, max_kids)
				_check_order(kids, LayoutEngine.compute(kids), "n%d k%d t%d" % [n, max_kids, trial])


func test_no_overlap_random() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for n: int in [5, 12, 40, 120]:
		for max_kids: int in [1, 2, 3, 6, 45]:
			for trial: int in 3:
				var kids: Array[PackedInt32Array] = _random_tree(rng, n, max_kids)
				_check_no_overlap(LayoutEngine.compute(kids), "n%d k%d t%d" % [n, max_kids, trial])


func test_chain_does_not_explode() -> void:
	var layout: Dictionary = LayoutEngine.compute(_chain(9))
	var extents: PackedFloat32Array = layout["extents"]
	check(extents[0] < 2000.0, "9-deep chain stays compact (extent %f)" % extents[0])


func test_clockwise_order_wraps() -> void:
	# Points at 3, 6, 9 and 12 o'clock around the origin, sweep starting at 12.
	var pts := PackedVector2Array([Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1), Vector2(1, 0)])
	var got: PackedInt32Array = LayoutEngine.clockwise_order(Vector2.ZERO, LayoutEngine.START_ANGLE, pts)
	check(got == PackedInt32Array([2, 3, 0, 1]), "clockwise from 12: 12, 3, 6, 9 (got %s)" % got)
