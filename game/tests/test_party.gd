# game/tests/test_party.gd
extends TestCase

## Fixture bodies are never added to the tree, so every test frees them by hand.
## The runner reuses one instance for all tests, hence the array is cleared after
## each free.
var _bodies: Array[Node3D] = []

func _member(id: int, at := Vector3.ZERO) -> PartyMember:
	var m := PartyMember.new()
	m.id = id
	m.class_id = "cleric"
	m.base_health = 110.0
	var body := Node3D.new()
	body.position = at
	m.wizard = null  # Party must not need the node for these rules
	m.meta = body
	_bodies.append(body)
	return m

func _party() -> Party:
	var p := Party.new()
	p.add(_member(1, Vector3.ZERO))
	p.add(_member(2, Vector3(10, 0, 0)))
	return p

func _free_bodies() -> void:
	for body in _bodies:
		if is_instance_valid(body):
			body.free()
	_bodies.clear()

func test_two_downings_are_revives_and_the_third_is_out() -> void:
	var p := _party()
	assert_eq(p.on_defeated(1), "downed", "first death downs")
	assert_eq(p.on_defeated(1), "downed", "second death downs")
	assert_eq(p.on_defeated(1), "out", "third death is out")
	assert_true(p.member(1).is_out(), "member is out")
	assert_true(not p.member(1).is_alive(), "out is not alive")
	_free_bodies()

func test_solo_death_ends_the_run() -> void:
	var p := Party.new()
	p.add(_member(1))
	assert_eq(p.on_defeated(1), "run_end", "only player dying ends the run")
	_free_bodies()

func test_the_second_player_dying_while_the_first_is_downed_ends_the_run() -> void:
	var p := _party()
	p.on_defeated(1)
	assert_eq(p.on_defeated(2), "run_end", "no living player left")
	_free_bodies()

func test_one_player_dying_while_the_other_lives_does_not_end_the_run() -> void:
	var p := _party()
	assert_eq(p.on_defeated(1), "downed", "first downed")
	assert_true(p.member(2).is_alive(), "the other is alive")
	assert_eq(p.alive_count(), 1, "one alive")
	_free_bodies()

func test_a_revive_takes_five_seconds_of_standing_close() -> void:
	var p := _party()
	(p.member(2).meta as Node3D).position = Vector3(1.0, 0.0, 0.0)
	p.on_defeated(1)
	var radius := func(_m: PartyMember) -> float: return 2.2
	var revived: Array = []
	for i in 49:
		revived = p.tick_revives(0.1, radius)
	assert_eq(revived.size(), 0, "not yet at 4.9 s")
	revived = p.tick_revives(0.1, radius)
	assert_eq(revived, [1], "revived at 5.0 s")
	assert_true(p.member(1).is_alive(), "alive again")
	assert_almost_eq(p.member(1).revive_progress, 0.0, 0.0001, "progress cleared")
	_free_bodies()

func test_revive_resets_when_the_helper_leaves_range() -> void:
	var p := _party()
	(p.member(2).meta as Node3D).position = Vector3(1.0, 0.0, 0.0)
	p.on_defeated(1)
	var near := func(_m: PartyMember) -> float: return 2.2
	for i in 30:
		p.tick_revives(0.1, near)
	assert_almost_eq(p.member(1).revive_progress, 3.0, 0.0001, "three seconds banked")
	var nobody := func(_m: PartyMember) -> float: return -1.0
	p.tick_revives(0.1, nobody)
	assert_almost_eq(p.member(1).revive_progress, 0.0, 0.0001, "walking away resets")
	_free_bodies()

func test_a_revive_restores_half_health() -> void:
	var p := _party()
	p.on_defeated(1)
	assert_almost_eq(p.member(1).base_health, 110.0, 0.0001, "fixture")
	assert_eq(p.member(1).state, Party.State.DOWNED, "downed")
	p.member(1).revive()
	assert_eq(p.member(1).state, Party.State.ALIVE, "alive")
	# The half-health value is applied by whichever body exists; Party records the
	# fraction it asked for so Main and the guest agree on the number.
	assert_almost_eq(p.member(1).revive_fraction, 0.5, 0.0001, "half health asked for")
	_free_bodies()

func test_an_out_player_cannot_be_revived() -> void:
	var p := _party()
	for i in 3:
		p.on_defeated(1)
	var revived: Array = []
	for i in 60:
		revived = p.tick_revives(0.1, func(_m: PartyMember) -> float: return 2.2)
	assert_eq(revived.size(), 0, "out stays out")
	assert_true(p.member(1).is_out(), "still out")
	_free_bodies()

func test_the_centroid_is_the_mean_of_living_players() -> void:
	var p := _party()
	assert_almost_eq(p.centroid().x, 5.0, 0.0001, "mean x")
	assert_almost_eq(p.centroid().z, 0.0, 0.0001, "mean z")
	p.on_defeated(2)
	assert_almost_eq(p.centroid().x, 0.0, 0.0001, "downed players do not drag the horde")
	_free_bodies()

func test_the_nearest_living_player_is_chosen_from_both_sides() -> void:
	var p := _party()
	assert_eq(p.nearest_living(Vector3(9.0, 0, 0)).id, 2, "near the second")
	assert_eq(p.nearest_living(Vector3(1.0, 0, 0)).id, 1, "near the first")
	p.on_defeated(2)
	assert_eq(p.nearest_living(Vector3(9.0, 0, 0)).id, 1, "downed is skipped")
	_free_bodies()

func test_the_last_living_players_third_death_ends_the_run() -> void:
	var p := _party()
	for i in 2:
		p.on_defeated(2)
		p.member(2).revive()
	for i in 3:
		p.on_defeated(1)
	assert_true(p.member(1).is_out(), "the other is out")
	assert_eq(p.member(2).deaths, 2, "two deaths behind them")
	assert_eq(p.on_defeated(2), "run_end", "emptying the party ends the run")
	assert_true(p.member(2).is_out(), "the third death is out")
	_free_bodies()

func test_an_out_player_is_never_counted_again() -> void:
	var p := _party()
	for i in 3:
		p.on_defeated(1)
	assert_eq(p.member(1).deaths, 3, "three deaths")
	p.on_defeated(1)
	assert_eq(p.member(1).deaths, 3, "a dead player is not defeated twice")
	assert_true(p.member(1).is_out(), "still out")
	_free_bodies()

func test_an_unknown_id_is_ignored() -> void:
	var p := _party()
	assert_eq(p.on_defeated(99), "", "no such member")
	assert_eq(p.alive_count(), 2, "party untouched")
	_free_bodies()

func test_a_wizard_body_drives_revive_reachability() -> void:
	var p := Party.new()
	var downed := _member(1, Vector3(8, 0, 8))
	var rescuer := _member(2, Vector3(0, 0, 0))
	var wizard := Wizard.new()
	wizard.position = Vector3(9, 0, 9)
	rescuer.wizard = wizard
	rescuer.meta = null
	p.add(downed)
	p.add(rescuer)
	p.on_defeated(1)
	var radius := func(_m: PartyMember) -> float: return 2.2
	var revived: Array = []
	for i in 19:
		revived = p.tick_revives(0.25, radius)
	assert_eq(revived.size(), 0, "not yet at 4.75 s")
	revived = p.tick_revives(0.25, radius)
	assert_eq(revived, [1], "revived from the wizard position")
	wizard.free()
	_free_bodies()

func test_revive_counts_down_in_any_delta() -> void:
	var p := _party()
	(p.member(2).meta as Node3D).position = Vector3(1.0, 0.0, 0.0)
	p.on_defeated(1)
	var radius := func(_m: PartyMember) -> float: return 2.2
	var revived: Array = []
	for i in 19:
		revived = p.tick_revives(0.25, radius)
	assert_eq(revived.size(), 0, "not yet at 4.75 s")
	revived = p.tick_revives(0.25, radius)
	assert_eq(revived, [1], "revived at 5.0 s with 0.25 steps")
	_free_bodies()

func test_a_freed_body_is_out_of_range() -> void:
	var p := _party()
	(p.member(2).meta as Node3D).position = Vector3(1.0, 0.0, 0.0)
	p.on_defeated(1)
	p.member(2).meta.free()
	var revived: Array = []
	for i in 60:
		revived = p.tick_revives(0.1, func(_m: PartyMember) -> float: return 2.2)
	assert_eq(revived.size(), 0, "a freed helper cannot revive")
	assert_almost_eq(p.member(1).revive_progress, 0.0, 0.0001, "progress resets")
	_free_bodies()
