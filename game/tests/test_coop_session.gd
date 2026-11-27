extends TestCase

func test_a_host_session_shows_a_code_even_when_upnp_refuses() -> void:
	var session := CoopSession.new()
	var code := session.host_session_with(7777, FakeUpnpRefusing.new())
	assert_eq(session.role, "host", "role is host")
	assert_eq(code, "", "no code without a mapping")
	assert_true(session.lobby_text().contains("7777"), "text names the port")
	session.stop()
	session.free()

func test_joining_a_bad_code_reports_failure() -> void:
	var session := CoopSession.new()
	assert_true(not session.join_session("not a code"), "bad code refused")
	assert_eq(session.role, "", "no role")
	session.free()

func test_the_guest_role_disables_local_simulation() -> void:
	var session := CoopSession.new()
	assert_true(session.join_session_with(FakeTransport.new(), "127.0.0.1", 7777), "joined")
	assert_eq(session.role, "guest", "guest role")
	assert_true(session.remote, "guest is a remote run")
	session.stop()
	session.free()

func test_the_guest_banks_the_hosts_payout() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_coop_session.json"
	# Only a remote run accepts a summary; a host banks its own payout in _finish.
	main.remote = true
	main.start_run("wizard")
	var before := main.meta.gold
	main._on_summary({"kind": "summary", "tick": 900.0, "survived": true, "gold": 42, "kills": 7})
	assert_eq(main.meta.gold, before + 42, "the host's gold is banked")
	main.free()

class FakeUpnpRefusing extends RefCounted:
	func discover(_timeout: int, _ttl: int) -> int:
		return UPNP.UPNP_RESULT_SUCCESS

	func get_gateway() -> Object:
		return null

class FakeTransport extends Transport:
	var sent: Array[PackedByteArray] = []
	var closed := false

	func host(_port: int) -> void:
		_host = true
		local_id = 1

	func join(_ip: String, _port: int) -> void:
		_host = false
		local_id = 2

	func close() -> void:
		closed = true

	func send(_peer_id: int, bytes: PackedByteArray) -> void:
		sent.append(bytes)

	func send_unreliable(_peer_id: int, bytes: PackedByteArray) -> void:
		sent.append(bytes)

	# A fake is always "connected": the join wait exists to catch a real ENet
	# client that never reaches a host, not to break the seam tests.
	func has_peer() -> bool:
		return true
