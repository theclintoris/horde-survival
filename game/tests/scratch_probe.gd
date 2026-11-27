extends SceneTree

func _initialize() -> void:
	var node: Node3D = Node3D.new()
	node.some_script_only_method()
	print("TYPED_CALL_OK")
	node.free()
	quit(0)
