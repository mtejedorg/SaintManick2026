extends "res://tests/framework/test_case.gd"

## An enemy body that lands on Nick's head must not stay there (his attacks cannot reach it):
## EnemyCombatComponent pushes it off and it falls to the floor. The REAL player.tscn and enemy
## scenes on real physics frames; the grunts stay dormant (no player in the test scene), so
## nothing but the slide-off can move them.

const PLAYER_SCENE := "res://characters/player/player.tscn"
const RUNNER_SCENE := "res://characters/enemies/runner/runner.tscn"
const BRUISER_SCENE := "res://characters/enemies/bruiser/bruiser.tscn"
## Far from every other test body. The floor top sits at ORIGIN.y.
const ORIGIN := Vector3(0.0, 0.0, 7600.0)
const NICK_HALF := 1.0
const DROP_GAP := 0.5
const MAX_FRAMES := 120
const FLOOR_MARGIN := 0.3

var _nodes: Array[Node] = []

func after_each() -> void:
	super.after_each()
	await _clear()

func _clear() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			n.queue_free()
	_nodes.clear()
	await get_tree().physics_frame

func _keep(n: Node) -> Node:
	_nodes.append(n)
	add_child(n)
	return n

func _add_box(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = center
	_keep(body)

func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

## Floor plus Nick standing on it at ORIGIN, in top-down (no rail) unless `on_rail`.
## `floor_max_x` cuts the floor off at that x (a pit beyond it); INF = a whole 40 m floor.
func _setup_nick(on_rail: bool = false, floor_max_x: float = INF) -> PlayerController:
	var right := minf(floor_max_x, 20.0)
	_add_box(Vector3(ORIGIN.x + (right - 20.0) / 2.0, ORIGIN.y - 0.5, ORIGIN.z), Vector3(right + 20.0, 1.0, 40.0))
	var player := (load(PLAYER_SCENE) as PackedScene).instantiate() as PlayerController
	player.position = ORIGIN + Vector3(0.0, NICK_HALF, 0.0)
	if on_rail:
		var path := Path3D.new()
		var curve := Curve3D.new()
		curve.add_point(Vector3(-10.0, 0.0, 0.0))
		curve.add_point(Vector3(10.0, 0.0, 0.0))
		path.curve = curve
		path.position = ORIGIN
		_keep(path)
		_keep(player)
		player.current_path = path
	else:
		_keep(player)
	await _frames(20)
	return player

func _enemy_half(enemy: CharacterBody3D) -> float:
	var shape := (enemy.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D
	return shape.height / 2.0

## The y this enemy scene has when it stands on the floor, measured on a spot away from Nick.
func _standing_y(scene_path: String) -> float:
	var enemy := (load(scene_path) as PackedScene).instantiate() as CharacterBody3D
	enemy.position = ORIGIN + Vector3(8.0, 2.0, 8.0)
	_keep(enemy)
	await _frames(60)
	assert_true(enemy.is_on_floor(), "Precondition: the reference enemy stands on the floor")
	var y := enemy.global_position.y
	enemy.queue_free()
	return y

## Drops an enemy on Nick's head with a horizontal offset and steps physics until it is down.
func _drop(scene_path: String, player: PlayerController, dx: float, floor_y: float) -> CharacterBody3D:
	var enemy := (load(scene_path) as PackedScene).instantiate() as CharacterBody3D
	enemy.position = player.global_position + Vector3(dx, NICK_HALF + DROP_GAP, 0.0)
	_keep(enemy)
	enemy.global_position.y += _enemy_half(enemy)
	for i in MAX_FRAMES:
		await get_tree().physics_frame
		if enemy.is_on_floor() and absf(enemy.global_position.y - floor_y) <= FLOOR_MARGIN:
			break
	return enemy

func _assert_off_nick(enemy: CharacterBody3D, floor_y: float, what: String) -> void:
	assert_almost_eq(enemy.global_position.y, floor_y, FLOOR_MARGIN, "%s ends on the floor, not on Nick (y %.2f, floor %.2f)" % [what, enemy.global_position.y, floor_y])
	assert_true(enemy.is_on_floor(), "%s is on the floor" % what)

func test_runner_dropped_centred_on_nick_slides_off() -> void:
	var player: PlayerController = await _setup_nick()
	var floor_y: float = await _standing_y(RUNNER_SCENE)
	var runner: CharacterBody3D = await _drop(RUNNER_SCENE, player, 0.0, floor_y)
	_assert_off_nick(runner, floor_y, "Runner")

func test_runner_on_a_rail_slides_off_along_its_plane() -> void:
	var player: PlayerController = await _setup_nick(true)
	var floor_y: float = await _standing_y(RUNNER_SCENE)
	var start_z := player.global_position.z
	var runner: CharacterBody3D = await _drop(RUNNER_SCENE, player, 0.2, floor_y)
	_assert_off_nick(runner, floor_y, "Runner on the rail")
	assert_gt(runner.global_position.x, player.global_position.x, "It leaves on the +X side it was on")
	assert_almost_eq(runner.global_position.z, start_z, 0.01, "It stays on its plane")

func test_blocked_side_slides_off_the_other_way() -> void:
	var player: PlayerController = await _setup_nick()
	var floor_y: float = await _standing_y(RUNNER_SCENE)
	# Wall face 5 cm past the Runner's side when it sits centred (radius 0.5).
	_add_box(ORIGIN + Vector3(1.05, 2.5, 0.0), Vector3(1.0, 5.0, 4.0))
	var runner: CharacterBody3D = await _drop(RUNNER_SCENE, player, 0.0, floor_y)
	_assert_off_nick(runner, floor_y, "Runner next to a wall")
	assert_lt(runner.global_position.x, player.global_position.x, "It leaves on the free side")

## Walls with some room before them, near and far: the push must never bounce between the wall
## and Nick's head, whichever side it ends up choosing.
func test_wall_further_out_does_not_trap_the_enemy_on_top() -> void:
	# Distance from Nick's centre to the wall face; the Runner needs 1.5 m to pass on that side.
	for face: float in [0.9, 1.3, 1.6, 2.0, 2.4]:
		var player: PlayerController = await _setup_nick()
		var floor_y: float = await _standing_y(RUNNER_SCENE)
		_add_box(ORIGIN + Vector3(face + 0.5, 2.5, 0.0), Vector3(1.0, 5.0, 4.0))
		var runner: CharacterBody3D = await _drop(RUNNER_SCENE, player, 0.2, floor_y)
		_assert_off_nick(runner, floor_y, "Runner with a wall %.1f m out" % face)
		await _clear()

func test_bruiser_dropped_on_nick_slides_off() -> void:
	var player: PlayerController = await _setup_nick()
	var floor_y: float = await _standing_y(BRUISER_SCENE)
	var bruiser: CharacterBody3D = await _drop(BRUISER_SCENE, player, 0.0, floor_y)
	_assert_off_nick(bruiser, floor_y, "Bruiser")

## BL-066: a pit on the push side sends the enemy off Nick on the side that has floor.
func test_pit_on_the_push_side_slides_the_enemy_the_other_way() -> void:
	var player: PlayerController = await _setup_nick(false, 0.6)
	# The reference Runner stands at x + 8, which is over the pit here: measure on full floor.
	var floor_y := ORIGIN.y + 1.0
	var probe: CharacterBody3D = (load(RUNNER_SCENE) as PackedScene).instantiate() as CharacterBody3D
	floor_y = ORIGIN.y + _enemy_half(probe)
	probe.free()
	var runner: CharacterBody3D = await _drop(RUNNER_SCENE, player, 0.0, floor_y)
	_assert_off_nick(runner, floor_y, "Runner next to a pit")
	assert_lt(runner.global_position.x, player.global_position.x, "It leaves on the side with floor")
