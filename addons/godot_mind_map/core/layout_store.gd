@tool
extends RefCounted
## Manual layout positions for this editor session (saved to disk in v0.4).
##
## Per scene key: { node path (String) : Vector2(relative angle, distance) }.
## Values are relative to the parent's incoming link (see LayoutEngine.place).
## Changed only through EditCommands, so every change is undoable.

signal changed

var _scenes: Dictionary = {}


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
