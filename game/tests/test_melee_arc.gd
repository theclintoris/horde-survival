extends TestCase

func _enemy(enemy_name: String, at: Vector3) -> Enemy:
	var foe := Enemy.new()
	foe.name = enemy_name
	foe.position = at
	return foe

# 110 degrees of arc means a 55 degree half-angle; 54 and 56 sit either side
# without landing on the boundary where float error would decide the result.
func _at_angle(degrees: float, distance: float) -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(degrees)) * distance

func test_hits_only_the_front_arc() -> void:
	var front := _enemy("front", Vector3(0, 0, -2.0))
	var back := _enemy("back", Vector3(0, 0, 2.0))
	var far := _enemy("far", Vector3(0, 0, -2.7))
	var found := MeleeArc.hits(Vector3.ZERO, Vector3.FORWARD, 2.6, 110.0, [front, back, far])
	assert_eq(found.size(), 1, "one target")
	assert_eq(found[0].name, "front", "the one in front")
	front.free()
	back.free()
	far.free()

func test_enemy_directly_behind_is_not_hit() -> void:
	var behind := _enemy("behind", Vector3(0, 0, 2.0))
	var found := MeleeArc.hits(Vector3.ZERO, Vector3.FORWARD, 2.6, 110.0, [behind])
	assert_eq(found.size(), 0, "nothing behind the caster")
	behind.free()

func test_beyond_reach_is_not_hit() -> void:
	var in_reach := _enemy("in_reach", Vector3(0, 0, -2.5))
	var beyond := _enemy("beyond", Vector3(0, 0, -2.7))
	var found := MeleeArc.hits(Vector3.ZERO, Vector3.FORWARD, 2.6, 110.0, [in_reach, beyond])
	assert_eq(found.size(), 1, "only the one inside reach")
	assert_eq(found[0].name, "in_reach", "reach excludes 2.7 m")
	in_reach.free()
	beyond.free()

func test_arc_edge_is_inside_at_54_and_outside_at_56() -> void:
	var inside := _enemy("inside", _at_angle(54.0, 2.0))
	var outside := _enemy("outside", _at_angle(56.0, 2.0))
	var found := MeleeArc.hits(Vector3.ZERO, Vector3.FORWARD, 2.6, 110.0, [inside, outside])
	assert_eq(found.size(), 1, "one of the two edge targets")
	assert_eq(found[0].name, "inside", "54 degrees is inside the 55 degree half-angle")
	inside.free()
	outside.free()

func test_empty_list_returns_empty() -> void:
	var found := MeleeArc.hits(Vector3.ZERO, Vector3.FORWARD, 2.6, 110.0, [])
	assert_eq(found.size(), 0, "no enemies in, none out")
