extends RefCounted
class_name SessionModel

var players: Array[int] = []
var picks: Dictionary = {}
var _pending := false

func add_player(id: int) -> void:
	if not players.has(id):
		players.append(id)

func remove_player(id: int) -> void:
	players.erase(id)
	picks.erase(id)

func begin(_offers_by_player: Dictionary) -> void:
	picks.clear()
	for id in players:
		picks[id] = -1
	_pending = true

func submit(id: int, card_index: int) -> bool:
	if not _pending or not picks.has(id) or int(picks[id]) != -1:
		return false
	picks[id] = card_index
	return true

func resolved() -> bool:
	# Nothing pending means nothing to wait for; a host that asks at the wrong
	# moment must fall through, not trap the run.
	if not _pending:
		return true
	for id in players:
		if int(picks.get(id, -1)) == -1:
			return false
	return true

func take_picks() -> Dictionary:
	if not _pending or not resolved():
		return {}
	var result := picks.duplicate()
	# Clearing here is what makes a duplicate late pick unable to resolve twice.
	picks.clear()
	_pending = false
	return result
