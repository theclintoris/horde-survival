extends SceneTree

func _initialize() -> void:
	var transport := EnetTransport.new()
	transport.peer_joined.connect(func(id): print("CLIENT CONNECTED"))
	transport.failed.connect(func(reason): printerr("CLIENT FAILED: ", reason))
	transport.join("127.0.0.1", 9911)
	print("CLIENT CONNECTING")
	await create_timer(4.0).timeout
	quit(0)
