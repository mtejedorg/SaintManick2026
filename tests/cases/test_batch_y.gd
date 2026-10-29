extends "res://tests/framework/test_case.gd"

# Batch Y: hit_landed carries the attacker -> target normal (Y1), enemy_telegraphed is a plain
# bus signal (Y2), one zone count for HUD / results / game over (Y3).

const RUNNER := "res://characters/enemies/runner/runner.tscn"
const PLAYER := "res://characters/player/player.tscn"
const HudScript := preload("res://ui/hud/hud.gd")
const RunResultsScript := preload("res://ui/menus/run_results_screen.gd")
const GameOverScript := preload("res://ui/menus/game_over_screen.gd")

var _nodes: Array[Node] = []

func after_each() -> void:
	super.after_each()
	for n in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()

func _keep(n: Node) -> Node:
	_nodes.append(n)
	return n

func _runner(z: float) -> Node3D:
	var enemy: Node3D = _keep(load(RUNNER).instantiate())
	enemy.position = Vector3(4.0, 800.0, z)
	add_child(enemy)
	enemy.set_physics_process(false)
	return enemy

# --- Y1 --------------------------------------------------------------------------------

func test_y1_a_real_hit_emits_a_normal_pointing_from_attacker_to_target() -> void:
	var player: PlayerController = _keep(load(PLAYER).instantiate())
	player.position = Vector3(0.0, 800.0, 22000.0)
	add_child(player)
	player.set_physics_process(false)
	var enemy := _runner(22000.0)
	var hurtbox: Hurtbox3D = enemy.get_node("Hurtbox3D")
	var got: Array = []
	SignalBus.hit_landed.connect(func(pos: Vector3, type: String, normal: Vector3): got.append([pos, type, normal]))
	var info := DamageInfo.new()
	info.amount = 5.0
	info.source = player
	hurtbox.receive_hit(info)
	assert_eq(got.size(), 1, "The hit emitted hit_landed once")
	if got.size() != 1:
		return
	var normal: Vector3 = got[0][2]
	assert_true(normal.length() > 0.99 and normal.length() < 1.01, "The normal is unit length (%s)" % str(normal))
	var expected := (hurtbox.global_position - player.global_position).normalized()
	assert_true(normal.is_equal_approx(expected), "It points attacker -> target (%s vs %s)" % [str(normal), str(expected)])
	assert_true(normal.x > 0.9, "Nick is west of the Runner, so the normal is +X")

func test_y1_a_missing_or_detached_source_gives_a_zero_normal() -> void:
	var enemy := _runner(22100.0)
	var hurtbox: Hurtbox3D = enemy.get_node("Hurtbox3D")
	var info := DamageInfo.new()
	info.amount = 5.0
	assert_eq(hurtbox._hit_normal(info), Vector3.ZERO, "No source: zero normal")
	var loose := Node3D.new()
	info.source = loose
	assert_eq(hurtbox._hit_normal(info), Vector3.ZERO, "A source outside the tree: zero normal")
	loose.free()

func test_y1_the_bus_signal_declares_a_normal() -> void:
	var args := 0
	for s in SignalBus.get_signal_list():
		if s.name == "hit_landed":
			args = s.args.size()
	assert_eq(args, 3, "hit_landed(position, hit_type, normal)")

# --- Y2 --------------------------------------------------------------------------------

func test_y2_flash_telegraph_fires_the_bus_signal_with_the_enemy() -> void:
	var enemy := _runner(22200.0)
	var got: Array = []
	SignalBus.enemy_telegraphed.connect(func(who: Node3D): got.append(who))
	(enemy.get_node("MeshInstance3D") as CharacterVisual).flash_telegraph()
	assert_eq(got.size(), 1, "enemy_telegraphed fired on flash_telegraph()")
	assert_true(got.size() == 1 and got[0] == enemy, "...with the enemy body")

# --- Y3 --------------------------------------------------------------------------------

func test_y3_hud_results_and_game_over_read_the_game_managers_zone_count() -> void:
	for script in [HudScript, RunResultsScript, GameOverScript]:
		var s := script as Script
		assert_false(s.get_script_constant_map().has("ZONE_COUNT"), "%s keeps no zone-count constant of its own" % s.resource_path)
	var results: CanvasLayer = _keep(load("res://ui/menus/run_results_screen.tscn").instantiate())
	var found := false
	for row in results.stat_rows():
		if row[0] == "ZONES CLEARED":
			found = true
			assert_true(String(row[1]).ends_with("/ %d" % GameManager.ZONE_COUNT), "Results row ends '/ %d' (%s)" % [GameManager.ZONE_COUNT, row[1]])
	assert_true(found, "The results screen has a ZONES CLEARED row")
	var over: CanvasLayer = _keep(load("res://ui/menus/game_over_screen.tscn").instantiate())
	var prev: String = GameManager.checkpoint_zone
	GameManager.checkpoint_zone = "SECTOR 99 - OVERFLOW"
	assert_eq(over.zones_reached(), GameManager.ZONE_COUNT, "zones_reached clamps to GameManager.ZONE_COUNT")
	GameManager.checkpoint_zone = prev
