extends RefCounted
class_name TestCase

var failures: Array[String] = []
var assert_count := 0
## Nodes a test builds by hand (an Ability, a Wizard, a whole Main) are not in
## the scene tree, so nothing frees them when the test object dies and Godot
## reports them as leaked at exit. Register them here; the runner calls
## cleanup() after the last test of this file.
var _tracked: Array[Node] = []

## Returns the node as a Variant so `var x: Ability = track(Ability.new())` keeps
## working with the node's own members.
func track(node: Node) -> Variant:
	_tracked.append(node)
	return node

func cleanup() -> void:
	for node in _tracked:
		if is_instance_valid(node):
			node.free()
	_tracked.clear()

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
