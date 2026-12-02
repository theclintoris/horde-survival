extends TestCase

## The guest's half of the co-op cast echo: a received `cast` row replays the
## host's picture and resolves nothing. Health, cooldowns, the build, runes and
## spell zones are all the host's business, so a replay must leave every one of
## them exactly where the last state put it.
##
## The last test is the whole wire in one process: a host `_play_cast`, encoded,
## decoded, routed by `_on_coop_message`, deduplicated, replayed. The unit tests
## can each pass while a seam between them is wrong; this one cannot.

class _Wire extends Transport:
	var target: Main = null

	func send(_peer_id: int, bytes: PackedByteArray) -> void:
		if target != null:
			target._on_coop_message(1, bytes)
		received.emit(1, bytes)


## A guest is a normal run that renders the host's state. `remote` and the guest
## half are set before `start_run`, as the real session does, so the local body is
## the host's member 2 — the body a cast row from the host names here.
func _guest_main() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_cast_replay.json"
	_clear(main.profile_path)
	main.remote = true
	main.guest = CoopGuest.new()
	Engine.get_main_loop().root.add_child(main)
	main.start_run("wizard")
	return main


func _clear(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## A wire cast as the host's `_echo_cast` would build it, naming the guest's own
## body (member 2). -Z is straight ahead.
func _row(seq: int, ability := "arcane_bolt", member := 2) -> Dictionary:
	return CoopProtocol.cast_message(seq, member, ability, Vector3.ZERO,
			Vector3(0.0, 0.0, -5.0), Vector3(0.0, 0.0, -5.0), 2.0, 9.0, 0.5, 0.0, "",
			0.0)


func test_a_received_cast_replays_on_the_guest() -> void:
	var main := _guest_main()
	main.guest.on_cast(main, _row(1))
	assert_true(main.spell_fx.active_effects() > 0, "the guest draws the host's cast")
	assert_true(main.player._cast_time > 0.0, "and the body performs it")
	main.free()


func test_a_replay_leaves_the_run_alone() -> void:
	var main := _guest_main()
	var health := main.player.health
	var cooldown: float = main.abilities[0]._cooldown
	var rows := main.build.ability_rows().size()
	# Zeal is the one row that would change blessing state, cooldowns and the
	# halo clock if the replay resolved it like a host cast does.
	main.guest.on_cast(main, _row(1, "zeal"))
	assert_eq(main.player.health, health, "no health was spent or healed")
	assert_eq(main.abilities[0]._cooldown, cooldown, "no cooldown started")
	assert_eq(main.build.ability_rows().size(), rows, "the build did not change")
	assert_true(main.runes.is_empty(), "no rune was placed")
	assert_eq(main.spell_zones.count(), 0, "no zone was opened")
	main.free()


func test_a_duplicate_seq_replays_once() -> void:
	var main := _guest_main()
	main.guest.on_cast(main, _row(4))
	var once := main.spell_fx.active_effects()
	assert_true(once > 0, "the first cast draws")
	main.guest.on_cast(main, _row(4))
	assert_eq(main.spell_fx.active_effects(), once, "the same seq replays nothing")
	main.guest.on_cast(main, _row(3))
	assert_eq(main.spell_fx.active_effects(), once, "an older seq replays nothing")
	main.guest.on_cast(main, _row(5))
	assert_true(main.spell_fx.active_effects() > once, "a newer seq replays")
	main.free()


func test_a_replayed_blink_does_not_move_the_local_body() -> void:
	var main := _guest_main()
	var at := main.player.position
	var msg := _row(1, "blink")
	msg["reach"] = 8.0
	main.guest.on_cast(main, msg)
	assert_true(main.spell_fx.active_effects() > 0, "the blink draws")
	assert_eq(main.player.position, at, "the guest's body stays where the state put it")
	main.free()


func test_malformed_casts_draw_nothing() -> void:
	var main := _guest_main()
	main.guest.on_cast(main, _row(1, "not_a_spell"))
	assert_eq(main.spell_fx.active_effects(), 0, "an unknown ability is dropped")
	main.guest.on_cast(main, _row(2, "arcane_bolt", 99))
	assert_eq(main.spell_fx.active_effects(), 0, "an unknown member is dropped")
	var nan_msg := _row(3)
	nan_msg["radius"] = NAN
	main.guest.on_cast(main, nan_msg)
	assert_eq(main.spell_fx.active_effects(), 0, "a non-finite number is dropped")
	main.free()


## The whole wire in one process: host play, encode, decode, route, replay.
func test_a_host_cast_reaches_the_guest_through_the_wire() -> void:
	var host := Main.new()
	host.profile_path = "user://test_meta_cast_wire_host.json"
	_clear(host.profile_path)
	host.start_run("wizard")
	var guest := Main.new()
	guest.profile_path = "user://test_meta_cast_wire_guest.json"
	_clear(guest.profile_path)
	# The guest's half is in place before its run starts, so its own body is the
	# host's member 2, exactly as a real guest builds it.
	guest.remote = true
	guest.guest = CoopGuest.new()
	guest.start_run("wizard")
	assert_eq(guest.party.members[0].id, CoopSession.GUEST_MEMBER_ID,
			"the guest's own body is member 2")
	# On a real guest the host's member 1 arrives with the first state row; the
	# replay needs a body for the row's member id, so stage that slot here.
	guest.spawn_guest_body(1, "wizard")
	var wire := _Wire.new()
	wire.target = guest
	host.coop_host = CoopHost.new()
	host.coop_host.attach(wire)
	var health := guest.player.health
	var cooldown: float = guest.abilities[0]._cooldown
	var rows := guest.party.member(1).build.ability_rows().size()
	host._play_cast(host.party.member(1), host.abilities[0], host.kit_row,
			Vector3.ZERO, Vector3(0.0, 0.0, -5.0), Vector3(0.0, 0.0, -5.0))
	assert_true(guest.spell_fx.active_effects() > 0,
			"the guest replays the cast that crossed the wire")
	assert_eq(guest.player.health, health, "no health crossed with it")
	assert_eq(guest.abilities[0]._cooldown, cooldown, "no cooldown crossed with it")
	assert_eq(guest.party.member(1).build.ability_rows().size(), rows,
			"no build change crossed with it")
	_clear(host.profile_path)
	_clear(guest.profile_path)
	host.free()
	guest.free()

func test_rally_replay_lifts_and_lights_the_recipient_for_one_second() -> void:
	var main := _guest_main()
	var cleric := main.spawn_guest_body(1, "cleric")
	var body := main.player
	var at := body.position
	var health := body.health
	var defensive_layer := body.collision_layer
	main.guest.on_cast(main, _row(1, "rally", 1))
	var rig := body.rig
	assert_true(rig._rally_shell != null and rig._rally_shell.visible, "the recipient's glow starts")
	assert_eq(cleric.rig._rally_shell, null, "Rally does not lift the Cleric")
	main._tick_numbers(0.25)
	assert_almost_eq(rig._rally_height, ActorVisual.RALLY_LIFT_HEIGHT, 0.001, "the recipient rises")
	var lift := rig._pose_root.position.y
	body.tick_remote(0.016)
	assert_true(rig._pose_root.position.y > 1.4, "walking and cast poses preserve the lift")
	assert_eq(body.position, at, "the hitbox retains its ground position")
	assert_eq(body.collision_layer, defensive_layer, "collision stays active")
	assert_eq(body.health, health, "the replay is visual only")
	main.clock.pause()
	main._tick_numbers(1.0)
	assert_almost_eq(rig._rally_height, lift, 0.01, "the lift freezes on the card screen")
	main.clock.resume()
	main._tick_numbers(0.74)
	assert_true(rig._rally_shell.visible, "visible before the one-second boundary")
	main._tick_numbers(0.01)
	assert_almost_eq(rig._rally_height, 0.0, 0.001, "the recipient lands at one second")
	assert_true(not rig._rally_shell.visible, "the glow clears at one second")
	main.free()

func test_a_coop_snapshot_carries_status_badges_and_tick_numbers() -> void:
	var guest := _guest_main()
	var host := Main.new()
	host.profile_path = "user://test_meta_cast_replay.json"
	host.start_run("wizard")
	var wire := _Wire.new()
	wire.target = guest
	wire.local_id = 2
	guest.guest.attach(guest, wire)
	host.coop_host = CoopHost.new()
	host.coop_host.attach(wire)
	host.player.apply_status("chilled")
	var foe := Enemy.new()
	host.spawner.add_child(foe)
	foe.apply_status("burn", 1.0, 3.0)
	foe.apply_status("poison", 1.0, 5.0)
	foe.status_damage.connect(host._report_status_damage)
	foe.tick_statuses(0.5)
	var previous_setting := Settings.damage_numbers
	Settings.damage_numbers = true
	host.coop_host.tick(host, 0.05)
	assert_true(guest.party.member(1) != null and guest.party.member(1).wizard != null,
			"snapshot created the host body")
	var host_body: Wizard = guest.party.member(1).wizard
	assert_eq(host_body.rig._debuff_icons[0].texture, IconSet.debuff_icon("chilled"))
	var replica: Enemy = guest.guest.actors.values()[0]
	assert_eq(replica.rig._debuff_icons.size(), 2, "both status badges travelled")
	assert_eq(guest.numbers.active_count(), 2, "both status damage numbers travelled")
	Settings.damage_numbers = previous_setting
	host.free()
	guest.free()
