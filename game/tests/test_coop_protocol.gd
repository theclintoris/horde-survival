# game/tests/test_coop_protocol.gd
extends TestCase

func test_a_player_row_round_trips_every_field() -> void:
	var row := CoopProtocol.player_row(1, "cleric", Vector3(1.5, 0.0, -2.5), 55.0, 110.0, 12.0, 4, 0.25, CoopProtocol.STATE_DOWNED, 2, 0.6, "Mace 1 · Mend 2")
	var msg := CoopProtocol.state_message(1.0, [row], [], [], [], {}, [], false, "")
	var back := CoopProtocol.decode(CoopProtocol.encode(msg))
	assert_true(back["ok"], "state with a row encodes and decodes")
	var decoded: Array = back["state"]["players"][0]
	assert_eq(decoded[0], 1, "id travels")
	assert_eq(decoded[1], "cleric", "class_id travels")
	assert_almost_eq(decoded[2], 1.5, 0.0001, "x travels")
	assert_almost_eq(decoded[3], -2.5, 0.0001, "z travels")
	assert_almost_eq(decoded[4], 55.0, 0.0001, "health travels")
	assert_almost_eq(decoded[5], 110.0, 0.0001, "max_health travels")
	assert_almost_eq(decoded[6], 12.0, 0.0001, "shield travels")
	assert_eq(decoded[7], 4, "level travels")
	assert_almost_eq(decoded[8], 0.25, 0.0001, "xp_fraction travels")
	assert_eq(decoded[9], CoopProtocol.STATE_DOWNED, "state travels")
	assert_eq(decoded[10], 2, "deaths travel")
	assert_almost_eq(decoded[11], 0.6, 0.0001, "revive progress travels")
	assert_eq(decoded[12], "Mace 1 · Mend 2", "ability line travels")

func test_an_enemy_row_keeps_health_as_a_fraction() -> void:
	var row := CoopProtocol.enemy_row(7, 2, Vector3(3.0, 0.0, 4.0), 0.5, true, 3)
	assert_eq(row.size(), 7, "row shape")
	assert_almost_eq(row[4], 0.5, 0.0001, "health fraction, not absolute")

func test_a_state_message_decodes_through_snapshot() -> void:
	var msg := CoopProtocol.state_message(12.5, [], [], [], [], {}, [], false, "")
	var back := CoopProtocol.decode(CoopProtocol.encode(msg))
	assert_true(back["ok"], "encodes and decodes")
	assert_almost_eq(back["state"]["tick"], 12.5, 0.0001, "tick travels")
	assert_eq(back["state"]["kind"], "state", "kind travels")

func test_an_input_message_round_trips_with_its_tick() -> void:
	var msg := {"kind": "input", "tick": 4.25, "seq": 3, "move": Vector2(0.3, -1.0)}
	var back := CoopProtocol.decode(CoopProtocol.encode(msg))
	assert_true(back["ok"], "input message frames")
	assert_eq(CoopProtocol.kind_of(back["state"]), "input", "kind travels")
	assert_almost_eq(back["state"]["tick"], 4.25, 0.0001, "tick travels")
	assert_eq(back["state"]["seq"], 3, "seq travels")
	var move: Variant = back["state"]["move"]
	assert_true(move is Vector2, "move stays a Vector2")
	if move is Vector2:
		assert_almost_eq(move.x, 0.3, 0.0001, "move x travels")
		assert_almost_eq(move.y, -1.0, 0.0001, "move y travels")

func test_a_state_message_at_the_worst_case_fits_the_budget() -> void:
	var players: Array = []
	for i in 2:
		players.append(CoopProtocol.player_row(i + 1, "cleric", Vector3(i, 0, 0), 110.0, 110.0, 40.0, 12, 0.9, 0, 0, 0.0, "Mace 12 · Mend 6 · Warding Light 3"))
	var enemies: Array = []
	for i in 60:
		enemies.append(CoopProtocol.enemy_row(i, 1, Vector3(i, 0, i), 0.75, i % 5 == 0, 2))
	var gems: Array = []
	for i in 40:
		gems.append([i, float(i), 0.0, float(i)])
	var bytes := CoopProtocol.encode(CoopProtocol.state_message(899.9, players, enemies, gems, [], {"id": 0, "health_fraction": 0.9}, [], false, ""))
	assert_true(bytes.size() > 0, "worst case produced bytes")
	var back := CoopProtocol.decode(bytes)
	assert_true(back["ok"], "worst case decodes")
	assert_eq(back["state"]["players"].size(), 2, "witnesses 2 players")
	assert_eq(back["state"]["enemies"].size(), 60, "witnesses 60 enemies")
	assert_eq(back["state"]["gems"].size(), 40, "witnesses 40 gems")
	assert_true(bytes.size() <= Snapshot.MAX_BYTES, "worst case fits 64 KiB: %d" % bytes.size())

func test_an_unknown_kind_is_reported_not_guessed() -> void:
	var back := CoopProtocol.decode(CoopProtocol.encode({"kind": "mystery", "tick": 1.0}))
	assert_true(back["ok"], "framing is still valid")
	assert_eq(CoopProtocol.kind_of(back["state"]), "", "unknown kind resolves to empty")

func test_kind_of_reads_a_known_message() -> void:
	var msg := CoopProtocol.state_message(1.0, [], [], [], [], {}, [], true, "scroll")
	assert_eq(CoopProtocol.kind_of(msg), "state", "kind is readable")
	assert_true(msg["paused"], "paused flag is present")
	assert_eq(msg["reason"], "scroll", "reason is present")
