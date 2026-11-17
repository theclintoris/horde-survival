extends Node
class_name Ability

signal cast_fired(origin: Vector3, target: Vector3, damage: float)

var definition: AbilityDef
var level := 1
var imbue := ""
var origin := Vector3.ZERO
var casts := 0
var last_target := Vector3.ZERO
var last_damage := 0.0
var _cooldown := 0.0

func tick(delta: float, enemies: Array) -> void:
	_cooldown = maxf(0.0, _cooldown - minf(delta, 0.10))
	var target := _nearest(enemies)
	if target == null or _cooldown > 0.0:
		return
	_cooldown = definition.cadence
	casts += 1
	last_target = _position_of(target)
	last_damage = DamageModel.ability_base(definition.base_1, level)
	cast_fired.emit(origin, last_target, last_damage)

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
