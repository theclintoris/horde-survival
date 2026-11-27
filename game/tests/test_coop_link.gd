extends TestCase

## The seams that turn two built halves of co-op into one run: the host's frame
## clock, the guest's input and pick, the offers round trip, a join that nobody
## answers, and a peer who leaves. Each test drives the real class, not a mock of
## the thing under test; only the transport is a double, because a socket is not
## deterministic.

const PROFILE := "user://test_meta_coop_link.json"

func _clean_profile() -> void:
	if FileAccess.file_exists(PROFILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROFILE))

func _host_run() -> Main:
	_clean_profile()
	var main := Main.new()
	main.profile_path = PROFILE
	main.start_run("wizard")
	main.spawn_guest_body(2, "cleric")
	return main

func _guest_run() -> Main:
	_clean_profile()
	var main := Main.new()
	main.profile_path = PROFILE
	main.remote = true
	main.start_run("cleric")
	return main

func _guest_in_tree() -> Main:
	var tree := Engine.get_main_loop() as SceneTree
	_clean_profile()
	var main := Main.new()
	main.profile_path = PROFILE
	main.remote = true
	tree.root.add_child(main)
	main.start_run("cleric")
	await tree.process_frame
	return main

func _card_view_of(main: Main) -> CardScreen:
	for child in main.get_children():
		if child is CardScreen:
			return child
	return null

func _actions_of(main: Main) -> Control:
	var view := _card_view_of(main)
	if view == null or not view.has_node("Actions"):
		return null
	return view.get_node("Actions") as Control

func test_the_host_sends_a_state_frame_from_the_run() -> void:
	var main := _host_run()
	var transport := RecordingTransport.new()
	transport.local_id = 1
	var host := CoopHost.new()
	host.attach(transport)
	main.coop_host = host
	# Two MAX_STEP ticks cover one send interval at the host's 20 Hz.
	main.tick(RunClock.MAX_STEP)
	main.tick(RunClock.MAX_STEP)
	assert_true(not transport.unreliable.is_empty(), "the host put a state frame on the wire")
	if transport.unreliable.is_empty():
		main.free()
		return
	var decoded := CoopProtocol.decode(transport.unreliable[transport.unreliable.size() - 1])
	assert_true(bool(decoded.get("ok", false)), "the frame decodes")
	var state: Dictionary = decoded.get("state", {})
	assert_eq(CoopProtocol.kind_of(state), CoopProtocol.KIND_STATE, "a state message")
	var players: Array = state.get("players", [])
	assert_eq(players.size(), 2, "both party members are in the frame")
	main.free()

func test_a_guest_input_moves_the_hosts_guest_body() -> void:
	var main := _host_run()
	var transport := RecordingTransport.new()
	transport.local_id = 1
	var host := CoopHost.new()
	host.attach(transport)
	main.coop_host = host
	if not host.has_method("on_message"):
		assert_true(false, "CoopHost accepts an inbound message")
		main.free()
		return
	var member := main.party.member(2)
	var start := member.wizard.position
	assert_true(host.on_message(main, 2, CoopProtocol.input_message(Vector2(1.0, 0.0), 0.0, 1)), "input accepted")
	assert_true(member.wizard.position.x > start.x + 0.1, "the guest's body moved on the host")
	# A downed member cannot steer.
	main.party.on_defeated(2)
	var downed := member.wizard.position
	assert_eq(host.on_message(main, 2, CoopProtocol.input_message(Vector2(1.0, 0.0), 0.0, 2)), false, "downed ignored")
	assert_almost_eq(member.wizard.position.x, downed.x, 0.001, "downed body stayed put")
	member.revive()
	# A paused run cannot steer.
	main.clock.pause()
	var paused := member.wizard.position
	assert_eq(host.on_message(main, 2, CoopProtocol.input_message(Vector2(1.0, 0.0), 0.0, 3)), false, "paused ignored")
	assert_almost_eq(member.wizard.position.x, paused.x, 0.001, "paused body stayed put")
	main.clock.resume()
	# Malformed input is dropped, not trusted.
	var malformed := {"kind": CoopProtocol.KIND_INPUT, "tick": 0.0, "x": "left", "z": 0.0, "seq": 4}
	assert_eq(host.on_message(main, 2, malformed), false, "non-numeric input refused")
	assert_almost_eq(member.wizard.position.x, paused.x, 0.001, "malformed input moved nothing")
	main.free()

func test_a_guest_pick_is_accepted_only_from_its_own_offers() -> void:
	var main := _host_run()
	var transport := RecordingTransport.new()
	transport.local_id = 1
	var host := CoopHost.new()
	host.attach(transport)
	main.coop_host = host
	if not host.has_method("on_message"):
		assert_true(false, "CoopHost accepts an inbound message")
		main.free()
		return
	main.begin_party_pause()
	var offers: Array = main.pick_offers(2)
	assert_true(not offers.is_empty(), "the guest was offered cards")
	if offers.is_empty():
		main.free()
		return
	var before := var_to_str(main.party.member(2).build.as_context())
	assert_true(host.on_message(main, 2, CoopProtocol.pick_message(2, 0, main.clock.time)), "the guest's pick is accepted")
	assert_eq(int(main.session.picks.get(2, -1)), 0, "the pick is recorded against the guest")
	assert_eq(host.on_message(main, 2, CoopProtocol.pick_message(2, offers.size(), main.clock.time)), false, "an index that was not offered is refused")
	assert_eq(int(main.session.picks.get(2, -1)), 0, "the refused pick did not overwrite the first")
	assert_eq(host.on_message(main, 3, CoopProtocol.pick_message(3, 0, main.clock.time)), false, "a peer with no member is refused")
	assert_true(main.submit_pick(1, 0), "the host picks too")
	assert_eq(main.session.resolved(), true, "both picks resolved the pause")
	var after := var_to_str(main.party.member(2).build.as_context())
	assert_true(before != after, "the guest's card was applied to the guest's build")
	main.free()

func test_the_guest_opens_the_hosts_offers_and_closes_on_forced() -> void:
	var host_run := _host_run()
	host_run.begin_party_pause()
	var offers: Array = host_run.pick_offers(2).duplicate(true)
	var build: Dictionary = host_run.party.member(2).build.as_context()
	host_run.free()
	var main := await _guest_in_tree()
	var transport := RecordingTransport.new()
	transport.local_id = 2
	var guest := CoopGuest.new()
	guest.attach(main, transport)
	if not guest.has_method("on_offers"):
		assert_true(false, "CoopGuest opens the host's offers")
		main.free()
		return
	var tree := Engine.get_main_loop() as SceneTree
	assert_true(guest.on_offers(main, CoopProtocol.offers_message(2, offers, build, 4.0)), "offers accepted")
	assert_true(main.screen != null, "the guest has a card screen")
	if main.screen != null:
		assert_eq(main.screen.offers.size(), offers.size(), "the host's offers, not a local draw")
		assert_almost_eq(main.screen.seconds_left, 20.0, 0.001, "the host's twenty second budget")
	var view := _card_view_of(main)
	assert_true(view != null, "the guest sees the cards")
	var actions := _actions_of(main)
	assert_true(actions != null, "the screen has an actions row")
	if actions != null:
		assert_true(not actions.visible, "the guest never gets the draft toolbox")
	if view != null:
		view.choose(0)
	assert_eq(transport.reliable.size(), 1, "the guest sent its pick to the host")
	if transport.reliable.size() == 1:
		var decoded := CoopProtocol.decode(transport.reliable[0])
		var pick: Dictionary = decoded.get("state", {})
		assert_eq(CoopProtocol.kind_of(pick), CoopProtocol.KIND_PICK, "a pick message")
		assert_eq(int(pick.get("index", -1)), 0, "the chosen index")
	# Forced closes the screen even when the guest is still looking at it.
	guest.on_forced(main, CoopHost.new().forced_pick(2, 1, 5.0))
	assert_eq(main.screen, null, "the forced card closed the model")
	assert_eq(main._card_view, null, "the forced card closed the view")
	# A resumed host state also closes a pause the guest opened again.
	assert_true(guest.on_offers(main, CoopProtocol.offers_message(2, offers, build, 6.0)), "offers reopened")
	assert_true(main.screen != null, "the guest is paused again")
	var resumed := CoopProtocol.state_message(6.0, [], [], [], [], {}, [], false, "")
	main._on_coop_message(1, CoopProtocol.encode(resumed))
	assert_eq(main.screen, null, "a state with paused false resumed the guest")
	tree.paused = false
	main.free()

func test_a_join_that_nobody_answers_reports_a_failure() -> void:
	var session := CoopSession.new()
	if not session.has_signal("failed"):
		assert_true(false, "CoopSession reports a failed join")
		session.free()
		return
	var reasons: Array[String] = []
	session.failed.connect(func(reason: String) -> void: reasons.append(reason))
	var started := Time.get_ticks_msec()
	var joined := session.join_session_with(EnetTransport.new(), "127.0.0.1", 7791)
	var elapsed := Time.get_ticks_msec() - started
	assert_true(not joined, "an unanswered join is not a success")
	assert_true(not reasons.is_empty(), "the failure was reported")
	assert_true(elapsed < 8000, "the failure arrived inside the timeout")
	if not joined:
		assert_true(session.error != "", "the lobby has a reason to show")
	session.stop()
	session.free()

func test_a_peer_leaving_removes_it_from_the_party_without_a_death() -> void:
	var main := _host_run()
	var session := CoopSession.new()
	session._peer_members[7] = 2
	main.coop = session
	var member := main.party.member(2)
	var body: Wizard = member.wizard
	var deaths := member.deaths
	main._on_peer_left(7)
	assert_eq(member.state, PartyMember.State.OUT, "the departed member is out")
	assert_eq(member.deaths, deaths, "leaving is not a death")
	assert_almost_eq(member.revive_progress, 0.0, 0.001, "no revive bar keeps waiting")
	assert_true(not body.visible, "the body is gone")
	assert_true(not main.session.players.has(2), "the vote no longer waits for it")
	assert_true(not main.picker_ids().has(2), "the departed member cannot draw")
	main.coop = null
	session.free()
	main.free()

## Records outgoing frames without a socket. A real loopback pair is the other
## option, but it makes the host's 20 Hz accumulator depend on wall time.
class RecordingTransport extends Transport:
	var unreliable: Array[PackedByteArray] = []
	var reliable: Array[PackedByteArray] = []
	var closed := false
	var connected := true

	func host(_port: int) -> void:
		_host = true
		local_id = 1

	func join(_ip: String, _port: int) -> void:
		_host = false
		local_id = 2

	func close() -> void:
		closed = true

	func has_peer() -> bool:
		return connected

	func send(_peer_id: int, bytes: PackedByteArray) -> void:
		reliable.append(bytes)

	func send_unreliable(_peer_id: int, bytes: PackedByteArray) -> void:
		unreliable.append(bytes)
