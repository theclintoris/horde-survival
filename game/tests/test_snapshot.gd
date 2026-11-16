extends TestCase

func test_roundtrip() -> void:
	var state := {"tick": 42, "players": [{"id": 1, "x": 1.5, "z": -2.0, "hp": 90.0, "level": 4}], "enemies": [{"id": 7, "x": 3.0, "z": 3.0, "hp": 12.0}]}
	var decoded := Snapshot.decode(Snapshot.encode(state))
	assert_true(decoded["ok"], "ok")
	assert_eq(decoded["state"]["tick"], 42, "tick")
	assert_almost_eq(decoded["state"]["players"][0]["x"], 1.5, 0.001, "x")

func test_garbage_is_rejected_not_crashed() -> void:
	var decoded := Snapshot.decode(PackedByteArray([1, 2, 3]))
	assert_eq(decoded["ok"], false, "garbage rejected")
	assert_true(decoded["error"] != "", "error text")
	# Eight bytes of noise is exactly the minimum length, and on 4.7.2
	# `bytes_to_var` decodes it silently to `true` - so the type guard, not the
	# length guard, is what rejects it. Pin that specifically.
	assert_eq(Snapshot.decode(PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8]))["ok"], false, "noise is not a state")
	# A Dictionary that merely has a `tick` key is not a snapshot either; pin the
	# numeric guard so a future cleanup cannot delete it silently.
	assert_eq(Snapshot.decode(Snapshot.encode({"tick": "later"}))["ok"], false, "non-numeric tick")
	var oversized := PackedByteArray()
	oversized.resize(70000)
	var refused := Snapshot.decode(oversized)
	assert_eq(refused["ok"], false, "oversized refused")
	assert_eq(str(refused["error"]), "Buffer too large.", "the size guard speaks")

func test_empty_is_rejected() -> void:
	assert_eq(Snapshot.decode(PackedByteArray())["ok"], false, "empty")
