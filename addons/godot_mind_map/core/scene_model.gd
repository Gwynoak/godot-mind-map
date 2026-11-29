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


func build(scene_root: Node) -> void:
	root = scene_root
	nodes.clear()
	children.clear()
	is_instance = PackedByteArray()
	has_script = PackedByteArray()
	if scene_root == null:
		return
	_add(scene_root)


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
