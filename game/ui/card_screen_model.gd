extends RefCounted
class_name CardScreenModel

signal picked(card: Dictionary)
signal timed_out(card: Dictionary)

var offers: Array[Dictionary] = []
var state: Dictionary = {}
var seconds_left := 30.0
var resolved := false

func open(new_offers: Array[Dictionary], new_state: Dictionary, seconds: float = 30.0) -> void:
	offers = new_offers
	state = new_state
	seconds_left = seconds
	resolved = false

func tick(delta: float) -> void:
	if resolved:
		return
	seconds_left -= delta
	if seconds_left <= 0.0:
		resolved = true
		timed_out.emit(AutoPick.choose(offers, state))

func choose(index: int) -> bool:
	if resolved or index < 0 or index >= offers.size():
		return false
	resolved = true
	picked.emit(offers[index])
	return true
