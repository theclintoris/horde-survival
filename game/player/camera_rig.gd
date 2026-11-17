extends Node3D
class_name CameraRig

const PITCH_DEG := 35.0
const DISTANCE := 22.0

static func offset_for(pitch_deg: float, distance: float) -> Vector3:
	var pitch := deg_to_rad(pitch_deg)
	return Vector3(0.0, sin(pitch) * distance, cos(pitch) * distance)

func attach_to(target: Node3D) -> void:
	var camera: Camera3D = get_node_or_null("Camera3D")
	if camera == null or target == null:
		return
	global_position = target.global_position
	camera.position = offset_for(PITCH_DEG, DISTANCE)
	camera.look_at(target.global_position, Vector3.UP)
