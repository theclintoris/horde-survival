extends TestCase

const EXPECTED := {
	"wizard": {"move": 0.0, "cast": 5.0, "crit": 0.0},
	"cleric": {"move": -5.0, "cast": 0.0, "crit": 0.0},
	"paladin": {"move": -5.0, "cast": -5.0, "crit": 0.0},
	"knight": {"move": -10.0, "cast": -10.0, "crit": 0.0},
	"rogue": {"move": 15.0, "cast": 10.0, "crit": 0.0},
	"assassin": {"move": 10.0, "cast": 0.0, "crit": 5.0},
	"ranger": {"move": 5.0, "cast": 5.0, "crit": 0.0},
	"sorcerer": {"move": 0.0, "cast": 15.0, "crit": 0.0},
	"necromancer": {"move": -5.0, "cast": -5.0, "crit": 0.0},
	"warlock": {"move": 0.0, "cast": -5.0, "crit": 0.0},
}

## A run of `class_id` gives the stats their witness; `_drop` releases it.
func _boot(class_id: String) -> Main:
	var tree := Engine.get_main_loop() as SceneTree
	var main := Main.new()
	main.profile_path = "user://test_meta_roster_" + class_id + ".json"
	tree.root.add_child(main)
	main.start_run(class_id)
	# A frame lets the run settle the bodies it just installed before the test
	# reads the stats they were synced from.
	await tree.process_frame
	return main

func _drop(main: Main) -> void:
	# The body is a physics node the server holds a RID for; releasing it before
	# the scene frees keeps the suite's exit clean.
	for member in main.party.members:
		if member.wizard != null and is_instance_valid(member.wizard):
			member.wizard.free()
	var tree := main.get_tree()
	if tree != null:
		tree.root.remove_child(main)
	main.free()

func test_every_class_seeds_its_stat_deviation() -> void:
	for id in EXPECTED:
		var main := await _boot("knight")
		var member: PartyMember = main.make_member(0, str(id))
		var e: Dictionary = EXPECTED[id]
		assert_almost_eq(member.build.stat_total("Move Speed"), e["move"], 0.001, id)
		assert_almost_eq(member.build.stat_total("Cast Speed"), e["cast"], 0.001, id)
		assert_almost_eq(member.build.stat_total("Critical Chance"), e["crit"], 0.001, id)
		# This member is never added to the tree, so its body is ours to release.
		member.wizard.free()
		_drop(main)

func test_guest_members_get_the_same_seed_as_the_host() -> void:
	var main := await _boot("knight")
	var host: PartyMember = main.make_member(0, "knight")
	var guest: PartyMember = main.make_member(1, "knight")
	assert_almost_eq(host.build.stat_total("Move Speed"), guest.build.stat_total("Move Speed"), 0.001)
	assert_almost_eq(host.build.stat_total("Cast Speed"), guest.build.stat_total("Cast Speed"), 0.001)
	host.wizard.free()
	guest.wizard.free()
	_drop(main)

func test_a_knight_body_actually_moves_slower_than_a_rogue() -> void:
	var main := await _boot("knight")
	assert_almost_eq(main.party.members[0].wizard.speed_multiplier, 0.9, 0.001)
	_drop(main)
