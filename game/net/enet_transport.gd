extends Transport
class_name EnetTransport

const MAX_PEERS := 4

# This build's SceneTree exposes its MultiplayerAPI through get_multiplayer();
# it has no `multiplayer` property to read. All API access below goes through
# that getter for exactly that reason.
func host(port: int) -> void:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(port, MAX_PEERS - 1) != OK:
		failed.emit("Could not host on port %d." % port)
		return
	var tree := Engine.get_main_loop() as SceneTree
	tree.get_multiplayer().multiplayer_peer = peer
	_connect(tree)
	_host = true

func join(ip: String, port: int) -> void:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(ip, port) != OK:
		failed.emit("Could not reach %s." % ip)
		return
	var tree := Engine.get_main_loop() as SceneTree
	tree.get_multiplayer().multiplayer_peer = peer
	_connect(tree)
	_host = false

# Signals are connected by name, not by lambda, so `is_connected` can guard the
# connection. A second `host()`/`join()` on the same tree otherwise logs
# "Signal 'peer_connected' is already connected" - a warning this project treats
# as a failure - and would double-emit `peer_joined`. The smoke test cannot catch
# that because it connects exactly once; Task 20's boot path may call twice.
func _connect(tree: SceneTree) -> void:
	var api := tree.get_multiplayer()
	if not api.peer_connected.is_connected(_on_peer_connected):
		api.peer_connected.connect(_on_peer_connected)
	if not api.peer_disconnected.is_connected(_on_peer_left):
		api.peer_disconnected.connect(_on_peer_left)
	if not api.connected_to_server.is_connected(_on_connected):
		api.connected_to_server.connect(_on_connected)
	if not api.connection_failed.is_connected(_on_connection_failed):
		api.connection_failed.connect(_on_connection_failed)
	if not api.server_disconnected.is_connected(_on_server_lost):
		api.server_disconnected.connect(_on_server_lost)

# Godot reports the server to a client twice: `peer_connected(1)` for the
# server peer and `connected_to_server` for the local connection. Emitting from
# both would announce one join twice (and the same for `peer_disconnected(1)`
# plus `server_disconnected` on leave). The local join is `_on_connected`'s job
# (with the client's own id) and server loss is `_on_server_lost`'s, so the
# server peer echo is dropped here. The host still reports every client.
func _on_peer_connected(id: int) -> void:
	if not _host and id == 1:
		return
	peer_joined.emit(id)

func _on_peer_left(id: int) -> void:
	if not _host and id == 1:
		return
	peer_left.emit(id)

func _on_connected() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	peer_joined.emit(tree.get_multiplayer().get_unique_id())

func _on_connection_failed() -> void:
	failed.emit("No host answered.")

func _on_server_lost() -> void:
	peer_left.emit(1)

func close() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var api := tree.get_multiplayer()
	if api.multiplayer_peer != null:
		api.multiplayer_peer.close()
	api.multiplayer_peer = null
	for connection in [
		[api.peer_connected, _on_peer_connected],
		[api.peer_disconnected, _on_peer_left],
		[api.connected_to_server, _on_connected],
		[api.connection_failed, _on_connection_failed],
		[api.server_disconnected, _on_server_lost],
	]:
		var sig: Signal = connection[0]
		if sig.is_connected(connection[1]):
			sig.disconnect(connection[1])
	_host = false
