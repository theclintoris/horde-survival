extends TestCase

func _all_class_ids() -> Array:
	return ClassRegistry.load_all("res://classes/classes.json").keys()

func _class_of(id: String) -> String:
	for class_id in _all_class_ids():
		for row in ClassKit.rows_for(str(class_id)):
			if str(row["id"]) == id:
				return str(class_id)
	return "wizard"

func _ctx(id: String, overrides := {}) -> Dictionary:
	var row := ClassKit.row(_class_of(id), id)
	var ctx := {
		"id": id,
		"emitter": str(row.get("emitter", "projectile")),
		"origin": Vector3.ZERO,
		"aim": Vector3.FORWARD,
		"target": Vector3(0.0, 0.0, 8.0),
		"radius": float(row.get("radius", 3.0)),
		"reach": float(row.get("range", 14.0)),
		"duration": float(row.get("duration", 0.0)),
		"delay": float(row.get("delay", 0.0)),
		"element": "",
		"base_tint": Color(0.55, 0.47, 1.0),
	}
	ctx.merge(overrides, true)
	return ctx

func test_every_planned_spell_has_a_recipe() -> void:
	for class_id in _all_class_ids():
		for row in ClassKit.rows_for(str(class_id)):
			assert_true(SpellRecipes.has(str(row["id"])), "%s has a recipe" % row["id"])

func test_every_shipped_spell_has_its_own_recipe() -> void:
	# The ranger bug in one line: a spell with no recipe fell through to
	# build_weapon(), which swings a generic 120-degree arc at the caster.
	var generic := str(SpellRecipes.build_weapon(_ctx("longbow")))
	for class_id in _all_class_ids():
		for row in ClassKit.rows_for(str(class_id)):
			var id := str(row["id"])
			var beats := SpellRecipes.build(id, _ctx(id))
			assert_true(beats.size() > 0, "%s builds something" % id)
			assert_true(str(beats) != generic, "%s is not the generic slash" % id)

func test_every_class_has_its_own_tint() -> void:
	var tints := {}
	for class_id in _all_class_ids():
		var id := str(class_id)
		assert_true(SpellRecipes.CLASS_TINTS.has(id), "%s has a tint" % id)
		var tint: Color = SpellRecipes.CLASS_TINTS.get(id, Color.BLACK)
		assert_eq(tints.has(tint), false, "%s does not share a colour" % id)
		tints[tint] = id

func test_every_recipe_is_more_than_one_beat() -> void:
	for id in SpellRecipes.ids():
		assert_true(SpellRecipes.build(id, _ctx(id)).size() >= 2, "%s is not a single flash" % id)

func test_every_beat_is_valid() -> void:
	for id in SpellRecipes.ids():
		for beat in SpellRecipes.build(id, _ctx(id)):
			assert_true(SpellRecipes.SHAPES.has(str(beat.get("shape", ""))), "%s shape" % id)
			assert_true(float(beat.get("life", 0.0)) > 0.0, "%s life" % id)
			assert_true(float(beat.get("delay", 0.0)) >= 0.0, "%s delay" % id)
			var at: Variant = beat.get("at", Vector3.ZERO)
			assert_true(at is Vector3 or SpellRecipes.AT_NAMES.has(str(at)), "%s at" % id)
			assert_true(float(beat.get("size", 0.0)) > 0.0, "%s size" % id)

func test_every_recipe_starts_at_the_caster() -> void:
	for id in SpellRecipes.ids():
		var anchors := ["feet", "muzzle", "body"]
		var found := false
		for beat in SpellRecipes.build(id, _ctx(id)):
			if anchors.has(str(beat.get("at", ""))):
				found = true
		assert_true(found, "%s has a caster-side tell" % id)

func test_an_imbued_cast_takes_the_element_colour() -> void:
	var fire := SpellRecipes.tint_for(_ctx("arcane_bolt", {"element": "Fire"}))
	assert_eq(fire, ElementFx.COLORS["Fire"], "the bolt's element colour")
	var plain := SpellRecipes.tint_for(_ctx("arcane_bolt"))
	assert_eq(plain, Color(0.55, 0.47, 1.0), "the wand's own colour")

func test_the_blast_ring_matches_its_radius() -> void:
	var widest := 0.0
	for beat in SpellRecipes.build("arcane_blast", _ctx("arcane_blast")):
		if str(beat["shape"]) == "ring":
			widest = maxf(widest, float(beat["size"]))
	assert_almost_eq(widest, 4.5, 0.7, "the ring is the hitbox, not a decoration")

func test_the_lance_reaches_its_range() -> void:
	for beat in SpellRecipes.build("mana_lance", _ctx("mana_lance")):
		if str(beat["shape"]) == "beam":
			assert_almost_eq(float(beat["size"]), 14.0, 0.5, "the beam is 14 m")
			return
	assert_true(false, "the lance has a beam")

func test_the_meteor_waits_for_its_delay() -> void:
	for beat in SpellRecipes.build("meteor", _ctx("meteor")):
		if str(beat["shape"]) == "rock":
			assert_true(float(beat["delay"]) >= 0.7, "the rock falls late, not on cast")
			return
	assert_true(false, "the meteor has a falling rock")

func test_a_bow_fires_an_arrow_per_shot() -> void:
	var arrows := 0
	for beat in SpellRecipes.build("volley", _ctx("volley")):
		if str(beat["shape"]) == "shard":
			arrows += 1
	assert_true(arrows >= 5, "volley sends five arrows, not one flash")

func test_rain_of_arrows_marks_the_ground_first() -> void:
	var marked := false
	var falls := 0
	for beat in SpellRecipes.build("rain_of_arrows", _ctx("rain_of_arrows")):
		if str(beat["shape"]) == "shard" and float(beat.get("rise", 0.0)) < 0.0:
			falls += 1
		if str(beat["at"]) == "target" and str(beat["shape"]) == "disc" \
				and float(beat["life"]) >= 0.8:
			marked = true
	assert_true(marked, "the patch is telegraphed before the shafts land")
	assert_true(falls >= 3, "shafts actually fall")

func test_a_rune_stays_for_its_duration() -> void:
	var hold := 0.0
	for beat in SpellRecipes.build("snare_trap", _ctx("snare_trap")):
		if str(beat["at"]) == "target" and str(beat["shape"]) in ["disc", "ring"]:
			hold = maxf(hold, float(beat["life"]))
	assert_almost_eq(hold, 8.0, 0.4, "the trap lasts the eight seconds the data says")

func test_a_weapon_without_a_row_gets_a_generic_slash() -> void:
	var ctx := {"origin": Vector3.ZERO, "aim": Vector3.FORWARD, "radius": 2.6,
			"element": "", "base_tint": Color(0.9, 0.85, 0.7)}
	var beats := SpellRecipes.build_weapon(ctx)
	assert_true(beats.size() >= 1, "something swings")
	assert_eq(str(beats[0]["shape"]), "slash", "an arc, not a ring")
