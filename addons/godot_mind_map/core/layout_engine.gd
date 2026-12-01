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

	var layout: Dictionary = {
		"positions": positions, "radii": radii, "angles": angles,
		"distances": distances, "sectors": sectors, "rel_angles": rel_angles,
		"extents": extents, "offsets": offsets,
		"depths": depths, "parents": parents,
	}
	place(layout, children)
	return layout


## Angle that a node's children are measured from: its incoming link, or for
## the root a virtual link from below, so the root's fan starts at 12 o'clock.
static func base_angle(index: int, parents: PackedInt32Array, angles: PackedFloat32Array) -> float:
	if parents[index] < 0:
		return START_ANGLE + PI
	return angles[index]


## Recomputes positions and incoming angles (top-down) from the fan data in
## [param layout].
##
## Free mode ([param zones] false): [param overrides] maps index ->
## Vector2(angle relative to the parent's base angle, distance) and replaces the
## node's auto values. Moving a node swings its whole subtree rigidly, and the
## clockwise order inside the subtree never changes.
##
## Zones mode ([param zones] true): every child sits at the centre of its zone
## (its auto sector), turned by the parent's fan rotation ([param rotations]:
## parent index -> radians). Only the distance of an override is used.
## [param rel_overrides] (index -> relative angle) replaces a child's zone
## centre, which is used while previewing a drag.
static func place(layout: Dictionary, children: Array[PackedInt32Array], overrides: Dictionary = {},
		rotations: Dictionary = {}, zones: bool = false, rel_overrides: Dictionary = {},
		free_angles: bool = false) -> void:
	var parents: PackedInt32Array = layout["parents"]
	var rel: PackedFloat32Array = layout["rel_angles"]
	var dist: PackedFloat32Array = layout["distances"]
	var n: int = parents.size()
	var positions := PackedVector2Array()
	var angles := PackedFloat32Array()
	positions.resize(n)
	angles.resize(n)
	if n > 0:
		angles[0] = START_ANGLE
		positions[0] = Vector2.ZERO
		for v: int in bfs_order(children):
			var base: float = base_angle(v, parents, angles)
			if zones:
				base += float(rotations.get(v, 0.0))
			# Free placement (v0.8): stored angles count, kept inside each zone.
			var free_rel: Dictionary = {}
			if zones and free_angles and not children[v].is_empty():
				free_rel = free_zone_angles(layout, v, children[v], overrides)
			for c: int in children[v]:
				var a: float = base + rel[c]
				var d: float = dist[c]
				if zones:
					if rel_overrides.has(c):
						a = base + float(rel_overrides[c])
					elif overrides.has(c) and free_rel.has(c):
						a = base + float(free_rel[c])
					if overrides.has(c):
						var oz: Vector2 = overrides[c]
						d = oz.y
				elif overrides.has(c):
					var o: Vector2 = overrides[c]
					a = base + o.x
					d = o.y
				angles[c] = a
				positions[c] = positions[v] + Vector2.from_angle(a) * d
	layout["positions"] = positions
	layout["angles"] = angles


## Free placement keeps a node this fraction of its zone's width away from
## the zone edges, so neighbours never touch and the order stays readable.
const FREE_ZONE_INSET: float = 0.12


## Free placement: relative angle of each child of [param parent] (children
## in [param order]): its stored angle (overrides[c].x) clamped inside its
## zone, or the zone centre when it has none.
static func free_zone_angles(layout: Dictionary, parent: int, order: PackedInt32Array,
		overrides: Dictionary) -> Dictionary:
	var bounds: PackedFloat32Array = zone_bounds(layout, parent, order)
	var out: Dictionary = {}
	for k: int in order.size():
		var c: int = order[k]
		var lo: float = bounds[k]
		var hi: float = bounds[k + 1]
		if overrides.has(c):
			out[c] = clamp_in_zone(lo, hi, (overrides[c] as Vector2).x)
		else:
			out[c] = (lo + hi) * 0.5
	return out


## [param angle] (relative) clamped into the zone [lo, hi] minus the inset.
static func clamp_in_zone(lo: float, hi: float, angle: float) -> float:
	var inset: float = (hi - lo) * FREE_ZONE_INSET
	var mid: float = (lo + hi) * 0.5
	# Compare on the side of the circle nearest the zone.
	var a: float = mid + wrapf(angle - mid, -PI, PI)
	return clampf(a, lo + inset, hi - inset)


## Free placement drop: [param angle] for [param child] clamped into its zone
## when [param parent]'s children are in [param order].
static func clamp_to_zone(layout: Dictionary, parent: int, order: PackedInt32Array, child: int,
		angle: float) -> float:
	var k: int = order.find(child)
	if k < 0:
		return angle
	var bounds: PackedFloat32Array = zone_bounds(layout, parent, order)
	return clamp_in_zone(bounds[k], bounds[k + 1], angle)


## Angular span of a parent's fan: all the way round for the root, forward
## FAN_SPAN for every other node.
static func fan_span(index: int, parents: PackedInt32Array) -> float:
	return TAU if parents[index] < 0 else FAN_SPAN


## Zone centres (relative to the parent's rotated base angle) when the children
## of [param parent] are in [param order]. Each child keeps its own zone width
## (its auto sector), so zones are sized by subtree. Returns child index -> centre.
static func zone_centers(layout: Dictionary, parent: int, order: PackedInt32Array) -> Dictionary:
	var parents: PackedInt32Array = layout["parents"]
	var sectors: PackedFloat32Array = layout["sectors"]
	var span: float = fan_span(parent, parents)
	var cursor: float = -span * 0.5
	var out: Dictionary = {}
	for c: int in order:
		out[c] = cursor + sectors[c] * 0.5
		cursor += sectors[c]
	return out


## Zone boundaries (relative angles, N + 1 values from -span/2 to +span/2) for
## the children of [param parent] in [param order].
static func zone_bounds(layout: Dictionary, parent: int, order: PackedInt32Array) -> PackedFloat32Array:
	var parents: PackedInt32Array = layout["parents"]
	var sectors: PackedFloat32Array = layout["sectors"]
	var span: float = fan_span(parent, parents)
	var bounds := PackedFloat32Array([-span * 0.5])
	var cursor: float = -span * 0.5
	for c: int in order:
		cursor += sectors[c]
		bounds.append(cursor)
	return bounds


## Which zone (0-based) of [param parent]'s fan, laid out in [param order] and
## turned by [param fan_rotation], contains [param world_pos]. Points behind a
## non-root fan go to the nearest end zone.
static func zone_index_at(layout: Dictionary, parent: int, order: PackedInt32Array, fan_rotation: float,
		world_pos: Vector2) -> int:
	var parents: PackedInt32Array = layout["parents"]
	var angles: PackedFloat32Array = layout["angles"]
	var positions: PackedVector2Array = layout["positions"]
	var count: int = order.size()
	if count == 0:
		return -1
	var base: float = base_angle(parent, parents, angles) + fan_rotation
	var rel: float = wrapf((world_pos - positions[parent]).angle() - base, -PI, PI)
	var bounds: PackedFloat32Array = zone_bounds(layout, parent, order)
	if rel <= bounds[0]:
		return 0
	for k: int in count:
		if rel < bounds[k + 1]:
			return k
	return count - 1


## Override value (relative angle, distance) that puts node [param index] at
## [param world_pos], given the current [param layout].
static func local_polar(index: int, layout: Dictionary, world_pos: Vector2) -> Vector2:
	var parents: PackedInt32Array = layout["parents"]
	var angles: PackedFloat32Array = layout["angles"]
	var positions: PackedVector2Array = layout["positions"]
	var p: int = parents[index]
	var offset: Vector2 = world_pos - positions[p]
	var rel: float = wrapf(offset.angle() - base_angle(p, parents, angles), -PI, PI)
	return Vector2(rel, offset.length())


## Where node [param index] falls among its siblings, by clockwise order from
## the parent's incoming link, at the current positions.
static func drop_order_index(index: int, parents: PackedInt32Array, children: Array[PackedInt32Array], positions: PackedVector2Array) -> int:
	var order: PackedInt32Array = child_order(parents[index], parents, children, positions)
	return order.find(index)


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


## Slot (0..count-1) that [param angle] picks when a fan centred on
## [param base] with width [param span] is split into [param count] equal
## slots, first slot at the fan's start. Angles outside clamp to the ends.
static func equal_slot(base: float, span: float, count: int, angle: float) -> int:
	if count <= 1 or span <= 0.0:
		return 0
	var rel: float = wrapf(angle - base, -PI, PI)
	var t: float = clampf((rel + span * 0.5) / span, 0.0, 0.9999)
	return int(t * float(count))


# --- Signal cross-links (v0.7) ----------------------------------------------

## Points of a curved link from circle (a, ra) to circle (b, rb): a quadratic
## curve bowed to one side of a→b (Vector2.orthogonal(), counter-clockwise) by
## [param bend] × length, so a→b and b→a bow apart; trimmed to start and end on the circle edges. Empty when the
## circles overlap.
static func link_curve(a: Vector2, b: Vector2, ra: float, rb: float, bend: float = 0.18,
		samples: int = 16) -> PackedVector2Array:
	var out := PackedVector2Array()
	var length: float = a.distance_to(b)
	if length <= ra + rb + 1.0:
		return out
	var ctrl: Vector2 = (a + b) * 0.5 + (b - a).orthogonal().normalized() * length * bend
	for k: int in samples + 1:
		var t: float = float(k) / float(samples)
		var p: Vector2 = a.lerp(ctrl, t).lerp(ctrl.lerp(b, t), t)
		if p.distance_to(a) < ra or p.distance_to(b) < rb:
			continue
		out.append(p)
	return out


## Points of a small loop for a node connected to itself: leaves and returns
## to the circle (c, r) at its upper right.
static func self_loop(c: Vector2, r: float, samples: int = 16) -> PackedVector2Array:
	var out := PackedVector2Array()
	var loop_r: float = maxf(r * 0.6, 6.0)
	var centre: Vector2 = c + Vector2.from_angle(-PI * 0.25) * (r + loop_r * 0.7)
	for k: int in samples + 1:
		# Start facing the node, so the part inside its circle is trimmed off both ends.
		var ang: float = PI * 0.75 + TAU * float(k) / float(samples)
		var p: Vector2 = centre + Vector2.from_angle(ang) * loop_r
		if p.distance_to(c) >= r:
			out.append(p)
	return out


## Shortest distance from [param p] to the polyline [param pts].
static func distance_to_polyline(p: Vector2, pts: PackedVector2Array) -> float:
	var best: float = INF
	for k: int in range(1, pts.size()):
		var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, pts[k - 1], pts[k])
		best = minf(best, p.distance_to(q))
	return best
