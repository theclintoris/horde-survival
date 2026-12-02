extends TestCase

class Capture extends Transport:
	var frames: Array = []
	func send(peer_id: int, packet: PackedByteArray) -> void:
		frames.append([peer_id, CoopProtocol.decode(packet)["state"]])

func test_host_assigns_distinct_seats_and_classes_to_three_guests() -> void:
	var main := Main.new()
	main.profile_path = "user://test_four_host.json"
	main.start_run("wizard")
	main.coop = CoopSession.new()
	main.add_child(main.coop)
	main.coop.role = "host"
	var capture := Capture.new()
	main.coop.transport = capture
	main.coop.host = CoopHost.new()
	main.coop.attach_run(main)
	for peer: int in [101, 202, 303]:
		main.coop._on_peer_joined(peer)
	main.coop.learn_guest_class(101, "cleric")
	main.coop.learn_guest_class(202, "knight")
	main.coop.learn_guest_class(303, "bard")
	assert_eq(main.party.members.size(), 4, "host and three guests")
	assert_eq(main.party.member(2).class_id, "cleric", "seat 2 keeps its own class")
	assert_eq(main.party.member(3).class_id, "knight", "seat 3 keeps its own class")
	assert_eq(main.party.member(4).class_id, "bard", "seat 4 keeps its own class")
	assert_eq(main.coop.peer_for_member(4), 303, "control frames go to the owning peer")
	assert_true(main.party.member(3).wizard.position != main.party.member(4).wizard.position, "guests have distinct spawn points")

	main.begin_party_pause()
	assert_eq(main.picker_ids(), [1, 2, 3, 4], "all seats get offers")
	assert_true(main.submit_pick(1, 0) and main.submit_pick(2, 0) and main.submit_pick(3, 0), "first three picks land")
	assert_true(main.clock.paused, "last guest still has a vote")
	assert_true(main.submit_pick(4, 0), "last vote lands")
	assert_true(not main.clock.paused, "everyone resumes after fourth pick")

	main._on_peer_left(202)
	main.coop._on_peer_left(202)
	main.run_score.add_damage(3, "longsword", 30.0, true)
	main.coop._on_peer_joined(404)
	main.coop.learn_guest_class(404, "ranger")
	assert_eq(main.party.member(3).class_id, "ranger", "free seat can admit a new guest")
	assert_eq(main.coop.peer_for_member(3), 404, "new owner")
	assert_eq(main.run_score.row_for(3)["kills"], 0, "new guest does not inherit kills")
	main.free()

func test_guest_four_receives_its_own_body_xp_and_offers() -> void:
	var main := Main.new()
	main.profile_path = "user://test_four_guest.json"
	main.remote = true
	main.start_run("bard")
	var link := Capture.new()
	link.local_id = 404
	main.coop = CoopSession.new()
	main.add_child(main.coop)
	main.coop.role = "guest"
	main.coop.guest = CoopGuest.new()
	main.coop.transport = link
	main.coop.attach_run(main)
	main.coop._on_lobby_message(1, CoopProtocol.encode(CoopProtocol.seat_message(4)))
	assert_eq(main.player, main.party.member(4).wizard, "seat assignment preserves the real local body")
	var players: Array = []
	for i in range(1, 5):
		var hero: String = ["wizard", "cleric", "knight", "bard"][i - 1]
		players.append(CoopProtocol.player_row(i, hero, Vector3(i * 3.0, 0.0, 0.0),
				60.0, 100.0, 0.0, 3, 0.25, 0, 0, 0.0, ""))
	main.guest.apply(CoopProtocol.state_message(7.0, players, [], [], [], {}, [], false, ""))
	assert_eq(main.party.members.size(), 4, "all replicated bodies are accounted for")
	assert_eq(main.player.position.x, 12.0, "its own position came from row four")
	assert_eq(main.xp.level, 3, "shared level is shown to the guest")
	assert_almost_eq(main.xp_fraction(), 0.25, 0.001, "shared progress is shown to the guest")
	main.guest.send_pick(0, 7.0)
	assert_eq(link.frames[0][1]["player"], 4, "card request carries the correct seat")
	main.free()
