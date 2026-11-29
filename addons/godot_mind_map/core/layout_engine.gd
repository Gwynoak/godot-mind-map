@tool
extends RefCounted
## Pure radial ("balloon") layout and ordering math for the mind map.
##
## No editor or scene calls: input is plain index data, output is plain data,
## so everything here is unit-testable headless.
##
## Conventions
## - Index 0 is the root. children[i] lists i's children in Godot child order.
## - Angles are in radians in screen space (y points down), so a growing angle
##   turns clockwise on screen. The root's children start at 12 o'clock.
##
## Layout model
## - The root fans its children all the way round (TAU). Every other node fans
##   its children forward, inside FAN_SPAN centred on its incoming link, so a
##   child never sits behind its parent. This makes "clockwise from the incoming
##   link" ordering hold by construction.
## - Each subtree is bounded by a disc whose centre lies on the node's incoming
##   link, shifted forward by `offsets[i]`, with radius `extents[i]`. Sibling
##   discs get disjoint angular sectors, so nothing overlaps.

const START_ANGLE: float = -PI / 2.0
const ROOT_RADIUS: float = 40.0
const CHILD_SCALE: float = 0.75
const MIN_RADIUS: float = 6.0
const CROWD_FREE: int = 3
const CROWD_STEP: float = 0.08
const CROWD_MIN: float = 0.5
const LINK_GAP: float = 24.0
const SIBLING_PAD: float = 8.0
const FAN_SPAN: float = TAU * 2.0 / 3.0
const ENCLOSE_STEPS: int = 60


## Size multiplier for a fan with [param sibling_count] children.
## Fans up to CROWD_FREE children are not shrunk; bigger fans shrink gradually.
static func crowd_factor(sibling_count: int) -> float:
	if sibling_count <= CROWD_FREE:
		return 1.0
	return maxf(CROWD_MIN, 1.0 / (1.0 + float(sibling_count - CROWD_FREE) * CROWD_STEP))


## Parent index per node (-1 for the root), derived from [param children].
static func parents_of(children: Array[PackedInt32Array]) -> PackedInt32Array:
	var parents := PackedInt32Array()
	parents.resize(children.size())
	parents.fill(-1)
	for i: int in children.size():
		for c: int in children[i]:
			parents[c] = i
	return parents


## Breadth-first order from the root: parents always come before children.
static func bfs_order(children: Array[PackedInt32Array]) -> PackedInt32Array:
	var order := PackedInt32Array()
	if children.is_empty():
		return order
	order.append(0)
	var head: int = 0
	while head < order.size():
		var p: int = order[head]
		head += 1
		for c: int in children[p]:
			order.append(c)
	return order


## Radius of the smallest disc centred at (o, 0) holding a disc of radius
## [param own_radius] at the origin plus every disc in [param discs]
## (each Vector3 is x, y, radius).
static func _enclosing_radius(o: float, own_radius: float, discs: Array[Vector3]) -> float:
	var m: float = own_radius + absf(o)
	for disc: Vector3 in discs:
		m = maxf(m, Vector2(disc.x - o, disc.y).length() + disc.z)
	return m


## Best centre offset along +x (ternary search; the radius is convex in o).
static func _best_offset(own_radius: float, discs: Array[Vector3]) -> float:
	var lo: float = 0.0
	var hi: float = 0.0
	for disc: Vector3 in discs:
		hi = maxf(hi, disc.x + disc.z)
	for _step: int in ENCLOSE_STEPS:
		var m1: float = lo + (hi - lo) / 3.0
		var m2: float = hi - (hi - lo) / 3.0
		if _enclosing_radius(m1, own_radius, discs) < _enclosing_radius(m2, own_radius, discs):
			hi = m2
		else:
			lo = m1
	return (lo + hi) * 0.5


## Auto-layout. Returns a Dictionary with:
##   positions (PackedVector2Array), radii (PackedFloat32Array),
##   angles (PackedFloat32Array: direction of each node's incoming link; START_ANGLE for the root),
##   distances (PackedFloat32Array: link length from the parent),
##   sectors (PackedFloat32Array: angular slice of the parent's fan),
##   extents / offsets (PackedFloat32Array: subtree bounding disc),
##   depths (PackedInt32Array), parents (PackedInt32Array).
static func compute(children: Array[PackedInt32Array]) -> Dictionary:
	var n: int = children.size()
	var positions := PackedVector2Array()
	var radii := PackedFloat32Array()
	var angles := PackedFloat32Array()
	var distances := PackedFloat32Array()
	var sectors := PackedFloat32Array()
	var rel_angles := PackedFloat32Array()
	var extents := PackedFloat32Array()
	var offsets := PackedFloat32Array()
	var depths := PackedInt32Array()
	positions.resize(n)
	radii.resize(n)
	angles.resize(n)
	distances.resize(n)
	sectors.resize(n)
	rel_angles.resize(n)
	extents.resize(n)
	offsets.resize(n)
	depths.resize(n)
	var parents: PackedInt32Array = parents_of(children)
	var order: PackedInt32Array = bfs_order(children)

	if n > 0:
		# Depths and sizes (top-down).
		radii[0] = ROOT_RADIUS
		for p: int in order:
			var kids: PackedInt32Array = children[p]
			var factor: float = crowd_factor(kids.size())
			for c: int in kids:
				depths[c] = depths[p] + 1
				radii[c] = maxf(MIN_RADIUS, radii[p] * CHILD_SCALE * factor)

		# Fans and subtree discs (bottom-up).
		for k: int in range(order.size() - 1, -1, -1):
			var v: int = order[k]
			var kids: PackedInt32Array = children[v]
			if kids.is_empty():
				extents[v] = radii[v]
				offsets[v] = 0.0
				continue
			var span: float = TAU if parents[v] < 0 else FAN_SPAN
			var total: float = 0.0
			for c: int in kids:
				total += extents[c] + SIBLING_PAD * 0.5
			var cursor: float = -span * 0.5
			var discs: Array[Vector3] = []
			for c: int in kids:
				var phi: float = span * (extents[c] + SIBLING_PAD * 0.5) / total
				sectors[c] = phi
				# Distance from v to the centre of c's subtree disc.
				var disc_dist: float = radii[v] + extents[c] + LINK_GAP
				if phi < PI:
					disc_dist = maxf(disc_dist, (extents[c] + SIBLING_PAD * 0.5) / sin(phi * 0.5))
				var d: float = maxf(disc_dist - offsets[c], radii[v] + radii[c] + LINK_GAP)
				distances[c] = d
				disc_dist = d + offsets[c]
				var a: float = cursor + phi * 0.5
				cursor += phi
				rel_angles[c] = a
				discs.append(Vector3(cos(a) * disc_dist, sin(a) * disc_dist, extents[c]))
			if parents[v] < 0:
				var ext: float = radii[v]
				for disc: Vector3 in discs:
					ext = maxf(ext, Vector2(disc.x, disc.y).length() + disc.z)
				extents[v] = ext
				offsets[v] = 0.0
			else:
				var o: float = _best_offset(radii[v], discs)
				offsets[v] = o
				extents[v] = _enclosing_radius(o, radii[v], discs)

		# Positions (top-down). The root's fan is centred opposite START_ANGLE,
		# so its first child sits just clockwise of 12 o'clock.
		angles[0] = START_ANGLE
		positions[0] = Vector2.ZERO
		for v: int in order:
			var base: float = START_ANGLE + PI if parents[v] < 0 else angles[v]
			for c: int in children[v]:
				var a: float = base + rel_angles[c]
				angles[c] = a
				positions[c] = positions[v] + Vector2.from_angle(a) * distances[c]

	return {
		"positions": positions, "radii": radii, "angles": angles,
		"distances": distances, "sectors": sectors,
		"extents": extents, "offsets": offsets,
		"depths": depths, "parents": parents,
	}


## Direction the clockwise sweep starts from at [param index]:
## the incoming parent link (pointing back at the parent), or START_ANGLE for the root.
static func reference_angle(index: int, parents: PackedInt32Array, positions: PackedVector2Array) -> float:
	var p: int = parents[index]
	if p < 0:
		return START_ANGLE
	return (positions[p] - positions[index]).angle()


## Indices into [param points], sorted clockwise around [param center]
## starting at [param ref_angle].
static func clockwise_order(center: Vector2, ref_angle: float, points: PackedVector2Array) -> PackedInt32Array:
	var count: int = points.size()
	var keys := PackedFloat32Array()
	var idx := PackedInt32Array()
	keys.resize(count)
	idx.resize(count)
	for i: int in count:
		keys[i] = wrapf((points[i] - center).angle() - ref_angle, 0.0, TAU)
		idx[i] = i
	# Insertion sort: fans are small and this keeps the sort stable.
	for i: int in range(1, count):
		var key: float = keys[i]
		var id: int = idx[i]
		var j: int = i - 1
		while j >= 0 and keys[j] > key:
			keys[j + 1] = keys[j]
			idx[j + 1] = idx[j]
			j -= 1
		keys[j + 1] = key
		idx[j + 1] = id
	return idx


## Children of [param index] in the order their map positions imply
## (clockwise from the incoming parent link).
static func child_order(index: int, parents: PackedInt32Array, children: Array[PackedInt32Array], positions: PackedVector2Array) -> PackedInt32Array:
	var kids: PackedInt32Array = children[index]
	var pts := PackedVector2Array()
	for c: int in kids:
		pts.append(positions[c])
	var ref: float = reference_angle(index, parents, positions)
	var sorted: PackedInt32Array = clockwise_order(positions[index], ref, pts)
	var out := PackedInt32Array()
	for k: int in sorted:
		out.append(kids[k])
	return out
