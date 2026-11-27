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

func bind(session: CoopSession, mode: String, class_id: String) -> void:
	_session = session
	_mode = mode
	_class_id = class_id
	var hosting := mode == "host"
	$Title.text = "Host a co-op run" if hosting else "Join a co-op run"
	$Code.visible = hosting
	$Actions/Copy.visible = hosting
	$Paste.visible = not hosting
	$Actions/Join.visible = not hosting
	$Actions/Start.visible = hosting
	_wire()
	if hosting:
		var code := _session.host_session()
		$Code.text = code if code != "" else "No room code"
		$Actions/Copy.disabled = code == ""
		$Instructions.text = _session.lobby_text()
	else:
		$Instructions.text = "Ask the host for the room code, then paste it below."

func _wire() -> void:
	if not $Actions/Start.pressed.is_connected(_on_start):
		$Actions/Start.pressed.connect(_on_start)
	if not $Actions/Copy.pressed.is_connected(_on_copy):
		$Actions/Copy.pressed.connect(_on_copy)
	if not $Actions/Join.pressed.is_connected(_on_join):
		$Actions/Join.pressed.connect(_on_join)
	if not $Actions/Back.pressed.is_connected(_on_back):
		$Actions/Back.pressed.connect(_on_back)

func _on_copy() -> void:
	var code := _session.lobby.code()
	if code == "":
		return
	DisplayServer.clipboard_set(code)
	$Instructions.text = "Code copied. Share it with your friend."

func _on_join() -> void:
	if _session.join_session($Paste.text.strip_edges()):
		_session.start(_class_id, _class_id)
	else:
		$Instructions.text = _session.error

func _on_start() -> void:
	_session.start(_class_id, CoopSession.DEFAULT_GUEST_CLASS)

func _on_back() -> void:
	closed.emit()
