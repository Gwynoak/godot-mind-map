@tool
extends RefCounted
## Read-only snapshot of the edited scene's node tree, as index data.
##
## Only nodes the Scene dock would show are included: nodes owned by the
## edited root, plus the insides of instanced scenes marked "Editable Children".
## Index 0 is the root. This class never changes the scene.

var root: Node = null
var nodes: Array[Node] = []
var children: Array[PackedInt32Array] = []
## 1 when the node is an instanced scene (not the root itself).
var is_instance := PackedByteArray()
## 1 when the node has a script attached.
var has_script := PackedByteArray()
## current_state() as it was when the model was built.
var state_at_build := PackedByteArray()
## Filtered models only (see build_filtered): 1 when the node is collapsed.
var is_collapsed := PackedByteArray()
## Filtered models only: how many direct children are hidden by the collapse.
var hidden_count := PackedInt32Array()
## Filtered models only: index of each node in the full model.
var source_index := PackedInt32Array()
## Saved (CONNECT_PERSIST) signal connections between nodes of this model:
## { "from": int, "to": int, "signal": String, "method": String,
##   "owned": bool (both ends belong to the edited scene itself),
##   "from_name" / "to_name": the real nodes' names,
##   "from_id" / "to_id": their instance ids, "flags": the connect flags,
##   "hidden": bool (filtered models: an end was rolled up into a collapsed
##   ancestor) }. Index order: by target node, then Godot's order.
var connections: Array[Dictionary] = []
## Array.hash() of collect_connections() when the model was built.
var connections_at_build: int = 0


func build(scene_root: Node) -> void:
	_reset(scene_root)
	if scene_root == null:
		state_at_build = PackedByteArray()
		return
	_add(scene_root)
	state_at_build = current_state()
	connections = collect_connections()
	connections_at_build = connections.hash()


## Copy of [param source] (a full model) without the descendants of collapsed
## nodes. [param collapsed]: source index -> true. Collapsed nodes keep their
## place but get no children here; is_collapsed / hidden_count say so.
## source is typed loosely because a script can't name its own type without
## a class_name.
func build_filtered(source: RefCounted, collapsed: Dictionary) -> void:
	var src_root: Node = source.get("root")
	_reset(src_root)
	state_at_build = PackedByteArray()
	var src_nodes: Array[Node] = source.get("nodes")
	if src_root == null or src_nodes.is_empty():
		return
	_add_filtered(source, 0, collapsed)
	connections = _map_connections(source)


func _reset(scene_root: Node) -> void:
	root = scene_root
	nodes.clear()
	children.clear()
	is_instance = PackedByteArray()
	has_script = PackedByteArray()
	is_collapsed = PackedByteArray()
	hidden_count = PackedInt32Array()
	source_index = PackedInt32Array()
	connections = []
	connections_at_build = 0


func _add_filtered(source: RefCounted, si: int, collapsed: Dictionary) -> int:
	var src_nodes: Array[Node] = source.get("nodes")
	var src_children: Array[PackedInt32Array] = source.get("children")
	var src_instance: PackedByteArray = source.get("is_instance")
	var src_script: PackedByteArray = source.get("has_script")
	var idx: int = nodes.size()
	nodes.append(src_nodes[si])
	children.append(PackedInt32Array())
	is_instance.append(src_instance[si])
	has_script.append(src_script[si])
	source_index.append(si)
	var src_kids: PackedInt32Array = src_children[si]
	if collapsed.has(si) and not src_kids.is_empty():
		is_collapsed.append(1)
		hidden_count.append(src_kids.size())
		return idx
	is_collapsed.append(0)
	hidden_count.append(0)
	var kids := PackedInt32Array()
	for c: int in src_kids:
		kids.append(_add_filtered(source, c, collapsed))
	children[idx] = kids
	return idx


## Saved signal connections whose source and target are both nodes of this
## model (see [member connections]). One get_incoming_connections() call per
## node, so it's cheap enough for the 0.5 s poll.
func collect_connections() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var index: Dictionary = {}
	for i: int in nodes.size():
		var item: Variant = nodes[i]
		if is_instance_valid(item):
			index[(item as Object).get_instance_id()] = i
	for j: int in nodes.size():
		var item: Variant = nodes[j]
		if not is_instance_valid(item):
			continue
		var target: Node = item
		for c: Dictionary in target.get_incoming_connections():
			if (int(c.get("flags", 0)) & Object.CONNECT_PERSIST) == 0:
				continue
			var sig: Signal = c["signal"]
			var source: Object = sig.get_object()
			if source == null:
				continue
			var i: int = int(index.get(source.get_instance_id(), -1))
			if i < 0:
				continue
			var cb: Callable = c["callable"]
			var source_node: Node = source as Node
			var owned: bool = _owned(source_node) and _owned(target)
			out.append({
				"from": i, "to": j, "signal": String(sig.get_name()),
				"method": String(cb.get_method()), "owned": owned, "hidden": false,
				"from_name": String(source_node.name), "to_name": String(target.name),
				"from_id": source.get_instance_id(), "to_id": target.get_instance_id(),
				"flags": int(c.get("flags", 0)),
			})
	return out


func _owned(node: Node) -> bool:
	return node == root or node.owner == root


## A full model's connections re-indexed for this filtered model: an end
## inside a collapsed branch moves to the nearest shown ancestor.
func _map_connections(source: RefCounted) -> Array[Dictionary]:
	var src_children: Array[PackedInt32Array] = source.get("children")
	var src_conns: Array[Dictionary] = source.get("connections")
	var parent := PackedInt32Array()
	parent.resize(src_children.size())
	parent.fill(-1)
	for p: int in src_children.size():
		for c: int in src_children[p]:
			parent[c] = p
	var shown := PackedInt32Array()
	shown.resize(src_children.size())
	shown.fill(-1)
	for i: int in source_index.size():
		shown[source_index[i]] = i
	var out: Array[Dictionary] = []
	for conn: Dictionary in src_conns:
		var a: int = int(conn["from"])
		var b: int = int(conn["to"])
		var rolled: bool = false
		while a >= 0 and shown[a] < 0:
			a = parent[a]
			rolled = true
		while b >= 0 and shown[b] < 0:
			b = parent[b]
			rolled = true
		if a < 0 or b < 0:
			continue
		var copy: Dictionary = conn.duplicate()
		copy["from"] = shown[a]
		copy["to"] = shown[b]
		copy["hidden"] = rolled
		out.append(copy)
	return out


## True when the node has children in the scene (shown or collapsed away).
func has_any_children(index: int) -> bool:
	if not children[index].is_empty():
		return true
	return index < hidden_count.size() and hidden_count[index] > 0


func size() -> int:
	return nodes.size()


func index_of(node: Node) -> int:
	return nodes.find(node)


## True when the Scene dock would list [param node] under [member root].
func is_shown(node: Node) -> bool:
	if node == root:
		return true
	var node_owner: Node = node.owner
	if node_owner == null:
		return false
	if node_owner == root:
		return true
	return root.is_editable_instance(node_owner)


## Snapshot of state that changes without any tree signal: per node,
## bit 0 = has a script, bit 1 = instance with Editable Children on.
## Compare with [member state_at_build] to see whether a rebuild is needed.
func current_state() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(nodes.size())
	for i: int in nodes.size():
		var item: Variant = nodes[i]
		if not is_instance_valid(item):
			out[i] = 255
			continue
		var node: Node = item
		var bits: int = 1 if node.get_script() != null else 0
		if is_instance[i] == 1 and root.is_editable_instance(node):
			bits |= 2
		out[i] = bits
	return out


## Map selected nodes to indices: 1 = the node is on the map and selected;
## 2 = a selected node is hidden below this node (collapsed branch or
## instance insides), so this is the nearest shown ancestor.
func selection_marks(selected: Array[Node]) -> Dictionary:
	var out: Dictionary = {}
	if root == null or not is_instance_valid(root):
		return out
	for item: Variant in selected:
		if not is_instance_valid(item):
			continue
		var node: Node = item
		if node != root and not root.is_ancestor_of(node):
			continue
		var idx: int = index_of(node)
		if idx >= 0:
			out[idx] = 1
			continue
		var up: Node = node.get_parent()
		while up != null:
			var up_idx: int = index_of(up)
			if up_idx >= 0:
				if int(out.get(up_idx, 0)) != 1:
					out[up_idx] = 2
				break
			up = up.get_parent()
	return out


## True when the node at [param index] may be dropped under the node at
## [param target]: both are part of the edited scene itself, the target isn't
## the node, its current parent, or anything inside its own branch.
func can_reparent(index: int, target: int) -> bool:
	if index <= 0 or target < 0 or index == target:
		return false
	if index >= nodes.size() or target >= nodes.size():
		return false
	if not can_reorder(index):
		return false
	var node: Node = nodes[index]
	var dest: Node = nodes[target]
	if not is_instance_valid(node) or not is_instance_valid(dest):
		return false
	if dest == node.get_parent() or node.is_ancestor_of(dest):
		return false
	return target == 0 or dest.owner == root


## A child name for [param base] that's free under [param parent] (ignoring
## [param moving], which is about to arrive, and avoiding names in
## [param reserved], already promised to other new nodes). Follows Godot's
## "Name2" style.
static func unique_child_name(parent: Node, base: String, moving: Node = null,
		reserved: Dictionary = {}) -> String:
	var existing: Node = parent.get_node_or_null(NodePath(base))
	if (existing == null or existing == moving) and not reserved.has(base):
		return base
	var stem: String = base
	var n: int = 2
	var digits: int = 0
	while digits < stem.length() and stem[stem.length() - 1 - digits].is_valid_int():
		digits += 1
	if digits > 0 and digits < stem.length():
		n = int(stem.substr(stem.length() - digits)) + 1
		stem = stem.substr(0, stem.length() - digits)
	while parent.get_node_or_null(NodePath(stem + str(n))) != null or reserved.has(stem + str(n)):
		n += 1
	return stem + str(n)


## True when new nodes may be added under the node at [param index]: the root
## or anything owned by the edited scene (instance roots included, not their
## insides).
func can_add_child(index: int) -> bool:
	if index < 0 or index >= nodes.size() or not is_instance_valid(nodes[index]):
		return false
	return index == 0 or nodes[index].owner == root


## True when the node at [param index] can be renamed (the root too).
func can_rename(index: int) -> bool:
	return can_add_child(index)


## The nodes of [param picked] that may be duplicated or deleted (owned by
## [param scene_root], not the root itself), minus any whose ancestor is also
## picked, in tree order.
static func editable_top_level(scene_root: Node, picked: Array[Node]) -> Array[Node]:
	var live: Array[Node] = []
	for v: Variant in picked:
		if is_instance_valid(v):
			live.append(v as Node)
	var keep: Array[Node] = []
	for n: Node in live:
		if n == scene_root or n.owner != scene_root or keep.has(n):
			continue
		var covered: bool = false
		for other: Node in live:
			if other != n and other != scene_root and other.is_ancestor_of(n):
				covered = true
				break
		if not covered:
			keep.append(n)
	keep.sort_custom(func(a: Node, b: Node) -> bool: return b.is_greater_than(a))
	return keep


## True when [param node] or anything inside it is an instance of the scene
## at [param scene_path] (Godot's own cyclic-instancing check).
static func contains_scene(node: Node, scene_path: String) -> bool:
	if node.scene_file_path == scene_path:
		return true
	for c: Node in node.get_children(true):
		if contains_scene(c, scene_path):
			return true
	return false


## Path of [param node] relative to the root, used as a stable key ("." = root).
func path_key(index: int) -> String:
	if index == 0:
		return "."
	return String(root.get_path_to(nodes[index]))


## True when the node at [param index] can be reordered under its parent
## (it belongs to the edited scene itself, not to an instance's insides).
func can_reorder(index: int) -> bool:
	return index > 0 and nodes[index].owner == root


## Godot child index that puts [param node] at position [param slot] among
## [param others] (its shown siblings, in order, without [param node]).
## Hidden siblings keep their places. The result is the final index for move_child().
static func godot_index_for(node: Node, others: Array[Node], slot: int) -> int:
	var current: int = node.get_index()
	if others.is_empty():
		return current
	if slot < others.size():
		# Insert before others[slot].
		var anchor: int = others[slot].get_index()
		return anchor - 1 if current < anchor else anchor
	# Insert after the last shown sibling.
	var last: int = others[others.size() - 1].get_index()
	return last if current < last else last + 1


## Godot child index for a node joining a new parent at [param slot] among
## [param others] (the new parent's shown children, in order). Valid right
## after the node was appended as the last child; -1 = leave it last.
static func insert_index_for(others: Array[Node], slot: int) -> int:
	if others.is_empty() or slot < 0:
		return -1
	if slot < others.size():
		return others[slot].get_index()
	return others[others.size() - 1].get_index() + 1


# --- Group move (v0.8.1) ---------------------------------------------------

## Top level of a group: [param picked] map indices minus the root and any
## index whose ancestor (via [param parents]) is also picked, in tree order.
static func group_top_level(picked: PackedInt32Array, parents: PackedInt32Array) -> PackedInt32Array:
	var chosen: Dictionary = {}
	for i: int in picked:
		if i > 0 and i < parents.size():
			chosen[i] = true
	var out := PackedInt32Array()
	for i: int in chosen:
		var covered: bool = false
		var up: int = parents[i]
		while up > 0:
			if chosen.has(up):
				covered = true
				break
			up = parents[up]
		if not covered:
			out.append(i)
	out.sort()   # map indices are in tree (pre-)order
	return out


## Godot child index where a block of [param members] starts when joining
## [param dest_children] (all of the new parent's children, in order) at
## [param slot] among [param others] (its shown children without the members).
static func block_insert_pos(dest_children: Array[Node], members: Array[Node], others: Array[Node],
		slot: int) -> int:
	var base: Array[Node] = []
	for c: Node in dest_children:
		if not members.has(c):
			base.append(c)
	if others.is_empty() or slot < 0:
		return base.size()
	if slot < others.size():
		return base.find(others[slot])
	return base.find(others[others.size() - 1]) + 1


## Move [param members] (in order) under [param dest] as one block starting
## at child index [param pos], naming each [param names][k]. Global
## transforms are kept, like the Scene dock.
static func move_block(dest: Node, members: Array[Node], names: PackedStringArray, pos: int) -> void:
	for k: int in members.size():
		var m: Node = members[k]
		if m.get_parent() != dest:
			m.reparent(dest, true)
		else:
			dest.move_child(m, -1)
		if String(m.name) != names[k]:
			m.name = names[k]
	for k: int in members.size():
		dest.move_child(members[k], pos + k)


## Undo of move_block: each member back under [param parents][k] at child
## index [param indices][k] with name [param names][k].
static func restore_block(members: Array[Node], parents: Array[Node], indices: PackedInt32Array,
		names: PackedStringArray) -> void:
	for k: int in members.size():
		var m: Node = members[k]
		if m.get_parent() != parents[k]:
			m.reparent(parents[k], true)
		else:
			parents[k].move_child(m, -1)
		if String(m.name) != names[k]:
			m.name = names[k]
	var order: Array[int] = []
	for k: int in members.size():
		order.append(k)
	order.sort_custom(func(a: int, b: int) -> bool: return indices[a] < indices[b])
	for k: int in order:
		parents[k].move_child(members[k], indices[k])


func _add(node: Node) -> int:
	var idx: int = nodes.size()
	nodes.append(node)
	children.append(PackedInt32Array())
	is_instance.append(1 if (node != root and node.scene_file_path != "") else 0)
	has_script.append(1 if node.get_script() != null else 0)
	is_collapsed.append(0)
	hidden_count.append(0)
	source_index.append(idx)
	var kids := PackedInt32Array()
	for child: Node in node.get_children():
		if is_shown(child):
			kids.append(_add(child))
	# Packed arrays are values: assign the finished list back.
	children[idx] = kids
	return idx
