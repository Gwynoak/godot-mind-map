@tool
extends RefCounted
## Saves and loads a scene's map layout in a "sidecar" JSON file:
##   res://.mindmap/<scene path>.json  (e.g. res://.mindmap/levels/level_1.tscn.json)
## Godot doesn't import or show dot-folders, but git keeps them.
##
## Contents (all keyed by node path relative to the scene root, "." = root):
##   format     : file format version
##   scene_uid  : the scene's uid:// text (for future rename detection)
##   nodes      : { path: { "angle": degrees, "distance": px } }   manual placement
##   fans       : { path: degrees }                                fan rotations
##   collapsed  : { path: true/false }                             collapse choices
##   view       : { "x": px, "y": px, "zoom": z }                  pan + zoom
##
## Output is stable for git: keys sorted, numbers rounded, LF line endings,
## trailing newline. The pure to_json/from_json helpers are unit-tested.

const DIR: String = "res://.mindmap/"
const FORMAT: int = 1
const ANGLE_STEP: float = 0.1
const DISTANCE_STEP: float = 1.0
const ZOOM_STEP: float = 0.001


## Sidecar path for a scene file path.
static func path_for(scene_path: String) -> String:
	return DIR + scene_path.trim_prefix("res://") + ".json"


## True when there is something worth a file (view alone isn't).
static func has_content(raw: Dictionary) -> bool:
	for key: String in ["overrides", "rotations", "collapse"]:
		var part: Dictionary = raw.get(key, {})
		if not part.is_empty():
			return true
	return false


## Build the JSON text. [param raw] holds "overrides" (path -> Vector2(rad,
## px)), "rotations" (path -> rad) and "collapse" (path -> bool), as kept by
## LayoutStore. [param view] holds "offset" (Vector2) and "zoom" (float).
static func to_json(raw: Dictionary, view: Dictionary, scene_uid: String) -> String:
	var nodes: Dictionary = {}
	var overrides: Dictionary = raw.get("overrides", {})
	for path: String in overrides:
		var v: Vector2 = overrides[path]
		nodes[path] = {
			"angle": snappedf(rad_to_deg(v.x), ANGLE_STEP),
			"distance": snappedf(v.y, DISTANCE_STEP),
		}
	var fans: Dictionary = {}
	var rotations: Dictionary = raw.get("rotations", {})
	for path: String in rotations:
		fans[path] = snappedf(rad_to_deg(float(rotations[path])), ANGLE_STEP)
	var collapsed: Dictionary = {}
	var collapse: Dictionary = raw.get("collapse", {})
	for path: String in collapse:
		collapsed[path] = bool(collapse[path])
	var data: Dictionary = {
		"format": FORMAT,
		"scene_uid": scene_uid,
		"nodes": nodes,
		"fans": fans,
		"collapsed": collapsed,
	}
	if view.has("offset"):
		var offset: Vector2 = view["offset"]
		data["view"] = {
			"x": snappedf(offset.x, DISTANCE_STEP),
			"y": snappedf(offset.y, DISTANCE_STEP),
			"zoom": snappedf(float(view.get("zoom", 1.0)), ZOOM_STEP),
		}
	return JSON.stringify(data, "\t", true) + "\n"


## Parse sidecar text back into LayoutStore form plus the view:
## { "overrides": {path: Vector2}, "rotations": {path: rad},
##   "collapse": {path: bool}, "view": {"offset": Vector2, "zoom": float} }.
## Returns an empty Dictionary for missing or broken text.
static func from_json(text: String) -> Dictionary:
	if text.strip_edges().is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var data: Dictionary = parsed
	var out: Dictionary = {"overrides": {}, "rotations": {}, "collapse": {}, "view": {}}
	var overrides: Dictionary = out["overrides"]
	var nodes: Variant = data.get("nodes", {})
	if typeof(nodes) == TYPE_DICTIONARY:
		var node_map: Dictionary = nodes
		for path: Variant in node_map:
			var entry: Variant = node_map[path]
			if typeof(entry) == TYPE_DICTIONARY:
				var e: Dictionary = entry
				overrides[str(path)] = Vector2(deg_to_rad(float(e.get("angle", 0.0))),
						float(e.get("distance", 0.0)))
	var rotations: Dictionary = out["rotations"]
	var fans: Variant = data.get("fans", {})
	if typeof(fans) == TYPE_DICTIONARY:
		var fan_map: Dictionary = fans
		for path: Variant in fan_map:
			rotations[str(path)] = deg_to_rad(float(fan_map[path]))
	var collapse: Dictionary = out["collapse"]
	var collapsed: Variant = data.get("collapsed", {})
	if typeof(collapsed) == TYPE_DICTIONARY:
		var col_map: Dictionary = collapsed
		for path: Variant in col_map:
			collapse[str(path)] = bool(col_map[path])
	var view: Variant = data.get("view", {})
	if typeof(view) == TYPE_DICTIONARY:
		var vmap: Dictionary = view
		if vmap.has("x") and vmap.has("y"):
			out["view"] = {
				"offset": Vector2(float(vmap["x"]), float(vmap["y"])),
				"zoom": float(vmap.get("zoom", 1.0)),
			}
	return out


## Read the sidecar for [param scene_path] ("" when there is none).
static func load_text(scene_path: String) -> String:
	var path: String = path_for(scene_path)
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path)


## Write [param text] for [param scene_path], only if it differs from what's
## on disk. Returns OK, or an error code.
static func save_text(scene_path: String, text: String) -> Error:
	var path: String = path_for(scene_path)
	if FileAccess.file_exists(path) and FileAccess.get_file_as_string(path) == text:
		return OK
	var err: Error = DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if err != OK and err != ERR_ALREADY_EXISTS:
		return err
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(text)
	file.close()
	return OK


## Delete the sidecar for [param scene_path] if it exists.
static func remove(scene_path: String) -> void:
	var path: String = path_for(scene_path)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


## The scene's uid:// text, or "" when it has none yet.
static func scene_uid_text(scene_path: String) -> String:
	var id: int = ResourceLoader.get_resource_uid(scene_path)
	if id == ResourceUID.INVALID_ID:
		return ""
	return ResourceUID.id_to_text(id)


## Move the sidecar when its scene file moves/renames. Returns OK when there
## was nothing to move.
static func move(old_scene_path: String, new_scene_path: String) -> Error:
	var old_path: String = path_for(old_scene_path)
	if not FileAccess.file_exists(old_path):
		return OK
	var new_path: String = path_for(new_scene_path)
	var err: Error = DirAccess.make_dir_recursive_absolute(new_path.get_base_dir())
	if err != OK and err != ERR_ALREADY_EXISTS:
		return err
	return DirAccess.rename_absolute(old_path, new_path)


## True for scene file paths (the files that can have a sidecar).
static func is_scene_file(path: String) -> bool:
	return path.ends_with(".tscn") or path.ends_with(".scn")


## Move a whole folder of sidecars when a project folder moves/renames.
static func move_folder(old_folder: String, new_folder: String) -> Error:
	var old_dir: String = (DIR + old_folder.trim_prefix("res://")).trim_suffix("/")
	var new_dir: String = (DIR + new_folder.trim_prefix("res://")).trim_suffix("/")
	if not DirAccess.dir_exists_absolute(old_dir):
		return OK
	var err: Error = DirAccess.make_dir_recursive_absolute(new_dir.get_base_dir())
	if err != OK and err != ERR_ALREADY_EXISTS:
		return err
	return DirAccess.rename_absolute(old_dir, new_dir)
