extends "res://tests/framework/test_case.gd"

# XC1: a bot plays the vertical slice with REAL physics and real input events (see
# tests/framework/autoplay_bot.gd) and the test asserts the run holds together: zones are
# entered in order, every encounter that completes opens its gates, nothing is left pending
# (pool bullets, staged-wave arrivals), and the engine logged no error while it ran.
#
# Speed: the physics tick rate is raised to TICKS_PER_SECOND and Engine.time_scale to
# TIME_SCALE, so every physics step still simulates 1/60 s but 8x as many run per wall second.
# The bot is a stress test, not a balance test: it gets spare lives, and a zone it cannot
# finish inside ZONE_BUDGET simulated seconds is handed over (Nick is placed in the next
# zone's trigger exactly as the matrix does) so one stuck platform cannot hide the zones
# behind it. The Headliner fight is NOT played: the run ends when Zone 10 is entered.

const Harness := preload("res://tests/framework/slice_harness.gd")
const Bot := preload("res://tests/framework/autoplay_bot.gd")

const TIME_SCALE := 8.0
const TICKS_PER_SECOND := 480
const STEP_SECONDS := TIME_SCALE / TICKS_PER_SECOND
const SPARE_LIVES := 12
## Simulated seconds the bot gets in one zone before it is handed on.
const ZONE_BUDGET := 40.0
## Wall-clock cap for the whole run.
const WALL_BUDGET_MSEC := 80000
## A cleared top-down room opens when the camera shift back has landed (1.5 s); check later.
const GATE_CHECK_DELAY := 3.0

var _slice: Node3D
var _previous_scene: Node
var _bot
var _error_log

func before_each() -> void:
	GameManager.is_test = true
	_previous_scene = get_tree().current_scene

func after_each() -> void:
	super.after_each()
	if _bot != null:
		_bot.release_all()
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	if _error_log != null:
		OS.remove_logger(_error_log)
		_error_log = null
	if is_instance_valid(_slice):
		_slice.free()
	get_tree().current_scene = _previous_scene
	GameManager.has_checkpoint = false
	GameManager.checkpoint_path = null
	GameManager.checkpoint_top_down = false
	GameManager.checkpoint_zone = ""
	# The run above was a demo run (every combo unlocked, no banking): hand later suites a plain
	# fresh run instead of the demo's state.
	GameManager.start_new_run()

func test_xc1_a_bot_plays_the_slice_zone_by_zone() -> void:
	# The framework strips every SignalBus connection between tests -- put GameManager's back.
	if not SignalBus.zone_entered.is_connected(GameManager._on_zone_entered):
		SignalBus.zone_entered.connect(GameManager._on_zone_entered)
	if not SignalBus.enemy_died.is_connected(GameManager._on_enemy_died):
		SignalBus.enemy_died.connect(GameManager._on_enemy_died)
	_error_log = Harness.ErrorLog.new()
	OS.add_logger(_error_log)

	GameManager.start_new_run(true) # first: Nick reads his HP from the run when he enters the tree
	GameManager.current_lives = SPARE_LIVES
	_slice = Harness.spawn_slice(get_tree())
	var player := Harness.player_of(_slice)
	var camera := Harness.camera_of(_slice)

	var sim := {"t": 0.0}
	var entered: Array[String] = []          # every zone_entered, in order, repeats included
	var first_seen: Array[String] = []       # distinct zone names, in order of first entry
	var entered_at := {}                     # zone name -> sim time of its first entry
	var cleared_at := {}                     # encounter node name -> sim time of encounter_completed
	var gate_reports := {}                   # encounter node name -> shut gate names after the delay
	var handed_over: Array[int] = []         # zones the bot could not finish in budget
	SignalBus.zone_entered.connect(func(zone_name: String) -> void:
		entered.append(zone_name)
		if not first_seen.has(zone_name):
			first_seen.append(zone_name)
			entered_at[zone_name] = sim.t
	)
	var encounters: Array[ZoneEncounter] = []
	for node in _slice.find_children("*", "ZoneEncounter", true, false):
		var encounter := node as ZoneEncounter
		encounters.append(encounter)
		encounter.encounter_completed.connect(func() -> void: cleared_at[String(encounter.name)] = sim.t)

	_bot = Bot.new(player)
	Engine.physics_ticks_per_second = TICKS_PER_SECOND
	var wall_start := Time.get_ticks_msec()
	var verbose := OS.get_cmdline_user_args().has("--autoplay-log") # local debugging aid
	var next_log := 0.0
	var current_zone := 1 # index of the last zone the run has reached (1-based)
	var run_over := false
	while not run_over and Time.get_ticks_msec() - wall_start < WALL_BUDGET_MSEC:
		await get_tree().physics_frame
		Engine.time_scale = TIME_SCALE
		HitStop.hit_stop_timer = 0.0 # a hit-stop would drop the scale back to 1 mid-run
		sim.t += STEP_SECONDS
		_bot.tick(STEP_SECONDS)
		if verbose and sim.t >= next_log:
			next_log = sim.t + 3.0
			print("     t=%.0f x=%.1f y=%.1f z=%.1f hp=%.0f state=%s rail=%s cam=%s lives=%d target=%s" % [sim.t, player.global_position.x, player.global_position.y, player.global_position.z, player.health_component.current_health, player.state_machine.current_state.name, str(player.current_path.name) if player.current_path else "-", Harness.camera_mode(_slice), GameManager.current_lives, "%s@%s" % [_bot.last_target.name, _bot.last_target.global_position] if _bot.last_target else "-"])
		current_zone = first_seen.size()
		# Cleared encounters: their gates must be open GATE_CHECK_DELAY later.
		for encounter in encounters:
			var key := String(encounter.name)
			if cleared_at.has(key) and not gate_reports.has(key) and sim.t - float(cleared_at[key]) >= GATE_CHECK_DELAY:
				gate_reports[key] = Harness.shut_gates(encounter)
		if current_zone >= 10:
			run_over = sim.t - float(entered_at[Harness.zone_name(10)]) >= GATE_CHECK_DELAY
			continue
		var zones_left := 10 - current_zone
		var wall_left := (WALL_BUDGET_MSEC - (Time.get_ticks_msec() - wall_start)) / 1000.0
		# Never let a slow machine run out of wall clock before Zone 10: share what is left.
		var budget := minf(ZONE_BUDGET, maxf(6.0, wall_left / float(zones_left + 1) * TIME_SCALE * 0.7))
		if current_zone > 0 and sim.t - float(entered_at[first_seen[current_zone - 1]]) > budget:
			handed_over.append(current_zone)
			_bot.release_all()
			camera.snap_to_mode(false)
			player.is_jump_enabled = true
			Harness.place_in_zone(_slice, current_zone + 1)
			entered_at[first_seen[current_zone - 1]] = sim.t # no second hand-over while the next zone's trigger fires
	var wall_msec := Time.get_ticks_msec() - wall_start
	_bot.release_all()
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	# Let the last gate checks (a completion in the final seconds) land.
	for encounter in encounters:
		var key := String(encounter.name)
		if cleared_at.has(key) and not gate_reports.has(key):
			gate_reports[key] = Harness.shut_gates(encounter)

	print("   autoplay: zones %d/10, handed over %s, cleared %s, %d lives spent, %d engine warnings, %.1f sim s in %.1f wall s" % [
		first_seen.size(), str(handed_over), str(cleared_at.keys()), SPARE_LIVES - GameManager.current_lives, _error_log.snapshot_warnings().size(), sim.t, wall_msec / 1000.0])

	# --- zones advance in order -------------------------------------------------------
	assert_gt(Harness.ZONES.size(), 9, "Precondition: the zone table lists all ten zones")
	var expected_order: Array[String] = []
	for zone in range(1, first_seen.size() + 1):
		expected_order.append(Harness.zone_name(zone))
	assert_eq(first_seen, expected_order, "Zones are first entered in order 1..N with none skipped")
	assert_eq(first_seen.size(), 10, "The run reaches Zone 10 (the Headliner fight itself is not played)")
	assert_lt(wall_msec, WALL_BUDGET_MSEC, "The run finishes inside the wall-clock budget")

	# --- the bot genuinely fights --------------------------------------------------------
	assert_true(cleared_at.has("Z1_Encounter"), "The bot beats the Zone 1 encounter on its own")
	assert_gt(GameManager.enemies_defeated, 0, "The bot kills enemies")

	# --- every completed encounter opened its gates --------------------------------------
	for key in cleared_at.keys():
		assert_true(gate_reports.has(key), "%s was checked after completing" % key)
		assert_true((gate_reports.get(key, ["unchecked"]) as Array).is_empty(), "%s completed: its gates are open (still shut: %s)" % [key, str(gate_reports.get(key))])

	# --- nothing left pending ---------------------------------------------------------
	assert_eq(Harness.live_pool_bullets(_slice), 0, "No pool bullet is in flight at the end")
	assert_eq(Harness.pending_arrivals(_slice), 0, "No staged-wave arrival is still queued at the end")

	# --- the headless log stayed clean ------------------------------------------------
	var errors: Array[String] = _error_log.snapshot_errors()
	assert_true(errors.is_empty(), "No engine error while the bot played: %s" % str(errors.slice(0, 3)))
