extends TestCase

## What the element rules look like: a Lightning hit draws one arc to each body
## the chain reaches, and every hit reports a burst with its element name.

func _world() -> Node3D:
	var root := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	return root

func _enemy(root: Node3D, at: Vector3, health := 100.0) -> Enemy:
	var enemy := Enemy.new()
	root.add_child(enemy)
	enemy.position = at
	enemy.health = health
	enemy.max_health = health
	return enemy

func test_lightning_draws_an_arc_per_chain_hop() -> void:
	var root := _world()
	var center := _enemy(root, Vector3.ZERO)
	_enemy(root, Vector3(2.0, 0.0, 0.0))
	_enemy(root, Vector3(0.0, 0.0, 3.0))
	var arcs: Array[Array] = []
	var bursts: Array[String] = []
	var arc := func(from: Vector3, to: Vector3) -> void: arcs.append([from, to])
	var burst := func(at: Vector3, element: String) -> void: bursts.append(element)
	CombatWiring.resolve_hit(center, 10.0, "Lightning", "hit", false, Callable(), arc, burst)
	assert_eq(arcs.size(), 2, "two chains, two arcs")
	assert_eq(bursts.size(), 1, "the impact burst fires once")
	assert_eq(bursts[0], "Lightning", "and names the element")
	var from: Vector3 = arcs[0][0]
	assert_almost_eq(from.x, 0.0, 0.001, "the arc starts at the struck body")
	root.free()

func test_a_plain_weapon_hit_still_bursts() -> void:
	var root := _world()
	var center := _enemy(root, Vector3.ZERO)
	var bursts: Array[String] = []
	var burst := func(at: Vector3, element: String) -> void: bursts.append(element)
	CombatWiring.resolve_hit(center, 9.0, "", "hit", false, Callable(), Callable(), burst)
	assert_eq(bursts.size(), 1, "a weapon hit shows an impact too")
	assert_eq(bursts[0], "", "an unimbued weapon keeps the neutral colour")
	root.free()

func test_a_dead_body_gets_no_burst() -> void:
	var root := _world()
	var center := _enemy(root, Vector3.ZERO, 0.0)
	var bursts: Array[String] = []
	var burst := func(at: Vector3, element: String) -> void: bursts.append(element)
	CombatWiring.resolve_hit(center, 9.0, "Fire", "hit", false, Callable(), Callable(), burst)
	assert_eq(bursts.size(), 0, "nothing lands on a corpse")
	root.free()

func test_a_status_leaves_a_ring_at_the_feet() -> void:
	var root := _world()
	var center := _enemy(root, Vector3.ZERO)
	center.apply_status("burn", 3.0, 4.0, {})
	assert_true(center.status_ring_visible(), "a burning body wears a ring")
	center.tick_statuses(5.0)
	assert_true(not center.status_ring_visible(), "and loses it when the burn ends")
	root.free()
