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
## The host is member 1 and names the first connected peer `2`; the guest's own
## body always carries 2. These are party ids, not the transport's random ENet id.
const HOST_MEMBER_ID := 1
const GUEST_MEMBER_ID := 2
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
## The class the host gives its guest. Nothing on the wire carries it yet, so
## the lobby asks for the default the report's manual test expects.
var guest_class := DEFAULT_GUEST_CLASS
## Why the last join attempt failed, for the lobby to show.
var error := ""

var _main: Main = null
## Connected peer ids, oldest first. The first one owns member id 2.
var _peers: Array[int] = []
## Peer id -> member id. Kept after a disconnect so the host can still resolve
## which party member the dropped peer was.
var _peer_members: Dictionary = {}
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
	if role != "host":
		return
	var decoded := CoopProtocol.decode(bytes)
	if not bool(decoded.get("ok", false)):
		return
	var msg: Dictionary = decoded.get("state", {})
	if CoopProtocol.kind_of(msg) != CoopProtocol.KIND_HELLO:
		return
	learn_guest_class(peer_id, str(msg.get("class_id", "")))

## Validates the guest's claimed class against the class table and adopts it.
## An unknown id falls back to the default; the host never trusts a class name
## from the wire enough to build from it unchecked.
func learn_guest_class(peer_id: int, class_id: String) -> void:
	var rows := ClassRegistry.load_all("res://classes/classes.json")
	var chosen := class_id if rows.has(class_id) else DEFAULT_GUEST_CLASS
	guest_class = chosen
	var member_id := member_id_for_peer(peer_id)
	if member_id > 0 and is_instance_valid(_main) and _main.party != null:
		_main.respawn_guest_body(member_id, chosen)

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

## Spawns the body of a guest that connected before the host's run began.
func ensure_guest_body() -> void:
	if role != "host" or _main == null or _main.party == null:
		return
	if _peers.is_empty():
		return
	var member_id := member_id_for_peer(_peers[0])
	if member_id > 0:
		_main.spawn_guest_body(member_id, guest_class)

## The host names every player: itself is 1, the first connected peer is 2. A
## peer the host never saw join (0) cannot be mapped to a body.
func member_id_for_peer(peer_id: int) -> int:
	return int(_peer_members.get(peer_id, 0))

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
	_main = null
	error = ""
	_stopped = true

func _on_peer_joined(peer_id: int) -> void:
	if role != "host":
		return
	if not _peers.has(peer_id):
		_peers.append(peer_id)
	# The run supports one guest body (member 2). Another peer still connects
	# but gets no body; a spectator is not part of this plan.
	if not _peer_members.has(peer_id):
		_peer_members[peer_id] = 2 if _peers.size() == 1 else 0
	var member_id := member_id_for_peer(peer_id)
	if member_id > 0 and is_instance_valid(_main) and _main.party != null:
		# A peer that dropped and came back keeps its slot, so it has to be
		# brought back to life instead of ticking as a hidden OUT corpse.
		if _main.party.member(member_id) != null:
			_main.rejoin_guest_body(member_id)
		else:
			_main.spawn_guest_body(member_id, guest_class)

func _on_peer_left(peer_id: int) -> void:
	_peers.erase(peer_id)
	if role != "guest" or peer_id != 1 or _stopped:
		return
	left.emit("host lost")
