extends RefCounted
class_name TestCase

var failures: Array[String] = []
var assert_count := 0

func assert_eq(actual: Variant, expected: Variant, msg: String = "") -> void:
	assert_count += 1
	if actual != expected:
		failures.append("%s expected %s got %s" % [msg, str(expected), str(actual)])

func assert_true(condition: bool, msg: String = "") -> void:
	assert_count += 1
	if not condition:
		failures.append("%s expected true" % msg)

func assert_almost_eq(actual: float, expected: float, eps: float = 0.001, msg: String = "") -> void:
	assert_count += 1
	if absf(actual - expected) > eps:
		failures.append("%s expected %.4f got %.4f" % [msg, expected, actual])
