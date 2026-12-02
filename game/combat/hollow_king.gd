extends Enemy
class_name HollowKing

signal wave_called(center: Vector3)

const SIZE_SCALE := 4.0
const ENCOUNTER := "hollow_king"
const RECOVERY := 0.46
const PHASE_ATTACKS := [
	["death_grasp", "ground_slam"],
	["hollow_crown", "death_grasp", "summon_wave", "ground_slam"],
	["soul_harvest", "hollow_crown", "death_grasp", "ground_slam", "summon_wave"],
]
const CAST_GAPS := [1.15, 0.92, 0.74]
const ATTACKS := {
	"death_grasp": {"title": "Death Grasp", "damage": 18.0, "windup": 1.12, "color": Color("#cb8bff")},
	"hollow_crown": {"title": "Hollow Crown", "damage": 22.0, "windup": 1.36, "color": Color("#ffd778")},
	"soul_harvest": {"title": "Soul Harvest", "damage": 20.0, "windup": 1.24, "color": Color("#ff8bc7")},
	"ground_slam": {"title": "Ground Slam", "damage": 16.0, "windup": 1.02, "color": Color("#ffac62")},
	"summon_wave": {"title": "Summon Wave", "damage": 0.0, "windup": 1.18, "color": Color("#99ddba")},
}

var kit := Boss.new()
var current_attack := ""
var remote_attack_id := ""
var _reached_phase := 1
var _phase_playing := 0
var _rotation_index := 0
var _cast_left := 0.8
var _cast_elapsed := 0.0

func configure_fight(row: Dictionary, players: int) -> void:
	kit.configure(row)
	var party_scale := 1.0 if players <= 1 else 1.65
	make_boss(kit.name(), float(row.get("encounter_hp_multiplier", kit.hp_multiplier())) * party_scale, kit.element())
	_move_speed = 2.85
	map_id = ArenaCatalog.Map.MEADOW

func visual_model() -> ActorVisual.Model:
	return ActorVisual.Model.HOLLOW_KING

func visual_scale() -> float:
	return SIZE_SCALE

func _ready() -> void:
	_body_size = Vector2(1.55, 6.55)
	super._ready()

func fight_phase() -> int:
	kit.hp_fraction = clampf(health / maxf(max_health, 1.0), 0.0, 1.0)
	_reached_phase = maxi(_reached_phase, kit.phase())
	return _reached_phase

static func attack_title(id: String) -> String:
	return str(ATTACKS.get(id, {}).get("title", ""))

func _cancel_piper_attack() -> void:
	super._cancel_piper_attack()
	current_attack = ""
	_cast_elapsed = 0.0
	_cast_left = maxf(_cast_left, 0.3)

func _pursue(step: float, speed: float, attack_rate: float) -> void:
	if current_attack != "":
		_advance_attack(step * attack_rate)
		return
	_cast_left = maxf(0.0, _cast_left - step * attack_rate)
	var aim := _place(target)
	var offset := aim - _place(self)
	offset.y = 0.0
	if not offset.is_zero_approx():
		_facing = offset.normalized()
	# Ground Slam gets a close step when it is next in the rotation.
	var phase := fight_phase()
	if phase != _phase_playing:
		_phase_playing = phase
		_rotation_index = 0
	var attack := _next_attack(phase)
	var reach := 13.0
	match attack:
		"ground_slam": reach = 3.2
		"hollow_crown": reach = 6.8
		"death_grasp": reach = 15.8
		"soul_harvest": reach = 16.5
	var distance := offset.length()
	if attack != "" and _cast_left <= 0.0:
		if distance <= reach:
			_start_attack(attack, aim)
			_rotation_index += 1
			return
		# A kiting hero can avoid a close swing, but the King still threatens
		# the space where long-range weapons can reach him.
		if distance <= 15.8 and "death_grasp" in kit.abilities():
			_start_attack("death_grasp", aim)
			_rotation_index += 1
			return
	var stop_at := minf(5.0, reach - 0.3)
	velocity = _facing * speed if offset.length() > stop_at else Vector3.ZERO
	if is_inside_tree() and not velocity.is_zero_approx():
		move_and_slide()

func _next_attack(phase: int) -> String:
	var rotation: Array = PHASE_ATTACKS[phase - 1]
	var available := kit.abilities()
	for index in rotation.size():
		var id: String = rotation[(_rotation_index + index) % rotation.size()]
		if id in available:
			_rotation_index += index
			return id
	return ""

func _start_attack(id: String, aim: Vector3) -> void:
	current_attack = id
	_cast_elapsed = 0.0
	velocity = Vector3.ZERO
	var center := _place(self)
	match id:
		"death_grasp":
			_attack_form = EnemyFootprint.make(center + _facing * 8.3, _facing, 2.75, 16.6, EnemyFootprint.Shape.LANE)
		"hollow_crown":
			_attack_form = EnemyFootprint.make(center, _facing, 14.0, 14.0, EnemyFootprint.Shape.RING)
		"soul_harvest":
			_attack_form = EnemyFootprint.make(aim, _facing, 5.8, 5.8, EnemyFootprint.Shape.DISC)
		"ground_slam":
			_attack_form = EnemyFootprint.make(center, _facing, 7.3, 7.3, EnemyFootprint.Shape.DISC)
		_:
			_attack_form = EnemyFootprint.make(center, _facing, 8.7, 8.7, EnemyFootprint.Shape.DISC)

func _advance_attack(step: float) -> void:
	var cast: Dictionary = ATTACKS[current_attack]
	var windup: float = cast["windup"]
	var before := _cast_elapsed
	_cast_elapsed += step
	if before < windup and _cast_elapsed >= windup:
		_resolve_attack(float(cast["damage"]))
	if _cast_elapsed >= windup + RECOVERY:
		current_attack = ""
		_attack_form.clear()
		_cast_left = CAST_GAPS[fight_phase() - 1]

func _resolve_attack(damage: float) -> void:
	if current_attack == "summon_wave":
		wave_called.emit(_place(self))
		return
	var victims := targets if not targets.is_empty() else [target]
	var span := ArenaCatalog.span_for(map_id)
	for node in victims:
		var body := node as Wizard
		if not is_instance_valid(body) or body.health <= 0.0:
			continue
		if not EnemyFootprint.contains(_attack_form, _place(body), Wizard.BODY_RADIUS, span):
			continue
		body.take_damage(damage)
		if current_attack == "soul_harvest":
			health = minf(max_health, health + max_health * 0.016)
		elif current_attack == "death_grasp" and body.health > 0.0 and body.is_inside_tree():
			var pull := Torus.wrap_point(_place(self) - _place(body), span)
			pull.y = 0.0
			body.move_and_collide(pull.limit_length(1.55))

func attack_style() -> String:
	return current_attack if current_attack != "" else remote_attack_id

func attack_pose() -> float:
	if current_attack == "":
		return -1.0
	var windup: float = ATTACKS[current_attack]["windup"]
	if _cast_elapsed < windup:
		return 0.5 * _cast_elapsed / windup
	return 0.5 + 0.5 * clampf((_cast_elapsed - windup) / RECOVERY, 0.0, 1.0)

func attack_warning() -> PackedFloat32Array:
	var motion := attack_pose()
	return _attack_form if motion >= 0.0 and motion < 0.66 else PackedFloat32Array()

func warning_color() -> Color:
	return ATTACKS.get(attack_style(), {}).get("color", Color("#cb8bff"))

func _update_strike_marker() -> void:
	var shape := attack_warning()
	_draw_strike_marker(not shape.is_empty(), minf(attack_pose() * 2.0, 1.0), shape)

func tick_remote_pose(delta: float, speed: float, heading: Vector3) -> void:
	super.tick_remote_pose(delta, speed, heading)
	_draw_strike_marker(not remote_warning.is_empty(), minf(remote_attack * 2.0, 1.0), remote_warning)
