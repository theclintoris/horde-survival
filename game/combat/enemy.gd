extends CharacterBody3D
class_name Enemy

signal died(position: Vector3)

const SPEED := 3.2
const BASE_HEALTH := 30.0
const CONTACT_DAMAGE := 8.0
const CONTACT_INTERVAL := 0.8
const STATUS_COLORS := {
	"burn": Color(0.95, 0.32, 0.08, 0.86),
	"poison": Color(0.28, 0.67, 0.29, 0.87),
	"soaked": Color(0.11, 0.55, 0.94, 0.87),
	"corroded": Color(0.62, 0.81, 0.18, 0.86),
	"chilled": Color(0.50, 0.95, 1.0, 0.83),
}

var max_health := BASE_HEALTH
var health := BASE_HEALTH
var target: Node3D = null
var family := "undead"
var statuses: Array[String] = []
var _effects: Dictionary = {}
var _contact_cooldown := 0.0
var _alive := true

func _physics_process(delta: float) -> void:
	if not _alive:
		return
	var step := minf(delta, 0.10)
	tick_statuses(step)
	if health <= 0.0:
		_die()
		return
	if target == null:
		return
	var move_speed := SPEED
	var attack_rate := 1.0
	if _effects.has("chilled"):
		var chill: Dictionary = _effects["chilled"][0]
		move_speed *= 1.0 - float(chill["move_slow"])
		attack_rate -= float(chill["attack_slow"])
	velocity = (target.global_position - global_position).normalized() * move_speed
	move_and_slide()
	_contact_cooldown = maxf(0.0, _contact_cooldown - step * attack_rate)
	if _contact_cooldown == 0.0 and global_position.distance_to(target.global_position) < 1.0:
		_contact_cooldown = CONTACT_INTERVAL
		if target.has_method("take_damage"):
			target.take_damage(CONTACT_DAMAGE)

func take_damage(amount: float) -> void:
	if not _alive:
		return
	health -= amount
	if health <= 0.0:
		_die()

func _die() -> void:
	if not _alive:
		return
	_alive = false
	health = 0.0
	died.emit(global_position if is_inside_tree() else position)
	queue_free()

func apply_status(status: String, duration: float, damage_per_second: float, rule: Dictionary = {}) -> void:
	var active: Array = _effects.get(status, [])
	if active.size() >= maxi(1, int(rule.get("stacks", 1))):
		active.pop_front()
	active.append({
		"time_left": duration, "dps": damage_per_second,
		"move_slow": rule.get("move_slow", 0.0), "attack_slow": rule.get("attack_slow", 0.0),
	})
	_effects[status] = active
	if not statuses.has(status):
		statuses.append(status)
		_update_status_tint()

func tick_statuses(delta: float) -> void:
	if _effects.is_empty():
		return
	for status in _effects.keys():
		var active: Array = _effects[status]
		for i in range(active.size() - 1, -1, -1):
			var effect: Dictionary = active[i]
			var step := minf(delta, float(effect["time_left"]))
			health -= float(effect["dps"]) * step
			effect["time_left"] -= delta
			if float(effect["time_left"]) <= 0.0:
				active.remove_at(i)
		if active.is_empty():
			_effects.erase(status)
			statuses.erase(status)
			_update_status_tint()

func _update_status_tint() -> void:
	var mesh := get_node_or_null("Mesh") as MeshInstance3D
	if mesh != null:
		var tint := Color.TRANSPARENT
		if not statuses.is_empty():
			tint = STATUS_COLORS.get(statuses.back(), Color.TRANSPARENT)
		mesh.set_instance_shader_parameter("status_tint", tint)
