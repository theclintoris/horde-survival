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
	var raised := _enemy("raised", Vector3(0, 1.0, -2.0))
	var back := _enemy("back", Vector3(0, 0, 2.0))
	var far := _enemy("far", Vector3(0, 0, -2.7))
	var found := MeleeArc.hits(Vector3.ZERO, Vector3.FORWARD, 2.6, 110.0, [front, raised, back, far])
	assert_eq(found.size(), 2, "front and raised targets")
	assert_eq(found[0].name, "front", "the one in front")
	assert_eq(found[1].name, "raised", "height is flattened away")
	var ability: Ability = track(Ability.new())
	ability.definition = AbilityDef.new()
	assert_eq(ability.emitter_kind(), "projectile", "default emitter is projectile")
	assert_almost_eq(ability.definition.arc_degrees, 110.0, 0.001, "default arc is 110 degrees")
	ability.free()
	front.free()
	raised.free()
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
	var exact := _enemy("exact", Vector3(0, 0, -2.0))
	var at_limit := MeleeArc.hits(Vector3.ZERO, Vector3.FORWARD, 2.0, 110.0, [exact])
	assert_eq(at_limit.size(), 1, "reach includes its exact boundary")
	assert_eq(at_limit[0].name, "exact", "2.0 m is exactly representable on the limit")
	in_reach.free()
	beyond.free()
	exact.free()

func test_arc_edge_is_inside_at_54_and_outside_at_56() -> void:
	var inside := _enemy("inside", _at_angle(54.0, 2.0))
	var mirror := _enemy("mirror", _at_angle(-54.0, 2.0))
	var outside := _enemy("outside", _at_angle(56.0, 2.0))
	var found := MeleeArc.hits(Vector3.ZERO, Vector3.FORWARD, 2.6, 110.0, [inside, mirror, outside])
	assert_eq(found.size(), 2, "both 54 degree targets")
	assert_eq(found[0].name, "inside", "54 degrees is inside the 55 degree half-angle")
	assert_eq(found[1].name, "mirror", "-54 degrees is equally inside")
	inside.free()
	mirror.free()
	outside.free()

## A full circle reaches its own antipode. `Vector3` is single precision, so
## `angle_to` answers a float32 PI for the exact antipode while the 360 degree
## half-angle is a double PI; without the slack the last ray of the circle falls
## out and a 360 degree area hit (meteor, orbit) misses a body exactly behind.
func test_a_full_circle_reaches_its_own_antipode() -> void:
	var ahead := _enemy("ahead", Vector3(0, 0, -2.0))
	var behind := _enemy("behind", Vector3(0, 0, 2.0))
	var found := MeleeArc.hits(Vector3.ZERO, Vector3.FORWARD, 3.0, 360.0, [ahead, behind])
	assert_eq(found.size(), 2, "a full circle includes its antipode")
	assert_eq(found[0].name, "ahead", "in front")
	assert_eq(found[1].name, "behind", "and exactly behind")
	ahead.free()
	behind.free()

func test_empty_list_returns_empty() -> void:
	var found := MeleeArc.hits(Vector3.ZERO, Vector3.FORWARD, 2.6, 110.0, [])
	assert_eq(found.size(), 0, "no enemies in, none out")
	var front := _enemy("front", Vector3(0, 0, -2.0))
	var no_facing := MeleeArc.hits(Vector3.ZERO, Vector3.ZERO, 2.6, 110.0, [front])
	assert_eq(no_facing.size(), 0, "zero facing hits nothing")
	var plain := Node.new()
	var queued := _enemy("queued", Vector3(0, 0, -2.0))
	queued.queue_free()
	var skipped := MeleeArc.hits(Vector3.ZERO, Vector3.FORWARD, 2.6, 110.0, [null, plain, queued])
	assert_eq(skipped.size(), 0, "null, non-3D and queued enemies are skipped")
	plain.free()
	front.free()
