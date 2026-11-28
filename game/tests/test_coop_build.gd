extends TestCase

## The guest's own build: the host lands the card on its copy of the guest
## member, so the guest's bar would otherwise show the opener all run. These
## tests drive the real classes; only the transport is a double.

const PROFILE := "user://test_meta_coop_build.json"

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

func _handler(main: Main) -> CoopGuest:
	var handler := CoopGuest.new()
	handler.attach(main, RecordingTransport.new())
	return handler

func _last_build_frame(transport: RecordingTransport) -> Dictionary:
	for i in range(transport.reliable.size() - 1, -1, -1):
		var decoded := CoopProtocol.decode(transport.reliable[i])
		if not bool(decoded.get("ok", false)):
			continue
		var message: Dictionary = decoded.get("state", {})
		if CoopProtocol.kind_of(message) == CoopProtocol.KIND_BUILD:
			return message
	return {}

func test_a_build_message_round_trips() -> void:
	var rows := [{"ability_id": "mace", "aspects": {"strength": 3}, "imbue": "Fire", "second_imbue": ""}]
	var decoded := CoopProtocol.decode(CoopProtocol.encode(CoopProtocol.build_message(2, rows, 12.5)))
	assert_true(bool(decoded.get("ok", false)), "the frame decodes")
	var message: Dictionary = decoded.get("state", {})
	assert_eq(CoopProtocol.kind_of(message), CoopProtocol.KIND_BUILD, "a build frame")
	assert_eq(int(message.get("player", 0)), 2, "for the guest member")
	assert_eq((message.get("abilities", []) as Array).size(), 1, "one row")

func test_loading_rows_replaces_the_build() -> void:
	var build := BuildState.new()
	assert_true(build.load_abilities([
		{"ability_id": "mace", "aspects": {"strength": 3, "reach": 1}, "imbue": "Fire"},
		{"ability_id": "mend", "aspects": {"strength": 2}, "imbue": ""},
	]), "the rows load")
	assert_eq(build.abilities.size(), 2, "two spells")
	assert_eq(build.level_of("mace"), 5, "three strength and one reach make level five")
	assert_eq(build.rank_of("mend", "strength"), 2, "mend's strength")
	assert_eq(str(build.abilities[0].get("imbue", "")), "Fire", "the imbue travels")

func test_a_bad_row_leaves_the_build_alone() -> void:
	var build := BuildState.new()
	build.load_abilities([{"ability_id": "mace", "aspects": {"strength": 2}}])
	assert_eq(build.load_abilities([]), false, "no rows is not a build")
	assert_eq(build.load_abilities([{"aspects": {"strength": 9}}]), false, "a row without an id")
	assert_eq(build.abilities.size(), 1, "the previous build survives")
	assert_eq(build.rank_of("mace", "strength"), 2, "and keeps its ranks")

func test_unknown_aspects_and_bad_ranks_are_dropped() -> void:
	var build := BuildState.new()
	build.load_abilities([{"ability_id": "mace", "aspects": {"strength": 2, "banana": 3, "speed": -4, "reach": "x"}}])
	assert_eq(build.rank_of("mace", "strength"), 2, "a real rank")
	assert_eq(build.rank_of("mace", "banana"), 0, "an unknown aspect")
	assert_eq(build.rank_of("mace", "speed"), 0, "a negative rank")
	assert_eq(build.rank_of("mace", "reach"), 0, "a non-numeric rank")

func test_the_host_sends_the_guest_build_after_a_card() -> void:
	var main := _host_run()
	var transport := RecordingTransport.new()
	transport.local_id = 1
	var host := CoopHost.new()
	host.attach(transport)
	main.coop_host = host
	main._apply_card_for(main.party.member(2), {"kind": "learn", "ability_id": "mend", "rarity": 0, "new_level": 1})
	var frame := _last_build_frame(transport)
	assert_true(not frame.is_empty(), "a build frame went out")
	assert_eq(int(frame.get("player", 0)), 2, "for the guest")
	assert_true((frame.get("abilities", []) as Array).size() >= 1, "with the guest's rows")
	main.free()

func test_the_guest_bar_follows_the_host_build() -> void:
	var main := _guest_run()
	var rows := [
		{"ability_id": "mace", "aspects": {"strength": 3}, "imbue": ""},
		{"ability_id": "mend", "aspects": {"strength": 2}, "imbue": ""},
	]
	var handler := _handler(main)
	var frame := CoopProtocol.build_message(2, rows, 10.0)
	assert_true(handler.on_build(main, frame), "the guest takes its build")
	assert_eq(main.abilities.size(), 2, "two live spells")
	assert_eq(main.abilities[0].level, 4, "mace shows level four")
	assert_eq(main.abilities[1].level, 3, "mend shows level three")
	assert_true(main._ability_line().begins_with("Mace 4"), "the bar reads the new level")
	main.free()

func test_a_build_for_someone_else_is_ignored() -> void:
	var main := _guest_run()
	var before := main._ability_line()
	var handler := _handler(main)
	var frame := CoopProtocol.build_message(1, [{"ability_id": "arcane_bolt", "aspects": {"strength": 5}}], 10.0)
	assert_eq(handler.on_build(main, frame), false, "the host's member is not mine")
	assert_eq(main._ability_line(), before, "the bar did not move")
	main.free()

func test_a_host_never_applies_a_build() -> void:
	# A host's local member is 1; the guest's slot 2 is never the machine's own.
	var main := _host_run()
	var rows := [{"ability_id": "mend", "aspects": {"strength": 5}}]
	assert_eq(main._load_member_build(2, rows), false, "the guest's member is not local")
	assert_eq(main._load_member_build(1, rows), true, "the host may load its own")
	var before := main.party.member(1).build.slot_of("mend")
	var frame := CoopProtocol.encode(CoopProtocol.build_message(2, rows, 0.0))
	main._on_coop_message(2, frame)
	assert_eq(main.party.member(2).build.slot_of("mend"), -1, "the guest's build did not move")
	assert_eq(main.party.member(1).build.slot_of("mend"), before, "the host's build did not move")
	main.free()

class RecordingTransport extends Transport:
	var reliable: Array[PackedByteArray] = []

	func host(_port: int) -> void:
		_host = true
		local_id = 1

	func join(_ip: String, _port: int) -> void:
		_host = false
		local_id = 2

	func close() -> void:
		pass

	func has_peer() -> bool:
		return true

	func send(_peer_id: int, bytes: PackedByteArray) -> void:
		reliable.append(bytes)
