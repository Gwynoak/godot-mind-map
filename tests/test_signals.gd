extends "res://tests/test_base.gd"
## v0.7: saved signal connections in the model, filtered mapping, link geometry.
## v0.7.1: method stub helpers.

const SceneModel := preload("res://addons/godot_mind_map/core/scene_model.gd")
const LayoutEngine := preload("res://addons/godot_mind_map/core/layout_engine.gd")
const MethodStub := preload("res://addons/godot_mind_map/core/method_stub.gd")


func _add(parent: Node, node_name: String, owner_node: Node) -> Node:
	var n := Node.new()
	n.name = node_name
	parent.add_child(n)
	n.owner = owner_node
	return n


## Root -> A -> A1, Root -> B, Root -> Inst(instance) -> Inner
func _scene() -> Node:
	var root := Node.new()
	root.name = "Root"
	var a: Node = _add(root, "A", root)
	_add(a, "A1", root)
	_add(root, "B", root)
	var inst: Node = _add(root, "Inst", root)
	inst.scene_file_path = "res://samples/small.tscn"
	_add(inst, "Inner", inst)
	root.set_editable_instance(inst, true)
	return root


func _connect(from: Node, sig: StringName, to: Node, method: StringName, persist: bool = true) -> void:
	from.connect(sig, Callable(to, method), CONNECT_PERSIST if persist else 0)


func test_collects_saved_connections_only() -> void:
	var root: Node = _scene()
	var outsider := Node.new()
	_connect(root.get_node("A/A1"), &"renamed", root.get_node("B"), &"get_name")
	_connect(root.get_node("B"), &"ready", root, &"get_name")
	_connect(root.get_node("B"), &"tree_entered", root.get_node("A"), &"get_name", false)
	_connect(root.get_node("A"), &"ready", outsider, &"get_name")
	_connect(root.get_node("Inst/Inner"), &"ready", root.get_node("Inst"), &"get_name")
	var m := SceneModel.new()
	m.build(root)
	check(m.connections.size() == 3, "persistent, in-scene only (got %d)" % m.connections.size())
	var found: bool = false
	for c: Dictionary in m.connections:
		if c["signal"] == "renamed":
			found = c["from"] == m.index_of(root.get_node("A/A1")) and c["to"] == m.index_of(root.get_node("B")) \
					and c["method"] == "get_name" and c["owned"] == true and c["from_name"] == "A1"
	check(found, "A1.renamed → B.get_name() recorded with indices and names")
	for c: Dictionary in m.connections:
		if c["signal"] == "renamed":
			check(c["from_id"] == root.get_node("A/A1").get_instance_id() and c["to_id"] == root.get_node("B").get_instance_id(),
					"instance ids recorded")
			check((int(c["flags"]) & CONNECT_PERSIST) != 0, "flags recorded")
	for c: Dictionary in m.connections:
		if c["from_name"] == "Inner":
			check(c["owned"] == false, "connection inside an instance is not owned")
	check(m.collect_connections().hash() == m.connections_at_build, "hash stable without changes")
	_connect(root.get_node("A"), &"ready", root.get_node("B"), &"get_name")
	check(m.collect_connections().hash() != m.connections_at_build, "hash changes when one is added")
	outsider.free()
	root.free()


func test_filtered_rolls_up_into_collapsed() -> void:
	var root: Node = _scene()
	_connect(root.get_node("A/A1"), &"renamed", root.get_node("B"), &"get_name")
	_connect(root.get_node("A/A1"), &"ready", root.get_node("A"), &"get_name")
	var full := SceneModel.new()
	full.build(root)
	var a_full: int = full.index_of(root.get_node("A"))
	var shown := SceneModel.new()
	shown.build_filtered(full, {a_full: true})
	var a: int = shown.index_of(root.get_node("A"))
	var b: int = shown.index_of(root.get_node("B"))
	check(shown.connections.size() == 2, "both kept")
	var to_b: Dictionary = {}
	var self_link: Dictionary = {}
	for c: Dictionary in shown.connections:
		if c["to"] == b:
			to_b = c
		else:
			self_link = c
	check(not to_b.is_empty() and to_b["from"] == a and to_b["hidden"] == true, "A1 end moved to collapsed A")
	check(not self_link.is_empty() and self_link["from"] == a and self_link["to"] == a, "A1 → A becomes A → A")
	var open_model := SceneModel.new()
	open_model.build_filtered(full, {})
	for c: Dictionary in open_model.connections:
		check(c["hidden"] == false, "nothing rolled up when expanded")
	root.free()


func test_link_curve_geometry() -> void:
	var pts: PackedVector2Array = LayoutEngine.link_curve(Vector2(0, 0), Vector2(200, 0), 20.0, 30.0)
	check(pts.size() >= 2, "has points")
	check(pts[0].distance_to(Vector2(0, 0)) >= 20.0, "starts outside the source circle")
	check(pts[pts.size() - 1].distance_to(Vector2(200, 0)) >= 30.0, "ends outside the target circle")
	var mid: Vector2 = pts[pts.size() >> 1]
	check(mid.y < -5.0, "bows counter-clockwise of a→b (up on screen for left-to-right)")
	var back: PackedVector2Array = LayoutEngine.link_curve(Vector2(200, 0), Vector2(0, 0), 30.0, 20.0)
	check(back[back.size() >> 1].y > 5.0, "b→a bows the other way")
	check(LayoutEngine.link_curve(Vector2.ZERO, Vector2(10, 0), 8.0, 8.0).is_empty(), "overlapping circles: no link")


func test_self_loop_and_hit_distance() -> void:
	var loop: PackedVector2Array = LayoutEngine.self_loop(Vector2(100, 100), 20.0)
	check(loop.size() >= 4, "loop has points")
	var outside: bool = true
	for p: Vector2 in loop:
		if p.distance_to(Vector2(100, 100)) < 20.0:
			outside = false
	check(outside, "loop stays outside the node")
	var line := PackedVector2Array([Vector2(0, 0), Vector2(100, 0)])
	check(is_equal_approx(LayoutEngine.distance_to_polyline(Vector2(50, 7), line), 7.0), "distance to segment")
	check(is_equal_approx(LayoutEngine.distance_to_polyline(Vector2(110, 0), line), 10.0), "distance past the end")


func test_default_method_names() -> void:
	var t: String = "_on_{node_name}_{signal_name}"
	check(MethodStub.default_method_name(t, "Pause", "pressed") == "_on_pause_pressed", "snake-cased node name")
	check(MethodStub.default_method_name(t, "HealthBar", "value_changed") == "_on_health_bar_value_changed", "PascalCase → snake")
	check(MethodStub.default_method_name(t, "Enemy 2", "hit") == "_on_enemy_2_hit", "space becomes _")
	check(MethodStub.default_method_name("_on_{signal_name}", "Player", "ready") == "_on_ready", "self template")
	check(MethodStub.default_method_name("{nodeName}_{signal_name}", "health_bar", "x") == "healthBar_x", "camelCase variant")


func test_params_text() -> void:
	var args: Array = [
		{"name": "viewport", "type": TYPE_OBJECT, "class_name": "Node"},
		{"name": "event", "type": TYPE_OBJECT, "class_name": "InputEvent"},
		{"name": "shape_idx", "type": TYPE_INT, "class_name": ""},
		{"name": "", "type": TYPE_NIL, "class_name": ""},
		{"name": "thing", "type": TYPE_OBJECT, "class_name": ""},
	]
	var text: String = MethodStub.params_text(args)
	check(text == "viewport: Node, event: InputEvent, shape_idx: int, arg3: Variant, thing: Object", text)
	check(MethodStub.params_text([]) == "", "no args")


func test_indent_and_function_lookup() -> void:
	check(MethodStub.indent_of("extends Node\n\nfunc a() -> void:\n\tpass\n") == "\t", "tabs")
	check(MethodStub.indent_of("extends Node\nfunc a():\n    pass\n") == "    ", "four spaces")
	check(MethodStub.indent_of("extends Node\n") == "\t", "default tab")
	var src: String = "extends Node\n\nfunc _on_x() -> void:\n\tpass\n\nstatic func helper(a: int) -> int:\n\treturn a\n"
	check(MethodStub.has_function(src, "_on_x"), "finds func")
	check(MethodStub.has_function(src, "helper"), "finds static func")
	check(not MethodStub.has_function(src, "_on"), "no partial match")
	check(not MethodStub.has_function("# func ghost():", "ghost"), "ignores comments")


func test_stub_suffix() -> void:
	var src: String = "extends Node\n"
	var out: String = src + MethodStub.stub_suffix(src, "_on_a_b", "x: int")
	check(out == "extends Node\n\n\nfunc _on_a_b(x: int) -> void:\n\tpass # Replace with function body.\n", out)
	var src2: String = "extends Node\n\n\n"
	var out2: String = src2 + MethodStub.stub_suffix(src2, "f", "")
	check(out2 == "extends Node\n\n\nfunc f() -> void:\n\tpass # Replace with function body.\n", "no extra blank lines")
	var src3: String = "extends Node"
	check((src3 + MethodStub.stub_suffix(src3, "f", "")).begins_with("extends Node\n\n\nfunc f()"), "no trailing newline")
	check(MethodStub.stub_suffix("", "f", "") == "func f() -> void:\n\tpass # Replace with function body.\n", "empty script")


## v0.7.4: default path for a new script.
func test_default_script_path() -> void:
	check(MethodStub.default_script_path("res://samples/small.tscn", "HealthBar") == "res://samples/health_bar.gd", "next to the scene")
	check(MethodStub.default_script_path("res://main.tscn", "Player") == "res://player.gd", "scene in the project root")
	check(MethodStub.default_script_path("", "Enemy 2") == "res://enemy_2.gd", "unsaved scene → res://")


## v0.8.4: label text and readable options for the connection table.
func test_connection_label_text() -> void:
	check(MethodStub.connection_text("pressed", "_on_pause_pressed") == "pressed → _on_pause_pressed()", "label text")
	check(MethodStub.flags_text(0) == "—", "no options")
	check(MethodStub.flags_text(Object.CONNECT_PERSIST) == "—", "persist isn't shown")
	check(MethodStub.flags_text(Object.CONNECT_DEFERRED | Object.CONNECT_ONE_SHOT | Object.CONNECT_PERSIST)
			== "Deferred, One Shot", "deferred + one shot")
