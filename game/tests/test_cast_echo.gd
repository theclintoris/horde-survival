extends TestCase

## The host's half of the co-op cast echo: one reliable `cast` message per
## resolved cast this machine stages, naming the member, the spell and the
## numbers the recipe needs. The message is visual only — the guest replays the
## recipe and never resolves it.
##
## The five plan tests, plus the placement regression the halo's early return in
## `_play_cast` would otherwise swallow: a spell with no halo must echo exactly
## like Zeal does. The last test keeps the sender and the validator in agreement,
## so a cast the row refuses is never spent on the wire.

class _StubTransport extends Transport:
	var sent: Array = []
	var unreliable: Array = []

	func send(_peer: int, bytes: PackedByteArray) -> void:
		sent.append(bytes)

	## The base class routes this into `send`, so an override that records
	## separately is what tells "reliable" apart from "did not care".
	func send_unreliable(peer: int, bytes: PackedByteArray) -> void:
		unreliable.append(bytes)


func _main(class_id := "wizard") -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_cast_echo.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	# The halo lives on the body's rig and a rig is built when the body enters
	# the tree, so the run is tree-bound (`test_cast_effects.gd` does the same).
	Engine.get_main_loop().root.add_child(main)
	main.start_run(class_id)
	return main


func _attach_stub(main: Main) -> _StubTransport:
	var stub := _StubTransport.new()
	main.coop_host = CoopHost.new()
	main.coop_host.transport = stub
	return stub


## The three landed coordinates `_play_cast` takes: no cast, just the cast's own
## stage. -Z is straight ahead.
func _cast(main: Main, row: Dictionary) -> void:
	main._play_cast(main.party.member(1), main.abilities[0], row, Vector3.ZERO,
			Vector3(0.0, 0.0, -5.0), Vector3(0.0, 0.0, -5.0))


## The decoded row of the `index`-th message the host sent, or `{}` when there is
## no such message. A missing echo has to read as a wrong row, not as an index
## error: a test that crashes mid-body leaks its `Main` into the tree and takes
## the timing tests after it down with it.
func _echoed(stub: _StubTransport, index: int) -> Dictionary:
	if index >= stub.sent.size():
		return {}
	return CoopProtocol.cast_row(CoopProtocol.decode(stub.sent[index])["state"])


func test_a_cast_message_round_trips_through_the_wire() -> void:
	var msg := CoopProtocol.cast_message(7, 2, "mana_lance", Vector3(1.5, 0.0, -2.5),
			Vector3(0.0, 0.0, -1.0), Vector3(3.0, 0.0, -4.0), 2.5, 14.0, 3.0, 0.0, "fire", 12.5)
	assert_eq(CoopProtocol.kind_of(msg), "cast", "kind is cast")
	var back := CoopProtocol.decode(CoopProtocol.encode(msg))
	assert_true(back["ok"], "a cast message frames")
	var row := CoopProtocol.cast_row(back["state"])
	assert_true(not row.is_empty(), "a good cast has a row")
	assert_eq(int(row.get("seq", 0)), 7, "seq travels")
	assert_eq(int(row.get("member", 0)), 2, "member travels")
	assert_eq(str(row.get("ability", "")), "mana_lance", "ability travels")
	assert_almost_eq(float(row.get("tick", 0.0)), 12.5, 0.0001, "tick travels")
	var origin: Vector3 = row.get("origin", Vector3.ZERO)
	var aim: Vector3 = row.get("aim", Vector3.ZERO)
	var target: Vector3 = row.get("target", Vector3.ZERO)
	assert_almost_eq(origin.x, 1.5, 0.0001, "origin x")
	assert_almost_eq(origin.z, -2.5, 0.0001, "origin z")
	assert_almost_eq(aim.z, -1.0, 0.0001, "aim z")
	assert_almost_eq(target.x, 3.0, 0.0001, "target x")
	assert_almost_eq(target.z, -4.0, 0.0001, "target z")
	assert_almost_eq(float(row.get("radius", 0.0)), 2.5, 0.0001, "radius travels")
	assert_almost_eq(float(row.get("reach", 0.0)), 14.0, 0.0001, "reach travels")
	assert_almost_eq(float(row.get("duration", 0.0)), 3.0, 0.0001, "duration travels")
	assert_almost_eq(float(row.get("delay", 0.0)), 0.0, 0.0001, "delay travels")
	assert_eq(str(row.get("element", "")), "fire", "element travels")


func test_a_nan_coordinate_is_refused() -> void:
	# The NaN is encoded like a hostile peer's would be: the codec carries it, so
	# the gate has to be the row, not the frame.
	var msg := CoopProtocol.cast_message(1, 1, "arcane_bolt", Vector3(NAN, 0.0, -2.5),
			Vector3(0.0, 0.0, -1.0), Vector3(0.0, 0.0, -2.5), 2.5, 14.0, 0.0, 0.0, "", 1.0)
	var back := CoopProtocol.decode(CoopProtocol.encode(msg))
	assert_true(back["ok"], "framing survives a NaN coordinate")
	assert_true(CoopProtocol.cast_row(back["state"]).is_empty(), "a NaN coordinate is refused")


func test_a_played_cast_sends_one_message_and_seq_grows() -> void:
	var main := _main("wizard")
	var stub := _attach_stub(main)
	var row := ClassKit.row("wizard", "arcane_bolt")
	_cast(main, row)
	assert_eq(stub.sent.size(), 1, "one echo per played cast")
	var first := _echoed(stub, 0)
	assert_eq(int(first.get("member", 0)), 1, "the echo names member one")
	assert_eq(str(first.get("ability", "")), "arcane_bolt", "and the spell")
	assert_eq(int(first.get("seq", 0)), 1, "the first seq is one")
	_cast(main, row)
	assert_eq(stub.sent.size(), 2, "a second cast is a second echo")
	var second := _echoed(stub, 1)
	assert_true(int(second.get("seq", 0)) > int(first.get("seq", 0)), "seq only grows")
	assert_eq(stub.unreliable.size(), 0, "the echo is reliable")
	main.free()


func test_a_cast_with_no_transport_still_draws_and_echoes_nothing() -> void:
	var main := _main("wizard")
	var row := ClassKit.row("wizard", "arcane_bolt")
	# A hosted run whose transport has not attached yet: nowhere to send.
	main.coop_host = CoopHost.new()
	_cast(main, row)
	assert_true(main.spell_fx.active_effects() > 0, "the effect still plays")
	assert_eq(main.cast_seq, 0, "no seq is spent without a transport")
	main.coop_host = null
	_cast(main, row)
	assert_true(main.spell_fx.active_effects() > 0, "and it draws with no host at all")
	assert_eq(main.cast_seq, 0, "and still spends no seq")
	main.free()


func test_a_finished_run_sends_nothing() -> void:
	var main := _main("wizard")
	var stub := _attach_stub(main)
	var row := ClassKit.row("wizard", "arcane_bolt")
	main._finished = true
	# `_play_cast` refuses before it stages anything, so drive the echo seam
	# itself: its own guard is what has to hold for a cast resolved on the way
	# into the summary.
	var ctx := {
		"origin": Vector3.ZERO,
		"aim": Vector3(0.0, 0.0, -1.0),
		"target": Vector3(0.0, 0.0, -5.0),
		"radius": 2.5,
		"reach": 14.0,
		"duration": 0.0,
		"delay": 0.0,
		"element": "",
	}
	main._echo_cast(main.party.member(1), "arcane_bolt", ctx)
	assert_eq(stub.sent.size(), 0, "a finished run echoes nothing")
	assert_eq(main.cast_seq, 0, "and consumes no seq")
	# Clear first: otherwise this reads the message the direct call above could
	# have sent, and passes whether or not the seam below does anything.
	stub.sent.clear()
	_cast(main, row)
	assert_eq(main.spell_fx.active_effects(), 0, "the seam did not stage the cast")
	assert_eq(stub.sent.size(), 0, "the play seam returns before it can echo")
	main.free()


func test_a_non_finite_cast_sends_nothing_and_spends_no_seq() -> void:
	# The encoder writes raw floats, so a non-finite number frames fine and is
	# only refused by `cast_row` on arrival. A cast the validator would drop must
	# not reach the wire at all: the guest would get nothing, and the seq spent on
	# it would be a gap it cannot place.
	var main := _main("wizard")
	var stub := _attach_stub(main)
	var ctx := {
		"origin": Vector3.ZERO,
		"aim": Vector3(0.0, 0.0, -1.0),
		"target": Vector3(NAN, 0.0, -5.0),
		"radius": 2.5,
		"reach": 14.0,
		"duration": 0.0,
		"delay": 0.0,
		"element": "",
	}
	main._echo_cast(main.party.member(1), "arcane_bolt", ctx)
	assert_eq(stub.sent.size(), 0, "a cast the validator would drop is not echoed")
	assert_eq(main.cast_seq, 0, "and spends no seq")
	# The four numbers take the same gate, not just the three points.
	ctx["target"] = Vector3(0.0, 0.0, -5.0)
	ctx["radius"] = INF
	main._echo_cast(main.party.member(1), "arcane_bolt", ctx)
	assert_eq(stub.sent.size(), 0, "a non-finite number is refused too")
	assert_eq(main.cast_seq, 0, "and spends no seq either")
	# Strictly increasing, never contiguous: the refused cast leaves no gap that
	# matters, so the next good cast is still seq 1.
	_cast(main, ClassKit.row("wizard", "arcane_bolt"))
	assert_eq(stub.sent.size(), 1, "the next good cast still echoes")
	assert_eq(int(_echoed(stub, 0).get("seq", 0)), 1, "and it is seq one")
	main.free()


func test_a_halo_cast_and_a_plain_cast_both_echo() -> void:
	# `_play_cast` returns early for the spells with no halo, so an echo placed
	# after that return would only ever send Zeal and Swiftness. Both sides of the
	# return are pinned here.
	var main := _main("cleric")
	var stub := _attach_stub(main)
	_cast(main, ClassKit.row("cleric", "arcane_bolt"))
	assert_eq(stub.sent.size(), 1, "a spell with no halo echoes")
	_cast(main, ClassKit.row("cleric", "zeal"))
	assert_eq(stub.sent.size(), 2, "and so does a halo spell")
	var echoed := _echoed(stub, 1)
	assert_eq(str(echoed.get("ability", "")), "zeal", "the halo spell is named")
	main.free()

func test_rally_echoes_the_cleric_and_revived_ally() -> void:
	var main := _main("cleric")
	var ally := main.spawn_guest_body(2, "wizard")
	ally.position = main.player.position + Vector3(4.0, 0.0, 0.0)
	ally.take_damage(500.0)
	main._apply_card_for(main.party.member(1), {
		"kind": "learn", "ability_id": "rally", "aspect": "speed", "ranks": 0,
	})
	var stub := _attach_stub(main)
	main.tick(RunClock.MAX_STEP)
	var rallies := []
	for i in stub.sent.size():
		var cast := _echoed(stub, i)
		if cast.get("ability") == "rally":
			rallies.append(cast)
	assert_eq(rallies.size(), 1, "one reliable Rally animation is sent")
	if rallies.size() == 1:
		assert_eq(rallies[0]["member"], 1, "the echo names the Cleric who cast")
		assert_eq(rallies[0]["target"], ally.position, "the echo lands on the ally")
		assert_eq(rallies[0]["element"], "", "Rally keeps its own gold effect")
	assert_eq(main.party.member(2).state, Party.State.ALIVE, "the host performed the revive")
	main.free()
