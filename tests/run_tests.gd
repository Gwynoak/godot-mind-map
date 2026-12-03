extends SceneTree
## Headless test runner. From the repo folder:
##   godot --headless --path . --script res://tests/run_tests.gd
## Exit code 0 = all passed, 1 = failures.

const SUITES: Array[String] = [
	"res://tests/test_layout.gd",
	"res://tests/test_scene_model.gd",
	"res://tests/test_drag.gd",
	"res://tests/test_zones.gd",
	"res://tests/test_view.gd",
	"res://tests/test_collapse.gd",
	"res://tests/test_selection.gd",
	"res://tests/test_sidecar.gd",
	"res://tests/test_reparent.gd",
	"res://tests/test_structure.gd",
	"res://tests/test_signals.gd",
	"res://tests/test_group.gd",
]


func _init() -> void:
	var total: int = 0
	var failed: int = 0
	for path: String in SUITES:
		var script: GDScript = load(path)
		if script == null:
			print("FAIL  could not load %s" % path)
			failed += 1
			continue
		for method: Dictionary in script.get_script_method_list():
			var method_name: String = method["name"]
			if not method_name.begins_with("test_"):
				continue
			total += 1
			var suite: Object = script.new()
			suite.call(method_name)
			var errs: PackedStringArray = suite.get("errors")
			if errs.is_empty():
				print("ok    %s :: %s" % [path.get_file(), method_name])
			else:
				failed += 1
				print("FAIL  %s :: %s" % [path.get_file(), method_name])
				for e: String in errs:
					print("        - " + e)
	print("")
	print("%d tests, %d passed, %d failed" % [total, total - failed, failed])
	quit(1 if failed > 0 else 0)
