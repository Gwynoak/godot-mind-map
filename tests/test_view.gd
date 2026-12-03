extends "res://tests/test_base.gd"
## v0.2.3: the settle (float-into-place) step used for every position change.

const MapCanvas := preload("res://addons/godot_mind_map/view/map_canvas.gd")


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


## v0.8.2: link numbers shrink to fit the gap and are capped by the parent's size.
func test_link_number_px() -> void:
	var big_gap: float = MapCanvas.link_number_px(40.0, 500.0, 1.0)
	check_near(big_gap, 16.0, "long link: capped at 40% of the parent radius")
	check_near(MapCanvas.link_number_px(10.0, 500.0, 1.0), 6.0, "small parent: 6 px floor for the cap")
	check_near(MapCanvas.link_number_px(40.0, 10.0, 1.0), 6.0, "short link: shrinks to 60% of the gap")
	check_near(MapCanvas.link_number_px(40.0, -5.0, 1.0), 0.0, "overlapping circles: nothing")
	check_near(MapCanvas.link_number_px(40.0, 500.0, 2.0), 32.0, "cap scales with zoom")
