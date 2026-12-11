extends "res://tests/framework/test_case.gd"

## BL-064: Nick landing on an enemy body must not stay there, and an enemy body is never a
## fall-return point. The REAL player.tscn and enemy scenes on real physics frames; the enemies
## stay dormant (no player node for them, no zone entered), so only Nick's push moves anything.

const PLAYER_SCENE := "res://characters/player/player.tscn"
const RUNNER_SCENE := "res://characters/enemies/runner/runner.tscn"
const BRUISER_SCENE := "res://characters/enemies/bruiser/bruiser.tscn"
const ENFORCER_SCENE := "res://characters/enemies/enforcer/enforcer.tscn"
const BodySlideOff := preload("res://_core/components/body_slide_off.gd")
const SliceHarness := preload("res://tests/framework/slice_harness.gd")
## Far from every other test body. The floor top sits at ORIGIN.y.
const ORIGIN := Vector3(0.0, 0.0, 7700.0)
const NICK_HALF := 1.0
const DROP_GAP := 0.5
const MAX_FRAMES := 180
const FLOOR_MARGIN := 0.3

var _nodes: Array[Node] = []
## Highest last_safe_position.y seen on any frame of the running drop.
var _max_safe_y := -INF

func after_each() -> void:
	for action in ["jump", "roll", "attack_light"]:
		Input.action_release(action)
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

## The floor top at ORIGIN.y, 40 m deep in z, from x = -20 to `max_x` (capped at +20).
func _add_floor(max_x: float = INF) -> void:
	var right := minf(max_x, 20.0)
	_add_box(Vector3(ORIGIN.x + (right - 20.0) / 2.0, ORIGIN.y - 0.5, ORIGIN.z), Vector3(right + 20.0, 1.0, 40.0))

func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func _standing_nick_y() -> float:
	return ORIGIN.y + NICK_HALF

## Floor plus a dormant enemy standing on it at ORIGIN. `floor_max_x` cuts the floor off at
## that x (a pit beyond it); INF = a whole 40 m floor.
func _setup_enemy(scene_path: String, floor_max_x: float = INF) -> CharacterBody3D:
	_add_floor(floor_max_x)
	var enemy := (load(scene_path) as PackedScene).instantiate() as CharacterBody3D
	enemy.position = ORIGIN + Vector3(0.0, _enemy_half_of(enemy) + 0.05, 0.0)
	_keep(enemy)
	await _frames(40)
	assert_true(enemy.is_on_floor(), "Precondition: the enemy stands on the floor")
	return enemy

func _enemy_half_of(enemy: Node) -> float:
	var shape := (enemy.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D
	return shape.height / 2.0

## Nick in the air above the enemy's head, `dx` off centre; his fall-return point starts on the
## floor, as if he had walked there.
func _spawn_nick_above(enemy: CharacterBody3D, dx: float, on_rail: bool = false) -> PlayerController:
	var player := (load(PLAYER_SCENE) as PackedScene).instantiate() as PlayerController
	var top := enemy.global_position.y + _enemy_half_of(enemy)
	player.position = Vector3(ORIGIN.x + dx, top + DROP_GAP + NICK_HALF, ORIGIN.z)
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
	player.last_safe_position = Vector3(ORIGIN.x - 5.0, _standing_nick_y(), ORIGIN.z)
	_max_safe_y = player.last_safe_position.y
	return player

func _under_nick(player: PlayerController) -> CollisionObject3D:
	return BodySlideOff.floor_body(player, BodySlideOff.is_enemy_body)

func _is_down(player: PlayerController) -> bool:
	return player.is_on_floor() and _under_nick(player) == null \
			and absf(player.global_position.y - _standing_nick_y()) <= 0.1

## Steps physics until Nick is down on the real floor, tracking every recorded safe position.
## Returns true if he was seen resting on the enemy on the way (the drop really tested it).
func _fall_to_floor(player: PlayerController) -> bool:
	var was_on_enemy := false
	for i in MAX_FRAMES:
		await get_tree().physics_frame
		_max_safe_y = maxf(_max_safe_y, player.last_safe_position.y)
		was_on_enemy = was_on_enemy or _under_nick(player) != null
		if _is_down(player):
			break
	await _frames(2)
	_max_safe_y = maxf(_max_safe_y, player.last_safe_position.y)
	return was_on_enemy

func _assert_off_enemy(player: PlayerController, what: String) -> void:
	assert_almost_eq(player.global_position.y, _standing_nick_y(), FLOOR_MARGIN, "%s: Nick ends on the floor (y %.2f)" % [what, player.global_position.y])
	assert_true(player.is_on_floor(), "%s: Nick is on the floor" % what)
	assert_null(_under_nick(player), "%s: Nick no longer rests on the enemy" % what)
	assert_lt(_max_safe_y, _standing_nick_y() + FLOOR_MARGIN, "%s: the enemy is never recorded as safe ground (max y %.2f)" % [what, _max_safe_y])

func _drop_and_assert(scene_path: String, what: String) -> void:
	var enemy: CharacterBody3D = await _setup_enemy(scene_path)
	var enemy_pos := enemy.global_position
	var player := _spawn_nick_above(enemy, 0.0)
	var was_on: bool = await _fall_to_floor(player)
	assert_true(was_on, "%s: precondition, Nick landed on it" % what)
	_assert_off_enemy(player, what)
	assert_almost_eq(enemy.global_position.x, enemy_pos.x, 0.01, "%s: the push moves Nick, not the enemy" % what)

func test_nick_dropped_centred_on_a_runner_slides_off() -> void:
	await _drop_and_assert(RUNNER_SCENE, "Runner")

func test_nick_dropped_on_a_bruiser_slides_off() -> void:
	await _drop_and_assert(BRUISER_SCENE, "Bruiser")

func test_nick_dropped_on_a_boss_slides_off() -> void:
	await _drop_and_assert(ENFORCER_SCENE, "Enforcer")

func test_on_a_rail_nick_slides_off_along_its_plane() -> void:
	var enemy: CharacterBody3D = await _setup_enemy(RUNNER_SCENE)
	var player := _spawn_nick_above(enemy, 0.2, true)
	var was_on: bool = await _fall_to_floor(player)
	assert_true(was_on, "Precondition: Nick landed on it")
	_assert_off_enemy(player, "Rail")
	assert_gt(player.global_position.x, enemy.global_position.x, "He leaves on the +X side he was on")
	assert_almost_eq(player.global_position.z, ORIGIN.z, 0.01, "He stays on the rail")

func test_wall_on_the_push_side_sends_nick_the_other_way() -> void:
	var enemy: CharacterBody3D = await _setup_enemy(RUNNER_SCENE)
	# Wall face 5 cm past Nick's side when he sits centred (radius 0.5).
	_add_box(ORIGIN + Vector3(1.05, 2.5, 0.0), Vector3(1.0, 5.0, 4.0))
	var player := _spawn_nick_above(enemy, 0.0)
	var was_on: bool = await _fall_to_floor(player)
	assert_true(was_on, "Precondition: Nick landed on it")
	_assert_off_enemy(player, "Wall")
	assert_lt(player.global_position.x, enemy.global_position.x, "He leaves on the free side")

## The guard itself, with the push held back: Nick's own scripts are not stepped, he is moved
## onto the enemy by hand.
func test_an_enemy_body_is_not_a_safe_floor() -> void:
	var enemy: CharacterBody3D = await _setup_enemy(RUNNER_SCENE)
	var player := _spawn_nick_above(enemy, 0.0)
	player.set_physics_process(false)
	player.state_machine.set_physics_process(false)
	for i in MAX_FRAMES:
		await get_tree().physics_frame
		player.velocity = Vector3(0.0, -5.0, 0.0)
		player.move_and_slide()
		if player.is_on_floor():
			break
	assert_true(_under_nick(player) == enemy, "Precondition: Nick's floor contact is the enemy")
	assert_false(player._is_standing_on_safe_floor(), "An enemy body is not a safe floor")
	var marker := player.last_safe_position
	player._physics_process(1.0 / 60.0)
	assert_eq(player.last_safe_position, marker, "...so the fall-return point is not moved onto it")

func test_nick_can_jump_and_roll_after_sliding_off() -> void:
	var enemy: CharacterBody3D = await _setup_enemy(RUNNER_SCENE)
	var player := _spawn_nick_above(enemy, 0.2)
	var was_on: bool = await _fall_to_floor(player)
	assert_true(was_on, "Precondition: Nick landed on it")
	await _frames(20)
	_assert_off_enemy(player, "Before the jump")

	await get_tree().physics_frame
	Input.action_press("jump")
	await _frames(8)
	Input.action_release("jump")
	assert_gt(player.global_position.y, _standing_nick_y() + 0.5, "He can jump off the floor")
	await _fall_to_floor(player)
	await _frames(20)

	Input.action_press("roll")
	await _frames(3)
	Input.action_release("roll")
	assert_eq(player.state_machine.current_state.name, "StateRoll", "He can roll")
	await _frames(60)
	assert_eq(player.state_machine.current_state.name, "StateIdle", "...and recovers to Idle")

func test_an_attack_started_on_the_enemy_runs_clean() -> void:
	var errors := SliceHarness.ErrorLog.new()
	OS.add_logger(errors)
	var enemy: CharacterBody3D = await _setup_enemy(RUNNER_SCENE)
	var player := _spawn_nick_above(enemy, 0.0)
	for i in MAX_FRAMES:
		await get_tree().physics_frame
		if _under_nick(player) != null:
			break
	assert_true(_under_nick(player) == enemy, "Precondition: Nick is resting on the enemy")
	Input.action_press("attack_light")
	await _frames(3)
	Input.action_release("attack_light")
	assert_eq(player.state_machine.current_state.name, "StateAttack", "The attack starts on top of it")
	await _frames(60)
	await _fall_to_floor(player)
	_assert_off_enemy(player, "Attack")
	OS.remove_logger(errors)
	assert_eq(errors.snapshot_errors().size(), 0, "No engine errors: %s" % [errors.snapshot_errors()])

## BL-066: centred, Nick would leave on +X; with a pit there he must leave on the side that has
## floor instead of dropping in (and paying fall damage).
func test_pit_on_the_push_side_sends_nick_the_other_way() -> void:
	# Floor ends 0.6 m past the enemy's centre: the +X landing spot (~1 m out) is over the pit.
	var enemy: CharacterBody3D = await _setup_enemy(RUNNER_SCENE, 0.6)
	var player := _spawn_nick_above(enemy, 0.0)
	var was_on: bool = await _fall_to_floor(player)
	assert_true(was_on, "Precondition: Nick landed on it")
	_assert_off_enemy(player, "Pit")
	assert_lt(player.global_position.x, enemy.global_position.x, "He leaves on the side with floor")

## A wall on one side and a pit on the other: staying on top is the bug, so he leaves on the
## wall-free side even though it drops into the pit.
func test_wall_and_pit_still_get_nick_off_the_enemy() -> void:
	var enemy: CharacterBody3D = await _setup_enemy(RUNNER_SCENE, 0.6)
	_add_box(ORIGIN + Vector3(-1.05, 2.5, 0.0), Vector3(1.0, 5.0, 4.0))
	var player := _spawn_nick_above(enemy, 0.0)
	var top := enemy.global_position.y + _enemy_half_of(enemy)
	var left := false
	var was_on := false
	for i in MAX_FRAMES:
		await get_tree().physics_frame
		was_on = was_on or _under_nick(player) != null
		if was_on and _under_nick(player) == null and player.global_position.y < top:
			left = true
			break
	assert_true(was_on, "Precondition: Nick landed on it")
	assert_true(left, "Nick does not stay on top of the enemy")

func test_floor_probe_sees_the_pit() -> void:
	var enemy: CharacterBody3D = await _setup_enemy(RUNNER_SCENE, 0.6)
	var player := _spawn_nick_above(enemy, 0.0)
	await get_tree().physics_frame
	var y := enemy.global_position.y + 2.0
	assert_true(BodySlideOff.has_floor_below(player, enemy, Vector3(ORIGIN.x - 1.1, y, ORIGIN.z)), "Floor on the -X side")
	assert_false(BodySlideOff.has_floor_below(player, enemy, Vector3(ORIGIN.x + 1.1, y, ORIGIN.z)), "No floor over the pit")
