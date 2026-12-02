extends TestCase

const DEFS := "res://run/boss_defs.json"

func _defs() -> Dictionary:
	var file := FileAccess.open(DEFS, FileAccess.READ)
	assert_true(file != null, "boss defs exist")
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	assert_eq(typeof(parsed), TYPE_DICTIONARY, "boss defs are an object")
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}

func _boss(id: String) -> Boss:
	var boss := Boss.new()
	boss.configure(_defs()[id])
	return boss

func test_phase_boundaries() -> void:
	var boss := _boss("boss")
	boss.hp_fraction = 1.0
	assert_eq(boss.phase(), 1, "full health is phase one")
	boss.hp_fraction = 0.661
	assert_eq(boss.phase(), 1, "just above the break")
	boss.hp_fraction = 0.66
	assert_eq(boss.phase(), 2, "exactly 66% is phase two")
	boss.hp_fraction = 0.34
	assert_eq(boss.phase(), 2, "still phase two")
	boss.hp_fraction = 0.33
	assert_eq(boss.phase(), 3, "exactly 33% is phase three")

func test_the_boss_has_five_abilities() -> void:
	assert_eq(_boss("boss").abilities().size(), 5, "three unique and two shared")

func test_a_miniboss_has_three_abilities() -> void:
	assert_eq(_boss("miniboss_5").abilities().size(), 3, "one unique and two shared")
	assert_eq(_boss("miniboss_10").abilities().size(), 3, "one unique and two shared")

func test_both_kinds_share_the_two_shared_abilities() -> void:
	var boss: Array = _boss("boss").abilities()
	var five: Array = _boss("miniboss_5").abilities()
	var shared: Array = _defs()["boss"]["shared"]
	assert_eq(shared.size(), 2, "two shared")
	for id in shared:
		assert_true(boss.has(id), "boss carries %s" % id)
		assert_true(five.has(id), "miniboss carries %s" % id)

func test_every_kind_ignores_execution() -> void:
	assert_true(_boss("boss").immune_to_execute(), "boss immune")
	assert_true(_boss("miniboss_5").immune_to_execute(), "miniboss immune")
	var foe := Enemy.new()
	foe.is_boss = true
	foe.max_health = 100.0
	foe.health = 4.0
	CombatWiring.resolve_hit(foe, 1.0, "Death", "hit")
	assert_true(foe.health > 0.0, "a boss is never executed")
	foe.free()

func test_every_def_is_tuned() -> void:
	var defs := _defs()
	for id in ["miniboss_5", "miniboss_10", "boss"]:
		assert_true(defs.has(id), "%s defined" % id)
		assert_true(float(defs[id]["hp_multiplier"]) > 1.0, "%s is a wall" % id)
		assert_true(str(defs[id]["element"]) != "", "%s is imbued" % id)
		assert_true(str(defs[id]["name"]) != "", "%s is named" % id)
	assert_true(bool(defs["boss"]["boss"]), "the boss row is the boss")
	assert_true(not bool(defs["miniboss_5"]["boss"]), "a miniboss is not the boss")

func test_the_spawner_holds_still_while_a_boss_is_alive() -> void:
	var spawner := Spawner.new()
	spawner.enemy_scene = load("res://combat/enemy.tscn")
	var target := Wizard.new()
	var quiet := 0
	for i in 40:
		quiet += spawner.tick(0.1, 30.0, false, 4.0, target, false)
	assert_eq(quiet, 0, "nothing spawns while a boss is alive")
	var resumed := 0
	for i in 5:
		resumed += spawner.tick(0.1, 30.0, false, 4.0, target, true)
	assert_true(resumed > 0, "resumes when the boss dies")
	spawner.free()
	target.free()

func test_the_hud_reports_the_boss_fraction() -> void:
	var hud := load("res://ui/hud.tscn").instantiate() as Hud
	hud.show_boss("The Hollow King", 0.42)
	assert_eq(hud.boss_name, "The Hollow King", "named")
	assert_almost_eq(hud.boss_fraction, 0.42, 0.001, "fraction")
	assert_eq((hud.get_node("Top/Content/Boss") as Label).text, "The Hollow King", "label")
	assert_almost_eq((hud.get_node("Top/Content/BossBar") as ProgressBar).value, 0.42, 0.001, "bar")
	hud.hide_boss()
	assert_eq(hud.boss_name, "", "cleared")
	assert_true(not (hud.get_node("Top/Content/BossBar") as ProgressBar).visible, "bar hidden")
	hud.free()
