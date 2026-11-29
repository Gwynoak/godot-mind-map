@tool
extends RefCounted
## Manual layout positions for this editor session (saved to disk in v0.4).
##
## Per scene key: { node path (String) : Vector2(relative angle, distance) }.
## Values are relative to the parent's incoming link (see LayoutEngine.place).
## Also per scene: { parent path : fan rotation in radians } for Zones mode.
## Changed only through EditCommands, so every change is undoable, except
## collapse state: that is view state (like pan/zoom) and set directly.

signal changed

var _scenes: Dictionary = {}
var _rotations: Dictionary = {}
var _collapse: Dictionary = {}


## The overrides for [param scene_key] (a copy; edit through the setters).
func get_scene(scene_key: String) -> Dictionary:
	var data: Dictionary = _scenes.get(scene_key, {})
	return data.duplicate()


## Value for one node, or null when it follows the auto-layout.
func get_override(scene_key: String, path: String) -> Variant:
	var data: Dictionary = _scenes.get(scene_key, {})
	return data.get(path, null)


## Set (Vector2) or clear (null) one node's override.
func set_override(scene_key: String, path: String, value: Variant) -> void:
	var data: Dictionary = _scenes.get(scene_key, {})
	if typeof(value) == TYPE_NIL:
		data.erase(path)
	else:
		data[path] = value
	_scenes[scene_key] = data
	changed.emit()


## Replace all overrides of a scene (used by Reset layout and its undo).
func set_scene(scene_key: String, data: Dictionary) -> void:
	_scenes[scene_key] = data.duplicate()
	changed.emit()


## Fan rotations for [param scene_key] (a copy): parent path -> radians.
func get_rotations(scene_key: String) -> Dictionary:
	var data: Dictionary = _rotations.get(scene_key, {})
	return data.duplicate()


## Rotation of one parent's fan, or null when it isn't rotated.
func get_rotation(scene_key: String, path: String) -> Variant:
	var data: Dictionary = _rotations.get(scene_key, {})
	return data.get(path, null)


## Set (float) or clear (null) one parent's fan rotation.
func set_rotation(scene_key: String, path: String, value: Variant) -> void:
	var data: Dictionary = _rotations.get(scene_key, {})
	if typeof(value) == TYPE_NIL:
		data.erase(path)
	else:
		data[path] = value
	_rotations[scene_key] = data
	changed.emit()


## Replace all fan rotations of a scene (used by Reset layout and its undo).
func set_rotations(scene_key: String, data: Dictionary) -> void:
	_rotations[scene_key] = data.duplicate()
	changed.emit()


## Collapse choice for one node: true/false, or null when it follows the
## default (instances with Editable Children start collapsed).
func get_collapsed(scene_key: String, path: String) -> Variant:
	var data: Dictionary = _collapse.get(scene_key, {})
	return data.get(path, null)


func set_collapsed(scene_key: String, path: String, value: bool) -> void:
	var data: Dictionary = _collapse.get(scene_key, {})
	data[path] = value
	_collapse[scene_key] = data
	changed.emit()


## Replace all collapse choices of a scene (Expand All / Collapse All).
func set_collapse_scene(scene_key: String, data: Dictionary) -> void:
	_collapse[scene_key] = data.duplicate()
	changed.emit()
