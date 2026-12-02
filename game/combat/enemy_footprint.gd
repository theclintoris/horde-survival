extends RefCounted
class_name EnemyFootprint

## A fixed ground shape shared by collision, the warning shader, and replication.
## Packed layout is centre X/Z, yaw, width, length, and shape id.
enum Shape { DISC, LANE, RING, FAN }

const WISP_RADIUS := 2.0
const WISP_INNER := 0.95
const SLAM_LENGTH := 4.2
const SLAM_WIDTH := 1.65
const BLINK_RADIUS := 1.12

static func make(center: Vector3, direction: Vector3, width: float, length: float,
		form: Shape) -> PackedFloat32Array:
	return PackedFloat32Array([center.x, center.z, atan2(direction.x, direction.z), width, length, form])

static func contains(form: PackedFloat32Array, point: Vector3, padding: float, span := Torus.SPAN) -> bool:
	var delta := Torus.wrap_point(point - Vector3(form[0], 0.0, form[1]), span)
	delta.y = 0.0
	var radius := form[3] * 0.5
	if int(form[5]) == Shape.LANE:
		var local := delta.rotated(Vector3.UP, -form[2])
		return absf(local.x) <= radius + padding and absf(local.z) <= form[4] * 0.5 + padding
	var distance := delta.length()
	if int(form[5]) == Shape.RING:
		return distance >= radius * (WISP_INNER / WISP_RADIUS) and distance <= radius + padding
	return distance <= radius + padding

static func from_wire(value: Variant) -> PackedFloat32Array:
	if not value is PackedFloat32Array or value.size() != 6:
		return PackedFloat32Array()
	for part: float in value:
		if not is_finite(part):
			return PackedFloat32Array()
	if absf(value[0]) > ArenaCatalog.span_for(ArenaCatalog.Map.CALDERA) or absf(value[1]) > ArenaCatalog.span_for(ArenaCatalog.Map.CALDERA) or absf(value[2]) > PI + 0.01:
		return PackedFloat32Array()
	if value[3] <= 0.0 or value[3] > 20.0 or value[4] <= 0.0 or value[4] > 20.0:
		return PackedFloat32Array()
	if value[5] != floorf(value[5]) or value[5] < 0.0 or value[5] >= Shape.size():
		return PackedFloat32Array()
	return value
