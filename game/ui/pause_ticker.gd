extends Node

## Drives real-time deadlines while the scene tree is paused.
##
## A pause must stop the world, so `Main` stays PROCESS_MODE_INHERIT and its own
## `_physics_process` (which owns the run clock and the party deadline) stops
## with everything else. This node is the one process the pause keeps alive: it
## exists only while a party pause is open and is freed when the pause resolves.

signal ticked(delta: float)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _process(delta: float) -> void:
	ticked.emit(delta)
