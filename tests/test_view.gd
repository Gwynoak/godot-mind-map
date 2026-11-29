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
