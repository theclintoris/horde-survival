extends RefCounted
class_name MeleeArc

## Flat (XZ) melee sweep used by the `weapon` emitter: every enemy inside
## `reach` and within half of `arc_degrees` of `facing` is hit once per swing.
## Y is ignored so a swing aimed along the ground still catches enemies whose
## origin is at a different height. A parented enemy is measured in world space;
## an unparented one (as the tests use) falls back to its local position, the
## same idiom as `Ability._position_of`.
##
## `Vector3` is single precision, so an exact 360-degree sweep cannot reach its
## own antipode: `angle_to` answers a float32 PI (3.14159274) while the half-angle
## is a double (3.14159265), and the last ray of the circle falls out. The slack
## is a millionth of a radian — about eleven times that 8.7e-8 float32 error —
## which closes a full circle without widening a real arc perceptibly.
const ANGLE_SLACK := 0.000001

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
		var enemy_position: Vector3 = enemy.global_position if enemy.is_inside_tree() else enemy.position
		var offset: Vector3 = enemy_position - origin
		offset.y = 0.0
		if offset.length() > reach:
			continue
		if offset.is_zero_approx() or flat_facing.angle_to(offset.normalized()) <= half_angle + ANGLE_SLACK:
			found.append(enemy)
	return found
