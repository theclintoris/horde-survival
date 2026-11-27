extends SceneTree

func _initialize() -> void:
	var transport := EnetTransport.new()
	transport.peer_joined.connect(func(id): print("CLIENT CONNECTED"))
	transport.failed.connect(func(reason): printerr("CLIENT FAILED: ", reason))
	transport.join("127.0.0.1", 9911)
	print("CLIENT CONNECTING")
	# The transport owns its peer, so nothing polls it for us: pump it for the
	# four-second window this smoke documents.
	for i in 80:
		transport.poll()
		await create_timer(0.05).timeout
	quit(0)
