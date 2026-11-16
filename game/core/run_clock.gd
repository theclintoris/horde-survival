extends RefCounted
class_name RunClock

const RUN_LENGTH := 900.0
const SLICE_END := 300.0
const MAX_STEP := 0.10

var time := 0.0
var paused := false

func advance(delta: float) -> void:
	if paused:
		return
	time = minf(time + minf(delta, MAX_STEP), RUN_LENGTH)

func pause() -> void:
	paused = true

func resume() -> void:
	paused = false

func target_ttk() -> float:
	return 1.80 - 0.90 * (time / RUN_LENGTH)
