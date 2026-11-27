extends Node3D
class_name ScrollPickup

## A rolled scroll lying in the meadow. It has to be walked to: the run opens the
## choice screen only once the player is inside pickup range, and the HUD arrow
## points at it until then.

const RADIUS := 0.16
const LENGTH := 0.62

var tier := 1
var _glow: MeshInstance3D = null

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

	# A lit disc on the grass so the scroll reads from far off, not only when the
	# arrow points at it. Unshaded and additive-ish: it is light, not a surface.
	_glow = MeshInstance3D.new()
	var disc := QuadMesh.new()
	disc.size = Vector2(1.9, 1.9)
	_glow.mesh = disc
	var halo := StandardMaterial3D.new()
	halo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo.cull_mode = BaseMaterial3D.CULL_DISABLED
	halo.albedo_color = Color(1.0, 0.86, 0.48, 0.30) if tier <= 1 else Color(0.82, 0.58, 1.0, 0.34)
	halo.emission_enabled = true
	halo.emission = Color(1.0, 0.80, 0.40) if tier <= 1 else Color(0.72, 0.45, 1.0)
	halo.emission_energy_multiplier = 0.9
	_glow.material_override = halo
	_glow.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_glow.position = Vector3(0.0, 0.03, 0.0)
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glow)

## The scroll hovers a hand's width off the grass and turns slowly, so it reads
## as an object to collect rather than scenery.
func animate(seconds: float) -> void:
	rotation.y = seconds * 0.9
	position.y = 0.55 + sin(seconds * 2.2) * 0.09
	if _glow != null:
		var pulse := 1.0 + sin(seconds * 1.7) * 0.12
		_glow.scale = Vector3(pulse, pulse, 1.0)
