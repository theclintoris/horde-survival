extends TestCase
## The address field has to read what a person actually copies: a bare IP, an IP
## with a port, a tunnel name like `name.playit.gg:12345`, or `localhost`.

func test_a_bare_ipv4_keeps_the_lobby_port() -> void:
	var parsed := Lobby.parse_destination("127.0.0.1", 7777)
	assert_true(bool(parsed["ok"]), "a bare ip is accepted")
	assert_eq(str(parsed["host"]), "127.0.0.1", "host")
	assert_eq(int(parsed["port"]), 7777, "port falls back to the lobby port")

func test_an_ipv4_with_a_port_is_split() -> void:
	var parsed := Lobby.parse_destination("192.168.88.2:12345", 7777)
	assert_true(bool(parsed["ok"]), "ip:port is accepted")
	assert_eq(str(parsed["host"]), "192.168.88.2", "host")
	assert_eq(int(parsed["port"]), 12345, "port is taken from the text")

func test_a_tunnel_name_is_accepted() -> void:
	var parsed := Lobby.parse_destination("  something.playit.gg  ", 7777)
	assert_true(bool(parsed["ok"]), "a hostname is accepted")
	assert_eq(str(parsed["host"]), "something.playit.gg", "host is trimmed")

func test_a_tunnel_name_with_a_port_is_accepted() -> void:
	var parsed := Lobby.parse_destination("something.playit.gg:23456", 7777)
	assert_true(bool(parsed["ok"]), "hostname:port is accepted")
	assert_eq(str(parsed["host"]), "something.playit.gg", "host")
	assert_eq(int(parsed["port"]), 23456, "port")

func test_localhost_is_accepted() -> void:
	var parsed := Lobby.parse_destination("localhost:7778", 7777)
	assert_true(bool(parsed["ok"]), "localhost works")
	assert_eq(int(parsed["port"]), 7778, "port")

func test_an_empty_field_is_refused() -> void:
	var parsed := Lobby.parse_destination("   ", 7777)
	assert_true(not bool(parsed["ok"]), "empty is refused")
	assert_eq(str(parsed["error"]), "Type the host's address.", "error text")

func test_a_bad_port_is_refused() -> void:
	assert_true(not bool(Lobby.parse_destination("127.0.0.1:soon", 7777)["ok"]), "non-numeric port")
	assert_true(not bool(Lobby.parse_destination("127.0.0.1:0", 7777)["ok"]), "port zero")
	assert_true(not bool(Lobby.parse_destination("127.0.0.1:70000", 7777)["ok"]), "port too high")
	assert_true(not bool(Lobby.parse_destination(":7777", 7777)["ok"]), "missing host")

func test_text_that_is_not_an_address_is_refused() -> void:
	assert_true(not bool(Lobby.parse_destination("where is it?", 7777)["ok"]), "spaces are refused")
	assert_true(not bool(Lobby.parse_destination("a..b", 7777)["ok"]), "double dots are refused")
	assert_true(not bool(Lobby.parse_destination("name", 7777)["ok"]), "a bare word is not a hostname")

func test_a_hostname_resolves_and_joins_on_this_machine() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var port := 7844
	var server := EnetTransport.new()
	var client := EnetTransport.new()
	server.host(port)
	client.join("localhost", port)
	var connected := false
	for i in 400:
		server.poll()
		client.poll()
		await tree.process_frame
		if server.get_peer_count() > 0 and client.local_id != 0:
			connected = true
			break
	if server.has_method("close"):
		server.close()
	if client.has_method("close"):
		client.close()
	assert_true(connected, "localhost resolves to this machine")
