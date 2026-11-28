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

## A peer is not trusted with a vector: a finite double like 1e308 becomes an
## infinity when it is narrowed into a Vector2, and `limit_length` on that writes
## NaN into a body, which poisons the horde's targeting. Clamp before narrowing.
func test_an_overflowing_input_is_clamped_and_never_writes_a_nan() -> void:
	var main := _host_run()
	var host := CoopHost.new()
	host.attach(RecordingTransport.new())
	main.coop_host = host
	var member := main.party.member(2)
	var before := member.wizard.position
	var overflow := {"kind": CoopProtocol.KIND_INPUT, "tick": 0.0, "x": 1e308, "z": 0.0, "seq": 1}
	host.on_message(main, 2, overflow)
	assert_true(member.wizard.position.is_finite(), "the body never takes a NaN pose")
	assert_true(absf(member.wizard.position.x - before.x) <= 0.3, "an overflowing vector moves at most one step")
	assert_eq(main.party.member(2).state, Party.State.ALIVE, "the body is unharmed")
	main.free()

## A guest that drops and comes back keeps its slot, so the host has to bring
## that body back: an OUT member would otherwise stay hidden and unsteerable.
func test_a_rejoining_guest_is_alive_and_can_steer_again() -> void:
	var main := _host_run()
	var host := CoopHost.new()
	host.attach(RecordingTransport.new())
	main.coop_host = host
	var member := main.party.member(2)
	for death in 3:
		main.apply_death(member)
	assert_true(member.is_out(), "three deaths take the guest out")
	assert_true(not main.session.players.has(2), "an out guest leaves the vote")
	var body := main.rejoin_guest_body(2)
	assert_true(body != null, "the rejoin returns a body")
	assert_true(member.is_alive(), "the rejoin is alive again")
	assert_true(member.wizard.health > 0.0, "at full health")
	assert_true(member.wizard.visible, "and visible")
	assert_true(main.session.players.has(2), "and back in the vote")
	assert_true(host.on_message(main, 2, CoopProtocol.input_message(Vector2(1.0, 0.0), main.clock.time, 1000)), "a reconnected peer steers again")
	assert_true(member.wizard.position.x > 0.0, "and the body moved")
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
	var offer_frames := 0
	for bytes in transport.reliable:
		var frame := CoopProtocol.decode(bytes)
		if CoopProtocol.kind_of(frame.get("state", {})) == CoopProtocol.KIND_OFFERS:
			offer_frames += 1
	assert_eq(offer_frames, 1, "the guest's offers travel reliably")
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

func test_a_client_addresses_peer_zero_to_the_server() -> void:
	var client := EnetTransport.new()
	# A client has no peer list: ENet's server is always peer 1, so peer 0 has to
	# resolve to it or every client-to-host datagram is dropped.
	assert_eq(client._resolve_target(0), [1], "peer 0 on a client is the server")
	assert_eq(client._resolve_target(7), [7], "an explicit peer id is preserved")
	var server := EnetTransport.new()
	server._host = true
	server._peer_ids.append(4)
	server._peer_ids.append(9)
	assert_eq(server._resolve_target(0), [4, 9], "the host fans peer 0 over every peer")
	# EnetTransport is RefCounted: it frees itself, and `free` here would raise.

func test_the_guest_takes_the_hosts_member_id() -> void:
	# A real host offer set, so the guest screen is opened with cards it can show.
	var seed_run := _host_run()
	seed_run.begin_party_pause()
	var offers: Array = seed_run.pick_offers(2).duplicate(true)
	var build: Dictionary = seed_run.party.member(2).build.as_context()
	seed_run.free()
	_clean_profile()

	var main := await _guest_in_tree()
	var transport := RecordingTransport.new()
	# The random ENet id the run observed. It is not a party id and must never
	# replace the member the host named.
	transport.local_id = 1240665928
	var guest := CoopGuest.new()
	guest.attach(main, transport)
	assert_eq(main.party.members[0].id, 2, "the local body is the host's member 2")
	var party_ids: Array[int] = []
	for member in main.party.members:
		party_ids.append(member.id)
	party_ids.sort()
	assert_eq(party_ids, [1, 2], "the guest starts with exactly the host's two ids")
	assert_eq(main.party.members.size(), 2, "the random ENet id added no third member")
	var host_row := CoopProtocol.player_row(
			1, "wizard", Vector3(3.0, 0.0, 1.0), 90.0, 90.0, 0.0, 1, 0.0, 0, 0, 0.0, "")
	var mine := CoopProtocol.player_row(
			2, "cleric", Vector3(0.0, 0.0, 0.0), 110.0, 110.0, 0.0, 1, 0.0, 0, 0, 0.0, "")
	var state := CoopProtocol.state_message(1.0, [host_row, mine], [], [], [], {}, [], false, "")
	transport.received.emit(1, CoopProtocol.encode(state))
	var ids: Array[int] = []
	for member in main.party.members:
		ids.append(member.id)
	ids.sort()
	assert_eq(ids, [1, 2], "exactly the host's two ids")
	assert_eq(main.party.members.size(), 2, "no third body")
	assert_eq(main.party.members[0].id, 2, "the local body stays 2")
	assert_almost_eq(main.party.member(1).wizard.position.x, 3.0, 0.0001, "the host body is placed")
	assert_eq(main.party.member(1).class_id, "wizard", "the host slot took the class its row names")
	# A row whose health cannot be a number is not a body.
	var inf_row := CoopProtocol.player_row(
			3, "wizard", Vector3.ZERO, INF, 100.0, 0.0, 1, 0.0, 0, 0, 0.0, "")
	var with_inf := CoopProtocol.state_message(
			1.1, [host_row, mine, inf_row], [], [], [], {}, [], false, "")
	transport.received.emit(1, CoopProtocol.encode(with_inf))
	assert_true(main.party.member(3) == null, "a non-finite row builds nothing")
	# The host's offers name picker 2; that is the guest's own member.
	assert_true(guest.on_offers(main, CoopProtocol.offers_message(2, offers, build, 2.0)),
			"offers for member 2 open")
	assert_true(main.screen != null, "the guest's card screen opened")
	assert_eq(guest.on_offers(main, CoopProtocol.offers_message(1, offers, build, 2.0)), false,
			"offers for the host are not the guest's")
	main._close_guest_offers()
	(Engine.get_main_loop() as SceneTree).paused = false
	main.free()
	_clean_profile()

## The observed two-player frame was 1432 bytes with a 1392 byte ENet MTU. The
## state must fit one datagram with the players, the boss and the runes kept.
func test_a_full_state_frame_fits_one_datagram() -> void:
	var main := _host_run()
	var transport := RecordingTransport.new()
	var host := CoopHost.new()
	host.attach(transport)
	main.coop_host = host
	for i in 60:
		var enemy := Enemy.new()
		main.spawner.add_child(enemy)
		enemy.position = Vector3(float(i % 10) * 2.0, 0.0, float(i / 10) * 2.0)
		enemy.health = enemy.max_health
	for i in 40:
		main.gems.drop(Vector3(float(i), 0.0, float(i + 1)), 1.0)
	var boss := Enemy.new()
	boss.health = boss.max_health
	main.add_child(boss)
	main._boss = boss
	var state := host.state_for(main)
	var bytes := CoopProtocol.encode(state)
	assert_true(bytes.size() <= 1200, "one datagram: %d bytes" % bytes.size())
	var decoded := CoopProtocol.decode(bytes)
	assert_true(bool(decoded.get("ok", false)), "the fitted frame still decodes")
	var back: Dictionary = decoded.get("state", {})
	assert_eq(CoopProtocol.kind_of(back), CoopProtocol.KIND_STATE, "still a state")
	assert_eq(back.get("players", []).size(), 2, "both players are always kept")
	assert_eq(int(back.get("boss", {}).get("id", -1)), host.wire_id(boss.get_instance_id()),
			"the boss is always kept")
	main.free()
	_clean_profile()

func test_a_summary_from_the_wire_is_ignored_on_the_host() -> void:
	var main := _host_run()
	var before := main.meta.gold
	var forged := {
		"kind": CoopProtocol.KIND_SUMMARY,
		"tick": 1.0,
		"survived": true,
		"gold": 999999,
		"kills": 999999,
		"clock": 1.0,
	}
	main._on_coop_message(2, CoopProtocol.encode(forged))
	assert_eq(main.meta.gold, before, "the host banks nothing from a peer")
	assert_eq(main._finished, false, "the host's run did not end")
	main.free()
	_clean_profile()

func test_a_malformed_summary_is_ignored_on_the_guest() -> void:
	var main := await _guest_in_tree()
	var tree := Engine.get_main_loop() as SceneTree
	var before := main.meta.gold
	var bad := {
		"kind": CoopProtocol.KIND_SUMMARY,
		"tick": 1.0,
		"survived": true,
		"gold": "all of it",
		"kills": 4.0,
		"clock": 1.0,
	}
	main._on_coop_message(1, CoopProtocol.encode(bad))
	assert_eq(main.meta.gold, before, "a non-numeric gold is not banked")
	assert_eq(main._finished, false, "a malformed summary does not end the run")
	bad["gold"] = INF
	main._on_coop_message(1, CoopProtocol.encode(bad))
	assert_eq(main.meta.gold, before, "an infinite gold is not banked")
	assert_eq(main._finished, false, "the run is still live")
	# A well-typed but hostile summary is clamped rather than trusted.
	var clamped := {
		"kind": CoopProtocol.KIND_SUMMARY,
		"tick": 1.0,
		"survived": true,
		"gold": -500,
		"kills": -9,
		"clock": 1.0,
	}
	main._on_coop_message(1, CoopProtocol.encode(clamped))
	assert_eq(main.meta.gold, before, "negative gold clamps to zero")
	assert_eq(main._finished, true, "the host's verdict still ends the guest run")
	tree.paused = false
	main.free()
	_clean_profile()

func test_the_host_caps_a_guests_input_rate_and_ignores_stale_seq() -> void:
	var main := _host_run()
	var host := CoopHost.new()
	var member := main.party.member(2)
	var start := member.wizard.position.x
	var accepted := 0
	for seq in range(1, 41):
		if host.on_message(main, 2, CoopProtocol.input_message(Vector2(1.0, 0.0), main.clock.time, seq)):
			accepted += 1
	assert_eq(accepted, int(host.send_hz), "one second's worth of steps is accepted")
	var travelled := member.wizard.position.x - start
	# The guest's class baseline is part of its speed now, so the expected
	# distance is the body's own multiplier rather than the bare constant.
	assert_almost_eq(travelled, Wizard.SPEED * member.wizard.speed_multiplier * (1.0 / host.send_hz) * float(accepted), 0.01,
			"the extra packets bought no distance")
	# A late datagram inside a fresh rate window is still refused by seq.
	main.clock.time = 1.0
	var before := member.wizard.position.x
	assert_eq(host.on_message(main, 2, CoopProtocol.input_message(Vector2(1.0, 0.0), 1.0, 20)), false,
			"a stale seq is refused")
	assert_almost_eq(member.wizard.position.x, before, 0.001, "a stale datagram moved nothing")
	assert_true(host.on_message(main, 2, CoopProtocol.input_message(Vector2(1.0, 0.0), 1.0, 21)),
			"a fresh seq is accepted")
	main.free()
	_clean_profile()

func test_offers_and_forced_travel_reliably() -> void:
	var main := _host_run()
	var transport := RecordingTransport.new()
	var host := CoopHost.new()
	host.attach(transport)
	main.coop_host = host
	main.begin_party_pause()
	var offers := 0
	for bytes in transport.reliable:
		var frame := CoopProtocol.decode(bytes)
		if CoopProtocol.kind_of(frame.get("state", {})) == CoopProtocol.KIND_OFFERS:
			offers += 1
	assert_eq(offers, 1, "the guest's offers arrive over the reliable channel")
	assert_true(not main.pick_offers(2).is_empty(), "the guest was offered cards")
	main.tick_pick_timer(main.pick_seconds + 1.0)
	var forced := 0
	for bytes in transport.reliable:
		var frame := CoopProtocol.decode(bytes)
		if CoopProtocol.kind_of(frame.get("state", {})) == CoopProtocol.KIND_FORCED:
			forced += 1
	assert_true(forced >= 1, "the host's forced pick arrives reliably")
	main.free()
	_clean_profile()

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
