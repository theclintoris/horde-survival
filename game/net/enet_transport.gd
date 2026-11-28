extends Transport
class_name EnetTransport

const MAX_PEERS := 4

# The transport owns its ENet peer instead of assigning it to the SceneTree's
# MultiplayerAPI. Replication in this project is raw datagrams, not `@rpc`, so
# polling the socket and draining packets is this class's job; the MultiplayerAPI
# would keep polling for node replication and never hand us the packets. (This
# build's SceneTree exposes that API through get_multiplayer() only - it has no
# `multiplayer` property to read - which is another reason to stay off it.)
var _peer: ENetMultiplayerPeer = null
var _last_status := MultiplayerPeer.CONNECTION_DISCONNECTED
var _announced := false
# ENetMultiplayerPeer in this build has no get_peers(); the server keeps the
# connected client ids itself, fed by the peer's connected/disconnected signals.
var _peer_ids: Array[int] = []

func host(port: int) -> void:
	# A second host()/join() replaces the previous session: the old peer is
	# closed explicitly rather than left to the destructor, and local_id is 0
	# until this session is actually ready (ruling R1). Unlike a client, a host
	# never emits `peer_joined` for itself - it is ready at local_id = 1 - so
	# there is no join announcement to match.
	_host = false
	if _peer != null:
		_peer.close()
	_peer_ids.clear()
	_announced = false
	_last_status = MultiplayerPeer.CONNECTION_DISCONNECTED
	local_id = 0
	_peer = ENetMultiplayerPeer.new()
	if _peer.create_server(port, MAX_PEERS - 1) != OK:
		_peer = null
		failed.emit("Could not host on port %d." % port)
		return
	_attach_peer_signals()
	local_id = 1
	_host = true

func join(ip: String, port: int) -> void:
	# A second host()/join() replaces the previous session: the old peer is
	# closed explicitly rather than left to the destructor, and the new link is
	# not ready until it connects (local_id is 0 in the meantime, ruling R1).
	_host = false
	if _peer != null:
		_peer.close()
	_peer_ids.clear()
	_announced = false
	_last_status = MultiplayerPeer.CONNECTION_DISCONNECTED
	local_id = 0
	# A tunnel endpoint arrives as a hostname (`abc.playit.gg:12345`), and ENet wants
	# an address, so the name is resolved here rather than in the lobby. The lookup
	# is blocking on purpose: the lobby is already a modal click handler, and a name
	# that does not resolve must fail with a sentence instead of a silent socket.
	var address := ip.strip_edges()
	if not address.is_valid_ip_address():
		var resolved := IP.resolve_hostname(address, IP.TYPE_ANY)
		if resolved == "":
			failed.emit("Could not find %s." % address)
			return
		address = resolved
	_peer = ENetMultiplayerPeer.new()
	if _peer.create_client(address, port) != OK:
		_peer = null
		failed.emit("Could not reach %s." % ip)
		return
	_attach_peer_signals()
	_host = false

# Signals are connected by name, not by lambda, so `is_connected` can guard the
# connection. A peer object is fresh per host()/join(), but the guard keeps the
# handlers single-shot if one is ever re-attached: a second connect logs
# "Signal 'peer_connected' is already connected" (a warning this project treats
# as a failure) and would double-emit `peer_joined`.
func _attach_peer_signals() -> void:
	if not _peer.peer_connected.is_connected(_on_peer_connected):
		_peer.peer_connected.connect(_on_peer_connected)
	if not _peer.peer_disconnected.is_connected(_on_peer_left):
		_peer.peer_disconnected.connect(_on_peer_left)

func poll() -> void:
	var peer := _peer
	if peer == null:
		return
	peer.poll()
	# A peer_joined/peer_connected handler may have closed or replaced the peer.
	if _peer != peer:
		return
	var status := peer.get_connection_status()
	if status != _last_status:
		_last_status = status
		_handle_status(status)
		if _peer != peer:
			return
		if status == MultiplayerPeer.CONNECTION_DISCONNECTED:
			# ENet closes a peer for good when no host answered or the host was
			# lost; nothing is left to poll. Report the loss once (above) and
			# drop the socket - otherwise every later poll()/send() hits ENet's
			# "The multiplayer instance isn't currently active." guard.
			_peer = null
			_peer_ids.clear()
			local_id = 0
			_host = false
			_last_status = MultiplayerPeer.CONNECTION_DISCONNECTED
			_announced = false
			return
	while peer.get_available_packet_count() > 0:
		var from := peer.get_packet_peer()
		received.emit(from, peer.get_packet())
		# A received handler may have closed or replaced the peer; stop rather
		# than draining a dead (or foreign) socket.
		if _peer != peer:
			return

## Peer 0 means "everyone" to a host and "the server" to a client. Only the
## server fills `_peer_ids`, so fanning a client's peer 0 over that empty list
## sent its input nowhere; ENet's server is peer 1 for every client.
func _resolve_target(peer_id: int) -> Array[int]:
	if peer_id != 0:
		return [peer_id]
	if _host:
		return _peer_ids.duplicate()
	return [1]

func send(peer_id: int, bytes: PackedByteArray) -> void:
	if _peer == null or _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	for id in _resolve_target(peer_id):
		_peer.set_target_peer(id)
		_peer.put_packet(bytes)
	_peer.set_target_peer(0)

## Same delivery guards as `send`, but the packet travels unreliable-ordered so a
## late snapshot is dropped instead of queued behind the newest one. Peer id 0
## resolves to every peer on the host and to the server on a client; the mode and
## target are restored afterwards so the next reliable send is unaffected.
func send_unreliable(peer_id: int, bytes: PackedByteArray) -> void:
	if _peer == null or _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	_peer.set_transfer_mode(MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED)
	for id in _resolve_target(peer_id):
		_peer.set_target_peer(id)
		_peer.put_packet(bytes)
	_peer.set_target_peer(0)
	_peer.set_transfer_mode(MultiplayerPeer.TRANSFER_MODE_RELIABLE)

func get_peer_count() -> int:
	if _peer == null or not _host:
		return 0
	return _peer_ids.size()

func has_peer() -> bool:
	return _peer != null and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

# Godot reports the server to a client twice: `peer_connected(1)` for the server
# peer and CONNECTION_CONNECTED for the local link. Emitting from both would
# announce one join twice (and the same for `peer_disconnected(1)` plus
# CONNECTION_DISCONNECTED on leave). The client's local join is `_handle_status`'s
# job (with the client's own id) and server loss is too, so the server peer echo
# is dropped here. The host still reports every client.
func _on_peer_connected(id: int) -> void:
	if _host and not _peer_ids.has(id):
		_peer_ids.append(id)
	if not _host and id == 1:
		return
	peer_joined.emit(id)

func _on_peer_left(id: int) -> void:
	if _host:
		_peer_ids.erase(id)
	if not _host and id == 1:
		return
	peer_left.emit(id)

func _handle_status(status: MultiplayerPeer.ConnectionStatus) -> void:
	if status == MultiplayerPeer.CONNECTION_CONNECTED:
		if not _host and not _announced:
			_announced = true
			local_id = _peer.get_unique_id()
			peer_joined.emit(local_id)
	elif status == MultiplayerPeer.CONNECTION_DISCONNECTED:
		if _announced:
			_announced = false
			# Ruling R1: local_id is 0 without a connection, so a peer_left
			# handler that reads it must not see the dead id.
			local_id = 0
			peer_left.emit(1)
		elif not _host:
			failed.emit("No host answered.")

func close() -> void:
	if _peer != null:
		_peer.close()
	_peer = null
	_peer_ids.clear()
	local_id = 0
	_last_status = MultiplayerPeer.CONNECTION_DISCONNECTED
	_announced = false
	_host = false
