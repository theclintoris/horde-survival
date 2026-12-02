extends Node3D
class_name ActorVisual

enum Model {
	WIZARD, CLERIC, PALADIN, KNIGHT, ROGUE, ASSASSIN,
	RANGER, SORCERER, NECROMANCER, WARLOCK,
	BONE_RAIDER, BRAMBLE_HOUND, BRIAR_GUARD,
	BONE_ARCHER, MIRE_SKITTER, BOG_TOAD, LANTERN_WISP, GRANITE_SENTINEL,
	ROOTBOUND_MENDER, SHARDBACK, CINDER_IMP, DUSK_STALKER, HOLLOW_KING, BARD,
}

## Every playable class owns exactly one body. The enemies that are not classes
## are deliberately absent: nothing looks them up by class id.
const CLASS_MODELS := {
	"wizard": Model.WIZARD,
	"cleric": Model.CLERIC,
	"paladin": Model.PALADIN,
	"knight": Model.KNIGHT,
	"rogue": Model.ROGUE,
	"assassin": Model.ASSASSIN,
	"ranger": Model.RANGER,
	"sorcerer": Model.SORCERER,
	"necromancer": Model.NECROMANCER,
	"warlock": Model.WARLOCK,
	"bard": Model.BARD,
}

static func model_for_class(class_id: String) -> Model:
	return CLASS_MODELS.get(class_id, -1)

## The one place a model turns into parts. An unmapped value is a programming
## error, so it says so and builds nothing rather than falling back to a wizard.
static func _model_parts(model: Model) -> Dictionary:
	if _models.has(model):
		return _models[model]
	var parts: Dictionary
	match model:
		Model.WIZARD:
			parts = ActorModels.wizard()
		Model.CLERIC:
			parts = ActorModels.cleric()
		Model.PALADIN:
			parts = ActorModelsRoster.paladin()
		Model.KNIGHT:
			parts = ActorModelsRoster.knight()
		Model.ROGUE:
			parts = ActorModelsRoster.rogue()
		Model.ASSASSIN:
			parts = ActorModelsRoster.assassin()
		Model.RANGER:
			parts = ActorModelsRoster.ranger()
		Model.SORCERER:
			parts = ActorModelsRoster.sorcerer()
		Model.NECROMANCER:
			parts = ActorModelsRoster.necromancer()
		Model.WARLOCK:
			parts = ActorModelsRoster.warlock()
		Model.BONE_RAIDER:
			parts = ActorModels.raider()
		Model.BRAMBLE_HOUND:
			parts = ActorModels.hound()
		Model.BRIAR_GUARD:
			parts = ActorModels.guard()
		Model.HOLLOW_KING:
			parts = EnemyModels.hollow_king()
		Model.BARD:
			parts = ActorModelsRoster.bard()
		_:
			parts = EnemyModels.parts(int(model) - int(Model.BONE_RAIDER))
			if parts.is_empty():
				push_error("ActorVisual: unmapped model %d" % int(model))
				return {}
	_models[model] = parts
	return parts

static var _models: Dictionary = {}
static var _surface: ShaderMaterial
static var _outline: ShaderMaterial
static var _shadow_material: ShaderMaterial
static var _shadow_mesh: QuadMesh
static var _dome_mesh: SphereMesh
static var _shell_mesh: SphereMesh
static var _halo_mesh: TorusMesh
static var _orb_mesh: SphereMesh
static var _aura_surface: StandardMaterial3D
static var _barrier_surface: StandardMaterial3D
static var _ring_surface: StandardMaterial3D
static var _rally_surface: ShaderMaterial

## How many orbs the arcane orbit ring can show. `set_orbit` takes the count the
## record paid for and hides the rest.
const ORBIT_ORBS := 4
const RALLY_LIFT_SECONDS := 1.0
const RALLY_LIFT_HEIGHT := 1.55
const RALLY_GOLD := Color(1.0, 0.84, 0.39, 0.84)
## The halo floats above both head-pieces: the wizard's cone reaches 2.47 m and
## the cleric's mitre 2.14 m, so a ring at 2.55 never sinks into either.
const HALO_Y := 2.55
## The gold a blessing halo starts as, until `set_halo` names its own colour.
const HALO_TINT := Color(1.0, 0.86, 0.45, 0.78)

## The colour the cleric's ground effects read as: green for what heals, gold
## for what protects.
const AURA_TINT := Color(0.42, 1.0, 0.62, 0.22)
const BARRIER_TINT := Color(1.0, 0.86, 0.45, 0.30)

var model := Model.WIZARD
var model_scale := 1.0
var _parts: Dictionary = {}
var _stride := 0.0
var _stride_weight := 0.0
var _idle_time := 0.0
var _flash := 0.0
var _body: Node3D
var _head: Node3D
var _arm_left: Node3D
var _arm_right: Node3D
var _leg_left: Node3D
var _leg_right: Node3D
var _tail: Node3D
var _pose_root: Node3D
var _aura_dome: MeshInstance3D
var _barrier_shell: MeshInstance3D
## The blessing halo and the arcane orbit: built with the body, hidden until a
## cast says otherwise. Their colours live on a material of their own because
## two bodies can carry two different blessings at once.
var _halo: MeshInstance3D
var _halo_surface: StandardMaterial3D
var _halo_color := Color.WHITE
## Seconds left on this body's halo; -1.0 means the lit halo never expires. The
## clock lives on the rig so a halo on any body (including a remote one) hides on
## that body's own timer, not the local hero's.
var _halo_left := -1.0
var _orbit: Node3D
var _orbit_surface: StandardMaterial3D
var _orbit_orbs: Array[MeshInstance3D] = []
var _orbit_radius := 0.0
var _orbit_count := 0
var _rally_shell: MeshInstance3D
var _rally_elapsed := RALLY_LIFT_SECONDS
var _rally_height := 0.0
var _debuff_mask := 0
var _debuff_icons: Array[Sprite3D] = []

func _ready() -> void:
	_prepare_materials()
	var parts := _model_parts(model)
	if parts.is_empty():
		return

	_pose_root = Node3D.new()
	_pose_root.scale = Vector3.ONE * model_scale
	add_child(_pose_root)
	for id in parts:
		var part := MeshInstance3D.new()
		part.name = id
		part.position = parts[id]["pivot"]
		part.mesh = parts[id]["mesh"]
		part.material_override = _surface
		part.material_overlay = _outline
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pose_root.add_child(part)
		_parts[id] = part
	_body = _parts[&"body"]
	_head = _parts[&"head"]
	_arm_left = _parts[&"arm_left"]
	_arm_right = _parts[&"arm_right"]
	_leg_left = _parts[&"leg_left"]
	_leg_right = _parts[&"leg_right"]
	_tail = _parts.get(&"tail")

	var shadow := MeshInstance3D.new()
	shadow.mesh = _shadow_mesh
	shadow.material_override = _shadow_material
	shadow.position.y = 0.025
	shadow.rotation.x = -PI * 0.5
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	match model:
		Model.BRAMBLE_HOUND:
			shadow.scale = Vector3(0.98, 1.63, 1.0)
		Model.BRIAR_GUARD:
			shadow.scale = Vector3(1.56, 1.26, 1.0)
	shadow.scale *= model_scale
	add_child(shadow)

	# The cleric's two ground effects are primitives, not shaders: a flattened
	# hemisphere for the aura and a thin shell for the barrier. Both are hidden
	# until the run says otherwise, so a plain actor pays two hidden nodes.
	_prepare_effects()
	_aura_dome = MeshInstance3D.new()
	_aura_dome.name = "AuraDome"
	_aura_dome.mesh = _dome_mesh
	_aura_dome.material_override = _aura_surface
	_aura_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aura_dome.visible = false
	add_child(_aura_dome)
	_barrier_shell = MeshInstance3D.new()
	_barrier_shell.name = "BarrierShell"
	_barrier_shell.mesh = _shell_mesh
	_barrier_shell.material_override = _barrier_surface
	_barrier_shell.position = Vector3(0.0, 0.9, 0.0)
	_barrier_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_barrier_shell.visible = false
	add_child(_barrier_shell)

	# A blessing halo above the head and a ring of orbit orbs around the body.
	# Both are built once with the rig and hidden, so a body that never casts one
	# pays two hidden nodes and no allocation at cast time.
	_halo = MeshInstance3D.new()
	_halo.name = "Halo"
	_halo.mesh = _halo_mesh
	_halo_surface = _glass(HALO_TINT)
	_halo.material_override = _halo_surface
	_halo.position = Vector3(0.0, HALO_Y, 0.0)
	_halo.rotation.x = -0.16
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo.visible = false
	add_child(_halo)
	_orbit = Node3D.new()
	_orbit.name = "Orbit"
	_orbit.position = Vector3(0.0, 0.95, 0.0)
	_orbit.visible = false
	add_child(_orbit)
	_orbit_surface = _glass(Color(0.62, 0.52, 1.0, 0.9))
	_orbit_orbs.clear()
	for i in ORBIT_ORBS:
		var orb := MeshInstance3D.new()
		orb.mesh = _orb_mesh
		orb.material_override = _orbit_surface
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		orb.visible = false
		_orbit.add_child(orb)
		_orbit_orbs.append(orb)

## How one class moves: the leg cadence, the arm's resting angle and swing, the
## forward lean, and which fallback attack style the class uses when the spell
## being cast does not ask for a specific performance. Enemy models have no
## profile and keep their own hand-tuned motion.
static func _profile(model: Model) -> Dictionary:
	match model:
		Model.WIZARD:
			return {"stride": 3.7, "arm_swing": 0.30, "arm_lift": 0.10, "lean": 0.00, "attack": "cast", "weapon_arm": "left"}
		Model.CLERIC:
			return {"stride": 3.7, "arm_swing": 0.34, "arm_lift": 0.05, "lean": 0.00, "attack": "swing", "weapon_arm": "right"}
		Model.PALADIN:
			return {"stride": 3.4, "arm_swing": 0.28, "arm_lift": 0.08, "lean": 0.05, "attack": "overhead", "weapon_arm": "right"}
		Model.KNIGHT:
			return {"stride": 3.2, "arm_swing": 0.26, "arm_lift": 0.06, "lean": 0.06, "attack": "overhead", "weapon_arm": "right"}
		Model.ROGUE:
			return {"stride": 4.3, "arm_swing": 0.40, "arm_lift": 0.12, "lean": 0.08, "attack": "stab", "weapon_arm": "right"}
		Model.ASSASSIN:
			return {"stride": 4.4, "arm_swing": 0.42, "arm_lift": 0.10, "lean": 0.10, "attack": "stab", "weapon_arm": "right"}
		Model.RANGER:
			return {"stride": 3.9, "arm_swing": 0.32, "arm_lift": 0.14, "lean": 0.05, "attack": "draw", "weapon_arm": "left"}
		Model.SORCERER:
			return {"stride": 3.6, "arm_swing": 0.30, "arm_lift": 0.16, "lean": 0.00, "attack": "incant", "weapon_arm": "right"}
		Model.NECROMANCER:
			return {"stride": 3.5, "arm_swing": 0.28, "arm_lift": 0.12, "lean": 0.00, "attack": "cast", "weapon_arm": "left"}
		Model.BARD:
			return {"stride": 4.0, "arm_swing": 0.12, "arm_lift": 0.0, "lean": 0.01, "attack": "flute", "weapon_arm": "right"}
		Model.WARLOCK:
			return {"stride": 3.8, "arm_swing": 0.36, "arm_lift": 0.14, "lean": 0.02, "attack": "incant", "weapon_arm": "right"}
		_:
			return {}

func pose(heading: Vector3, speed: float, delta: float, attack: float = -1.0,
		move: String = "") -> void:
	if _pose_root == null:
		return
	rotation.y = lerp_angle(rotation.y, atan2(heading.x, heading.z), minf(1.0, delta * 21.0))
	var profile := _profile(model)
	_idle_time += delta
	var stride_rate := 4.6 if model == Model.BRAMBLE_HOUND else 3.7
	var arm_swing := 0.4
	var arm_lift := 0.0
	var lean := 0.08
	if not profile.is_empty():
		stride_rate = float(profile["stride"])
		arm_swing = float(profile["arm_swing"])
		arm_lift = float(profile["arm_lift"])
		lean = float(profile["lean"])
	_stride += speed * delta * stride_rate
	_stride_weight = move_toward(_stride_weight, minf(speed / 2.3, 1.0), delta * 8.5)
	var phase := sin(_stride)
	var swing := phase * _stride_weight
	var lift := absf(swing)
	var windup := sin(maxf(attack, 0.0) * PI) if attack < 0.5 else 0.0
	var follow := 0.0 if attack < 0.5 else cos((attack - 0.5) * PI)
	var strike := windup if attack < 0.5 else -follow
	# The walk and the generic attack write only some rotation components, so the
	# performance delta added below must not inherit last frame's leftover on the
	# ones they leave alone: those four parts start from rest every frame. With no
	# performance these are the values they were already carrying.
	_arm_left.rotation = Vector3.ZERO
	_arm_right.rotation = Vector3.ZERO
	_body.rotation = Vector3.ZERO
	_head.rotation = Vector3.ZERO
	_pose_root.position = Vector3(0.0, sin(_idle_time * 3.5) * 0.013 + lift * 0.065 + _rally_height, 0.0)
	_head.rotation.z = swing * 0.08
	_leg_left.rotation.x = swing * 0.62
	_leg_right.rotation.x = -swing * 0.62
	_arm_left.rotation.x = -swing * arm_swing + arm_lift
	_arm_right.rotation.x = swing * arm_swing - arm_lift
	_body.rotation.z = swing * 0.07
	_body.rotation.y = 0.0
	_pose_root.rotation.x = _stride_weight * lean
	if model == Model.BRAMBLE_HOUND:
		_arm_left.rotation.x = -swing * 0.69 - follow * 0.23
		_arm_right.rotation.x = swing * 0.69 - follow * 0.23
		_head.rotation.x = strike * 0.31
		_tail.rotation.y = sin(_stride + 0.91) * 0.27 * _stride_weight + sin(_idle_time * 3.4) * 0.10
		_pose_root.rotation.x += follow * 0.15 - windup * 0.10
	elif model == Model.BRIAR_GUARD:
		_leg_left.rotation.x *= 0.70
		_leg_right.rotation.x *= 0.70
		_arm_left.rotation.x -= windup * 1.80 - follow * 0.28
		_arm_right.rotation.x -= windup * 1.70 - follow * 0.24
		_pose_root.rotation.x += follow * 0.33 - windup * 0.12
	elif model == Model.BONE_RAIDER:
		_arm_right.rotation.x += strike * 1.63
		_arm_right.rotation.z = -strike * 0.37
		_pose_root.rotation.x += follow * 0.20 - windup * 0.08
	elif model == Model.HOLLOW_KING:
		_pose_king(swing, windup, follow, move)
	elif model == Model.BARD:
		var trill := sin(_idle_time * 9.0) * (0.032 if attack >= 0.0 else 0.012)
		_arm_left.rotation.x = -0.09 - trill - windup * 0.13
		_arm_right.rotation.x = -0.09 - trill - windup * 0.13
		_head.rotation.x = -0.06 - windup * 0.12
		_head.rotation.z = sin(_idle_time * 2.4) * 0.06
	elif model >= Model.BONE_ARCHER:
		_pose_specialist(swing, windup, follow)
	else:
		if move == "":
			var style: String = profile["attack"]
			var weapon_left := String(profile["weapon_arm"]) == "left"
			var weapon: Node3D = _arm_left if weapon_left else _arm_right
			var offhand: Node3D = _arm_right if weapon_left else _arm_left
			var way := -1.0 if weapon_left else 1.0
			match style:
				"cast":
					# Today's staff-raise, unchanged for the wizard: the 0.49 is the
					# caster's arm-swing damping, not a different motion.
					weapon.rotation.x *= 0.49
					weapon.rotation.x += strike * 0.82
					weapon.rotation.z = strike * 0.29 * way
				"swing":
					weapon.rotation.x += strike * 1.10
					weapon.rotation.z = strike * 0.55 * way
					offhand.rotation.x *= 0.70
					offhand.rotation.z = strike * 0.18 * way
					_body.rotation.z += strike * 0.16 * way
				"overhead":
					_arm_left.rotation.x = -swing * arm_swing - windup * 1.75 + follow * 0.55 + arm_lift
					_arm_right.rotation.x = swing * arm_swing - windup * 1.75 + follow * 0.55 - arm_lift
					_arm_left.rotation.z = swing * 0.10 + windup * 0.35
					_arm_right.rotation.z = -swing * 0.10 - windup * 0.35
					_pose_root.rotation.x += follow * 0.30 - windup * 0.12
				"thrust":
					weapon.rotation.x += strike * 1.35
					weapon.rotation.z = strike * 0.12 * way
					offhand.rotation.x *= 0.55
					offhand.rotation.z = -strike * 0.20 * way
					_body.rotation.y = strike * 0.10 * way
				"stab":
					_arm_left.rotation.x += strike * (0.95 if weapon_left else -0.30)
					_arm_right.rotation.x += strike * (-0.30 if weapon_left else 0.95)
					_arm_left.rotation.z = strike * 0.24
					_arm_right.rotation.z = -strike * 0.24
				"draw":
					weapon.rotation.x = -swing * arm_swing - strike * 0.30 + arm_lift
					weapon.rotation.z = way * (0.55 + strike * 0.35)
					offhand.rotation.x = swing * arm_swing + strike * 0.55
					offhand.rotation.z = -way * (0.35 + strike * 0.30)
				"incant":
					var tremble := sin(_idle_time * 42.0) * 0.04 * maxf(strike, 0.0)
					_arm_left.rotation.x = -swing * arm_swing + strike * 0.70 + tremble + arm_lift
					_arm_right.rotation.x = swing * arm_swing + strike * 0.70 + tremble - arm_lift
					_arm_left.rotation.z = 0.26 + strike * 0.16
					_arm_right.rotation.z = -0.26 - strike * 0.16
					_pose_root.rotation.x += follow * 0.06
	if move != "":
		# The authored curves run start -> end as `attack` goes 0 -> 1, so the
		# progress is direct; `1 - attack` would play every beat backwards. An
		# idle attack of -1 clamps to 0, where the sample and the weight are zero.
		var t := clampf(attack, 0.0, 1.0)
		var w := MovePerformance.weight(t)
		w = w * (1.30 - 0.30 * w)
		var offset: Dictionary = MovePerformance.sample(move, t)
		var arm_left: Vector3 = offset["arm_left"]
		var arm_right: Vector3 = offset["arm_right"]
		var torso: Vector3 = offset["body"]
		var neck: Vector3 = offset["head"]
		var root_offset: Vector3 = offset["root"]
		_arm_left.rotation += arm_left * w
		_arm_right.rotation += arm_right * w
		_body.rotation += torso * w
		_head.rotation += neck * w
		_pose_root.position += root_offset * w
	# A live halo turns slowly and breathes with the idle bob so it reads as
	# something the body carries, not a decal; the orbit only ever spins. Both
	# are skipped for every body that has neither, which is most of the horde.
	if _halo != null and _halo.visible:
		_halo.rotation.y += delta * 0.9
		var pulse := 0.5 + 0.5 * sin(_idle_time * 3.3)
		_halo.position.y = HALO_Y + pulse * 0.10
		_halo.rotation.x = -0.17 + sin(_idle_time * 1.9) * 0.12
		_halo.scale = Vector3.ONE * (0.94 + 0.13 * pulse)
		# The halo's clock is this body's own: a blessing handed to a remote body
		# has to fade there too, and -1 means it never expires.
		if _halo_left >= 0.0:
			_halo_left = maxf(0.0, _halo_left - delta)
			if _halo_left <= 0.0:
				_halo.visible = false
	if _orbit != null and _orbit.visible:
		_orbit.rotation.y += delta * 2.3
		for i in _orbit_count:
			var orb := _orbit_orbs[i]
			var pulse := sin(_idle_time * 5.6 - float(i) * TAU / float(_orbit_count))
			orb.position.y = pulse * 0.24
			orb.scale = Vector3.ONE * (1.08 + 0.22 * pulse)


## The revive moves the presentation root. The ground shadow, character body
## and collision stay where the revive placed them.
func start_rally_lift() -> void:
	if _pose_root == null:
		return
	if _rally_shell == null:
		if _rally_surface == null:
			_rally_surface = ShaderMaterial.new()
			_rally_surface.shader = preload("res://shaders/spell_glow.gdshader")
			_rally_surface.set_shader_parameter("profile", 4)
		_rally_shell = MeshInstance3D.new()
		_rally_shell.name = "RallyGlow"
		_rally_shell.mesh = _dome_mesh
		_rally_shell.material_override = _rally_surface
		_rally_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rally_shell.position.y = 1.26
		_pose_root.add_child(_rally_shell)
	_rally_elapsed = 0.0
	_rally_shell.show()
	tick_rally_lift(0.0)

func tick_rally_lift(delta: float) -> void:
	if _rally_elapsed >= RALLY_LIFT_SECONDS:
		return
	_rally_elapsed = minf(_rally_elapsed + delta, RALLY_LIFT_SECONDS)
	var phase := _rally_elapsed / RALLY_LIFT_SECONDS
	var height := RALLY_LIFT_HEIGHT * smoothstep(0.0, 0.23, phase) * (1.0 - smoothstep(0.69, 1.0, phase))
	_pose_root.position.y += height - _rally_height
	_rally_height = height

	var intensity := (0.63 + 0.37 * smoothstep(0.0, 0.14, phase)) * (1.0 - smoothstep(0.78, 1.0, phase))
	for part: MeshInstance3D in _parts.values():
		part.set_instance_shader_parameter("rally_glow", intensity)
	var pulse := 1.0 + 0.065 * sin(phase * TAU * 2.0)
	_rally_shell.scale = Vector3(2.18, 3.0, 2.18) * pulse
	_rally_shell.transparency = 1.0 - intensity
	_rally_shell.set_instance_shader_parameter("glow_color", RALLY_GOLD)
	_rally_shell.set_instance_shader_parameter("beat_clock", Vector2(_rally_elapsed, phase))
	_rally_shell.visible = phase < 1.0

func set_debuff_mask(mask: int) -> void:
	if mask == _debuff_mask:
		return
	_debuff_mask = mask
	var used := 0
	for i in IconSet.DEBUFFS.size():
		if (mask & (1 << i)) == 0:
			continue
		if used == _debuff_icons.size():
			var badge := Sprite3D.new()
			badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			badge.no_depth_test = true
			badge.pixel_size = 0.0017
			badge.position.y = 0.36
			badge.offset.x = 349.0 * model_scale + 262.0 * used
			badge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(badge)
			_debuff_icons.append(badge)
		var active := _debuff_icons[used]
		var status: String = IconSet.DEBUFFS[i]
		active.texture = IconSet.debuff_icon(status)
		active.set_meta(&"debuff", status)
		if not active.is_in_group(IconSet.DEBUFF_BADGES):
			active.add_to_group(IconSet.DEBUFF_BADGES)
		active.show()
		used += 1
	for i in range(used, _debuff_icons.size()):
		var badge := _debuff_icons[i]
		if badge.is_in_group(IconSet.DEBUFF_BADGES):
			badge.remove_from_group(IconSet.DEBUFF_BADGES)
		badge.hide()

func set_status_tint(color: Color) -> void:
	for part: MeshInstance3D in _parts.values():
		part.set_instance_shader_parameter("status_tint", color)

func set_hit_flash(value: float) -> void:
	if is_equal_approx(value, _flash):
		return
	_flash = value
	for part: MeshInstance3D in _parts.values():
		part.set_instance_shader_parameter("hit_flash", value)

## Shows the aura's circle around the actor it is healing. The dome is parented
## to the rig, so it follows the hero; `fraction` is the aura's remaining life
## and thins the dome out as the clock empties. A zero radius hides it.
func _pose_king(swing: float, windup: float, follow: float, move: String) -> void:
	_leg_left.rotation.x = swing * 0.35
	_leg_right.rotation.x = -swing * 0.35
	_body.rotation.z = swing * 0.07
	if move == "death_grasp" or move == "soul_harvest":
		_arm_left.rotation.x += -1.25 * windup - 0.58 * follow
		_arm_left.rotation.z = -0.52 * windup + 0.24 * follow
		_head.rotation.x = -0.10 * windup
	else:
		_arm_right.rotation.x += -1.66 * windup + 1.05 * follow
		_arm_right.rotation.z = -0.66 * windup
		_arm_left.rotation.z = 0.66 * windup
		_pose_root.rotation.x += 0.18 * follow

func _pose_specialist(swing: float, windup: float, follow: float) -> void:
	match model:
		Model.BONE_ARCHER:
			_arm_left.rotation.x -= windup * 1.22
			_arm_right.rotation.x -= windup * 0.94
			_arm_right.rotation.z -= windup * 0.61
		Model.MIRE_SKITTER:
			_arm_left.rotation.z -= swing * 0.46 + windup * 0.42
			_arm_right.rotation.z -= swing * 0.46 - windup * 0.42
			_body.rotation.x = windup * -0.18 + follow * 0.31
		Model.SHARDBACK:
			_arm_left.rotation.z -= swing * 0.22 + windup * 0.58
			_arm_right.rotation.z -= swing * 0.22 - windup * 0.58
			_body.rotation.x = windup * 0.55 - follow * 0.22
			_head.rotation.x = -windup * 0.31
		Model.BOG_TOAD:
			_pose_root.position.y += absf(sin(_stride)) * _stride_weight * 0.20
			_head.rotation.x = windup * -0.62 + follow * 0.38
		Model.LANTERN_WISP:
			_pose_root.position.y += sin(_idle_time * 4.2) * 0.14 + windup * 0.22
			_arm_left.rotation.z = -windup * 1.2
			_arm_right.rotation.z = windup * 1.2
		Model.GRANITE_SENTINEL:
			_arm_left.rotation.x -= windup * 2.05 - follow * 0.7
			_arm_right.rotation.x -= windup * 2.05 - follow * 0.7
			_pose_root.rotation.x += follow * 0.52
		Model.ROOTBOUND_MENDER:
			_arm_left.rotation.x -= windup * 1.05
			_arm_left.rotation.z -= windup * 0.46
			_arm_right.rotation.x -= windup * 0.7
		Model.CINDER_IMP:
			_arm_right.rotation.x -= windup * 1.7 - follow * 0.72
			_pose_root.position.y += absf(swing) * 0.14
		Model.DUSK_STALKER:
			_pose_root.rotation.x += windup * 0.29 + follow * 0.42
			_arm_left.rotation.z = -windup * 0.72 + follow * 0.45
			_arm_right.rotation.z = windup * 0.72 - follow * 0.45

func set_aura(radius: float, fraction: float) -> void:
	if _aura_dome == null:
		return
	var alive := radius > 0.0 and fraction > 0.0
	_aura_dome.visible = alive
	if not alive:
		return
	_aura_dome.scale = Vector3(radius * 2.0, maxf(radius * 0.7, 0.05), radius * 2.0)
	# The mesh is a unit sphere centred on its parent; lift it by half its height
	# so the dome sits on the floor instead of sinking into it.
	_aura_dome.position.y = _aura_dome.scale.y * 0.5
	_aura_dome.transparency = clampf(1.0 - fraction, 0.0, 1.0)

## The barrier is a translucent shell around the body: while it is visible the
## hero still has shield to spend, and it drops the moment the shield is gone.
func set_barrier(on: bool) -> void:
	if _barrier_shell != null:
		_barrier_shell.visible = on

## Lights the blessing halo above the head for `seconds` and hands the fade to
## this rig: `-1` never expires, `0` hides at once, anything else counts down in
## `pose`. The caller owns the number (only it knows the cast); the rig owns how
## it looks, so a gold zeal and a teal swiftness read apart at a glance.
func set_halo(color: Color, seconds := -1.0) -> void:
	if _halo == null:
		return
	_halo_color = color
	_halo_surface.albedo_color = Color(color.r, color.g, color.b, HALO_TINT.a)
	_halo_left = seconds
	_halo.visible = seconds != 0.0

func halo_visible() -> bool:
	return _halo != null and _halo.visible

func halo_color() -> Color:
	return _halo_color

## The arcane orbit's ring of orbs: `count` of them, `radius` metres out, in
## `color`. The ring is laid out here and only spun by `pose`, so the record
## owns its life and this owns the picture. A zero count or `on = false` hides
## the whole ring.
func set_orbit(radius: float, count: int, color: Color, on := true) -> void:
	if _orbit == null:
		return
	_orbit_radius = maxf(radius, 0.2)
	_orbit_count = clampi(count, 0, ORBIT_ORBS)
	_orbit_surface.albedo_color = Color(color.r, color.g, color.b, _orbit_surface.albedo_color.a)
	for i in _orbit_orbs.size():
		var orb := _orbit_orbs[i]
		var live := i < _orbit_count
		orb.visible = live
		if live:
			var angle := TAU * float(i) / float(_orbit_count)
			orb.position = Vector3(cos(angle), 0.0, sin(angle)) * _orbit_radius
	_orbit.visible = on and _orbit_count > 0

func orbit_visible() -> bool:
	return _orbit != null and _orbit.visible

## A thin ring for a ground effect, flat in XZ and sized to the effect's radius.
## `Main` parents one to each rune; the rune's own lifetime frees the ring.
static func make_ground_ring(radius: float) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(radius - 0.09, 0.01)
	mesh.outer_radius = maxf(radius, mesh.inner_radius + 0.01)
	mesh.rings = 32
	mesh.ring_segments = 6
	ring.mesh = mesh
	ring.material_override = _ring_material()
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.03
	return ring

## The effect meshes and their flat unshaded materials are shared by every rig:
## a rig only ever needs the two shapes, and the fade is a per-instance
## `transparency`, so no actor gets a material of its own.
static func _prepare_effects() -> void:
	if _dome_mesh != null:
		return
	_dome_mesh = SphereMesh.new()
	_dome_mesh.radius = 0.5
	_dome_mesh.height = 1.0
	_dome_mesh.radial_segments = 24
	_dome_mesh.rings = 8
	_shell_mesh = SphereMesh.new()
	_shell_mesh.radius = 0.72
	_shell_mesh.height = 1.72
	_shell_mesh.radial_segments = 16
	_shell_mesh.rings = 8
	_aura_surface = _glass(AURA_TINT)
	_barrier_surface = _glass(BARRIER_TINT)
	_halo_mesh = TorusMesh.new()
	_halo_mesh.inner_radius = 0.27
	_halo_mesh.outer_radius = 0.35
	_halo_mesh.rings = 28
	_halo_mesh.ring_segments = 6
	_orb_mesh = SphereMesh.new()
	_orb_mesh.radius = 0.085
	_orb_mesh.height = 0.17
	_orb_mesh.radial_segments = 8
	_orb_mesh.rings = 4

static func _glass(tint: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = tint
	return material

static func _ring_material() -> StandardMaterial3D:
	if _ring_surface == null:
		_ring_surface = _glass(Color(1.0, 0.8, 0.45, 0.6))
	return _ring_surface

static func _prepare_materials() -> void:
	if _surface != null:
		return
	_surface = ShaderMaterial.new()
	_surface.shader = preload("res://shaders/actor.gdshader")
	_outline = ShaderMaterial.new()
	_outline.shader = preload("res://shaders/outline.gdshader")
	_outline.set_shader_parameter("thickness", 0.015)
	_shadow_material = ShaderMaterial.new()
	_shadow_material.shader = preload("res://shaders/contact_shadow.gdshader")
	_shadow_mesh = QuadMesh.new()
	_shadow_mesh.size = Vector2(1.57, 1.57)

## Swaps the body for another one, used when the player picks a class. Children are
## freed rather than reused because each model has a different part set.
func set_model(new_model: Model) -> void:
	if new_model == model:
		return
	for child in get_children():
		child.queue_free()
	model = new_model
	_parts.clear()
	_ready()
