extends Node
class_name CoopSession

## One lobby's worth of co-op: the transport, the host's streamer or the guest's
## replica, and the forwarder result the lobby shows. `Main` owns one of these
## per attempt; it never outlives the run it started.

## Emitted when the player presses Start (host) or connects (guest). Named
## `run_ready` rather than `ready` because `Node` already declares a `ready`
## signal, and a subclass cannot redeclare it.
signal run_ready(host_class: String, guest_class: String)
signal started()
signal left(reason: String)
## A join attempt that never reached a host. The lobby shows the reason; a
## failed attempt leaves no half-open session behind.
signal failed(reason: String)

const DEFAULT_GUEST_CLASS := "cleric"
## Seat 1 belongs to the host. Remote seats start at 2.
const HOST_MEMBER_ID := 1
const GUEST_MEMBER_ID := 2
const PARTY_SIZE := EnetTransport.MAX_PEERS
## How long `join_session_with` waits for the transport to connect before it
## reports failure. A LAN host answers in milliseconds; the timeout is for a
## closed port or a wrong address, where ENet would otherwise sit silently.
var join_timeout := 5.0

var transport: Transport = null
var host: CoopHost = null
var guest: CoopGuest = null
var lobby := LobbyModel.new()
## "host", "guest", or "" before a role is chosen.
var role := ""
## True when this machine renders someone else's run.
var remote := false
## The class the local player takes into the run.
var local_class := "wizard"
## The class selected on a joining client. The host stores choices per peer.
var guest_class := DEFAULT_GUEST_CLASS
var seat_id := 0
## Why the last join attempt failed, for the lobby to show.
var error := ""

var _main: Main = null
## Connected transport IDs in join order.
var _peers: Array[int] = []
## Peer id -> member id. Kept after a disconnect so the host can still resolve
## which party member the dropped peer was.
var _peer_members: Dictionary = {}
var _seat_owners: Dictionary = {}
var _guest_classes: Dictionary = {}
var _upnp: Object = null
var _stopped := true
## Set by the transport's `failed` while `join_session_with` is waiting, so the
## wait can stop before its own deadline and report the transport's reason.
var _join_failure := ""

func _init() -> void:
	# The transport must keep answering while the tree is paused (a party pause
	# lasts up to 20 s, longer than an ENet peer's patience).
	process_mode = Node.PROCESS_MODE_ALWAYS

func _process(_delta: float) -> void:
	poll()

## Opens the default co-op port and returns the code to share, or "" when the
## router would not hand out a reachable mapping.
func host_session(port := LobbyModel.PORT) -> String:
	return host_session_with(port, null)

func host_session_with(port: int, upnp: Object = null) -> String:
	stop()
	lobby = LobbyModel.new()
	lobby.port = port
	_upnp = upnp
	role = "host"
	remote = false
	transport = EnetTransport.new()
	transport.host(port)
	transport.peer_joined.connect(_on_peer_joined)
	transport.peer_left.connect(_on_peer_left)
	transport.received.connect(_on_lobby_message)
	host = CoopHost.new()
	host.attach(transport)
	_stopped = false
	return lobby.open_port(upnp)

func join_session(code: String) -> bool:
	stop()
	var decoded := RoomCode.decode(code)
	if not bool(decoded.get("ok", false)):
		error = str(decoded.get("error", "That does not look like a room code."))
		return false
	return join_session_with(null, str(decoded["ip"]), int(decoded["port"]))

func join_session_with(t: Transport, ip: String, port: int) -> bool:
	stop()
	lobby = LobbyModel.new()
	lobby.port = port
	role = "guest"
	remote = true
	error = ""
	_join_failure = ""
	transport = t if t != null else EnetTransport.new()
	guest = CoopGuest.new()
	transport.received.connect(_on_lobby_message)
	transport.peer_left.connect(_on_peer_left)
	if not transport.failed.is_connected(_on_transport_failed):
		transport.failed.connect(_on_transport_failed)
	_stopped = false
	transport.join(ip, port)
	# A join is not a success until the socket is connected: the lobby's Start
	# would otherwise build a run over a host that never answered.
	if not _wait_for_connection():
		var reason := _join_failure if _join_failure != "" else "No host answered."
		stop()
		error = reason
		failed.emit(reason)
		return false
	return true

func _wait_for_connection() -> bool:
	if transport == null:
		return false
	var deadline := Time.get_ticks_msec() + int(maxf(join_timeout, 0.0) * 1000.0)
	while true:
		transport.poll()
		if transport.has_peer():
			return true
		if _join_failure != "":
			return false
		if Time.get_ticks_msec() >= deadline:
			return false
		OS.delay_msec(10)
	return false

func _on_transport_failed(reason: String) -> void:
	if role == "guest" and _join_failure == "":
		_join_failure = reason if reason != "" else "No host answered."

## The host learns the guest's class before (or shortly after) the body exists.
## Hello may arrive while the host is still in the lobby, so this stores the
## class even when there is no run to spawn into yet.
func _on_lobby_message(peer_id: int, bytes: PackedByteArray) -> void:
	var decoded := CoopProtocol.decode(bytes)
	if not bool(decoded.get("ok", false)):
		return
	var msg: Dictionary = decoded["state"]
	var kind := CoopProtocol.kind_of(msg)
	if role == "host" and kind == CoopProtocol.KIND_HELLO:
		learn_guest_class(peer_id, str(msg.get("class_id", "")))
	elif role == "guest" and peer_id == 1 and kind == CoopProtocol.KIND_SEAT and seat_id == 0:
		var member: Variant = msg.get("member")
		if member is int and member >= GUEST_MEMBER_ID and member <= PARTY_SIZE:
			seat_id = member
			guest.assign_member_id(seat_id)

## Each peer chooses its own class. A first hello is also the signal that the
## peer is ready to receive control messages and its initial build.
func learn_guest_class(peer_id: int, class_id: String) -> void:
	var member_id := member_id_for_peer(peer_id)
	if member_id <= 0 or _guest_classes.has(peer_id):
		return
	var chosen := class_id if ClassRegistry.has_class(class_id) else DEFAULT_GUEST_CLASS
	_guest_classes[peer_id] = chosen
	if transport != null:
		transport.send(peer_id, CoopProtocol.encode(CoopProtocol.seat_message(member_id)))
	if is_instance_valid(_main) and _main.party != null:
		_admit_guest(peer_id)

func _admit_guest(peer_id: int) -> void:
	if _main._finished:
		return
	var member_id := member_id_for_peer(peer_id)
	if member_id <= 0 or not _guest_classes.has(peer_id):
		return
	var chosen := str(_guest_classes[peer_id])
	var member := _main.party.member(member_id)
	if member == null:
		_main.spawn_guest_body(member_id, chosen)
	elif int(_seat_owners.get(member_id, 0)) != peer_id:
		_main.respawn_guest_body(member_id, chosen, true)
	elif member.is_out():
		_main.rejoin_guest_body(member_id)
	_seat_owners[member_id] = peer_id

## What the lobby shows: the code when the router mapped the port, otherwise the
## manual instruction. Either way it names the port the friend must reach.
func lobby_text() -> String:
	var code := lobby.code()
	if code != "":
		return "Room code %s (UDP %d)." % [code, lobby.port]
	return lobby.instructions()

## Called by the lobby when the player commits: the host starts its own run, the
## guest asks to render the host's. `Main` decides what to do with the pair.
func start(host_class: String, guest_class_name: String) -> void:
	# A guest that joined before the host pressed Start has already said which
	# class it brought. The lobby's default must not overwrite a real hello; an
	# explicit non-default choice still wins.
	if remote or guest_class_name != DEFAULT_GUEST_CLASS or guest_class == DEFAULT_GUEST_CLASS:
		guest_class = guest_class_name
	local_class = guest_class if remote else host_class
	run_ready.emit(host_class, guest_class_name)
	# A guest tells the host which class it brought. `Main` is already attached
	# by `run_ready`, but the host may still be in its lobby: the session stores
	# the class and spawns the body when its own run starts.
	if remote and transport != null and transport.has_peer():
		transport.send(0, CoopProtocol.encode(CoopProtocol.hello_message(guest_class)))

## Hands the transport and the streamer/replica to a live run.
func attach_run(main: Main) -> void:
	_main = main
	if transport == null:
		return
	if role == "host" and host != null:
		main.coop_host = host
		host.attach(transport)
	elif role == "guest" and guest != null:
		# A guest's `start_run` skips the timeline and the boss table, so this
		# must be set before the caller starts the run.
		main.remote = true
		main.guest = guest
		guest.attach(main, transport)
		if seat_id > 0:
			guest.assign_member_id(seat_id)

## Admit the guests who were already in the lobby when the host started.
func ensure_guest_body() -> void:
	if role != "host" or _main == null or _main.party == null:
		return
	for peer_id in _peers:
		_admit_guest(peer_id)

func member_id_for_peer(peer_id: int) -> int:
	return int(_peer_members.get(peer_id, 0))

func peer_for_member(member_id: int) -> int:
	for peer_id in _peers:
		if member_id_for_peer(peer_id) == member_id and _guest_classes.has(peer_id):
			return peer_id
	return 0

func poll() -> void:
	if transport != null and not _stopped:
		transport.poll()

func stop() -> void:
	if transport != null:
		transport.close()
	if is_instance_valid(_main) and _main.guest == guest:
		_main.guest = null
	# A refused or absent mapping has nothing to remove, and `close` would
	# discover the router again on a machine that has none.
	if role == "host" and lobby.forwarded:
		PortForwarder.close(lobby.port, _upnp)
	transport = null
	host = null
	guest = null
	role = ""
	remote = false
	_peers.clear()
	_peer_members.clear()
	_seat_owners.clear()
	_guest_classes.clear()
	seat_id = 0
	_main = null
	error = ""
	_stopped = true

func _on_peer_joined(peer_id: int) -> void:
	if role != "host" or _peers.has(peer_id):
		return
	for seat in range(GUEST_MEMBER_ID, PARTY_SIZE + 1):
		var occupied := false
		for connected in _peers:
			if member_id_for_peer(connected) == seat:
				occupied = true
				break
		if occupied:
			continue
		for previous: int in _peer_members.keys():
			if member_id_for_peer(previous) == seat and previous != peer_id:
				_peer_members.erase(previous)
		_peer_members[peer_id] = seat
		_peers.append(peer_id)
		return

func _on_peer_left(peer_id: int) -> void:
	_peers.erase(peer_id)
	_guest_classes.erase(peer_id)
	if role != "guest" or peer_id != 1 or _stopped:
		return
	left.emit("host lost")
