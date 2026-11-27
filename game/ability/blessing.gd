extends RefCounted
class_name Blessing

# The player's buff container: named, timed bundles of positive modifiers.
# The status system is Enemy's (it deals damage per second and reads enemy
# rules), so a blessing keeps its own timer and exposes a fresh RunModifiers
# stack to the seams that already read one.
var _active: Dictionary = {}

func apply(id: String, duration: float, entries: Array) -> void:
	if duration <= 0.0:
		return
	var copied: Array = entries.duplicate(true)
	_active[id] = {"entries": copied, "time_left": duration}

func tick(delta: float) -> void:
	var expired: Array = []
	for id in _active.keys():
		var record: Dictionary = _active[id]
		record["time_left"] = float(record["time_left"]) - delta
		if record["time_left"] <= 0.0:
			expired.append(id)
	for id in expired:
		_active.erase(id)

func mods() -> RunModifiers:
	var stack := RunModifiers.new()
	for id in _active:
		for entry in _active[id]["entries"]:
			stack.add_entry(str(entry["kind"]), float(entry["value"]))
	return stack

func has(id: String) -> bool:
	return _active.has(id)

func remaining(id: String) -> float:
	if not _active.has(id):
		return 0.0
	return float(_active[id]["time_left"])

func clear() -> void:
	_active.clear()
