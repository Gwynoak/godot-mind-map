extends RefCounted
## Base for test suites: methods named test_* are run by run_tests.gd.

var errors := PackedStringArray()


func check(condition: bool, message: String) -> void:
	if not condition:
		errors.append(message)


func check_near(actual: float, expected: float, message: String, tolerance: float = 0.001) -> void:
	if absf(actual - expected) > tolerance:
		errors.append("%s (expected %f, got %f)" % [message, expected, actual])
