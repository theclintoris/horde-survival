extends TestCase

const PORT := 7841

func test_two_peers_exchange_a_datagram() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var server := EnetTransport.new()
	var client := EnetTransport.new()
	var got: Array = []
	client.received.connect(func(from: int, bytes: PackedByteArray) -> void: got.append([from, bytes]))
	server.host(PORT)
	client.join("127.0.0.1", PORT)
	for i in 200:
		server.poll()
		client.poll()
		await tree.process_frame
		if server.get_peer_count() > 0 and client.local_id != 0:
			break
	var id := client.local_id
	assert_true(id != 0, "client learns its own id")
	server.send(id, PackedByteArray([9, 8, 7]))
	for i in 200:
		server.poll()
		client.poll()
		await tree.process_frame
		if got.size() > 0:
			break
	assert_eq(got.size(), 1, "client receives exactly one datagram")
	assert_eq(got[0][1], PackedByteArray([9, 8, 7]), "bytes survive the wire")
	server.close()
	client.close()

func test_close_is_idempotent() -> void:
	var transport := EnetTransport.new()
	transport.close()
	transport.close()
	assert_true(true, "closing twice does not raise")
