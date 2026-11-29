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
# Scenes whose sidecar has been read (so it is only loaded once).
var _loaded: Dictionary = {}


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


## True once the sidecar for [param scene_key] has been read.
func is_loaded(scene_key: String) -> bool:
	return _loaded.has(scene_key)


## Load a scene's saved layout (from SidecarStore.from_json) without emitting
## [signal changed]; marks the scene as loaded.
func import_scene(scene_key: String, data: Dictionary) -> void:
	_scenes[scene_key] = (data.get("overrides", {}) as Dictionary).duplicate()
	_rotations[scene_key] = (data.get("rotations", {}) as Dictionary).duplicate()
	_collapse[scene_key] = (data.get("collapse", {}) as Dictionary).duplicate()
	_loaded[scene_key] = true


func mark_loaded(scene_key: String) -> void:
	_loaded[scene_key] = true


## A scene's layout in the form SidecarStore.to_json expects.
func export_scene(scene_key: String) -> Dictionary:
	return {
		"overrides": get_scene(scene_key),
		"rotations": get_rotations(scene_key),
		"collapse": (_collapse.get(scene_key, {}) as Dictionary).duplicate(),
	}


## Every scene key the store has data for or has loaded.
func scene_keys() -> PackedStringArray:
	var keys: Dictionary = {}
	for d: Dictionary in [_scenes, _rotations, _collapse, _loaded]:
		for k: Variant in d:
			keys[str(k)] = true
	return PackedStringArray(keys.keys())


## Move everything stored for [param old_key] to [param new_key] (a new scene
## saved for the first time, or "Save Scene As"). Keeps old data for old_key
## only when it was a real saved scene path.
func rename_scene(old_key: String, new_key: String) -> void:
	if old_key == new_key:
		return
	var keep_old: bool = old_key.begins_with("res://")
	for d: Dictionary in [_scenes, _rotations, _collapse]:
		if d.has(old_key):
			d[new_key] = (d[old_key] as Dictionary).duplicate()
			if not keep_old:
				d.erase(old_key)
	_loaded[new_key] = true
	if not keep_old:
		_loaded.erase(old_key)


## Move stored entries from old node paths to new ones for one scene
## ([param mapping]: old path -> new path), across distances, fan rotations
## and collapse choices. Two-phase, so swaps work; entries whose old path has
## nothing stored are skipped (their destination is left alone).
## Emits [signal changed] when anything moved.
func remap_keys(scene_key: String, mapping: Dictionary) -> void:
	var moved: bool = false
	for store_dict: Dictionary in [_scenes, _rotations, _collapse]:
		if not store_dict.has(scene_key):
			continue
		var data: Dictionary = store_dict[scene_key]
		var carried: Dictionary = {}
		for old_path: Variant in mapping:
			if data.has(old_path):
				carried[mapping[old_path]] = data[old_path]
				data.erase(old_path)
		for new_path: Variant in carried:
			data[new_path] = carried[new_path]
			moved = true
	if moved:
		changed.emit()


## Rename a scene key for a moved/renamed scene file (data moves, nothing kept).
func move_scene(old_key: String, new_key: String) -> void:
	if old_key == new_key:
		return
	for d: Dictionary in [_scenes, _rotations, _collapse, _loaded]:
		if d.has(old_key):
			d[new_key] = d[old_key]
			d.erase(old_key)


## Drop everything for a scene (its file was deleted).
func forget_scene(scene_key: String) -> void:
	for d: Dictionary in [_scenes, _rotations, _collapse, _loaded]:
		d.erase(scene_key)



## Everything stored for [param path] and the nodes under it, keyed by the
## part after [param path] ("" = the node itself, "/Child" = below it):
## { "overrides": {...}, "rotations": {...}, "collapse": {...} }.
func branch_data(scene_key: String, path: String) -> Dictionary:
	var out: Dictionary = {}
	for pair: Array in [["overrides", _scenes], ["rotations", _rotations], ["collapse", _collapse]]:
		var part: Dictionary = {}
		var data: Dictionary = (pair[1] as Dictionary).get(scene_key, {})
		for k: Variant in data:
			var key: String = str(k)
			if key == path or key.begins_with(path + "/"):
				part[key.substr(path.length())] = data[k]
		out[pair[0]] = part
	return out


## Remove everything stored for [param path] and the nodes under it.
func remove_branch(scene_key: String, path: String) -> void:
	var removed: bool = false
	for store_dict: Dictionary in [_scenes, _rotations, _collapse]:
		var data: Dictionary = store_dict.get(scene_key, {})
		for k: Variant in data.keys():
			var key: String = str(k)
			if key == path or key.begins_with(path + "/"):
				data.erase(k)
				removed = true
	if removed:
		changed.emit()


## Store [param data] (from branch_data) under [param path].
func put_branch(scene_key: String, path: String, data: Dictionary) -> void:
	var put: bool = false
	for pair: Array in [["overrides", _scenes], ["rotations", _rotations], ["collapse", _collapse]]:
		var part: Dictionary = data.get(pair[0], {})
		if part.is_empty():
			continue
		var store_dict: Dictionary = pair[1]
		var target: Dictionary = store_dict.get(scene_key, {})
		for suffix: Variant in part:
			target[path + str(suffix)] = part[suffix]
			put = true
		store_dict[scene_key] = target
	if put:
		changed.emit()
