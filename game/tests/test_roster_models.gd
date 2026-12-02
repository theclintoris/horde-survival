extends TestCase

const IDS := ["wizard", "cleric", "paladin", "knight", "rogue", "assassin",
	"ranger", "sorcerer", "necromancer", "warlock", "bard"]
const PARTS := ["body", "head", "arm_left", "arm_right", "leg_left", "leg_right"]

func test_model_for_class_is_total_over_the_roster() -> void:
	for id in IDS:
		assert_true(ActorVisual.model_for_class(id) >= 0, id)
	var seen := {}
	for id in IDS:
		var model := ActorVisual.model_for_class(id)
		assert_eq(seen.has(model), false, "duplicate model for " + id)
		seen[model] = true

func test_unknown_class_is_refused() -> void:
	assert_eq(ActorVisual.model_for_class("dragon"), -1)

func test_every_body_has_the_six_parts_and_geometry() -> void:
	for id in IDS:
		var parts: Dictionary = ActorVisual._model_parts(ActorVisual.model_for_class(id))
		for part in PARTS:
			assert_true(parts.has(part), id + " missing " + part)
			var mesh: ArrayMesh = parts[part]["mesh"]
			assert_true(mesh != null, id + " " + part)
			assert_true(mesh.get_surface_count() > 0, id + " " + part)
			assert_true(mesh.surface_get_array_len(0) > 0, id + " " + part)

func test_the_roster_bodies_are_distinct() -> void:
	var counts := {}
	for id in IDS:
		var parts: Dictionary = ActorVisual._model_parts(ActorVisual.model_for_class(id))
		var total := 0
		for part in PARTS:
			total += (parts[part]["mesh"] as ArrayMesh).surface_get_array_len(0)
		counts[total] = str(counts.get(total, "")) + id
	assert_eq(counts.size(), IDS.size(), "two bodies share a vertex count: " + str(counts))

## The one test that expects an error line in the suite output: an unmapped enum
## value must not quietly build a wizard, so `_ready()` reports it. The runner
## does not fail on stderr text, only on assertions.
func test_unmapped_enum_fails_loudly_instead_of_building_a_wizard() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var rig := ActorVisual.new()
	rig.model = 99 as ActorVisual.Model
	tree.root.add_child(rig)
	assert_eq(rig.get_child_count(), 0)
	tree.root.remove_child(rig)
	rig.free()
