extends SceneTree

func _initialize() -> void:
	var transport := EnetTransport.new()
	transport.peer_joined.connect(func(id): print("PEER ", id, " JOINED"))
	transport.peer_left.connect(func(id): print("PEER ", id, " LEFT"))
	transport.failed.connect(func(reason): printerr("HOST FAILED: ", reason))
	transport.host(9911)
	print("HOST READY 9911")
	await create_timer(8.0).timeout
	print("HOST DONE")
	quit(0)
