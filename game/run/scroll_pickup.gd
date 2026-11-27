extends Node3D
class_name ScrollPickup

## A rolled scroll lying in the meadow. It has to be walked to: the run opens the
## choice screen only once the player is inside pickup range, and the HUD arrow
## points at it until then.

const RADIUS := 0.16
const LENGTH := 0.62

var tier := 1

func setup(which_tier: int, where: Vector3) -> void:
	tier = which_tier
	position = where
	var body := MeshInstance3D.new()
	var roll := CylinderMesh.new()
	roll.top_radius = RADIUS
	roll.bottom_radius = RADIUS
	roll.height = LENGTH
	roll.radial_segments = 8
	roll.rings = 1
	body.mesh = roll
	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color(0.94, 0.90, 0.74) if tier <= 1 else Color(0.86, 0.72, 0.98)
	paper.emission_enabled = true
	paper.emission = paper.albedo_color * 0.35
	body.material_override = paper
	body.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(body)

## The scroll hovers a hand's width off the grass and turns slowly, so it reads
## as an object to collect rather than scenery.
func animate(seconds: float) -> void:
	rotation.y = seconds * 0.9
	position.y = 0.55 + sin(seconds * 2.2) * 0.09
