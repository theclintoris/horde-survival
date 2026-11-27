extends TestCase

const PORT := 7841

func test_two_peers_exchange_a_datagram() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var server := EnetTransport.new()
	var client := EnetTransport.new()
	var got: Array = []
	var server_got: Array = []
	var server_failures: Array = []
	var client_failures: Array = []
	client.received.connect(func(from: int, bytes: PackedByteArray) -> void: got.append([from, bytes]))
	server.received.connect(func(from: int, bytes: PackedByteArray) -> void: server_got.append([from, bytes]))
	server.failed.connect(func(reason: String) -> void: server_failures.append(reason))
	client.failed.connect(func(reason: String) -> void: client_failures.append(reason))
	server.host(PORT)
	client.join("127.0.0.1", PORT)
	for i in 200:
		server.poll()
		client.poll()
		await tree.process_frame
		if server.get_peer_count() > 0 and client.local_id != 0:
			break
	assert_eq(server_failures.size(), 0, "server reports no failure (is port %d already in use?): %s" % [PORT, str(server_failures)])
	assert_eq(client_failures.size(), 0, "client reports no failure: %s" % str(client_failures))
	var id := client.local_id
	assert_true(id != 0, "client learns its own id (server failures: %s, client failures: %s)" % [str(server_failures), str(client_failures)])
	server.send(id, PackedByteArray([9, 8, 7]))
	server.send(id, PackedByteArray([6, 5, 4]))
	for i in 200:
		server.poll()
		client.poll()
		await tree.process_frame
		if got.size() >= 2:
			break
	assert_eq(got.size(), 2, "client drains both datagrams")
	if got.size() == 2:
		assert_eq(got[0][0], 1, "the server's datagram reports the server peer id")
		assert_eq(got[0][1], PackedByteArray([9, 8, 7]), "the first datagram survives the wire")
		assert_eq(got[1][0], 1, "the second datagram reports the server peer id")
		assert_eq(got[1][1], PackedByteArray([6, 5, 4]), "the second datagram survives the wire in order")
	client.send(1, PackedByteArray([1, 2, 3]))
	for i in 200:
		server.poll()
		client.poll()
		await tree.process_frame
		if server_got.size() > 0:
			break
	assert_eq(server_got.size(), 1, "server receives exactly one datagram")
	if server_got.size() == 1:
		assert_eq(server_got[0][0], id, "the guest's datagram reports the guest's own id")
		assert_eq(server_got[0][1], PackedByteArray([1, 2, 3]), "the guest's bytes survive the wire")
	assert_eq(server_failures.size(), 0, "server reports no failure: %s" % str(server_failures))
	assert_eq(client_failures.size(), 0, "client reports no failure: %s" % str(client_failures))
	server.close()
	client.close()

func test_a_lost_host_is_reported_once_and_the_socket_is_reaped() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var server := EnetTransport.new()
	var client := EnetTransport.new()
	var left: Array = []
	var failures: Array = []
	var server_failures: Array = []
	client.peer_left.connect(func(id: int) -> void: left.append(id))
	client.failed.connect(func(reason: String) -> void: failures.append(reason))
	server.failed.connect(func(reason: String) -> void: server_failures.append(reason))
	server.host(PORT)
	client.join("127.0.0.1", PORT)
	for i in 200:
		server.poll()
		client.poll()
		await tree.process_frame
		if server.get_peer_count() > 0 and client.local_id != 0:
			break
	assert_eq(server_failures.size(), 0, "server reports no failure (is port %d already in use?): %s" % [PORT, str(server_failures)])
	assert_true(client.local_id != 0, "client connects before the host is lost")
	server.close()
	for i in 600:
		client.poll()
		await tree.process_frame
		if left.size() > 0:
			break
	assert_eq(left.size(), 1, "the lost host is reported once")
	if left.size() == 1:
		assert_eq(left[0], 1, "the lost peer is the server")
	assert_eq(failures.size(), 0, "a lost host is peer_left, not failed: %s" % str(failures))
	# A reaped peer is silent: polling after the loss must not hit ENet's
	# inactive-peer guard, and the transport must not still claim the link.
	for i in 5:
		client.poll()
		await tree.process_frame
	assert_eq(client.local_id, 0, "the reaped transport clears the local id")
	assert_eq(client.has_peer(), false, "the socket is reaped")
	assert_eq(left.size(), 1, "polling after the loss does not repeat peer_left")
	client.close()

func test_close_is_idempotent() -> void:
	var transport := EnetTransport.new()
	transport.host(PORT)
	assert_eq(transport.local_id, 1, "a host is ready as peer 1 (is port %d already in use?)" % PORT)
	assert_true(transport.is_host(), "host() takes the host role")
	transport.close()
	transport.close()
	assert_eq(transport.local_id, 0, "close clears the local id")
	assert_true(not transport.is_host(), "close ends the host role")
	assert_eq(transport.get_peer_count(), 0, "close leaves no peers")
	transport.poll()
	assert_eq(transport.local_id, 0, "polling a closed transport is a no-op")

func test_a_refused_join_reports_once_and_leaves_nothing_polling() -> void:
	var transport := EnetTransport.new()
	var failures: Array = []
	transport.failed.connect(func(reason: String) -> void: failures.append(reason))
	transport.join("127.0.0.1", 7842)
	# Nothing listens on 7842, so ENet reports the refusal on its own - but only
	# after its default timeout of tens of seconds. Shortening the peer's timeout
	# surfaces that same refusal quickly without faking the transport's state.
	# Poll in a wall-clock loop: a headless frame is far shorter than an ENet
	# timeout, so counting frames would race the clock.
	var peer := transport._peer.get_peer(1)
	assert_true(peer != null, "the client tracks its server peer before the first poll")
	if peer != null:
		peer.set_timeout(100, 100, 300)
	for i in 600:
		transport.poll()
		if failures.size() > 0:
			break
		OS.delay_msec(5)
	assert_eq(failures.size(), 1, "the refused join is reported exactly once")
	assert_eq(transport.local_id, 0, "a refused join leaves no local id")
	assert_eq(transport.has_peer(), false, "a refused join leaves no peer")
	# The reaped transport is inert: polling and sending must not raise.
	for i in 2:
		transport.poll()
	transport.send(0, PackedByteArray([1]))
	assert_eq(failures.size(), 1, "polling and sending after the refusal stay silent")
	transport.close()
