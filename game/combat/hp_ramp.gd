extends RefCounted
class_name HpRamp

const KEYS := [0.0, 180.0, 300.0, 360.0, 540.0, 600.0, 720.0, 900.0]
const VALUES := [1.0, 1.6, 2.2, 2.7, 4.2, 5.0, 7.0, 11.0]

static func at(seconds: float) -> float:
	if seconds <= KEYS[0]:
		return VALUES[0]
	for i in range(1, KEYS.size()):
		if seconds <= KEYS[i]:
			var t: float = (seconds - KEYS[i - 1]) / (KEYS[i] - KEYS[i - 1])
			return lerpf(VALUES[i - 1], VALUES[i], t)
	return VALUES[VALUES.size() - 1]
