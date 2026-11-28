extends TestCase

## Every body owns its halo clock: the rig is handed the blessing's seconds and its
## own `pose` counts them down. The tests drive the production drivers — `Main.tick`
## for the guest's bodies and `Wizard.move` for the host's remote one — because a
## clock that rides `pose` only runs where the body is actually posed.

func test_a_rig_counts_its_own_halo_down() -> void:
	var main := _host()
	var rig := main.player.rig
	rig.set_halo(Color.GOLD, 0.5)
	assert_true(rig.halo_visible(), "the halo is lit")
	_step(main.player, 4)
	assert_true(rig.halo_visible(), "four tenths of a second is not half")
	_step(main.player, 2)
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
	_run(main, 61)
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
	_step(body, 61)
	assert_true(not body.rig.halo_visible(), "and its own clock hides it")
	main.free()

## The body the host owns is only placed on a guest screen, so its halo clock runs
## only on the frames the guest poses it. Before that driver existed, a replayed
## 6 s zeal on member 1 stayed lit for ever on the guest.
func test_a_hosts_halo_on_the_guests_view_fades() -> void:
	var main := _guest()
	var body := _stage_host_body(main)
	assert_true(body != null and body.rig != null, "the host's body is replicated")
	var member := main.party.member(1)
	main._replay_cast(member, "zeal", Vector3.ZERO, Vector3(0.0, 0.0, -5.0),
			Vector3(0.0, 0.0, -5.0), 2.0, 9.0, 6.0, 0.0, "")
	assert_true(body.rig.halo_visible(), "the replay lights the host's body")
	_run(main, 61)
	assert_true(not body.rig.halo_visible(), "and the guest's own frames take it away")
	main.free()

## The wire carries the halo's seconds: `on_cast` hands the row's duration to the
## replay, and the body's own clock spends it. This is the reviewer's throwaway
## probe, kept so the whole path stays covered.
func test_a_wire_cast_halo_fades_on_its_row_duration() -> void:
	var main := _guest()
	var body := _stage_host_body(main)
	main.guest.reset_casts()
	var row := CoopProtocol.cast_message(1, 1, "zeal", Vector3.ZERO,
			Vector3(0.0, 0.0, -5.0), Vector3(0.0, 0.0, -5.0), 2.0, 9.0, 2.0, 0.0, "", 1.0)
	main.guest.on_cast(main, row)
	assert_true(body.rig.halo_visible(), "the wire cast lights the host's body")
	_run(main, 10)
	assert_true(body.rig.halo_visible(), "one second of a two second halo is not the end")
	_run(main, 15)
	assert_true(not body.rig.halo_visible(), "and the row's duration takes it away")
	main.free()

## A paused run holds the replicated bodies too. The host owns the pause, and a
## guest watching a card must not see the host's halo spend itself on frames where
## the local bodies and the spell effects are frozen.
func test_a_paused_run_holds_the_halo_clock() -> void:
	var main := _guest()
	var body := _stage_host_body(main)
	var member := main.party.member(1)
	main._replay_cast(member, "zeal", Vector3.ZERO, Vector3(0.0, 0.0, -5.0),
			Vector3(0.0, 0.0, -5.0), 2.0, 9.0, 6.0, 0.0, "")
	assert_true(body.rig.halo_visible(), "the replay lights the host's body")
	# What the host's paused state row sets on this side.
	main.guest.paused = true
	_run(main, 61)
	assert_true(body.rig.halo_visible(), "paused frames do not spend the halo")
	# Unpausing is the next state row plus the frame that mirrors it onto `clock`.
	main.guest.paused = false
	main.clock.paused = false
	_run(main, 61)
	assert_true(not body.rig.halo_visible(), "and the run picks the clock back up")
	main.free()

func test_a_dropped_replay_does_not_eat_its_seq() -> void:
	var main := _host()
	var guest := CoopGuest.new()
	var origin := Vector3.ZERO
	var aim := Vector3(0.0, 0.0, -5.0)
	var unknown := CoopProtocol.cast_message(3, 1, "not_a_spell", origin, aim, aim, 2.0, 9.0, 0.5, 0.0, "", 0.0)
	guest.on_cast(main, unknown)
	assert_eq(main.spell_fx.active_effects(), 0, "an unknown ability draws nothing")
	assert_eq(guest.last_cast_seq, -1, "and it does not spend its seq")
	var zeal := CoopProtocol.cast_message(3, 1, "zeal", origin, aim, aim, 2.0, 9.0, 0.5, 0.0, "", 0.0)
	guest.on_cast(main, zeal)
	assert_true(main.spell_fx.active_effects() > 0, "and the seq it did not spend still replays")
	assert_eq(guest.last_cast_seq, 3, "and now the cursor is on it")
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

## The host's body as the guest's own state stream makes one: a player row creates
## the member, registers it as a remote body and remembers where it is.
func _stage_host_body(main: Main) -> Wizard:
	var row := CoopProtocol.player_row(1, "wizard", Vector3.ZERO, 100.0, 100.0, 0.0,
			1, 0.0, PartyMember.State.ALIVE, 0, 0.0, "")
	main.guest.apply({"players": [row]})
	var member := main.party.member(1)
	return member.wizard if member != null else null

## One local frame: the body walks and poses itself, as `Main.tick` drives it.
func _step(body: Wizard, count: int) -> void:
	for i in count:
		body.move(Vector2.ZERO, 0.1)

## One guest frame: the local body walks and every replicated body is posed.
func _run(main: Main, count: int) -> void:
	for i in count:
		main.tick(0.1)

func _clear(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
