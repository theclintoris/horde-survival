extends RefCounted
class_name CombatWiring

const CHAIN_RADIUS := 6.0

static func resolve_hit(foe: Enemy, base_damage: float, element: String, event_kind: String,
		crit := false, reporter := Callable(), arc := Callable(), burst := Callable(), credit := Callable()) -> Dictionary:
	var damage := base_damage
	var applied: Array[String] = []
	if foe == null or foe.health <= 0.0:
		return {"damage": 0.0, "statuses": applied}
	# Where the number goes: read before the hit, because a kill frees the body.
	var at := _position_of(foe)

	if burst.is_valid():
		burst.call(at, element)
	var rule := ImbueEffects.effect(element, event_kind)
	damage *= ImbueEffects.damage_multiplier(element, event_kind, foe.family)
	for status in ImbueEffects.statuses(element, event_kind):
		applied.append(status)
		foe.apply_status(status, float(rule.get("duration", 3.0)), float(rule.get("damage", 0.0)), rule, credit)
	foe.take_damage(damage, "", credit)
	_report(reporter, at, damage, crit)

	if rule.has("chains"):
		var targets := _chain(foe, int(rule["chains"]), damage * float(rule["damage"]), crit, reporter, arc, credit)
		return {"damage": damage, "statuses": applied, "chain_targets": targets}
	elif rule.has("execute_threshold") and not foe.is_boss and foe.health > 0.0 and foe.max_health > 0.0:
		if foe.health / foe.max_health < float(rule["execute_threshold"]):
			foe.take_damage(foe.health, "", credit)
	return {"damage": damage, "statuses": applied}

## Tells the run's floating numbers where a hit landed and for how much. The
## reporter is a plain callable so `CombatWiring` keeps no process-wide state: a
## test passes a collector, a run passes the damage view.
static func _report(reporter: Callable, at: Vector3, damage: float, crit: bool) -> void:
	if reporter.is_valid() and damage > 0.0:
		reporter.call(at, damage, crit)

static func _chain(center: Enemy, remaining: int, damage: float, crit := false,
		reporter := Callable(), arc := Callable(), credit := Callable()) -> Array[Vector3]:
	var targets: Array[Vector3] = []
	var parent := center.get_parent()
	if parent == null:
		return targets
	var here := _position_of(center)
	for sibling in parent.get_children():
		if remaining <= 0:
			break
		var other := sibling as Enemy
		if other != null and other != center and other.health > 0.0:
			var target := _position_of(other)
			if target.distance_squared_to(here) <= CHAIN_RADIUS * CHAIN_RADIUS:
				targets.append(target)
				if arc.is_valid():
					arc.call(here, target)
				other.take_damage(damage, "", credit)
				_report(reporter, target, damage, crit)
				remaining -= 1
	return targets

static func _position_of(node: Node3D) -> Vector3:
	return node.global_position if node.is_inside_tree() else node.position

## A ground effect's hit: a nova or rune burn takes the same damage-modifier seam
## a weapon swing does, so a drafted +30% or the glass cannon reaches the burst
## as well. `resolve_hit` still owns the element, statuses and the kill.
static func resolve_area(foe: Enemy, base_damage: float, element: String,
		event_kind: String, mods: RunModifiers, crit := false, reporter := Callable(),
		arc := Callable(), burst := Callable(), credit := Callable()) -> Dictionary:
	var damage := base_damage * (mods.mult("damage_mult") if mods != null else 1.0)
	return resolve_hit(foe, damage, element, event_kind, crit, reporter, arc, burst, credit)

static func resolve_weapon(ability: Ability, enemies: Array, mods: RunModifiers,
		from: Vector3, facing: Vector3, reporter := Callable(), arc := Callable(),
		burst := Callable(), element := "", credit := Callable()) -> Array:
	var hit: Array = []
	if ability == null or ability.definition == null:
		return hit
	var damage := ability.last_damage * (mods.mult("damage_mult") if mods != null else 1.0)
	var targets: Array = MeleeArc.hits(from, facing, ability.area(),
		ability.definition.arc_degrees, enemies)
	for target in targets:
		var foe := target as Enemy
		if foe == null:
			continue
		resolve_hit(foe, damage, element, "hit", ability.last_crit, reporter, arc, burst, credit)
		hit.append(foe)
	return hit
