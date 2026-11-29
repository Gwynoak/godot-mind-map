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


func build(scene_root: Node) -> void:
	root = scene_root
	nodes.clear()
	children.clear()
	is_instance = PackedByteArray()
	has_script = PackedByteArray()
	if scene_root == null:
		state_at_build = PackedByteArray()
		return
	_add(scene_root)
	state_at_build = current_state()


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


func _add(node: Node) -> int:
	var idx: int = nodes.size()
	nodes.append(node)
	children.append(PackedInt32Array())
	is_instance.append(1 if (node != root and node.scene_file_path != "") else 0)
	has_script.append(1 if node.get_script() != null else 0)
	var kids := PackedInt32Array()
	for child: Node in node.get_children():
		if is_shown(child):
			kids.append(_add(child))
	# Packed arrays are values: assign the finished list back.
	children[idx] = kids
	return idx
