extends TestCase

## Every body owns its halo clock: the rig is handed the blessing's seconds and its
## own `pose` counts them down. Before this, `Main.halo_time` faded the local hero
## alone, so a halo on a remote body never hid (on the host, member 2) and every
## replayed halo on a guest screen stayed lit forever.

func test_a_rig_counts_its_own_halo_down() -> void:
	var main := _host()
	var rig := main.player.rig
	rig.set_halo(Color.GOLD, 0.5)
	assert_true(rig.halo_visible(), "the halo is lit")
	_tick(rig, 4)
	assert_true(rig.halo_visible(), "four tenths of a second is not half")
	_tick(rig, 2)
	assert_true(not rig.halo_visible(), "and six tenths takes it away")
	main.free()

func test_a_zero_second_halo_hides_at_once() -> void:
	var main := _host()
	var rig := main.player.rig
	rig.set_halo(Color.GOLD, 0.5)
	rig.set_halo(Color.GOLD, 0.0)
	assert_true(not rig.halo_visible(), "zero seconds hides the halo on the same call")
	main.free()

func test_a_replayed_halo_on_the_guests_own_body_fades() -> void:
	var main := _guest()
	assert_eq(main.party.members[0].id, CoopSession.GUEST_MEMBER_ID, "the guest's own body is member 2")
	var member := main.party.member(CoopSession.GUEST_MEMBER_ID)
	main._replay_cast(member, "zeal", Vector3.ZERO, Vector3(0.0, 0.0, -5.0),
			Vector3(0.0, 0.0, -5.0), 2.0, 9.0, 6.0, 0.0, "")
	assert_true(main.player.rig.halo_visible(), "the replay lights the guest's own body")
	_tick(main.player.rig, 61)
	assert_true(not main.player.rig.halo_visible(), "and the wire duration takes it away")
	main.free()

func test_a_hosts_halo_on_a_remote_body_fades() -> void:
	var main := _host()
	var body := main.spawn_guest_body(CoopSession.GUEST_MEMBER_ID, "cleric")
	assert_true(body != null and body.rig != null, "the guest's body is in the tree")
	var member := main.party.member(CoopSession.GUEST_MEMBER_ID)
	main._replay_cast(member, "zeal", Vector3.ZERO, Vector3(0.0, 0.0, -5.0),
			Vector3(0.0, 0.0, -5.0), 2.0, 9.0, 6.0, 0.0, "")
	assert_true(body.rig.halo_visible(), "the halo is on the guest's body")
	assert_true(not main.player.rig.halo_visible(), "the host's own body stays dark")
	_tick(body.rig, 61)
	assert_true(not body.rig.halo_visible(), "and its own clock hides it")
	main.free()

func test_a_dropped_replay_does_not_eat_its_seq() -> void:
	var main := _host()
	var guest := CoopGuest.new()
	var origin := Vector3.ZERO
	var aim := Vector3(0.0, 0.0, -5.0)
	var unknown := CoopProtocol.cast_message(3, 1, "not_a_spell", origin, aim, aim, 2.0, 9.0, 0.5, 0.0, "", 0.0)
	guest.on_cast(main, unknown)
	assert_eq(main.spell_fx.active_effects(), 0, "an unknown ability draws nothing")
	var zeal := CoopProtocol.cast_message(3, 1, "zeal", origin, aim, aim, 2.0, 9.0, 0.5, 0.0, "", 0.0)
	guest.on_cast(main, zeal)
	assert_true(main.spell_fx.active_effects() > 0, "and the seq it did not spend still replays")
	main.free()

func _host() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_halo_clock_host.json"
	_clear(main.profile_path)
	track(main)
	Engine.get_main_loop().root.add_child(main)
	main.start_run("wizard")
	return main

## The guest half is in place before the run starts, as the real session does, so
## `start_run` builds this guest's own body as member 2.
func _guest() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_halo_clock_guest.json"
	_clear(main.profile_path)
	main.remote = true
	CoopGuest.new().attach(main, null)
	track(main)
	Engine.get_main_loop().root.add_child(main)
	main.start_run("wizard")
	return main

## One frame of a body's own pose: the halo clock rides it.
func _tick(rig: ActorVisual, count: int) -> void:
	for i in count:
		rig.pose(Vector3.FORWARD, 0.0, 0.1, -1.0, "")

func _clear(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
