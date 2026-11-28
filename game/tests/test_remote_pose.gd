extends TestCase

## A body this machine does not simulate is only placed by the state stream. Until
## the guest's own frame posed it, its performance and its halo froze; these tests
## drive `Main.tick` -> `CoopGuest.interpolate` and watch the body move and act.

func test_a_replicated_body_walks_and_turns() -> void:
	var main := _guest()
	var body := _stage_host_body(main)
	assert_true(body != null and body.rig != null, "the host's body is replicated")
	var start := body.position
	main.guest.posers["p1"] = {"to": start + Vector3.RIGHT * 3.0, "at": 0.0}
	# Sixty hertz frames keep the approach weight under one, so this pins the
	# interpolation rate: a snap would already be three metres after ten frames.
	_run(main, 10, 1.0 / 60.0)
	var early := body.position.distance_to(start)
	assert_true(early > 0.3 and early < 2.75, "the approach is gradual, not a snap")
	_run(main, 230, 1.0 / 60.0)
	assert_true(body.position.distance_to(start) > 2.99, "and the body finishes the walk")
	assert_true(body.facing.dot(Vector3.RIGHT) > 0.9, "and it turns to face the way it went")
	main.free()

func test_a_replayed_cast_plays_on_the_host_body() -> void:
	var main := _guest()
	var body := _stage_host_body(main)
	assert_true(body != null, "the host's body is replicated")
	# A target where the body already stands: what the frames drive is the cast,
	# not a walk.
	main.guest.posers["p1"] = {"to": body.position, "at": 0.0}
	var member := main.party.member(1)
	main._replay_cast(member, "zeal", Vector3.ZERO, Vector3(0.0, 0.0, -5.0),
			Vector3(0.0, 0.0, -5.0), 2.0, 9.0, 6.0, 0.0, "")
	assert_true(body._cast_time > 0.0, "the replay starts the cast on the host's body")
	_run(main, 40)
	assert_true(body._cast_time <= 0.0, "and the guest's frames play it out")
	main.free()

## The guest half is in place before the run starts, as the real session does, so
## `start_run` builds this guest's own body as member 2.
func _guest() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_remote_pose.json"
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

## One guest frame: the local body walks and every replicated body is posed.
func _run(main: Main, count: int, delta := 0.1) -> void:
	for i in count:
		main.tick(delta)

func _clear(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
