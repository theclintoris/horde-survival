extends RefCounted
class_name MeleeArc

## Flat (XZ) melee sweep used by the `weapon` emitter: every enemy inside
## `reach` and within half of `arc_degrees` of `facing` is hit once per swing.
## Y is ignored so a swing aimed along the ground still catches enemies whose
## origin is at a different height. `position` is used rather than
## `global_position` because callers (and tests) hand in unparented nodes.
static func hits(origin: Vector3, facing: Vector3, reach: float, arc_degrees: float, enemies: Array) -> Array:
	var flat_facing := Vector3(facing.x, 0.0, facing.z)
	if flat_facing.is_zero_approx():
		return []
	flat_facing = flat_facing.normalized()
	var half_angle := deg_to_rad(arc_degrees) * 0.5
	var found: Array = []
	for enemy in enemies:
		if not (enemy is Node3D) or enemy.is_queued_for_deletion():
			continue
		var offset: Vector3 = enemy.position - origin
		offset.y = 0.0
		if offset.length() > reach:
			continue
		if offset.is_zero_approx() or flat_facing.angle_to(offset.normalized()) <= half_angle:
			found.append(enemy)
	return found
