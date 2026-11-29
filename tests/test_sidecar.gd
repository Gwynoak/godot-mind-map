extends "res://tests/test_base.gd"
## v0.5: sidecar JSON (pure parts) and the store's import/export/rename.
## No files are written by these tests.

const SidecarStore := preload("res://addons/godot_mind_map/core/sidecar_store.gd")
const LayoutStore := preload("res://addons/godot_mind_map/core/layout_store.gd")


func _raw() -> Dictionary:
	return {
		"overrides": {"Player": Vector2(deg_to_rad(33.333), 140.4), "Enemies/Enemy1": Vector2(0.0, 80.0)},
		"rotations": {".": deg_to_rad(90.04)},
		"collapse": {"Spawner": true, "UI": false},
	}


func test_path_for() -> void:
	check(SidecarStore.path_for("res://samples/small.tscn") == "res://.mindmap/samples/small.tscn.json",
			"sidecar path mirrors the scene path")


func test_has_content() -> void:
	check(not SidecarStore.has_content({"overrides": {}, "rotations": {}, "collapse": {}}), "empty = no file")
	check(SidecarStore.has_content(_raw()), "data = file")


func test_round_trip_with_rounding() -> void:
	var view: Dictionary = {"offset": Vector2(120.4, -33.6), "zoom": 0.87654}
	var text: String = SidecarStore.to_json(_raw(), view, "uid://abc")
	var back: Dictionary = SidecarStore.from_json(text)
	var ov: Dictionary = back["overrides"]
	var player: Vector2 = ov["Player"]
	check_near(rad_to_deg(player.x), 33.3, "angle rounded to 0.1 degree", 0.001)
	check_near(player.y, 140.0, "distance rounded to 1 px", 0.001)
	var rot: Dictionary = back["rotations"]
	check_near(rad_to_deg(float(rot["."])), 90.0, "fan rotation rounded", 0.001)
	var col: Dictionary = back["collapse"]
	check(col["Spawner"] == true and col["UI"] == false, "collapse choices kept")
	var v: Dictionary = back["view"]
	check((v["offset"] as Vector2).is_equal_approx(Vector2(120.0, -34.0)), "view offset rounded")
	check_near(float(v["zoom"]), 0.877, "zoom rounded", 0.0001)
	check(text.ends_with("\n") and not text.contains("\r"), "LF endings with a trailing newline")


func test_output_is_stable_for_git() -> void:
	var a: Dictionary = _raw()
	var b: Dictionary = {
		"collapse": {"UI": false, "Spawner": true},
		"rotations": {".": deg_to_rad(90.04)},
		"overrides": {"Enemies/Enemy1": Vector2(0.0, 80.0), "Player": Vector2(deg_to_rad(33.333), 140.4)},
	}
	var view: Dictionary = {"offset": Vector2(1, 2), "zoom": 1.0}
	check(SidecarStore.to_json(a, view, "u") == SidecarStore.to_json(b, view, "u"),
			"same data in a different order gives identical text")


func test_broken_or_empty_text() -> void:
	check(SidecarStore.from_json("").is_empty(), "empty text")
	check(SidecarStore.from_json("{not json").is_empty(), "broken JSON")
	check(SidecarStore.from_json("[1, 2]").is_empty(), "wrong shape")
	var partial: Dictionary = SidecarStore.from_json('{"nodes": {"A": {"distance": 50}}}')
	var ov: Dictionary = partial["overrides"]
	check((ov["A"] as Vector2).is_equal_approx(Vector2(0.0, 50.0)), "missing fields default sensibly")


func test_store_import_export() -> void:
	var store := LayoutStore.new()
	check(not store.is_loaded("res://a.tscn"), "not loaded at first")
	var back: Dictionary = SidecarStore.from_json(SidecarStore.to_json(_raw(), {}, ""))
	store.import_scene("res://a.tscn", back)
	check(store.is_loaded("res://a.tscn"), "loaded after import")
	var out: Dictionary = store.export_scene("res://a.tscn")
	check((out["overrides"] as Dictionary).has("Player"), "overrides exported")
	check((out["collapse"] as Dictionary).has("Spawner"), "collapse exported")
	check(store.scene_keys().has("res://a.tscn"), "scene key listed")


func test_store_rename_for_first_save() -> void:
	var store := LayoutStore.new()
	store.set_collapsed("unsaved:42", "A", true)
	store.rename_scene("unsaved:42", "res://new.tscn")
	check(store.get_collapsed("res://new.tscn", "A") == true, "data moved to the new path")
	check(typeof(store.get_collapsed("unsaved:42", "A")) == TYPE_NIL, "unsaved key cleared")
	check(store.is_loaded("res://new.tscn"), "new path counts as loaded")
	store.rename_scene("res://new.tscn", "res://copy.tscn")
	check(store.get_collapsed("res://new.tscn", "A") == true, "Save As keeps the original scene's data")
	check(store.get_collapsed("res://copy.tscn", "A") == true, "and copies it to the new path")
