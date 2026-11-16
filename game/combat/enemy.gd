extends CharacterBody3D
class_name Enemy

signal died(position: Vector3)

const SPEED := 3.2
const BASE_HEALTH := 30.0
const CONTACT_DAMAGE := 8.0
const CONTACT_INTERVAL := 0.8

var max_health := BASE_HEALTH
var health := BASE_HEALTH
var target: Node3D = null
var family := "undead"
var statuses: Array[String] = []
var _dots: Array[Dictionary] = []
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
	velocity = (target.global_position - global_position).normalized() * SPEED
	move_and_slide()
	_contact_cooldown = maxf(0.0, _contact_cooldown - step)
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

func apply_status(name: String, duration: float, damage_per_second: float) -> void:
	if not statuses.has(name):
		statuses.append(name)
	_dots.append({"name": name, "time_left": duration, "dps": damage_per_second})

func tick_statuses(delta: float) -> void:
	var expired: Array[int] = []
	for i in _dots.size():
		var dot: Dictionary = _dots[i]
		var step: float = minf(delta, float(dot["time_left"]))
		dot["time_left"] = float(dot["time_left"]) - delta
		health -= float(dot["dps"]) * step
		if float(dot["time_left"]) <= 0.0:
			expired.append(i)
	for i in range(expired.size() - 1, -1, -1):
		var dead: Dictionary = _dots[expired[i]]
		_dots.remove_at(expired[i])
		statuses.erase(dead["name"])
