extends Node
class_name RunHost

signal level_up_resolved

var world: Node3D
var clock: RunClock
var model: SessionModel
var _paused_for_level_up := false

func attach(new_world: Node3D, new_clock: RunClock, new_model: SessionModel) -> void:
	world = new_world
	clock = new_clock
	model = new_model

func begin_level_up(_offers_by_player: Dictionary) -> void:
	_paused_for_level_up = true
	model.begin(_offers_by_player)
	clock.pause()

func handle_pick(id: int, index: int) -> void:
	if not _paused_for_level_up:
		return
	if model.submit(id, index):
		_check_resolved()

func handle_player_left(id: int) -> void:
	model.remove_player(id)
	_check_resolved()

func _check_resolved() -> void:
	# The latch is what makes resolution happen exactly once: without it a late
	# duplicate pick would take an empty pick set again and emit a second resume.
	if not _paused_for_level_up or not model.resolved():
		return
	_paused_for_level_up = false
	model.take_picks()
	clock.resume()
	level_up_resolved.emit()
