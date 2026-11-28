extends RefCounted
class_name LineCast

## Flat (XZ) corridor test used by the `line` emitter: every body within
## `half_width` of the segment from `origin` along `aim` for `length` metres is
## caught once. Y is ignored, so a beam aimed along the ground catches bodies
## whose origin sits at a different height. The near end and the far end are
## both inside the corridor. Non-3D entries and bodies already queued for
## deletion are skipped here, the same way `MeleeArc` does: the caller may hand
## over a spawner's whole child list. A parented body is measured in world
## space; an unparented one (as the tests use) falls back to its local position.
static func hits(origin: Vector3, aim: Vector3, length: float, half_width: float, enemies: Array) -> Array:
	var flat_aim := Vector3(aim.x, 0.0, aim.z)
	if flat_aim.is_zero_approx():
		return []
	flat_aim = flat_aim.normalized()
	var width_squared := half_width * half_width
	var found: Array = []
	for enemy in enemies:
		if not (enemy is Node3D) or enemy.is_queued_for_deletion():
			continue
		var enemy_position: Vector3 = enemy.global_position if enemy.is_inside_tree() else enemy.position
		var offset := Vector3(enemy_position.x - origin.x, 0.0, enemy_position.z - origin.z)
		var along := offset.dot(flat_aim)
		if along < 0.0 or along > length:
			continue
		if (offset - flat_aim * along).length_squared() <= width_squared:
			found.append(enemy)
	return found
