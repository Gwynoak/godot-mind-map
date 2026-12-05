extends "res://tests/test_base.gd"
## v0.2.3: the settle (float-into-place) step used for every position change.

const MapCanvas := preload("res://addons/godot_mind_map/view/map_canvas.gd")
const MapStyle := preload("res://addons/godot_mind_map/view/map_style.gd")


func test_settle_moves_partway_without_overshoot() -> void:
	var from := Vector2(0.0, 0.0)
	var to := Vector2(100.0, 0.0)
	var step: Vector2 = MapCanvas.settle(from, to, MapCanvas.SETTLE_RATE, 1.0 / 60.0)
	check(step.x > 0.0 and step.x < 100.0, "one frame moves partway (got %f)" % step.x)
	var big: Vector2 = MapCanvas.settle(from, to, MapCanvas.SETTLE_RATE, 10.0)
	check(big.x <= 100.0 and big.x > 99.9, "a huge step lands on the target without overshoot")


func test_settle_is_quick_and_frame_rate_independent() -> void:
	var to := Vector2(200.0, -50.0)
	var at60 := Vector2.ZERO
	for _f: int in 15:
		at60 = MapCanvas.settle(at60, to, MapCanvas.SETTLE_RATE, 1.0 / 60.0)
	var at30 := Vector2.ZERO
	for _f: int in 8:
		at30 = MapCanvas.settle(at30, to, MapCanvas.SETTLE_RATE, 1.0 / 30.0)
	# After a quarter second most of the way is covered, at either frame rate.
	check(at60.distance_to(to) < to.length() * 0.05, "within 5% after 0.25 s at 60 fps")
	check(absf(at60.distance_to(to) - at30.distance_to(to)) < to.length() * 0.03,
			"30 fps and 60 fps end up in nearly the same place")


func test_focus_offset_centres_the_box() -> void:
	var view := Vector2(800.0, 600.0)
	var box := Rect2(Vector2(100.0, 50.0), Vector2(40.0, 20.0))
	var zoom: float = 2.0
	var off: Vector2 = MapCanvas.focus_offset(view, zoom, box)
	# screen = offset + world * zoom; the box centre must land on the view centre.
	var centre_on_screen: Vector2 = off + box.get_center() * zoom
	check(centre_on_screen.is_equal_approx(view * 0.5), "box centre lands mid-view (got %s)" % centre_on_screen)


## v0.8.2: Focus Selected zooms in to fill part of the view, never out, capped.
func test_focus_zoom() -> void:
	var view := Vector2(800.0, 600.0)
	var small := Rect2(Vector2.ZERO, Vector2(30.0, 30.0))
	var z: float = MapCanvas.focus_zoom(view, 0.1, small, 0.45, 8.0)
	check_near(z, 8.0, "small box: zooms in (would be 9), capped at max 8")
	var mid := Rect2(Vector2.ZERO, Vector2(200.0, 100.0))
	check_near(MapCanvas.focus_zoom(view, 0.5, mid, 0.45, 8.0), 1.8, "tighter side decides (800*0.45/200)")
	check_near(MapCanvas.focus_zoom(view, 3.0, mid, 0.45, 8.0), 3.0, "never zooms out from a closer view")


## v0.8.3: link numbers scale with the link (gap vs auto gap), capped by the parent.
func test_link_number_px() -> void:
	check_near(MapCanvas.link_number_px(40.0, 200.0, 200.0, 1.0), 16.0, "auto length: full size = 40% of the parent radius")
	check_near(MapCanvas.link_number_px(40.0, 400.0, 200.0, 1.0), 16.0, "longer than auto: still capped")
	check_near(MapCanvas.link_number_px(40.0, 100.0, 200.0, 1.0), 8.0, "half the length: half the size")
	check_near(MapCanvas.link_number_px(10.0, 200.0, 200.0, 1.0), 6.0, "small parent: 6 px floor for the full size")
	check_near(MapCanvas.link_number_px(40.0, 5.0, 10.0, 1.0), 3.0, "never more than 60% of the gap")
	check_near(MapCanvas.link_number_px(40.0, -5.0, 200.0, 1.0), 0.0, "overlapping circles: nothing")
	check_near(MapCanvas.link_number_px(40.0, 200.0, 200.0, 2.0), 32.0, "scales with zoom")


## v0.8.3: Focus glide eases in and out and takes longer for longer trips.
func test_focus_glide_timing() -> void:
	check_near(MapCanvas.ease_in_out(0.0), 0.0, "starts at 0")
	check_near(MapCanvas.ease_in_out(1.0), 1.0, "ends at 1")
	check_near(MapCanvas.ease_in_out(0.5), 0.5, "symmetric")
	check(MapCanvas.ease_in_out(0.1) < 0.02, "gentle start")
	var short: float = MapCanvas.focus_duration(50.0, 1.0)
	var long: float = MapCanvas.focus_duration(5000.0, 1.0)
	check(long > short, "longer trip, longer glide (%f vs %f)" % [long, short])
	check(MapCanvas.focus_duration(1.0e7, 1000.0) <= 1.2 + 0.0001, "capped at the max time")
	check(MapCanvas.focus_duration(0.0, 1.0) >= 0.35 - 0.0001, "at least the min time")


## v0.8.4: when an arrow shows its name, a "…" button, or nothing.
func test_label_mode() -> void:
	var pts := PackedVector2Array([Vector2.ZERO, Vector2(30.0, 40.0), Vector2(30.0, 100.0)])
	check_near(MapCanvas.polyline_length(pts), 110.0, "polyline length")
	check(MapCanvas.label_mode(50.0, 20.0, 1) == MapCanvas.LabelMode.NONE, "too short on screen: nothing")
	check(MapCanvas.label_mode(50.0, 100.0, 1) == MapCanvas.LabelMode.TEXT, "fits in 80%: text")
	check(MapCanvas.label_mode(90.0, 100.0, 1) == MapCanvas.LabelMode.MORE, "doesn't fit: …")
	check(MapCanvas.label_mode(10.0, 400.0, 2) == MapCanvas.LabelMode.MORE, "several connections: …")


## v0.8.4: the ↻ cursor image is drawn (opaque arc and head, clear centre).
func test_rotate_cursor_image() -> void:
	var img: Image = MapStyle.rotate_cursor_image(24)
	check(img.get_width() == 24 and img.get_height() == 24, "24 px square")
	check(img.get_pixel(12, 12).a == 0.0, "centre is clear")
	var opaque: int = 0
	for y: int in 24:
		for x: int in 24:
			if img.get_pixel(x, y).a > 0.0:
				opaque += 1
	check(opaque > 60 and opaque < 400, "a ring-sized amount of pixels drawn (%d)" % opaque)


## v0.9: detail tiers and label sizes by zoom.
func test_semantic_zoom_tiers() -> void:
	check(MapCanvas.detail_tier(3.0) == MapCanvas.Detail.DOT, "tiny: dot")
	check(MapCanvas.detail_tier(8.0) == MapCanvas.Detail.ICON, "small: icon")
	check(MapCanvas.detail_tier(20.0) == MapCanvas.Detail.FULL, "big: full")
	check_near(MapCanvas.label_px(40.0, 1.0, false), 16.8, "normal label size (40 * 0.42)")
	check_near(MapCanvas.label_px(10.0, 0.5, false), 0.0, "small and far: no label")
	check_near(MapCanvas.label_px(10.0, 0.5, true), 10.0, "landmark keeps the readable floor")
	check_near(MapCanvas.label_px(40.0, 2.0, true), 33.6, "landmark grows with zoom like others")


## v0.9: branch sizes (for label priority) include hidden nodes.
func test_subtree_sizes() -> void:
	# 0 -> 1 -> [2, 3], 0 -> 4 (collapsed, hides 5)
	var sizes: PackedInt32Array = MapCanvas.subtree_sizes(PackedInt32Array([-1, 0, 1, 1, 0]),
			PackedInt32Array([0, 0, 0, 0, 5]))
	check(sizes == PackedInt32Array([10, 3, 1, 1, 6]), "sizes (got %s)" % str(sizes))


## v0.9: labels never overlap; the most important wins.
func test_place_labels() -> void:
	var rects: Array[Rect2] = [
		Rect2(0, 0, 100, 12),     # 0: overlaps 1
		Rect2(50, 5, 100, 12),    # 1: most important
		Rect2(300, 0, 40, 12),    # 2: alone
		Rect2(140, 0, 30, 12),    # 3: overlaps 1 only
	]
	var kept: PackedByteArray = MapCanvas.place_labels(rects, PackedInt32Array([1, 0, 2, 3]), 96.0)
	check(kept == PackedByteArray([0, 1, 1, 0]), "important kept, overlapping dropped (got %s)" % str(kept))
	kept = MapCanvas.place_labels(rects, PackedInt32Array([0, 3, 1, 2]), 96.0)
	check(kept == PackedByteArray([1, 1, 0, 1]), "order decides (got %s)" % str(kept))


## v0.9.1: arrow-key targets in the tree.
func test_nav_target() -> void:
	# 0 -> [1, 2, 3], 1 -> [4, 5]
	var parents := PackedInt32Array([-1, 0, 0, 0, 1, 1])
	var children: Array = [PackedInt32Array([1, 2, 3]), PackedInt32Array([4, 5]), PackedInt32Array(),
			PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
	check(MapCanvas.nav_target(parents, children, 4, MapCanvas.Nav.UP) == 1, "up = parent")
	check(MapCanvas.nav_target(parents, children, 0, MapCanvas.Nav.UP) == -1, "root has no parent")
	check(MapCanvas.nav_target(parents, children, 1, MapCanvas.Nav.DOWN) == 4, "down = first child")
	check(MapCanvas.nav_target(parents, children, 1, MapCanvas.Nav.DOWN, 5) == 5, "down = remembered child")
	check(MapCanvas.nav_target(parents, children, 1, MapCanvas.Nav.DOWN, 3) == 4, "remembered must be a child")
	check(MapCanvas.nav_target(parents, children, 2, MapCanvas.Nav.DOWN) == -1, "leaf: nowhere")
	check(MapCanvas.nav_target(parents, children, 2, MapCanvas.Nav.RIGHT) == 3, "right = next sibling")
	check(MapCanvas.nav_target(parents, children, 3, MapCanvas.Nav.RIGHT) == 1, "wraps round")
	check(MapCanvas.nav_target(parents, children, 1, MapCanvas.Nav.LEFT) == 3, "left wraps too")
	check(MapCanvas.nav_target(parents, children, 0, MapCanvas.Nav.LEFT) == -1, "root has no siblings")
