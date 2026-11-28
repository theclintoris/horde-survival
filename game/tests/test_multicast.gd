extends TestCase

## Multicast is one firing per target: `Ability.tick` walks the enemies nearest
## first and emits once for each, and `Main` repeats each emitter's effect in
## the way that emitter can repeat it. The aura and the rune are one record
## whose pulse repeats; the heal nova lands on another wounded body; the bolt
## and the swing fire again.

func _enemy(at: Vector3) -> Enemy:
	var foe := Enemy.new()
	foe.position = at
	return foe

## An unparented `Enemy` owns a physics body, so the tests that hand one to a
## bare `Ability` free it themselves; the run's own spawner owns the rest.
func _free_all(nodes: Array) -> void:
	for node in nodes:
		if is_instance_valid(node):
			node.free()

func _main(hero: String) -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_multicast.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run(hero)
	main._regen = 0.0
	return main

func _silent_cleric() -> Main:
	var main := _main("cleric")
	main.abilities.clear()
	main.player.position = Vector3.ZERO
	return main

func _guard(main: Main, at: Vector3) -> Enemy:
	var foe := Enemy.new()
	foe.configure(Enemy.Archetype.BRIAR_GUARD)
	foe.max_health = foe.base_health
	foe.health = foe.max_health
	foe.position = at
	main.spawner.add_child(foe)
	return foe

func _for(main: Main, seconds: float) -> void:
	for _i in int(round(seconds / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)

func test_two_firings_pick_two_enemies() -> void:
	var made: Ability = track(Ability.new())
	made.definition = ClassKit.definition_for("wizard", "arcane_bolt")
	made.ranks = {Aspects.MULTICAST: 1}
	made.origin = Vector3.ZERO
	var foes := [_enemy(Vector3(2, 0, 0)), _enemy(Vector3(0, 0, 3))]
	var fired: Array = []
	made.cast_fired.connect(func(_o, _t, _d, at): fired.append(at))
	made.tick(0.1, foes)
	assert_eq(fired.size(), 2, "one firing per target")
	assert_true(fired[0] != fired[1], "different aims")
	_free_all(foes)
	made.free()

func test_one_enemy_is_fired_on_twice() -> void:
	var made: Ability = track(Ability.new())
	made.definition = ClassKit.definition_for("wizard", "arcane_bolt")
	made.ranks = {Aspects.MULTICAST: 1}
	made.origin = Vector3.ZERO
	var foes := [_enemy(Vector3(2, 0, 0))]
	var fired: Array = []
	made.cast_fired.connect(func(_o, _t, _d, at): fired.append(at))
	made.tick(0.1, foes)
	assert_eq(fired.size(), 2, "the same body twice")
	assert_eq(fired[0], fired[1], "same aim")
	_free_all(foes)
	made.free()

func test_no_multicast_still_fires_once() -> void:
	var made: Ability = track(Ability.new())
	made.definition = ClassKit.definition_for("wizard", "arcane_bolt")
	made.origin = Vector3.ZERO
	var foes := [_enemy(Vector3(2, 0, 0))]
	var fired: Array = []
	made.cast_fired.connect(func(_o, _t, _d, at): fired.append(at))
	made.tick(0.1, foes)
	assert_eq(fired.size(), 1, "single fire")
	_free_all(foes)
	made.free()

## `Ability` owns the firing, not the detonation: this pins one emission per
## target with its own point. That the emission then lands at that point is
## `test_a_nova_lands_at_the_second_target` and
## `test_resolve_cast_for_carries_the_emission_point`.
func test_a_multicast_nova_fires_once_per_target() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_multicast.json"
	main.start_run("wizard")
	var made: Ability = track(Ability.new())
	made.definition = ClassKit.definition_for("wizard", "arcane_blast")
	made.ranks = {Aspects.MULTICAST: 1}
	made.origin = Vector3.ZERO
	var foes := [_enemy(Vector3(3, 0, 0)), _enemy(Vector3(0, 0, -3))]
	var places: Array = []
	made.cast_fired.connect(func(_o, _t, _d, at): places.append(at))
	main.ability = made
	made.tick(0.1, foes)
	assert_eq(places.size(), 2, "two firings")
	_free_all(foes)
	main.free()
	made.free()

func test_a_nova_lands_at_the_second_target() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_multicast.json"
	main.start_run("wizard")
	var made: Ability = track(Ability.new())
	made.definition = ClassKit.definition_for("wizard", "arcane_blast")
	made.ranks = {Aspects.MULTICAST: 1}
	made.origin = Vector3.ZERO
	made.tick(0.1, [])
	main._nova(made, 10.0, null, Vector3(3, 0, 0))
	assert_true(main.nova_origin_for_test().is_equal_approx(Vector3(3, 0, 0)), "second detonation centred on the aim")
	main.free()
	made.free()

## The Task 4 seam: a zero-cadence aura re-arms on its grown duration, so the
## record it leaves behind has to live exactly that long.
func test_a_duration_rank_extends_the_aura_and_its_rearm() -> void:
	var main := _main("cleric")
	var def := ClassKit.definition_for("cleric", "hymn_of_renewal")
	var who: Ability = track(Ability.new())
	who.definition = def
	who.ranks = {Aspects.DURATION: 1}
	who.origin = main.player.position
	main._apply_aura(def, main.player.position, who.rank(Aspects.STRENGTH), who.rank(Aspects.MULTICAST), who)
	var record: Dictionary = main.auras[def.id]
	assert_almost_eq(float(record.time_left), 8.8, 0.001, "the aura lives the grown duration")
	who.tick(0.1, [])
	assert_almost_eq(who._rearm, float(record.time_left), 0.001, "re-arm matches the lifetime")
	main.free()
	who.free()

## Mend has one firing; its extra landing is the second heal.
func test_a_multicast_mend_heals_the_caster_twice() -> void:
	var main := _main("cleric")
	main.player.health = 50.0
	var who: Ability = track(Ability.new())
	who.definition = ClassKit.definition_for("cleric", "mend")
	who.ranks = {Aspects.MULTICAST: 1}
	main._nova(who, 0.0, null, main.player.position)
	assert_almost_eq(main.player.health, 50.0 + 36.0, 0.001, "two landings")
	main.free()
	who.free()

func test_a_multicast_mend_finds_another_wounded_body() -> void:
	var main := _main("cleric")
	var ally: Wizard = main.spawn_guest_body(2, "cleric")
	main.player.health = main.player.max_health
	ally.health = ally.max_health - 40.0
	var who: Ability = track(Ability.new())
	who.definition = ClassKit.definition_for("cleric", "mend")
	who.ranks = {Aspects.MULTICAST: 1}
	main._nova(who, 0.0, null, main.player.position)
	assert_almost_eq(ally.health, ally.max_health - 40.0 + 18.0, 0.001, "the extra landing finds the wounded body")
	assert_almost_eq(main.player.health, main.player.max_health, 0.001, "the healthy caster stays whole")
	main.free()
	who.free()

## A downed body keeps 0 health (and stays in the party) until a revive, so a
## Multicast landing must not pour healing into it: the extra firing falls back
## to the caster.
func test_a_multicast_mend_skips_a_downed_body() -> void:
	var main := _main("cleric")
	var ally: Wizard = main.spawn_guest_body(2, "cleric")
	main.apply_death(main.party.member(2))
	main.player.health = 50.0
	var who: Ability = track(Ability.new())
	who.definition = ClassKit.definition_for("cleric", "mend")
	who.ranks = {Aspects.MULTICAST: 1}
	main._nova(who, 0.0, null, main.player.position)
	assert_almost_eq(main.player.health, 50.0 + 36.0, 0.001, "both landings heal the living caster")
	assert_almost_eq(ally.health, 0.0, 0.001, "the downed body is not healed")
	main.free()
	who.free()

## Equal missing health is broken by member id, so the same body is picked on
## every machine even when the party array order is not the id order.
func test_a_multicast_mend_breaks_a_missing_health_tie_by_id() -> void:
	var main := _main("cleric")
	var later: Wizard = main.spawn_guest_body(3, "cleric")
	var earlier: Wizard = main.spawn_guest_body(2, "cleric")
	later.health = later.max_health - 30.0
	earlier.health = earlier.max_health - 30.0
	var who: Ability = track(Ability.new())
	who.definition = ClassKit.definition_for("cleric", "mend")
	who.ranks = {Aspects.MULTICAST: 1}
	main._nova(who, 0.0, null, main.player.position)
	assert_almost_eq(earlier.health, earlier.max_health - 30.0 + 18.0, 0.001, "the lower id wins the tie")
	assert_almost_eq(later.health, later.max_health - 30.0, 0.001, "the later body waits its turn")
	main.free()
	who.free()

func test_a_multicast_hymn_pulses_the_heal_twice() -> void:
	var main := _main("cleric")
	main.player.health = 50.0
	var who: Ability = track(Ability.new())
	who.definition = ClassKit.definition_for("cleric", "hymn_of_renewal")
	who.ranks = {Aspects.MULTICAST: 1}
	main._apply_aura(who.definition, main.player.position, who.rank(Aspects.STRENGTH), who.rank(Aspects.MULTICAST), who)
	_for(main, 1.1)
	assert_almost_eq(main.player.health, 50.0 + 8.0 * main.heal_mult(0), 0.001, "one pulse, two heals")
	main.free()
	who.free()

func test_a_multicast_rune_burns_twice_per_pulse() -> void:
	var main := _silent_cleric()
	var foe := _guard(main, Vector3(1.0, 0.0, 0.0))
	main._place_rune(ClassKit.definition_for("cleric", "consecration"), Vector3.ZERO, 10.0, 0, false, 1)
	_for(main, 1.1)
	assert_almost_eq(53.0 - foe.health, 20.0, 0.001, "one pulse, two burns")
	main.free()

func test_a_shield_ranked_barrier_uses_its_own_grown_values() -> void:
	var main := _main("cleric")
	var who: Ability = track(Ability.new())
	who.definition = ClassKit.definition_for("cleric", "warding_light")
	who.ranks = {Aspects.SHIELD: 1, Aspects.DURATION: 1}
	main._cast_barrier(who.definition, null, who)
	assert_almost_eq(main.player.shield, 44.0, 0.001, "40 x 1.1 shield")
	_for(main, 8.1)
	assert_almost_eq(main.player.shield, 44.0, 0.001, "the grown 8.8 s clock outlives 8.1 s")
	main.free()
	who.free()

func test_a_multicast_bolt_fires_a_bolt_per_target() -> void:
	var main := _main("wizard")
	main.ability.ranks = {Aspects.MULTICAST: 1}
	main.ability.crit_chance = 0.0
	var foes := [_enemy(Vector3(2, 0, 0)), _enemy(Vector3(0, 0, 3))]
	main.ability.tick(0.1, foes)
	var bolts := 0
	for child in main.get_children():
		if child is Projectile:
			bolts += 1
	assert_eq(bolts, 2, "one bolt per target")
	_free_all(foes)
	main.free()

func test_resolve_cast_for_carries_the_emission_point() -> void:
	var main := _main("wizard")
	var who: Ability = track(Ability.new())
	who.definition = ClassKit.definition_for("wizard", "arcane_blast")
	who.ranks = {Aspects.MULTICAST: 1}
	var member: PartyMember = main.party.members[0]
	main.resolve_cast_for(member, who, Vector3.ZERO, Vector3(3, 0, 0), 0.0, Vector3(3, 0, 0))
	assert_true(main.nova_origin_for_test().is_equal_approx(Vector3(3, 0, 0)),
			"the second emission resolves at its own point")
	main.free()
	who.free()
