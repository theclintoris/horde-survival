extends TestCase

const EMITTERS := ["weapon", "projectile", "nova", "barrier", "blessing", "aura",
	"placed_rune", "line", "pull_zone", "mobility", "orbit", "slow_field",
	"delayed_strike", "summon_persistent", "raise_corpse"]
const BUFF_KEYS := ["damage_bonus", "cast_speed_bonus", "speed_bonus", "dodge_bonus", "reduction", "base_heal"]

func _rows() -> Dictionary:
	return ClassRegistry.load_all("res://classes/classes.json")

func test_every_class_has_a_kit_with_its_opener_first() -> void:
	var openers := JSON.parse_string(FileAccess.get_file_as_string("res://classes/class_openers.json")) as Dictionary
	assert_eq(openers.size(), 10)
	for id in _rows():
		var rows := ClassKit.rows_for(str(id))
		assert_true(rows.size() >= 9, str(id) + " kit rows " + str(rows.size()))
		assert_true(openers.has(str(id)), str(id) + " has no opener")
		assert_eq(str(rows[0]["id"]), str(openers[str(id)]), str(id) + " opener is not row 0")

func test_kit_rows_are_well_formed() -> void:
	for id in _rows():
		var seen := {}
		for row in ClassKit.rows_for(str(id)):
			assert_true(EMITTERS.has(str(row["emitter"])), str(id) + " " + str(row.get("id")))
			assert_true(not seen.has(str(row["id"])), "duplicate id " + str(row["id"]))
			seen[row["id"]] = true
			assert_true(row.has("name"), str(row["id"]) + " has no name")
			for aspect in row.get("aspects", []):
				assert_true(Aspects.expressible(str(aspect), row), "%s/%s: %s" % [id, row["id"], aspect])
			if str(row["emitter"]) in ["blessing", "aura"]:
				var live := false
				for key in BUFF_KEYS:
					if float(row.get(key, 0.0)) != 0.0:
						live = true
				assert_true(live, str(row["id"]) + " buff row has no live key")

func test_cleric_is_the_only_short_kit() -> void:
	for id in _rows():
		var expected := 9 if str(id) == "cleric" else 10
		assert_eq(ClassKit.rows_for(str(id)).size(), expected, str(id))

func test_inert_rows_are_data_only_not_broken() -> void:
	# A row with no damage and no heal resolves, and its definition carries zeros.
	for pair in [["rogue", "dash"], ["ranger", "backstep"], ["warlock", "hellgate"], ["necromancer", "grasping_hands"]]:
		var def := ClassKit.definition_for(str(pair[0]), str(pair[1]))
		assert_eq(def.base_1, 0.0)
		assert_eq(def.base_heal, 0.0)

## The fast classes' cadence: a short cast and a fast weapon must still land on
## a human-timed beat rather than collapsing to one frame.
func test_short_cast_and_fast_weapon_keep_a_human_cadence() -> void:
	var sword := ClassKit.definition_for("knight", "longsword")
	var dagger := ClassKit.definition_for("assassin", "dagger")
	assert_almost_eq(sword.cadence, 1.0, 0.01)
	assert_almost_eq(dagger.cadence, 0.9, 0.01)
	assert_true(dagger.cadence < sword.cadence, "the dagger is the quicker weapon")
