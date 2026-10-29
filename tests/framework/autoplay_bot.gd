extends RefCounted

## Batch X (XC1): the bot behind test_autoplay.gd. It plays Nick through real input events only
## (Input.parse_input_event with InputEventAction): hold move_right, walk toward the nearest
## awake enemy and fight it with pulsed attack_light, hop gaps (jump at a ledge, steer onto the
## landing, double-jump a miss). It never touches the player node. Call tick() once per physics
## frame with the SIMULATED seconds that frame covers.

const ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down", &"attack_light", &"jump", &"roll"]
## An enemy this far (horizontally) draws the bot toward it.
const ENGAGE_RANGE := 16.0
## Closer than this horizontally the bot stops walking into the enemy and just swings.
const STAND_OFF := 1.5
## Enemies more than this far above/below Nick are out of reach (snipers on the catwalk).
const REACH_HEIGHT := 3.0
## Horizontal distance at which the bot starts swinging.
const SWING_RANGE := 3.5
const ATTACK_PERIOD := 0.4
const ROLL_PERIOD := 1.7
const ATTACK_HOLD := 0.1
## The longest jump (jump_force 18, gravity x3, 8 m/s) lands ~9.8 m on; never plan beyond this.
const JUMP_REACH := 9.0
const LEDGE_LOOKAHEAD := 0.5
const PROBE_DEPTH := 1.8
const WORLD_MASK := 1

var player: PlayerController
var _held: Dictionary = {}
var _sim: float = 0.0
var _jump_target_x: float = NAN
var _jump_dir: float = 1.0
## The floor height Nick last stood at on the level he is playing; well below it on solid
## ground means he is in a pit. Accepted as the new level after PIT_PATIENCE seconds.
var _level_y: float = -INF
var _below_time: float = 0.0
const PIT_DEPTH := 1.5
const PIT_PATIENCE := 5.0

func _init(nick: PlayerController) -> void:
	player = nick

## Lets go of every action the bot is holding.
func release_all() -> void:
	for action in ACTIONS:
		_hold(action, false)

var _step: float = 0.0
## The enemy the bot walked toward on its last tick (null = none): for logs.
var last_target: Node3D = null

func tick(dt: float) -> void:
	_sim += dt
	_step = dt
	var px := player.global_position.x
	var target := _nearest_enemy()
	last_target = target
	var dir_x := 1.0
	var dir_z := 0.0
	var swing := false
	if target != null:
		var dx := target.global_position.x - px
		if absf(dx) <= STAND_OFF:
			dir_x = 0.0
		else:
			dir_x = signf(dx)
		if player.current_path == null:
			var dz := target.global_position.z - player.global_position.z
			dir_z = signf(dz) if absf(dz) > 1.0 else 0.0
		# Swing only when something is in reach: an attack state would swallow a ledge jump.
		var flat := Vector2(dx, target.global_position.z - player.global_position.z).length() if player.current_path == null else absf(dx)
		swing = flat <= SWING_RANGE
	var jump_now := false
	if player.current_path != null:
		jump_now = _platforming(dir_x)
		if not is_nan(_jump_target_x):
			# Steer the airborne hop onto the landing instead of overshooting it.
			var remaining := (_jump_target_x - px) * _jump_dir
			if remaining > 0.3:
				dir_x = _jump_dir
			elif remaining < -1.0:
				dir_x = -_jump_dir
			else:
				dir_x = 0.0
	_hold(&"move_right", dir_x > 0.0)
	_hold(&"move_left", dir_x < 0.0)
	_hold(&"move_up", dir_z < 0.0)
	_hold(&"move_down", dir_z > 0.0)
	_hold(&"attack_light", swing and fmod(_sim, ATTACK_PERIOD) < ATTACK_HOLD)
	_hold(&"jump", jump_now)
	# A roll through the swarm (i-frames) every so often while something is in reach.
	_hold(&"roll", swing and not jump_now and fmod(_sim, ROLL_PERIOD) < ATTACK_HOLD)

## Jump decision for the side-scroll rails. True = press jump this frame.
func _platforming(dir_x: float) -> bool:
	if player.is_on_floor():
		_jump_target_x = NAN
		var y := player.global_position.y
		if y >= _level_y - PIT_DEPTH * 0.5:
			_level_y = y
			_below_time = 0.0
		elif y < _level_y - PIT_DEPTH:
			_below_time += _step
			if _below_time >= PIT_PATIENCE:
				_level_y = y # a deliberate drop (Zone 6 sits below Zone 5)
				_below_time = 0.0
			else:
				return true # climbing out of a pit is a jump every landing
		if dir_x != 0.0 and not _ground_at(dir_x * LEDGE_LOOKAHEAD, 0.0):
			var landing := _landing_x(dir_x)
			if not is_nan(landing):
				_jump_target_x = landing
				_jump_dir = dir_x
				return true
		return false
	# Airborne: a fall with nothing below spends the double jump to reach the far side.
	if player.velocity.y < 0.0 and player.can_double_jump and not _ground_at(0.0, 4.0):
		return true
	return false

## x to steer for when hopping from here toward `dir_x`: the middle of the first ledge within
## reach, or NAN if the gap is wider than a jump.
func _landing_x(dir_x: float) -> float:
	var step := 0.5
	var d := 1.0
	var start := NAN
	while d <= JUMP_REACH + 2.0:
		var solid := _ground_at(dir_x * d, 1.2)
		if is_nan(start):
			if solid and d > LEDGE_LOOKAHEAD:
				start = d
		elif not solid:
			return player.global_position.x + dir_x * minf((start + d) * 0.5, JUMP_REACH)
		d += step
	if not is_nan(start):
		return player.global_position.x + dir_x * minf(start + 1.5, JUMP_REACH)
	return NAN

## Is there floor `dx` ahead of Nick, within `tolerance` m of his own level (0 = just under his
## feet)? `tolerance` also sets how deep the probe looks.
func _ground_at(dx: float, tolerance: float) -> bool:
	var from := player.global_position + Vector3(dx, 0.3, 0.0)
	var depth := PROBE_DEPTH + tolerance
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -depth, 0.0), WORLD_MASK)
	return not player.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

## The closest awake, reachable enemy (a dormant boss or a corpse is not a target).
func _nearest_enemy() -> Node3D:
	var best: Node3D = null
	var best_dist := ENGAGE_RANGE
	for node in player.get_tree().get_nodes_in_group("enemy_hurtbox"):
		var enemy := node.owner as Node3D
		if enemy == null or not is_instance_valid(enemy) or not enemy.is_inside_tree():
			continue
		if enemy.get("is_active") == false or enemy.get("is_active_boss") == false:
			continue
		var health := enemy.get("health_component") as HealthComponent
		if health == null or health.current_health <= 0.0:
			continue
		if absf(enemy.global_position.y - player.global_position.y) > REACH_HEIGHT:
			continue
		var dist := absf(enemy.global_position.x - player.global_position.x)
		if player.current_path == null:
			dist = Vector2(enemy.global_position.x - player.global_position.x, enemy.global_position.z - player.global_position.z).length()
		if dist < best_dist:
			best_dist = dist
			best = enemy
	return best

## Sends an action press/release only when its state changes.
func _hold(action: StringName, down: bool) -> void:
	if bool(_held.get(action, false)) == down:
		return
	_held[action] = down
	var event := InputEventAction.new()
	event.action = action
	event.pressed = down
	Input.parse_input_event(event)
