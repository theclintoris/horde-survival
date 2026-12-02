extends Control
class_name Lobby

## The pre-run co-op screen. It shows whatever the session's forwarder said and
## lets the host start, or the guest paste a code and connect. It never invents a
## code: a refused router falls back to the manual instruction that names the
## port, and the host can still start and play alone.

signal closed

var _session: CoopSession = null
var _mode := "host"
var _class_id := "wizard"
var _share: LineEdit = null
var _requires_teammate := false

func bind(session: CoopSession, mode: String, class_id: String) -> void:
	_session = session
	_mode = mode
	_class_id = class_id
	_requires_teammate = bool(ClassRegistry.get_class_row(class_id).get("coop_only", false))
	var hosting := mode == "host"
	$Title.text = "Host a co-op run" if hosting else "Join a co-op run"
	$Code.visible = hosting
	$Actions/Copy.visible = hosting
	$Address.visible = not hosting
	$Paste.visible = not hosting
	$Actions/Join.visible = not hosting
	$Actions/Start.visible = hosting
	_wire()
	if hosting:
		var code := _session.host_session()
		$Code.text = code if code != "" else "No room code"
		$Actions/Copy.disabled = false
		$Actions/Copy.text = "Copy code" if code != "" else "Copy address"
		_ensure_share_field()
		$Instructions.text = _session.lobby_text()
		if _requires_teammate:
			$Instructions.text += "\nThe Bard needs a teammate to start."
	else:
		$Instructions.text = "Paste the address the host sent you (like 127.0.0.1:7777 or name.playit.gg:12345), or clear the address and paste their code."

func _process(_delta: float) -> void:
	_update_start_button()

func _update_start_button() -> void:
	if _requires_teammate and _mode == "host" and _session != null:
		$Actions/Start.disabled = _session.transport == null or _session.transport.get_peer_count() == 0
		$Actions/Start.tooltip_text = "Waiting for a teammate." if $Actions/Start.disabled else ""

func _wire() -> void:
	if not $Actions/Start.pressed.is_connected(_on_start):
		$Actions/Start.pressed.connect(_on_start)
	if not $Actions/Copy.pressed.is_connected(_on_copy):
		$Actions/Copy.pressed.connect(_on_copy)
	if not $Actions/Join.pressed.is_connected(_on_join):
		$Actions/Join.pressed.connect(_on_join)
	if not $Actions/Back.pressed.is_connected(_on_back):
		$Actions/Back.pressed.connect(_on_back)

## One button, whatever the host actually has to send: the room code when the
## router opened the port, or the tunnel address the host pasted in. A friend who
## receives either can just paste it and press Join.
func _on_copy() -> void:
	if _share != null:
		var shared := _share.text.strip_edges()
		if shared != "":
			DisplayServer.clipboard_set(shared)
			$Instructions.text = "Address copied. Send it to your friend."
			return
	var code := _session.lobby.code()
	if code == "":
		$Instructions.text = "Type the address your tunnel gave you in the box, then press Copy."
		return
	DisplayServer.clipboard_set(code)
	$Instructions.text = "Code copied. Share it with your friend."

## A typed address is the same-machine path (and any host reachable by IP); a
## code stays the router-minted path, and clearing the address is how the guest
## chooses it. Both go through the same verified join: no run starts until the
## socket is actually connected.
func _on_join() -> void:
	var typed: String = ($Address as LineEdit).text.strip_edges()
	var destination := parse_destination(typed, _session.lobby.port)
	var joined := false
	if bool(destination["ok"]):
		joined = _session.join_session_with(null, str(destination["host"]), int(destination["port"]))
	elif typed == "":
		joined = _session.join_session($Paste.text.strip_edges())
	else:
		$Instructions.text = str(destination["error"])
		return
	if joined:
		_session.start(_class_id, _class_id)
	else:
		$Instructions.text = _session.error

## The host's share field only exists when the router refused to open the port:
## the host pastes the tunnel address there, and Copy hands it to the friend.
func _ensure_share_field() -> void:
	if _share != null:
		return
	_share = LineEdit.new()
	_share.placeholder_text = "Paste the tunnel address, then press Copy address"
	_share.anchor_left = 0.5
	_share.anchor_top = 0.5
	_share.anchor_right = 0.5
	_share.anchor_bottom = 0.5
	_share.offset_left = -200.0
	_share.offset_top = 6.0
	_share.offset_right = 200.0
	_share.offset_bottom = 42.0
	add_child(_share)

## Reads the host's address the way a person copies it: `abc.playit.gg:12345`, a
## bare name, a bare IPv4, or `localhost`. A missing port falls back to the lobby
## port, so the short and long forms both work.
static func parse_destination(text: String, default_port: int) -> Dictionary:
	var clean := text.strip_edges()
	if clean == "":
		return {"ok": false, "host": "", "port": 0, "error": "Type the host's address."}
	var host := clean
	var port := default_port
	var colon := clean.rfind(":")
	if colon > 0:
		var tail := clean.substr(colon + 1)
		if not tail.is_valid_int():
			return {"ok": false, "host": "", "port": 0, "error": "The port after the colon is not a number."}
		port = int(tail)
		if port < 1 or port > 65535:
			return {"ok": false, "host": "", "port": 0, "error": "Ports run from 1 to 65535."}
		host = clean.substr(0, colon).strip_edges()
	if host == "":
		return {"ok": false, "host": "", "port": 0, "error": "Type the host's address."}
	if not _is_hostname(host) and not _is_ipv4(host):
		return {"ok": false, "host": "", "port": 0, "error": "That does not look like an address."}
	return {"ok": true, "host": host, "port": port, "error": ""}

static func _is_ipv4(text: String) -> bool:
	var parts := text.split(".")
	if parts.size() != 4:
		return false
	for part in parts:
		if not part.is_valid_int():
			return false
		var octet := int(part)
		if octet < 0 or octet > 255:
			return false
	return true

static func _is_hostname(text: String) -> bool:
	if text.length() > 253 or text.begins_with(".") or text.ends_with(".") or text.contains(".."):
		return false
	for i in text.length():
		var c := text[i]
		var ok := c >= "a" and c <= "z"
		ok = ok or (c >= "0" and c <= "9")
		ok = ok or c == "." or c == "-"
		if not ok:
			return false
	return text.contains(".") or text == "localhost"

func _on_start() -> void:
	_update_start_button()
	if not $Actions/Start.disabled:
		_session.start(_class_id, CoopSession.DEFAULT_GUEST_CLASS)

func _on_back() -> void:
	closed.emit()
