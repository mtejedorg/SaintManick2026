extends "res://tests/framework/test_case.gd"

# XC2: die in every zone. For each of the ten zone triggers of the real vertical slice: put Nick
# into the trigger, let it fire, kill him through HealthComponent.take_damage, run the death beat
# to its end and check the slice came back as the checkpoint says it should. One case per zone
# (test_respawn_zone_NN), a few variants for the zones where a fight or a ride is in flight, and
# the batch V "pause after the run ended" case after a FINAL death.
#
# A respawn is deferred (CodeArchitecture §14, first trap): the lethal hit defers begin_death_beat, the death beat
# resolves on finish_death_beat_now(), and the Area3D / CSG flips it triggers are set_deferred --
# hence the process_frame awaits before every assertion.

const Harness := preload("res://tests/framework/slice_harness.gd")

## Zones whose encounter gates must stand open after a respawn (node name under the slice).
const OPEN_GATES: Dictionary = {1: "Z1_Encounter", 3: "Z3_Encounter", 4: "Z4_Encounter", 5: "Z5_Encounter", 6: "Z6_Encounter"}

var _slice: Node3D
var _previous_scene: Node
var _banners: Array[String] = []
## GameManager.zones_cleared right after the zone was entered: a respawn must not change it.
var _zones_counted: int = 0

func before_each() -> void:
	GameManager.is_test = true
	_previous_scene = get_tree().current_scene
	_banners.clear()
	_zones_counted = 0

func after_each() -> void:
	super.after_each()
	get_tree().paused = false
	Engine.time_scale = 1.0
	if is_instance_valid(_slice):
		_slice.free()
	get_tree().current_scene = _previous_scene
	GameManager.has_checkpoint = false
	GameManager.checkpoint_path = null
	GameManager.checkpoint_top_down = false
	GameManager.checkpoint_zone = ""
	# The runs above were demo runs (every combo unlocked, no banking): hand later suites a plain
	# fresh run instead of the demo's state.
	GameManager.start_new_run()

# --- helpers ---------------------------------------------------------------------------

## A fresh demo run on a freshly instanced slice. The framework strips every SignalBus connection
## between tests, so GameManager's own listeners are put back first.
func _start() -> void:
	if not SignalBus.zone_entered.is_connected(GameManager._on_zone_entered):
		SignalBus.zone_entered.connect(GameManager._on_zone_entered)
	GameManager.start_new_run(true) # first: Nick reads his HP from the run when he enters the tree
	_slice = Harness.spawn_slice(get_tree())
	SignalBus.banner_requested.connect(func(text: String, _hold: float) -> void: _banners.append(text))
	await get_tree().physics_frame

## Teleports Nick into the zone's trigger and lets it fire (physics frames; if the overlap has not
## reported after a second the trigger's own body_entered handler is called -- same code path).
## Returns true when the trigger fired on its own.
func _enter_zone(zone: int) -> bool:
	var seen := {"fired": false}
	var listener := func(zone_name: String) -> void:
		if zone_name == Harness.zone_name(zone):
			seen.fired = true
	SignalBus.zone_entered.connect(listener)
	Harness.place_in_zone(_slice, zone)
	for i in 60:
		if seen.fired:
			break
		await get_tree().physics_frame
	var natural: bool = seen.fired
	if not natural:
		Harness.trigger_of(_slice, zone).call("_on_body_entered", Harness.player_of(_slice))
	SignalBus.zone_entered.disconnect(listener)
	# The deferred half of the trigger (gates, first wave, monitoring) lands.
	await get_tree().process_frame
	await get_tree().physics_frame
	_zones_counted = GameManager.zones_cleared
	return natural

## A lethal hit through the universal damage path, then the death beat to its end.
func _die_and_resolve() -> void:
	var player := Harness.player_of(_slice)
	var hit := DamageInfo.new()
	hit.amount = 9999.0
	hit.ignores_iframes = true
	player.health_component.take_damage(hit)
	await get_tree().process_frame # begin_death_beat is deferred
	assert_true(GameManager.death_beat_pending, "The lethal hit starts the death beat")
	GameManager.finish_death_beat_now()
	await get_tree().process_frame # respawn listeners + their deferred flips
	await get_tree().physics_frame
	await get_tree().process_frame

## Moves a trigger volume out of the way once it has fired. A respawn re-arms its trigger and
## puts Nick back at the checkpoint, which lies inside the volume -- so the zone would re-fire a
## frame later and start the fight again (that IS the design, see the *_refights tests). Parking
## the volume makes the reset state itself observable.
func _park(area: Node3D) -> void:
	area.global_position += Vector3(0.0, 500.0, 0.0)

## One bullet out of the Headliner's pool, parked far away: the respawn must take it back.
func _launch_a_bullet() -> void:
	var headliner := _slice.get_node("Headliner") as HeadlinerBoss
	var bullet := headliner.pool.acquire() as Node3D
	assert_not_null(bullet, "Precondition: the pool hands out a bullet")
	bullet.global_position = Vector3(0.0, -200.0, 0.0)
	assert_eq(Harness.live_pool_bullets(_slice), 1, "Precondition: one bullet is in flight")

func _gate_solid(gate: Node) -> bool:
	if gate is CSGPrimitive3D:
		return (gate as CSGPrimitive3D).use_collision
	var shape := gate.get_node_or_null("CollisionShape3D") as CollisionShape3D
	return shape != null and not shape.disabled

## Everything every zone must satisfy after Nick came back from a death in it.
func _assert_respawned(zone: int) -> void:
	var player := Harness.player_of(_slice)
	var label := "Zone %02d" % zone
	var expected_rail := Harness.rail_of(_slice, zone)
	assert_eq(GameManager.checkpoint_zone, Harness.zone_name(zone), "%s: the checkpoint is the zone entry" % label)
	assert_eq(GameManager.current_lives, GameManager.max_lives - 1, "%s: the death cost exactly one life" % label)
	assert_eq(GameManager.zones_cleared, _zones_counted, "%s: the zone was counted once (a respawn is not a new zone)" % label)
	assert_eq(String(player.state_machine.current_state.name), "StateIdle", "%s: Nick stands up Idle" % label)
	assert_false(player.input_locked, "%s: input is back" % label)
	assert_eq(player.current_path, GameManager.checkpoint_path, "%s: back on the checkpoint rail" % label)
	assert_eq(player.current_path, expected_rail, "%s: ...which is the zone's own rail (%s)" % [label, expected_rail.name])
	assert_false(GameManager.checkpoint_top_down, "%s: a zone is entered in side-scroll" % label)
	assert_eq(Harness.camera_mode(_slice), "TopDown" if GameManager.checkpoint_top_down else "Sidescroll", "%s: the camera mode follows the checkpoint flag" % label)
	assert_true(player.is_jump_enabled, "%s: jump is back with the side-scroll rail" % label)
	assert_almost_eq(player.global_position.x, GameManager.checkpoint_position.x, 0.5, "%s: Nick is at the checkpoint" % label)
	assert_eq(player.health_component.current_health, GameManager.max_hp, "%s: full HP" % label)
	assert_true(player.health_component.grace_invincible, "%s: the respawn grace is running" % label)
	# Bosses are dormant and fresh.
	var enforcer := _slice.get_node("RhythmEnforcer")
	var headliner := _slice.get_node("Headliner") as HeadlinerBoss
	assert_false(bool(enforcer.get("is_active")), "%s: the Enforcer is dormant" % label)
	assert_false(headliner.is_active_boss, "%s: the Headliner is dormant" % label)
	assert_eq(enforcer.health_component.current_health, enforcer.health_component.max_health, "%s: the Enforcer is at full HP" % label)
	assert_eq(headliner.health_component.current_health, headliner.health_component.max_health, "%s: the Headliner is at full HP" % label)
	# Nothing in flight or queued.
	assert_eq(Harness.live_pool_bullets(_slice), 0, "%s: no pool bullet survived the respawn" % label)
	assert_eq(Harness.pending_arrivals(_slice), 0, "%s: no staged-wave arrival is pending" % label)
	# The zone's own gates stand open (a respawn never leaves a room shut -- H1).
	if OPEN_GATES.has(zone):
		var encounter := _slice.get_node(String(OPEN_GATES[zone])) as ZoneEncounter
		assert_true(Harness.shut_gates(encounter).is_empty(), "%s: the encounter's gates are open (shut: %s)" % [label, str(Harness.shut_gates(encounter))])
		assert_false(encounter.active, "%s: the uncleared encounter is re-armed" % label)
		assert_true(encounter.monitoring, "%s: ...its trigger is listening again" % label)
		assert_eq(encounter.current_wave_index, 0, "%s: ...from wave one" % label)
		assert_true(encounter.spawner.active_enemies.is_empty(), "%s: ...with its enemies despawned" % label)
	if zone == 7:
		assert_false(_gate_solid(_slice.get_node("Z7_EntryGate")), "%s: the arena entry gate is open again" % label)
	if zone == 10:
		assert_false(_gate_solid(_slice.get_node("LeftGate")), "%s: the dock gate is open again" % label)
	# The banners: the death card, then the respawn card naming the lives and the sector.
	var respawn_text := "LIFE LOST — %d LEFT — RESUMING SECTOR %02d" % [GameManager.max_lives - 1, zone]
	assert_true(_banners.has("DESTROYED"), "%s: the death beat showed its card (%s)" % [label, str(_banners)])
	assert_true(_banners.has(respawn_text), "%s: the respawn card reads '%s' (got %s)" % [label, respawn_text, str(_banners)])
	assert_lt(_banners.find("DESTROYED"), _banners.find(respawn_text), "%s: the death card comes first" % label)

## The whole case for a plain zone.
func _zone_case(zone: int) -> void:
	await _start()
	await _enter_zone(zone)
	assert_eq(GameManager.checkpoint_zone, Harness.zone_name(zone), "Zone %02d: entering it stored the checkpoint" % zone)
	_park(Harness.trigger_of(_slice, zone))
	_launch_a_bullet()
	await _die_and_resolve()
	_assert_respawned(zone)

# --- one case per zone -----------------------------------------------------------------

func test_respawn_zone_01() -> void:
	await _zone_case(1)

func test_respawn_zone_02() -> void:
	await _zone_case(2)

func test_respawn_zone_03() -> void:
	await _zone_case(3)

func test_respawn_zone_04() -> void:
	await _zone_case(4)

func test_respawn_zone_05() -> void:
	await _zone_case(5)

func test_respawn_zone_06() -> void:
	await _zone_case(6)

func test_respawn_zone_07() -> void:
	await _zone_case(7)

func test_respawn_zone_08() -> void:
	await _zone_case(8)

func test_respawn_zone_09() -> void:
	await _zone_case(9)

func test_respawn_zone_10() -> void:
	await _zone_case(10)

# --- variants --------------------------------------------------------------------------

func test_respawn_zone_01_arms_a_wave_then_dies() -> void:
	# The staged wave is queued (arrivals pending) when Nick dies: the respawn must drop it.
	await _start()
	await _enter_zone(1)
	_park(Harness.trigger_of(_slice, 1))
	var spawner := (_slice.get_node("Z1_Encounter") as ZoneEncounter).spawner
	assert_gt(spawner.pending_count() + spawner.active_enemies.size(), 0, "Precondition: wave one is staged or standing")
	await _die_and_resolve()
	assert_eq(spawner.pending_count(), 0, "No arrival is pending after the respawn")
	assert_true(spawner.active_enemies.is_empty(), "No enemy of the old wave is left")
	_assert_respawned(1)

func test_respawn_zone_03_mid_top_down_fight() -> void:
	# Die inside the top-down room: the camera, the rail and the jump come back instantly.
	await _start()
	await _enter_zone(3)
	_park(Harness.trigger_of(_slice, 3))
	var camera := Harness.camera_of(_slice)
	for i in 600: # the 1.5 s shift into top-down lands (real time)
		if Harness.camera_mode(_slice) == "TopDown":
			break
		await get_tree().process_frame
	assert_eq(Harness.camera_mode(_slice), "TopDown", "Precondition: the camera is top-down")
	var player := Harness.player_of(_slice)
	assert_null(player.current_path, "Precondition: Nick moves freely")
	assert_false(player.is_jump_enabled, "Precondition: jump is off")
	assert_false(camera.is_shifting(), "Precondition: the shift has landed")
	await _die_and_resolve()
	_assert_respawned(3)

func test_respawn_zone_03_cleared_room_awaiting_its_shift_opens_on_respawn() -> void:
	# The room is cleared but the shift back to side-scroll has not landed (gates held shut):
	# a respawn snaps the camera back and must not leave the room shut (H1).
	await _start()
	await _enter_zone(3)
	var encounter := _slice.get_node("Z3_Encounter") as ZoneEncounter
	_park(encounter)
	encounter._awaiting_shift_unlock = true
	encounter.completed = true
	encounter.set_gate_locked(true)
	await get_tree().process_frame
	await get_tree().physics_frame
	assert_false(Harness.shut_gates(encounter).is_empty(), "Precondition: the cleared room is still shut")
	await _die_and_resolve()
	assert_true(Harness.shut_gates(encounter).is_empty(), "The respawn opened the cleared room")
	assert_true(encounter.completed, "...and it stays cleared (no death-farming)")
	assert_eq(Harness.camera_mode(_slice), "Sidescroll", "The camera is back in side-scroll")

func test_respawn_zone_06_mid_top_down_fight() -> void:
	await _start()
	await _enter_zone(6)
	_park(Harness.trigger_of(_slice, 6))
	for i in 600:
		if Harness.camera_mode(_slice) == "TopDown":
			break
		await get_tree().process_frame
	assert_eq(Harness.camera_mode(_slice), "TopDown", "Precondition: the plaza fight is top-down")
	await _die_and_resolve()
	_assert_respawned(6)

func test_respawn_zone_07_fights_the_enforcer_then_dies() -> void:
	await _start()
	await _enter_zone(7)
	_park(Harness.trigger_of(_slice, 7))
	var enforcer := _slice.get_node("RhythmEnforcer")
	assert_true(bool(enforcer.get("is_active")), "Precondition: the Enforcer woke on the zone entry")
	assert_true(_gate_solid(_slice.get_node("Z7_EntryGate")), "Precondition: the arena entry is sealed")
	enforcer.health_component.current_health = 40.0 # wounded
	await _die_and_resolve()
	_assert_respawned(7)
	assert_true((_slice.get_node("Z7_Trigger") as Area3D).monitoring, "The Zone 7 trigger is re-armed")

func test_respawn_zone_09_boarded_elevator_resets() -> void:
	# Nick boarded and the platform climbed: the respawn drops it back and re-arms boarding.
	await _start()
	await _enter_zone(9)
	_park(Harness.trigger_of(_slice, 9))
	var elevator := _slice.get_node("ElevatorEncounter") as ElevatorEncounter
	_park(elevator.entry_trigger)
	var platform := _slice.get_node("ElevatorPlatform") as AnimatableBody3D
	var base_y := platform.position.y
	elevator._on_entry_trigger_entered(Harness.player_of(_slice))
	await get_tree().process_frame
	assert_true(elevator.is_active, "Precondition: the ride started")
	platform.position.y = base_y + 6.0
	await _die_and_resolve()
	for i in 4: # an AnimatableBody3D settles on its reset transform a physics tick or two later
		await get_tree().physics_frame
	assert_false(elevator.is_active, "The ride is over")
	assert_almost_eq(platform.position.y, base_y, 0.001, "The platform is back at the bottom (y %s, base %s)" % [platform.position.y, base_y])
	assert_eq(elevator.spawner.pending_count(), 0, "No arrival is pending")
	assert_true(elevator.spawner.active_enemies.is_empty(), "The elevator wave is gone")
	assert_true(elevator.entry_trigger.monitoring, "Boarding is armed again")
	_assert_respawned(9)

func test_respawn_zone_10_fights_the_headliner_then_dies() -> void:
	await _start()
	await _enter_zone(10)
	_park(Harness.trigger_of(_slice, 10))
	var headliner := _slice.get_node("Headliner") as HeadlinerBoss
	assert_true(headliner.is_active_boss, "Precondition: the Headliner woke on the zone entry")
	assert_true(_gate_solid(_slice.get_node("LeftGate")), "Precondition: the dock is sealed")
	headliner.health_component.current_health = 120.0
	_launch_a_bullet()
	await _die_and_resolve()
	_assert_respawned(10)
	assert_true((_slice.get_node("Zone10_Trigger") as Area3D).monitoring, "The Zone 10 trigger is re-armed")

# --- the re-armed trigger: Nick comes back at the checkpoint, inside the volume -------------

## Respawn WITHOUT parking the trigger: the checkpoint lies inside the volume, the re-armed trigger
## sees Nick again and the zone starts over (the designed refight from wave one).
func _wait_until(condition: Callable, frames: int = 120) -> void:
	for i in frames:
		if condition.call():
			return
		await get_tree().physics_frame

func test_respawn_zone_01_refights_from_wave_one_when_the_trigger_sees_nick_again() -> void:
	await _start()
	await _enter_zone(1)
	var encounter := _slice.get_node("Z1_Encounter") as ZoneEncounter
	await _die_and_resolve()
	await _wait_until(func() -> bool: return encounter.active and encounter.spawner.pending_count() + encounter.spawner.active_enemies.size() > 0)
	assert_true(encounter.active, "The re-armed trigger started the encounter again")
	assert_eq(encounter.current_wave_index, 0, "...from wave one")
	assert_gt(encounter.spawner.pending_count() + encounter.spawner.active_enemies.size(), 0, "...with its first wave coming")
	assert_false(Harness.shut_gates(encounter).is_empty(), "...and the room sealed again")
	assert_eq(GameManager.zones_cleared, _zones_counted, "The zone is still counted once")

func test_respawn_zone_03_refights_the_top_down_room() -> void:
	await _start()
	await _enter_zone(3)
	var encounter := _slice.get_node("Z3_Encounter") as ZoneEncounter
	await _die_and_resolve()
	await _wait_until(func() -> bool: return encounter.active)
	assert_true(encounter.active, "The Security Lock encounter starts over")
	assert_false(Harness.shut_gates(encounter).is_empty(), "...sealed")
	assert_true(encounter.is_waiting_for_top_down_shift() or Harness.camera_mode(_slice) != "Sidescroll", "...with the camera shifting back into top-down")

func test_respawn_zone_07_the_enforcer_wakes_again_and_seals_the_arena() -> void:
	await _start()
	await _enter_zone(7)
	var enforcer := _slice.get_node("RhythmEnforcer")
	await _die_and_resolve()
	await _wait_until(func() -> bool: return bool(enforcer.get("is_active")))
	assert_true(bool(enforcer.get("is_active")), "The Enforcer wakes on the re-fired zone entry")
	await get_tree().physics_frame
	assert_true(_gate_solid(_slice.get_node("Z7_EntryGate")), "...and the arena entry is sealed again")
	assert_eq(enforcer.health_component.current_health, enforcer.health_component.max_health, "...at full HP")

func test_respawn_zone_10_the_headliner_wakes_again_and_seals_the_dock() -> void:
	await _start()
	await _enter_zone(10)
	var headliner := _slice.get_node("Headliner") as HeadlinerBoss
	await _die_and_resolve()
	await _wait_until(func() -> bool: return headliner.is_active_boss)
	assert_true(headliner.is_active_boss, "The Headliner wakes on the re-fired zone entry")
	await get_tree().physics_frame
	assert_true(_gate_solid(_slice.get_node("LeftGate")), "...and the dock is sealed again")
	assert_eq(Harness.live_pool_bullets(_slice), 0, "...with no bullet left over from the first fight")

# --- batch V: the pause after the run ended ----------------------------------------------

func test_respawn_final_death_ends_the_run_and_pause_stays_inert() -> void:
	await _start()
	await _enter_zone(5)
	_park(Harness.trigger_of(_slice, 5))
	GameManager.current_lives = 0 # the last life
	await _die_and_resolve()
	assert_true(GameManager.run_ended, "A death with no life left ends the run")
	assert_eq(GameManager.current_lives, 0, "...with no lives")
	assert_false(_banners.any(func(text: String) -> bool: return text.begins_with("LIFE LOST")), "No respawn card for a game over")
	var pause_menu := _slice.get_node("PauseMenu") as CanvasLayer
	var press := InputEventAction.new()
	press.action = "pause"
	press.pressed = true
	pause_menu._input(press)
	assert_false(get_tree().paused, "Esc after the run ended does not pause")
	assert_false(pause_menu.visible, "...and shows no menu")
	pause_menu.call("toggle")
	assert_false(get_tree().paused, "toggle() is guarded too")
