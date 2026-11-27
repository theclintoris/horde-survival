extends TestCase

class FakeUpnp:
	var discover_err := 0
	var discover_calls := 0
	var gateway_null := false
	var external := "203.211.104.85"
	var add_err := 0
	var mappings: Array = []
	func discover(_timeout: int, _ttl: int) -> int:
		discover_calls += 1
		return discover_err
	func get_gateway() -> Object:
		if gateway_null:
			return null
		return self
	func query_external_address() -> String: return external
	func add_port_mapping(port: int, internal: int, _d: String, proto: String, _dur: int) -> int:
		if add_err != 0:
			return add_err
		mappings.append([port, internal, proto])
		return 0
	func delete_port_mapping(port: int, proto: String) -> void:
		mappings = mappings.filter(func(m: Array) -> bool: return not (m[0] == port and m[2] == proto))

func test_a_working_router_reports_the_external_address() -> void:
	var fake := FakeUpnp.new()
	var result := PortForwarder.open(7777, fake)
	assert_true(result["ok"], "ok")
	assert_eq(result["external_ip"], "203.211.104.85", "external ip")
	assert_eq(fake.mappings.size(), 1, "one mapping added")
	assert_eq(fake.mappings[0], [7777, 7777, "UDP"], "router contract")

func test_a_refused_mapping_is_explained() -> void:
	var fake := FakeUpnp.new()
	fake.add_err = 3
	var result := PortForwarder.open(7777, fake)
	assert_true(not result["ok"], "not ok")
	assert_true(result["reason"].contains("router"), "reason names the router")

func test_no_upnp_gateway_is_explained() -> void:
	var fake := FakeUpnp.new()
	fake.discover_err = 1
	var result := PortForwarder.open(7777, fake)
	assert_true(not result["ok"], "not ok")
	assert_true(result["reason"].contains("UPnP"), "reason names UPnP")

func test_no_gateway_device_is_explained() -> void:
	var fake := FakeUpnp.new()
	fake.gateway_null = true
	var result := PortForwarder.open(7777, fake)
	assert_true(not result["ok"], "not ok")
	assert_true(result["reason"].contains("UPnP"), "reason names UPnP")
	assert_eq(fake.mappings.size(), 0, "no mapping added")
	PortForwarder.close(7777, fake)
	assert_eq(fake.mappings.size(), 0, "close survives a missing gateway")

func test_a_cgnat_address_is_flagged() -> void:
	assert_true(PortForwarder.is_cgnat("100.64.1.9"), "100.64/10 is cgnat")
	assert_true(PortForwarder.is_cgnat("100.64.0.0"), "lowest cgnat address")
	assert_true(PortForwarder.is_cgnat("100.127.255.255"), "highest cgnat address")
	assert_true(not PortForwarder.is_cgnat("100.63.255.255"), "just below the block")
	assert_true(not PortForwarder.is_cgnat("100.128.0.0"), "just above the block")
	assert_true(not PortForwarder.is_cgnat("203.211.104.85"), "public is not cgnat")
	for bad in ["", "100.64.1", "100.64.1.999", "not an ip", " 100.64.1.1 "]:
		assert_true(not PortForwarder.is_cgnat(bad), "malformed is not cgnat: " + bad)

func test_usable_lan_skips_unreachable_addresses() -> void:
	assert_eq(PortForwarder.usable_lan(PackedStringArray(["169.254.53.90", "192.168.88.2"])), "192.168.88.2", "link-local is skipped")
	assert_eq(PortForwarder.usable_lan(PackedStringArray(["fe80::1", "127.0.0.1", "0.0.0.0", "255.255.255.255", "224.0.0.1", "169.254.9.9"])), "", "nothing usable")
	assert_eq(PortForwarder.usable_lan(PackedStringArray(["10.1.2.3", "192.168.0.10"])), "192.168.0.10", "192.168 before 10")
	assert_eq(PortForwarder.usable_lan(PackedStringArray(["172.20.0.5", "10.0.0.9"])), "10.0.0.9", "10 before 172.16/12")
	assert_eq(PortForwarder.usable_lan(PackedStringArray(["172.32.0.1", "172.16.4.4"])), "172.16.4.4", "only 172.16-31 is private")

func test_a_public_address_is_openable_through_the_lobby() -> void:
	var model := LobbyModel.new()
	var fake := FakeUpnp.new()
	var code := model.open_port(fake)
	assert_true(code != "", "a code is produced")
	assert_eq(code, model.code(), "open_port returns the code")
	assert_true(model.forwarded, "forwarded")
	var lan := PortForwarder.lan_address()
	var expected := "Port 7777 is open. Open UDP 7777 on your router."
	if lan != "":
		expected = "Port 7777 is open. Open UDP 7777 on your router, forwarded to %s." % lan
	assert_eq(model.instructions(), expected, "instructions")

func test_a_cgnat_address_through_the_lobby_points_at_the_relay() -> void:
	var model := LobbyModel.new()
	var fake := FakeUpnp.new()
	fake.external = "100.100.1.1"
	var code := model.open_port(fake)
	assert_eq(code, "", "no code")
	assert_eq(model.code(), "", "no code")
	assert_true(not model.forwarded, "not forwarded")
	assert_eq(model.instructions(), "Your ISP may not allow this; if your friend cannot connect, port forwarding will not help and we will need the Steam relay.", "relay warning")

func test_a_failed_mapping_through_the_lobby_is_explained() -> void:
	var model := LobbyModel.new()
	var fake := FakeUpnp.new()
	fake.add_err = 3
	var code := model.open_port(fake)
	assert_eq(code, "", "no code")
	assert_eq(model.code(), "", "no code")
	assert_true(not model.forwarded, "not forwarded")
	assert_true(model.reason != "", "reason is present")

func test_an_empty_public_address_is_a_failure() -> void:
	var model := LobbyModel.new()
	var fake := FakeUpnp.new()
	fake.external = ""
	var code := model.open_port(fake)
	assert_eq(code, "", "no code")
	assert_eq(model.code(), "", "no code")
	assert_true(not model.forwarded, "not forwarded")
	assert_eq(model.external_ip, "", "no external ip")
	assert_eq(model.reason, "The router answered but would not report its public address; open UDP 7777 manually.", "reason explains")

func test_close_removes_the_mapping() -> void:
	var fake := FakeUpnp.new()
	PortForwarder.open(7777, fake)
	assert_eq(fake.mappings[0], [7777, 7777, "UDP"], "router contract")
	var tcp := [7777, 7777, "TCP"]
	fake.mappings.append(tcp)
	PortForwarder.close(7777, fake)
	assert_eq(fake.mappings.size(), 1, "only the udp mapping went away")
	assert_eq(fake.mappings[0], tcp, "the tcp mapping stays")

func test_close_reuses_the_discovered_gateway() -> void:
	var fake := FakeUpnp.new()
	PortForwarder.open(7777, fake)
	assert_eq(fake.discover_calls, 1, "open discovers once")
	PortForwarder.close(7777)
	assert_eq(fake.discover_calls, 1, "close reused the cached gateway")
	assert_eq(fake.mappings.size(), 0, "mapping removed through the cache")
