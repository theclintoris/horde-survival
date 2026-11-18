extends Node
class_name Ability

signal cast_fired(origin: Vector3, target: Vector3, damage: float)

var definition: AbilityDef
var level := 1
var origin := Vector3.ZERO
var casts := 0
var last_target := Vector3.ZERO
var last_damage := 0.0
var cast_speed_multiplier := 1.0
var character_dps := 0.0
var damage_bonus := 0.0
var crit_chance := 0.0
var crit_damage := 0.0
var _cooldown := 0.0
var _rng := RandomNumberGenerator.new()

func tick(delta: float, enemies: Array) -> void:
	_cooldown = maxf(0.0, _cooldown - minf(delta, 0.10))
	if _cooldown > 0.0:
		return
	var target := _nearest(enemies)
	if target == null:
		return
	var cadence := definition.cadence / cast_speed_multiplier
	_cooldown = cadence
	casts += 1
	last_target = _position_of(target)
	var base := DamageModel.ability_base(definition.base_1, level)
	last_damage = DamageModel.hit(character_dps, cadence, base, damage_bonus, 0.0)
	if _rng.randf() < clampf(crit_chance, 0.0, DamageModel.CRIT_CAP):
		last_damage *= 2.0 + crit_damage
	var aim := last_target
	if target is Enemy:
		var travel_time := minf(origin.distance_to(last_target) / Projectile.SPEED, 0.45)
		aim += target.velocity * travel_time
	cast_fired.emit(origin, aim, last_damage)

func _position_of(node: Node3D) -> Vector3:
	return node.global_position if node.is_inside_tree() else node.position

func _nearest(enemies: Array) -> Node3D:
	var best: Node3D = null
	var best_distance := definition.range_m * definition.range_m
	for enemy in enemies:
		if not (enemy is Node3D) or enemy.is_queued_for_deletion():
			continue
		var distance: float = _position_of(enemy).distance_squared_to(origin)
		if distance <= best_distance:
			best_distance = distance
			best = enemy
	return best
