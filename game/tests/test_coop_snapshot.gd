extends TestCase

class Capture extends Transport:
	var sent: Array = []
	var target := 0
	func send(peer_id: int, bytes: PackedByteArray) -> void:
		sent.append([peer_id, bytes])
		target = peer_id

func _host() -> Array:
	var main := Main.new()
	main.profile_path = "user://test_meta_coop_snapshot.json"
	main.start_run("wizard")
	main.spawn_guest_body(2, "cleric")
	var transport := Capture.new()
	var coop := CoopHost.new()
	coop.attach(transport)
	return [main, coop, transport]

func test_a_state_names_both_bodies() -> void:
	var setup := _host()
	var state: Dictionary = setup[1].state_for(setup[0])
	assert_eq(state["kind"], "state", "kind")
	assert_eq(state["players"].size(), 2, "two player rows")
	assert_eq(state["players"][0][0], 1, "host id")
	assert_eq(state["players"][1][0], 2, "guest id")
	assert_eq(state["players"][1][1], "cleric", "guest class")
	setup[0].free()

func test_the_host_is_player_one() -> void:
	var setup := _host()
	var main: Main = setup[0]
	assert_eq(main.party.members[0].id, 1, "the host member is player one")
	var state: Dictionary = setup[1].state_for(main)
	assert_eq(state["players"][0][0], 1, "the state row carries player one")
	main.free()

func test_ids_are_stable_and_never_reused() -> void:
	var setup := _host()
	var main: Main = setup[0]
	var coop: CoopHost = setup[1]
	var enemy := Enemy.new()
	main.add_child(enemy)
	var first := coop.wire_id(enemy.get_instance_id())
	var second := coop.wire_id(enemy.get_instance_id())
	assert_eq(first, second, "same instance keeps its id")
	enemy.free()
	var other := Enemy.new()
	main.add_child(other)
	assert_true(coop.wire_id(other.get_instance_id()) > first, "a new instance gets a new id")
	main.free()

func test_the_tick_is_rate_limited() -> void:
	var setup := _host()
	var coop: CoopHost = setup[1]
	var transport: Capture = setup[2]
	for i in 60:
		coop.tick(setup[0], 1.0 / 60.0)
	assert_true(transport.sent.size() >= 19 and transport.sent.size() <= 21, "≈20 packets, got %d" % transport.sent.size())
	setup[0].free()

func test_an_oversize_frame_is_dropped_not_truncated() -> void:
	var setup := _host()
	var coop: CoopHost = setup[1]
	coop.max_bytes = 8
	coop.tick(setup[0], 0.05)
	assert_eq(setup[2].sent.size(), 0, "nothing sent when the frame cannot fit")
	setup[0].free()

func test_the_summary_carries_the_payout() -> void:
	var setup := _host()
	var main: Main = setup[0]
	main.run_score.add_damage(1, "arcane_bolt", 3.5)
	main.run_score.add_damage(2, "mace", 41.0)
	var decoded := CoopProtocol.decode(CoopProtocol.encode(setup[1].summary_for(main, true)))
	assert_true(decoded["ok"], "summary decodes")
	var msg: Dictionary = decoded["state"]
	assert_eq(msg["scores"][2]["abilities"]["mace"], 41.0, "guest weapon carries its own total")
	assert_eq(msg["scores"][1][&"damage_dealt"], 3.5, "the host row travels")
	assert_eq(msg["scores"][2][&"damage_dealt"], 41.0, "the guest row travels separately")
	assert_eq(msg["kind"], "summary", "kind")
	assert_true(msg.has("gold"), "gold travels")
	assert_true(msg.has("survived"), "outcome travels")
	setup[0].free()

func test_a_forced_pick_names_the_player_and_the_index() -> void:
	var setup := _host()
	var msg: Dictionary = setup[1].forced_pick(2, 3)
	assert_eq(msg["kind"], "forced", "kind")
	assert_eq(msg["player"], 2, "player")
	assert_eq(msg["index"], 3, "index")
	setup[0].free()
