extends TestCase

func test_roundtrip() -> void:
	var state := {
		"tick": 42,
		"players": [{"id": 1, "x": 1.5, "z": -2.0, "hp": 90.0, "level": 4}],
		"enemies": [{"id": 7, "x": 3.0, "z": 3.0, "hp": 12.0}],
		"meta": {"seed": 9, "wave": 2},
	}
	var decoded := Snapshot.decode(Snapshot.encode(state))
	assert_true(decoded["ok"], "ok")
	assert_eq(decoded["state"]["tick"], 42, "tick")
	assert_almost_eq(decoded["state"]["players"][0]["x"], 1.5, 0.001, "x")
	# A shallow field check would let a codec that mangles nested containers
	# pass, so compare the whole state, nested array and dictionary included.
	assert_eq(decoded["state"], state, "nested state survives the round trip")

func test_garbage_is_rejected_not_crashed() -> void:
	var decoded := Snapshot.decode(PackedByteArray([1, 2, 3]))
	assert_eq(decoded["ok"], false, "garbage rejected")
	assert_eq(str(decoded["error"]), "Buffer too small.", "short buffer speaks")
	# Empty is the shortest short buffer; pin the same guard, not just "not ok".
	var empty := Snapshot.decode(PackedByteArray())
	assert_eq(empty["ok"], false, "empty rejected")
	assert_eq(str(empty["error"]), "Buffer too small.", "empty buffer speaks")
	# A Dictionary that merely has a `tick` key is not a snapshot; pin the
	# numeric guard so a future cleanup cannot delete it silently.
	var non_numeric := Snapshot.decode(Snapshot.encode({"tick": "later"}))
	assert_eq(non_numeric["ok"], false, "non-numeric tick")
	assert_eq(str(non_numeric["error"]), "State tick is not a number.", "numeric guard speaks")
	var no_tick := Snapshot.decode(Snapshot.encode({"players": []}))
	assert_eq(no_tick["ok"], false, "dictionary without a tick is not a state")
	assert_eq(str(no_tick["error"]), "State has no tick.", "tick guard speaks")
	# Exactly MAX_BYTES is legal: the guard is `>`, not `>=`. The fixture
	# assertion fails loudly if the wire format changes the header overhead,
	# instead of silently moving the boundary off MAX_BYTES.
	var at_limit_state: Dictionary = {"tick": 123456, "blob": ""}
	var overhead := Snapshot.encode(at_limit_state).size()
	at_limit_state["blob"] = "a".repeat(Snapshot.MAX_BYTES - overhead)
	var at_limit := Snapshot.encode(at_limit_state)
	assert_eq(at_limit.size(), Snapshot.MAX_BYTES, "fixture sits on the boundary")
	assert_true(Snapshot.decode(at_limit)["ok"], "a buffer of exactly MAX_BYTES decodes")
	var over_limit := at_limit.duplicate()
	over_limit.append(0)
	var refused := Snapshot.decode(over_limit)
	assert_eq(refused["ok"], false, "oversized refused")
	assert_eq(str(refused["error"]), "Buffer too large.", "the size guard speaks")

func test_eight_byte_noise_is_not_a_state() -> void:
	# Eight bytes of noise is exactly the minimum length, and on 4.7.2
	# `bytes_to_var` decodes it silently to `true`. This assertion must sit in
	# its own test, with the decode as the very first statement, so deleting the
	# type guard crashes before any assertion is counted: the runner then
	# reports "ran no assertions" rather than passing on earlier checks.
	var decoded := Snapshot.decode(PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8]))
	assert_eq(decoded["ok"], false, "noise is not a state")
	assert_eq(str(decoded["error"]), "Not a state dictionary.", "type guard speaks")
