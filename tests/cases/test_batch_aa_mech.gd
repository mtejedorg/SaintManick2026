extends "res://tests/framework/test_case.gd"

# Batch AA-mech (owner decisions D43, D45, D46, D51, D56): route identities, the Detonator, the storm
# shortcut, the two-lunge Enraged string, the combo meter payoff, the Repair Cell, the Bruiser's
# health bar and knockback as spacing.

const PLAYER_SCENE := "res://characters/player/player.tscn"
const RUNNER_SCENE := "res://characters/enemies/runner/runner.tscn"
const BRUISER_SCENE := "res://characters/enemies/bruiser/bruiser.tscn"
const ENFORCER_SCENE := "res://characters/enemies/enforcer/enforcer.tscn"
const DETONATOR_SCENE := "res://characters/enemies/detonator/detonator.tscn"
const HEADLINER_SCENE := "res://characters/enemies/headliner/headliner.tscn"
const REPAIR_CELL_SCENE := "res://characters/shared/repair_cell.tscn"
const COMBO_TRI_CUT := "res://characters/player/combos/combo_tri_cut.tres"
const COMBO_LAUNCHER := "res://characters/player/combos/combo_launcher.tres"
const COMBO_SWEEPER := "res://characters/player/combos/combo_sweeper.tres"
const COMBO_BATTERY_RAM := "res://characters/player/combos/combo_battery_ram.tres"
const SLICE_SCENE := "res://levels/slice/vertical_slice.tscn"
const QUOTE := '"'

var _nodes: Array[Node] = []

func after_each() -> void:
	super.after_each()
	for n in _nodes:
		if is_instance_valid(n):
			n.queue_free()
	_nodes.clear()
	Conductor.layers["primary"].time_accumulator = (60.0 / Conductor.bpm) * 0.5

func _keep(n: Node) -> Node:
	_nodes.append(n)
	return n

func _player(z: float) -> PlayerController:
	var player: PlayerController = load(PLAYER_SCENE).instantiate()
	player.position = Vector3(0.0, 200.0, z)
	add_child(player)
	_keep(player)
	Conductor.layers["primary"].time_accumulator = (60.0 / Conductor.bpm) * 0.5
	return player

func _unlock(seq: String) -> void:
	if not SaveManager.profile.unlocked_combos.has(seq):
		SaveManager.profile.unlocked_combos.append(seq) # the runner resets the profile after each test

func _attack(player: PlayerController, heavy: bool) -> Node:
	player.pending_attack_heavy = heavy
	player.state_machine._on_transition_requested("StateAttack")
	return player.state_machine.get_node("StateAttack")

## Runs `chain` ("ABB", "AAA", "BB") through StateAttack up to its finisher, the way a held chain
## does (every press consumed at once); returns the attack state.
func _finisher(player: PlayerController, chain: String) -> Node:
	var attack := _attack(player, chain[0] == "B")
	for i in range(1, chain.length()):
		attack.combo_step = i
		attack._start_attack(chain[i] == "B")
	return attack

func _finisher_info(player: PlayerController, chain: String) -> DamageInfo:
	var hitbox: Hitbox3D = player.bionic_arm_hitbox if chain.ends_with("B") else player.katana_hitbox
	return hitbox.damage_info

func _hit(amount: float, source: Node3D = null) -> DamageInfo:
	var info := DamageInfo.new()
	info.amount = amount
	info.source = source
	return info

func _combo_info(def: ComboDef) -> DamageInfo:
	var info := _hit(def.damage)
	info.knockback = def.knockback
	info.stun = def.stun_time
	info.is_launcher = def.is_launcher
	info.launch_vulnerable_seconds = def.launch_vulnerable_seconds
	info.launch_vulnerable_multiplier = def.launch_vulnerable_multiplier
	return info

# --- AA-M1 (D43): route identities ---------------------------------------------------------

func test_aa_m1_the_route_payoffs_ship_in_the_combo_resources() -> void:
	var sweeper: ComboDef = load(COMBO_SWEEPER)
	var launcher: ComboDef = load(COMBO_LAUNCHER)
	var tri: ComboDef = load(COMBO_TRI_CUT)
	var ram: ComboDef = load(COMBO_BATTERY_RAM)
	assert_almost_eq(sweeper.meter_per_extra_target, 9.0, 0.0001, "Sweeper: +9 meter per extra target")
	assert_almost_eq(launcher.launch_vulnerable_seconds, 1.5, 0.0001, "Launcher: 1.5 s airborne_vulnerable")
	assert_almost_eq(launcher.launch_vulnerable_multiplier, 1.25, 0.0001, "Launcher: x1.25 on the next hit")
	assert_true(tri.free_cancel_any_hit, "Tri-Cut: free dodge cancel after any hit")
	assert_true(ram.commits, "Battery Ram commits")
	assert_almost_eq(ram.commit_recovery_seconds, 0.25, 0.0001, "Battery Ram: 0.25 s vulnerable recovery")
	assert_almost_eq(ram.commit_vulnerability_multiplier, 1.25, 0.0001, "...x1.25 damage taken")
	# The other routes carry none of the other identities.
	assert_eq(tri.meter_per_extra_target, 0.0, "Tri-Cut: no extra-target meter")
	assert_false(sweeper.free_cancel_any_hit or launcher.free_cancel_any_hit or ram.free_cancel_any_hit, "Only Tri-Cut cancels after any hit")
	assert_false(sweeper.commits or launcher.commits or tri.commits, "Only Battery Ram commits")
	assert_eq(sweeper.launch_vulnerable_seconds + tri.launch_vulnerable_seconds + ram.launch_vulnerable_seconds, 0.0, "Only the Launcher marks airborne_vulnerable")
	# K1 (D3) damage order is untouched.
	assert_true(tri.damage < launcher.damage and launcher.damage < ram.damage, "D3 order: Tri-Cut < Launcher < Battery Ram")

func test_aa_m1_sweeper_pays_more_meter_than_tri_cut_on_three_targets() -> void:
	_unlock("ABB")
	var player := _player(21000.0)
	var meter := {}
	for chain in ["ABB", "AAA"]:
		player.state_machine._on_transition_requested("StateIdle")
		player.ability_meter = 0.0
		player.combo_component.combo_count = 0
		_finisher(player, chain)
		var info := _finisher_info(player, chain)
		# Three targets of ONE swing: the same DamageInfo (and swing_id) lands three times.
		for i in 3:
			player._on_player_hit_landed(info)
		meter[chain] = player.ability_meter
	print("     AA-M1 meter on 3 targets  sweeper %.1f  tri-cut %.1f" % [meter["ABB"], meter["AAA"]])
	assert_almost_eq(meter["AAA"], 27.0, 0.001, "Tri-Cut: 9 per hit on three targets, nothing extra")
	assert_almost_eq(meter["ABB"], 45.0, 0.001, "Sweeper: 27 plus 9 for each of the 2 extra targets")
	assert_gt(meter["ABB"], meter["AAA"], "The Sweeper wins the crowd")
	# One target pays no bonus: a second swing counts from zero again.
	player.state_machine._on_transition_requested("StateIdle")
	player.ability_meter = 0.0
	_finisher(player, "ABB")
	player._on_player_hit_landed(_finisher_info(player, "ABB"))
	assert_almost_eq(player.ability_meter, 9.0, 0.001, "A lone target gets no extra-target meter")

func test_aa_m1_launcher_marks_the_target_and_the_follow_up_hits_harder() -> void:
	var launcher: ComboDef = load(COMBO_LAUNCHER)
	var launched: Node = _keep(load(RUNNER_SCENE).instantiate())
	var control: Node = _keep(load(RUNNER_SCENE).instantiate())
	launched.position = Vector3(0.0, 600.0, 22000.0)
	control.position = Vector3(10.0, 600.0, 22000.0)
	add_child(launched)
	add_child(control)
	for r in [launched, control]:
		r.set_physics_process(false)
		r.health_component.max_health = 1000.0
		r.health_component.current_health = 1000.0
	var comp: Node = launched.combat_comp
	# Launcher finisher on one runner; a plain hit of the same size on the other.
	launched.get_node("Hurtbox3D").receive_hit(_combo_info(launcher))
	var plain := _combo_info(launcher)
	plain.is_launcher = false
	plain.launch_vulnerable_seconds = 0.0
	control.get_node("Hurtbox3D").receive_hit(plain)
	assert_true(comp.airborne_vulnerable, "The launched target is airborne_vulnerable")
	# The y-pop of the launch is unchanged.
	assert_almost_eq(launched.velocity.y, comp.launcher_hit_y_pop, 0.0001, "The Launcher keeps its y-pop")
	assert_false(control.combat_comp.airborne_vulnerable, "A non-launch hit marks nothing")
	var launched_before: float = launched.health_component.current_health
	var control_before: float = control.health_component.current_health
	launched.get_node("Hurtbox3D").receive_hit(_hit(12.0))
	control.get_node("Hurtbox3D").receive_hit(_hit(12.0))
	assert_almost_eq(launched_before - launched.health_component.current_health, 15.0, 0.001, "The follow-up deals x1.25 (12 -> 15)")
	assert_almost_eq(control_before - control.health_component.current_health, 12.0, 0.001, "Without the launch it deals 12")
	assert_false(comp.airborne_vulnerable, "The bonus is spent by that one hit")
	var after_first: float = launched.health_component.current_health
	launched.get_node("Hurtbox3D").receive_hit(_hit(12.0))
	assert_almost_eq(after_first - launched.health_component.current_health, 12.0, 0.001, "...the next hit is plain again")

func test_aa_m1_airborne_vulnerable_times_out_and_clears_on_landing() -> void:
	var runner: Node = _keep(load(RUNNER_SCENE).instantiate())
	runner.position = Vector3(0.0, 600.0, 22040.0)
	add_child(runner)
	runner.set_physics_process(false)
	var comp: Node = runner.combat_comp
	comp.mark_airborne_vulnerable(1.5, 1.25)
	assert_true(comp.airborne_vulnerable, "Marked")
	comp._tick_airborne_vulnerable(runner, 1.4)
	assert_true(comp.airborne_vulnerable, "Still marked at 1.4 s")
	comp._tick_airborne_vulnerable(runner, 0.2)
	assert_false(comp.airborne_vulnerable, "Cleared after 1.5 s")
	# Landing: a real body on a floor, popped, then left to fall back down.
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40.0, 1.0, 40.0)
	floor_shape.shape = box
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(300.0, 600.0, 22100.0)
	add_child(floor_body)
	_keep(floor_body)
	var landing: Node = _keep(load(RUNNER_SCENE).instantiate())
	landing.position = Vector3(300.0, 601.0, 22100.0)
	add_child(landing)
	for i in 20:
		await get_tree().physics_frame
	assert_true(landing.is_on_floor(), "Precondition: the runner stands on the floor")
	landing.combat_comp.mark_airborne_vulnerable(5.0, 1.25)
	landing.velocity.y = 3.0
	for i in 8:
		await get_tree().physics_frame
	assert_true(landing.combat_comp.airborne_vulnerable, "Still marked while it is in the air")
	for i in 90:
		await get_tree().physics_frame
	assert_false(landing.combat_comp.airborne_vulnerable, "Cleared on landing (before the 5 s timer)")

func test_aa_m1_tri_cut_cancels_after_a_whiff_and_battery_ram_cannot() -> void:
	_unlock("BB")
	# Tri-Cut: the first hit whiffs; the free cancel is open early in its recovery.
	var player := _player(21100.0)
	var attack := _attack(player, false)
	var recovery: float = attack.current_hit_duration * (1.0 - attack.ACTIVE_WINDOW_FRACTION)
	attack.attack_timer = recovery * 0.9 # 10 % into the recovery, far from the last 40 %
	assert_false(player.hit_connected, "Precondition: a whiff")
	assert_false(attack.is_in_free_cancel_window(), "Precondition: outside the K2 window")
	assert_true(attack.can_free_cancel(), "Tri-Cut: the free cancel is open through the whole recovery")
	player.buffer_dodge("StateRoll")
	assert_true(attack._try_dodge_cancel(false), "Tri-Cut cancels a whiffed hit into the roll")
	assert_eq(player.state_machine.current_state.name, "StateRoll", "...straight into StateRoll")
	# ...but not while the hit is still active (that is the paid EMP window).
	var player2 := _player(21140.0)
	var attack2 := _attack(player2, false)
	attack2.attack_timer = attack2.current_hit_duration * 0.9
	assert_false(attack2.can_free_cancel(), "No free cancel during the active window")
	# A mashed heavy whiff is not Tri-Cut: no free cancel.
	var player3 := _player(21180.0)
	var attack3 := _attack(player3, true)
	attack3.attack_timer = (attack3.current_hit_duration * (1.0 - attack3.ACTIVE_WINDOW_FRACTION)) * 0.9
	assert_false(attack3.can_free_cancel(), "A heavy whiff keeps the K2 rule (no cancel)")
	# Battery Ram commits: even a connected finisher in the last 40 % of recovery has none.
	var player4 := _player(21220.0)
	var ram := _finisher(player4, "BB")
	player4.hit_connected = true
	ram.attack_timer = (ram.current_hit_duration * (1.0 - ram.ACTIVE_WINDOW_FRACTION)) * 0.2
	assert_true(ram.is_in_free_cancel_window(), "Precondition: inside the old K2 window")
	assert_false(ram.can_free_cancel(), "Battery Ram never has the free cancel")
	player4.buffer_dodge("StateRoll")
	assert_false(ram._try_dodge_cancel(false), "...and a buffered dodge does not cancel it")
	assert_eq(player4.state_machine.current_state, ram, "Nick is committed to the finisher")

func test_aa_m1_battery_ram_recovery_takes_125_percent_damage_with_the_low_rim() -> void:
	_unlock("BB")
	var player := _player(21260.0)
	var ram := _finisher(player, "BB")
	var hc: HealthComponent = player.health_component
	hc.max_health = 100.0
	hc.current_health = 100.0
	hc.max_shield = 0.0
	hc.current_shield = 0.0
	# Mid-swing (before the recovery window): normal damage.
	ram.attack_timer = 0.5
	ram._update_commit_vulnerability()
	assert_false(player.commit_vulnerable, "Not vulnerable before the last 0.25 s")
	hc.take_damage(_hit(10.0))
	assert_almost_eq(hc.current_health, 90.0, 0.001, "10 damage outside the window")
	# Inside the last 0.25 s: x1.25.
	ram.attack_timer = 0.2
	ram._update_commit_vulnerability()
	assert_true(player.commit_vulnerable, "Vulnerable in the last 0.25 s of Battery Ram")
	assert_almost_eq(hc.damage_taken_multiplier, 1.25, 0.0001, "x1.25 damage taken")
	hc.take_damage(_hit(10.0))
	assert_almost_eq(hc.current_health, 77.5, 0.001, "10 damage inside the window costs 12.5")
	assert_eq(player._rest_rim_key, "commit_vulnerable", "The low rim cue is up")
	assert_true(player.character_visual.get_base_rim_color().is_equal_approx(CharacterVisual.VULNERABLE_RIM_COLOR), "...the vulnerable blue")
	# Leaving the state clears it.
	ram.exit()
	assert_false(player.commit_vulnerable, "Leaving the attack state closes the window")
	assert_almost_eq(hc.damage_taken_multiplier, 1.0, 0.0001, "...and the multiplier")

# --- AA-M2 (D45): the Detonator, the storm shortcut, the two-lunge Enraged -----------------------

func _detonator(at: Vector3, target: Node3D) -> Node:
	var det: Node = _keep(load(DETONATOR_SCENE).instantiate())
	det.position = at
	add_child(det)
	det.set_physics_process(false)
	det.player = target
	det.is_active = true
	return det

func _runner_at(at: Vector3) -> Node:
	var r: Node = _keep(load(RUNNER_SCENE).instantiate())
	r.position = at
	add_child(r)
	r.set_physics_process(false)
	return r

func test_aa_m2_detonator_stats_and_the_orange_rim() -> void:
	var stats: EnemyStats = load("res://characters/enemies/detonator/detonator_stats.tres")
	assert_almost_eq(stats.max_health, 24.0, 0.0001, "Detonator: 24 HP")
	assert_almost_eq(stats.speed, 4.0, 0.0001, "...4 m/s")
	assert_almost_eq(stats.damage, 18.0, 0.0001, "...18 damage burst")
	assert_almost_eq(stats.blast_radius, 2.5, 0.0001, "...2.5 m blast")
	assert_eq(stats.fuse_beats, 2, "...2-beat fuse")
	assert_almost_eq(stats.fuse_trigger_range, 3.0, 0.0001, "...lit at 3 m")
	var det := _detonator(Vector3(0.0, 700.0, 23000.0), null)
	assert_true(det.character_visual.get_default_rim_color().is_equal_approx(Color(1.0, 0.55, 0.1)), "Orange explosives rim")
	assert_almost_eq(det.health_component.max_health, 24.0, 0.0001, "The body reads detonator_stats.tres")
	assert_eq(det.hitbox.is_active, false, "No melee: the hitbox never arms")

func test_aa_m2_the_fuse_is_two_beats_then_bursts_on_the_beat() -> void:
	var saved_bpm: float = Conductor.bpm
	Conductor.bpm = 128.0
	var nick := Node3D.new()
	nick.position = Vector3(2.0, 700.0, 23100.0)
	add_child(nick)
	_keep(nick)
	var det := _detonator(Vector3(0.0, 700.0, 23100.0), nick)
	assert_almost_eq(det.fuse_seconds(), 2.0 * 60.0 / 128.0, 0.0001, "The fuse is 2 beats of the Conductor tempo")
	Conductor.bpm = 160.0
	assert_almost_eq(det.fuse_seconds(), 2.0 * 60.0 / 160.0, 0.0001, "...and follows the tempo")
	Conductor.bpm = saved_bpm
	var telegraphs: Array = []
	SignalBus.enemy_telegraphed.connect(func(e: Node3D): telegraphs.append(e))
	det._on_beat("primary", 1)
	assert_true(det.is_fusing, "Within 3 m the fuse is lit on the beat")
	assert_eq(det.fuse_beats_left, 2, "Two beats to go")
	assert_true(det.telegraph_zone.visible, "The blast footprint is shown")
	det._on_beat("primary", 2)
	assert_false(det.has_burst, "One beat in: still fusing")
	assert_eq(det.fuse_beats_left, 1, "One beat to go")
	assert_eq(telegraphs.size(), 2, "White-hot rim on each fuse beat (lit + second)")
	det._on_beat("secondary", 3)
	assert_false(det.has_burst, "Other layers do not burn the fuse")
	det._on_beat("primary", 3)
	assert_true(det.has_burst, "It bursts on the second beat after the one that lit it")
	assert_false(det.telegraph_zone.visible, "The footprint is gone")
	assert_true(det.combat_comp.is_dying, "...and the Detonator is dying")

func test_aa_m2_the_burst_hurts_nick_and_enemies_in_range_only() -> void:
	var origin := Vector3(0.0, 700.0, 23200.0)
	var player := _player(23200.0)
	player.position = origin + Vector3(1.0, 0.0, 0.0)
	var hc: HealthComponent = player.health_component
	hc.max_health = 100.0
	hc.current_health = 100.0
	hc.max_shield = 0.0
	hc.current_shield = 0.0
	var near := _runner_at(origin + Vector3(-1.8, 0.0, 0.0))
	var far := _runner_at(origin + Vector3(-4.5, 0.0, 0.0))
	var det := _detonator(origin, player)
	det._on_beat("primary", 1)
	det._on_beat("primary", 2)
	det._on_beat("primary", 3)
	assert_true(det.has_burst, "Precondition: it burst")
	assert_almost_eq(hc.current_health, 82.0, 0.001, "Nick inside 2.5 m takes 18")
	assert_almost_eq(near.health_component.current_health, near.health_component.max_health - 18.0, 0.001, "A Runner inside the radius takes 18 too")
	assert_almost_eq(far.health_component.current_health, far.health_component.max_health, 0.001, "A Runner outside the radius is untouched")
	# The burst goes through the normal Hurtbox path: the near Runner was knocked away from it.
	assert_gt(Vector2(near.velocity.x, near.velocity.z).length(), 1.0, "...with knockback (Hurtbox -> EnemyCombatComponent)")

func test_aa_m2_killed_before_the_fuse_ends_means_no_burst() -> void:
	var origin := Vector3(0.0, 700.0, 23300.0)
	var nick := Node3D.new()
	nick.position = origin + Vector3(2.0, 0.0, 0.0)
	add_child(nick)
	_keep(nick)
	var bystander := _runner_at(origin + Vector3(-1.5, 0.0, 0.0))
	var det := _detonator(origin, nick)
	det._on_beat("primary", 1)
	assert_true(det.is_fusing, "Precondition: the fuse is lit")
	det.get_node("Hurtbox3D").receive_hit(_hit(100.0))
	assert_false(det.is_fusing, "A kill defuses it")
	assert_false(det.has_burst, "...no burst")
	det._on_beat("primary", 2)
	det._on_beat("primary", 3)
	assert_false(det.has_burst, "The beats after the kill do nothing")
	assert_almost_eq(bystander.health_component.current_health, bystander.health_component.max_health, 0.001, "A bystander inside 2.5 m takes nothing")

func test_aa_m2_zone_5_and_zone_6_waves_carry_two_detonators_each() -> void:
	var text := FileAccess.get_file_as_string(SLICE_SCENE)
	var ext_re := RegEx.new()
	ext_re.compile("path=" + QUOTE + "res://characters/enemies/detonator/detonator.tscn" + QUOTE + " id=" + QUOTE + "([^" + QUOTE + "]+)" + QUOTE)
	var m := ext_re.search(text)
	assert_not_null(m, "The slice declares the Detonator scene")
	if m == null:
		return
	var det_ref := "ExtResource(" + QUOTE + m.get_string(1) + QUOTE + ")"
	for wave in ["Resource_z5_w1", "Resource_z6_w1"]:
		var at := text.find("id=" + QUOTE + wave + QUOTE)
		assert_true(at >= 0, "%s exists" % wave)
		var line_start := text.find("enemies = ", at)
		var line := text.substr(line_start, text.find("\n", line_start) - line_start)
		assert_eq(line.count(det_ref), 2, "%s carries 2 Detonators" % wave)
	var z5_line_at := text.find("enemies = ", text.find("id=" + QUOTE + "Resource_z5_w1" + QUOTE))
	var z5_line := text.substr(z5_line_at, text.find("\n", z5_line_at) - z5_line_at)
	assert_eq(z5_line.count("ExtResource("), 4, "Zone 5 stays a 4-enemy wave (2 Runners became Detonators)")
	var z6_at := text.find("enemies = ", text.find("id=" + QUOTE + "Resource_z6_w1" + QUOTE))
	var z6_line := text.substr(z6_at, text.find("\n", z6_at) - z6_at)
	assert_eq(z6_line.count("ExtResource("), 10, "Zone 6's first wave stays 10 enemies")

func test_aa_m2_a_beat_dodge_fast_forwards_the_storm_by_three_beats() -> void:
	var boss: HeadlinerBoss = load(HEADLINER_SCENE).instantiate()
	boss.position = Vector3(0.0, 50.0, 23400.0)
	add_child(boss)
	_keep(boss)
	boss.set_physics_process(false)
	boss.activate_boss()
	boss.phase_2_triggered = true
	boss.state_machine.transition_to("StateBulletHell")
	var storm = boss.state_machine.current_state
	assert_eq(storm.beat_counter, 0, "The storm starts at 0")
	SignalBus.beat_dodge_landed.emit()
	assert_eq(storm.beat_counter, 3, "A beat-aligned dodge adds 3 beats")
	storm.on_beat("primary", 1)
	SignalBus.beat_dodge_landed.emit()
	assert_eq(storm.beat_counter, 7, "...stacking with the regular beat (3 + 1 + 3)")
	# 24 beats overheat it, exactly as the timer would.
	for i in 6:
		SignalBus.beat_dodge_landed.emit()
	assert_eq(String(boss.state_machine.current_state.name), "StateEnraged", "Enough dodges overheat the shield like the timer")
	# Reward only: the signal does nothing outside the storm.
	SignalBus.beat_dodge_landed.emit()
	assert_eq(String(boss.state_machine.current_state.name), "StateEnraged", "Outside the storm the dodge is inert")

func test_aa_m2_enraged_runs_the_two_lunge_string_then_three_recovery_beats() -> void:
	var saved_bpm: float = Conductor.bpm
	Conductor.bpm = 160.0 # the boss tempo
	var boss: HeadlinerBoss = load(HEADLINER_SCENE).instantiate()
	boss.position = Vector3(0.0, 50.0, 23500.0)
	add_child(boss)
	_keep(boss)
	boss.set_physics_process(false)
	boss.activate_boss()
	boss.phase_2_triggered = true
	var nick := Node3D.new()
	nick.position = boss.position + Vector3(3.0, 0.0, 0.0)
	add_child(nick)
	_keep(nick)
	boss.player = nick
	boss.state_machine.transition_to("StateEnraged")
	var st = boss.state_machine.current_state
	var telegraphs: Array = []
	SignalBus.enemy_telegraphed.connect(func(e: Node3D): telegraphs.append(e))
	assert_eq(st.step, st.Step.CHASE, "Enraged starts chasing")
	# Beats 2-4 of a measure do not start the string.
	st.on_beat("primary", 2)
	assert_eq(st.step, st.Step.CHASE, "The string only starts on a beat 1")
	# b1 telegraph -> b2 melee -> b3 telegraph -> b4 melee.
	st.on_beat("primary", 1)
	assert_eq(st.step, st.Step.TELEGRAPH_1, "b1: telegraph")
	assert_true(boss.telegraph_zone.visible, "...with the strike footprint")
	assert_false(boss.hitbox.is_active, "...hitbox off")
	st.on_beat("primary", 2)
	assert_eq(st.step, st.Step.MELEE_1, "b2: melee")
	assert_true(boss.hitbox.is_active, "...the hitbox arms")
	assert_false(boss.telegraph_zone.visible, "...footprint off")
	st.on_beat("primary", 3)
	assert_eq(st.step, st.Step.TELEGRAPH_2, "b3: the second telegraph")
	assert_true(boss.telegraph_zone.visible, "...footprint on again")
	st.on_beat("primary", 4)
	assert_eq(st.step, st.Step.MELEE_2, "b4: the second melee")
	assert_true(boss.hitbox.is_active, "...hitbox armed again")
	assert_eq(telegraphs.size(), 2, "A white-hot telegraph before each lunge")
	assert_false(boss.is_vulnerable, "Not open yet")
	# 3 recovery beats, x1.5 damage taken.
	st.on_beat("primary", 1)
	assert_eq(st.step, st.Step.RECOVERY, "The beat after the second lunge: recovery")
	assert_true(boss.is_vulnerable, "The boss stands open")
	assert_false(boss.hitbox.is_active, "...hitbox off")
	assert_almost_eq(st.recovery_beats * 60.0 / Conductor.bpm, 3.0 * 60.0 / 160.0, 0.0001, "Recovery is 3 beats at 160 BPM (1.125 s)")
	var before: float = boss.health_component.current_health
	boss.get_node("Hurtbox3D").receive_hit(_hit(10.0))
	assert_almost_eq(before - boss.health_component.current_health, 15.0, 0.001, "Hits in the recovery deal x1.5")
	st.on_beat("primary", 2)
	st.on_beat("primary", 3)
	assert_true(boss.is_vulnerable, "Still open after 2 recovery beats")
	st.on_beat("primary", 4)
	assert_eq(st.step, st.Step.CHASE, "The third recovery beat ends the window")
	assert_false(boss.is_vulnerable, "...closed")
	boss.queue_free()
	Conductor.bpm = saved_bpm

func test_aa_m2_the_headliner_phase_one_strike_still_runs_through_the_shared_states() -> void:
	# The telegraph/strike were factored into headliner_state.gd for the Enraged string; the
	# Telegraph -> Melee pair of phase 1 must behave as before.
	var boss: HeadlinerBoss = load(HEADLINER_SCENE).instantiate()
	boss.position = Vector3(0.0, 50.0, 23600.0)
	add_child(boss)
	_keep(boss)
	boss.set_physics_process(false)
	boss.activate_boss()
	boss.state_machine.transition_to("StateTelegraph")
	assert_true(boss.telegraph_zone.visible, "Telegraph: footprint on")
	assert_false(boss.is_shield_active, "...shield down")
	boss.state_machine.transition_to("StateMelee")
	assert_true(boss.hitbox.is_active, "Melee: hitbox armed")
	assert_false(boss.telegraph_zone.visible, "...footprint off")
	boss.state_machine.transition_to("StateRecovery")
	assert_false(boss.hitbox.is_active, "Leaving Melee disarms the hitbox")

# --- AA-M3 (D46): combo payoff and the Repair Cell -------------------------------------------

func test_aa_m3_the_meter_multiplier_steps_at_10_and_25_combos() -> void:
	var player := _player(24000.0)
	assert_eq(player.tuning.combo_meter_tier_hits, [10, 25] as Array[int], "Tiers at 10 and 25 hits")
	assert_eq(player.tuning.combo_meter_tier_multipliers, [1.25, 1.5] as Array[float], "...x1.25 and x1.5")
	assert_true(player.tuning.validate(), "The tuning validates with the tiers")
	var light := _hit(12.0, player) # +4 base
	var heavy := _hit(28.0, player) # +9 base
	for row in [[9, 4.0, 9.0], [10, 5.0, 11.25], [24, 5.0, 11.25], [25, 6.0, 13.5]]:
		player.combo_component.combo_count = row[0]
		player.ability_meter = 0.0
		player._on_player_hit_landed(light)
		assert_almost_eq(player.ability_meter, row[1], 0.0001, "Light hit at combo %d: %.2f" % [row[0], row[1]])
		player.ability_meter = 0.0
		player._on_player_hit_landed(heavy)
		assert_almost_eq(player.ability_meter, row[2], 0.0001, "Heavy hit at combo %d: %.2f" % [row[0], row[2]])

func test_aa_m3_refunds_dodges_and_ability_hits_are_never_multiplied() -> void:
	var player := _player(24040.0)
	player.combo_component.combo_count = 30
	player.ability_meter = 0.0
	player.add_ability_meter(10.0) # the Bass Drop refund / beat-dodge reward path
	assert_almost_eq(player.ability_meter, 10.0, 0.0001, "A refund stays x1 at combo 30")
	var drop := _hit(90.0, player)
	drop.is_ability_hit = true
	player.ability_meter = 0.0
	player._on_player_hit_landed(drop)
	assert_almost_eq(player.ability_meter, 0.0, 0.0001, "An ability hit never refills the bar")
	player.ability_meter = 0.0
	player._on_player_hit_landed(_hit(12.0, player))
	assert_almost_eq(player.ability_meter, 6.0, 0.0001, "...while a normal hit at combo 30 is x1.5")

func test_aa_m3_the_heal_path_restores_ten_and_never_past_max() -> void:
	var player := _player(24080.0)
	var hc: HealthComponent = player.health_component
	hc.max_health = 100.0
	hc.current_health = 60.0
	assert_almost_eq(hc.heal(10.0), 10.0, 0.0001, "heal(10) restores 10")
	assert_almost_eq(hc.current_health, 70.0, 0.0001, "60 -> 70")
	hc.current_health = 96.0
	assert_almost_eq(hc.heal(10.0), 4.0, 0.0001, "Near max it restores only the gap")
	assert_almost_eq(hc.current_health, 100.0, 0.0001, "...and never exceeds max_health")
	assert_eq(hc.heal(10.0), 0.0, "At full health nothing is restored")
	hc.current_health = 0.0
	assert_eq(hc.heal(10.0), 0.0, "A dead body is not healed")
	assert_eq(hc.current_health, 0.0, "...stays at 0")
	assert_eq(hc.heal(-5.0), 0.0, "A negative heal is ignored")

func test_aa_m3_collecting_a_repair_cell_heals_ten_and_announces_it() -> void:
	var player := _player(24120.0)
	var hc: HealthComponent = player.health_component
	hc.max_health = 100.0
	hc.current_health = 55.0
	var cell: Area3D = load(REPAIR_CELL_SCENE).instantiate()
	cell.position = Vector3(0.0, 200.0, 24120.0)
	add_child(cell)
	_keep(cell)
	cell.on_acquire()
	assert_eq(cell.collision_mask, 2, "The cell masks Nick's body layer 2")
	assert_almost_eq(cell.heal_amount, 10.0, 0.0001, "One battery segment: 10 HP")
	assert_almost_eq(cell.lifetime_seconds, 20.0, 0.0001, "20 s lifetime")
	var seen: Array = []
	SignalBus.repair_cell_collected.connect(func(pos: Vector3, healed: float): seen.append([pos, healed]))
	assert_almost_eq(cell.collect(player), 10.0, 0.0001, "Collecting heals 10")
	assert_almost_eq(hc.current_health, 65.0, 0.0001, "55 -> 65")
	assert_almost_eq(GameManager.current_hp, 65.0, 0.0001, "GameManager mirrors the HP")
	assert_eq(seen.size(), 1, "repair_cell_collected fires once")
	assert_almost_eq(float(seen[0][1]), 10.0, 0.0001, "...carrying the HP restored")

func test_aa_m3_a_cell_stays_on_the_floor_while_nick_is_at_full_health() -> void:
	var player := _player(24160.0)
	player.health_component.max_health = 100.0
	player.health_component.current_health = 100.0
	var cell: Area3D = load(REPAIR_CELL_SCENE).instantiate()
	cell.position = Vector3(0.0, 200.0, 24160.0)
	add_child(cell)
	_keep(cell)
	cell.on_acquire()
	assert_eq(cell.collect(player), 0.0, "Full HP: nothing is restored")
	assert_true(cell.is_active_cell(), "...and the cell is not wasted")
	# Its 20 s are real: the lifetime runs down on physics ticks and the cell returns to its pool.
	cell._physics_process(19.9)
	assert_true(cell.is_active_cell(), "Alive at 19.9 s")
	cell._physics_process(0.2)
	assert_false(cell.is_active_cell(), "Gone after 20 s")

func _active_cells() -> int:
	var count := 0
	for c in get_tree().get_nodes_in_group("repair_cell"):
		if c.has_method("is_active_cell") and c.is_active_cell():
			count += 1
	return count

func _cleanup_cell_pools() -> void:
	for c in get_tree().get_nodes_in_group("repair_cell"):
		var pool := c.get_parent()
		if pool is ObjectPool and is_instance_valid(pool):
			pool.queue_free()

func test_aa_m3_only_the_bruiser_and_the_enforcer_drop_a_repair_cell() -> void:
	_cleanup_cell_pools()
	await get_tree().process_frame
	var kill := _hit(99999.0)
	kill.is_shield_breaker = true
	var runner: Node = _keep(load(RUNNER_SCENE).instantiate())
	runner.position = Vector3(0.0, 800.0, 24200.0)
	add_child(runner)
	runner.set_physics_process(false)
	var base := _active_cells()
	runner.get_node("Hurtbox3D").receive_hit(kill)
	for i in 3:
		await get_tree().process_frame
	assert_eq(_active_cells(), base, "A Runner drops nothing")
	var bruiser: Node = _keep(load(BRUISER_SCENE).instantiate())
	bruiser.position = Vector3(40.0, 800.0, 24200.0)
	add_child(bruiser)
	bruiser.set_physics_process(false)
	var kill2 := _hit(99999.0)
	kill2.is_shield_breaker = true
	bruiser.get_node("Hurtbox3D").receive_hit(kill2)
	for i in 3:
		await get_tree().process_frame
	assert_eq(_active_cells(), base + 1, "A Bruiser drops one Repair Cell")
	var enforcer: Node = _keep(load(ENFORCER_SCENE).instantiate())
	enforcer.position = Vector3(80.0, 800.0, 24200.0)
	add_child(enforcer)
	enforcer.set_physics_process(false)
	enforcer.health_component.take_damage(_hit(99999.0))
	for i in 3:
		await get_tree().process_frame
	assert_eq(_active_cells(), base + 2, "An Enforcer drops one too")
	var sniper_scene: PackedScene = load("res://characters/enemies/sniper/sniper.tscn")
	var sniper: Node = _keep(sniper_scene.instantiate())
	sniper.position = Vector3(120.0, 800.0, 24200.0)
	add_child(sniper)
	sniper.set_physics_process(false)
	sniper.get_node("Hurtbox3D").receive_hit(_hit(99999.0))
	for i in 3:
		await get_tree().process_frame
	assert_eq(_active_cells(), base + 2, "A Sniper drops nothing")
	_cleanup_cell_pools()

# --- AA-M4 (D51): the Bruiser's health bar ---------------------------------------------------

func test_aa_m4_the_bruiser_bar_is_hidden_until_damaged_tracks_hp_and_shield_and_fades() -> void:
	var bruiser: Node = _keep(load(BRUISER_SCENE).instantiate())
	bruiser.position = Vector3(0.0, 800.0, 25000.0)
	add_child(bruiser)
	bruiser.set_physics_process(false)
	var bar: Node3D = bruiser.get_node("HealthBar")
	assert_false(bar.is_showing(), "Hidden until the first damage")
	assert_almost_eq(bar.bar_width, 1.2, 0.0001, "1.2 m wide")
	assert_almost_eq(bar.bar_height, 0.06, 0.0001, "0.06 m tall")
	assert_almost_eq(bar.position.y, -1.1 + 0.1, 0.001, "0.1 m above the floor under the feet")
	assert_eq(((bar.hp_quad.material_override) as StandardMaterial3D).billboard_mode, BaseMaterial3D.BILLBOARD_ENABLED, "Billboard")
	var hurtbox: Hurtbox3D = bruiser.get_node("Hurtbox3D")
	hurtbox.receive_hit(_hit(40.0)) # shield 80 -> 40, HP untouched
	assert_true(bar.is_showing(), "Shown after the first damage")
	assert_almost_eq(bar.quad_width(bar.shield_quad), 0.6, 0.001, "Shield quad: 40 / 80 of 1.2 m")
	assert_almost_eq(bar.quad_width(bar.hp_quad), 1.2, 0.001, "HP quad: full")
	var broke := _hit(70.0)
	hurtbox.receive_hit(broke) # shield 40 -> 0, 30 through to HP (90 -> 60)
	assert_almost_eq(bar.quad_width(bar.shield_quad), 0.0, 0.001, "Shield gone: its quad has no width")
	assert_false(bar.shield_quad.visible, "...and hides")
	assert_almost_eq(bar.quad_width(bar.hp_quad), 1.2 * 60.0 / 90.0, 0.001, "HP quad: 60 / 90 of 1.2 m")
	# Held for hold_seconds after the LAST hit, then fades.
	bar._process(1.9)
	assert_true(bar.is_showing(), "Still on 1.9 s after the last hit")
	bar._process(0.2)
	bar._process(0.2)
	assert_true(bar.is_showing(), "Fading, not gone")
	assert_lt(bar._hp_material.albedo_color.a, 1.0, "...the alpha is dropping")
	bar._process(0.5)
	assert_false(bar.is_showing(), "Hidden once the fade is over")
	# Shield regeneration is not damage: it does not bring the bar back.
	bruiser.health_component.current_shield = 5.0
	bruiser.health_component.shield_changed.emit(5.0, 80.0)
	assert_false(bar.is_showing(), "Regeneration keeps it hidden")
	assert_almost_eq(bar.quad_width(bar.shield_quad), 1.2 * 5.0 / 80.0, 0.001, "...but the widths still follow")
	# A fresh hit shows it again.
	hurtbox.receive_hit(_hit(3.0))
	assert_true(bar.is_showing(), "The next damage shows it again")

func test_aa_m4_only_the_bruiser_has_a_health_bar() -> void:
	var z := 25200.0
	for path in [RUNNER_SCENE, DETONATOR_SCENE, ENFORCER_SCENE, HEADLINER_SCENE, "res://characters/enemies/sniper/sniper.tscn"]:
		var inst: Node3D = _keep((load(path) as PackedScene).instantiate())
		inst.position = Vector3(0.0, 800.0, z)
		z += 100.0
		add_child(inst)
		inst.set_physics_process(false)
		assert_null(inst.get_node_or_null("HealthBar"), "%s has no HealthBar" % path.get_file())
	var bruiser: Node3D = _keep((load(BRUISER_SCENE) as PackedScene).instantiate())
	bruiser.position = Vector3(0.0, 800.0, z)
	add_child(bruiser)
	bruiser.set_physics_process(false)
	assert_not_null(bruiser.get_node_or_null("HealthBar"), "The Bruiser has one")

func test_aa_m4_two_bruisers_do_not_share_their_bar_resources() -> void:
	var a: Node = _keep(load(BRUISER_SCENE).instantiate())
	var b: Node = _keep(load(BRUISER_SCENE).instantiate())
	a.position = Vector3(0.0, 800.0, 25100.0)
	b.position = Vector3(20.0, 800.0, 25100.0)
	add_child(a)
	add_child(b)
	a.set_physics_process(false)
	b.set_physics_process(false)
	a.get_node("Hurtbox3D").receive_hit(_hit(40.0))
	assert_true(a.get_node("HealthBar").is_showing(), "A's bar is up")
	assert_false(b.get_node("HealthBar").is_showing(), "B's bar stays hidden")
	assert_almost_eq(b.get_node("HealthBar").quad_width(b.get_node("HealthBar").shield_quad), 1.2, 0.001, "...and full width (own mesh)")

# --- AA-M5 (D56): knockback as spacing -------------------------------------------------------

func test_aa_m5_the_knockback_tuning_ships_055_and_13() -> void:
	var runner: Node = _keep(load(RUNNER_SCENE).instantiate())
	runner.position = Vector3(0.0, 800.0, 26000.0)
	add_child(runner)
	runner.set_physics_process(false)
	assert_almost_eq(runner.combat_comp.opener_knockback_scale, 0.55, 0.0001, "Opener knockback share 0.4 -> 0.55")
	assert_almost_eq(runner.combat_comp.air_friction, 13.0, 0.0001, "Air friction 18 -> 13")

const ORIGIN := Vector3(0.0, 0.0, 27000.0)
const START_GAP := 1.5

## Real player.tscn swings `chain` ("B", "AAA", "AAB", "ABB", "BB") at an UNFROZEN runner 1.5 m ahead
## on a floor (the chain_reach arena). Returns {hits, drift (m the target ended past its start),
## gaps}. The chain's own presses are re-buffered every frame, like mashing.
func _measure(chain: String, z_offset: float) -> Dictionary:
	var origin := ORIGIN + Vector3(0.0, 0.0, z_offset)
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, 40.0)
	floor_shape.shape = box
	floor_body.add_child(floor_shape)
	floor_body.position = origin + Vector3(0.0, -1.5, 0.0)
	add_child(floor_body)
	_keep(floor_body)
	var player: PlayerController = load(PLAYER_SCENE).instantiate()
	player.position = origin
	add_child(player)
	_keep(player)
	player.health_component.is_invincible = true
	player.is_facing_right = true
	player.mesh.rotation.y = PI / 2.0
	var runner: Node = _keep(load(RUNNER_SCENE).instantiate())
	runner.position = origin + Vector3(START_GAP, -0.1, 0.0)
	add_child(runner)
	runner.health_component.max_health = 100000.0
	runner.health_component.current_health = 100000.0
	var state := {"hits": 0}
	var gaps: Array[float] = []
	var on_hit := func(_pos: Vector3, _type: String, _normal: Vector3 = Vector3.ZERO):
		state["hits"] += 1
		if is_instance_valid(runner) and is_instance_valid(player):
			gaps.append(runner.global_position.x - player.global_position.x)
	SignalBus.hit_landed.connect(on_hit)
	var attack: Node = player.state_machine.get_node("StateAttack")
	for i in 3:
		await get_tree().physics_frame
	player.pending_attack_heavy = chain[0] == "B"
	player.state_machine.transition_to("StateAttack")
	for i in 150:
		if player.state_machine.current_state != attack:
			break
		var next: int = attack.combo_step + 1
		if next < chain.length():
			attack.buffered_attack = true
			attack.buffered_heavy = chain[next] == "B"
		await get_tree().physics_frame
	for i in 120:
		await get_tree().physics_frame
	var drift: float = runner.global_position.x - (origin.x + START_GAP)
	SignalBus.hit_landed.disconnect(on_hit)
	return {"hits": state["hits"], "drift": drift, "gaps": gaps}

func test_aa_m5_a_heavy_finisher_moves_a_lone_target_at_least_one_and_a_half_metres() -> void:
	_unlock("BB")
	_unlock("ABB")
	var report := PackedStringArray()
	var results := {}
	var offset := 0.0
	for chain in ["B", "AAA", "AAB", "ABB", "BB"]:
		results[chain] = await _measure(chain, offset)
		offset += 100.0
		report.append("%s %.2f m (%d hits)" % [chain, results[chain]["drift"], results[chain]["hits"]])
	print("     AA-M5 target displacement per move: ", ", ".join(report))
	assert_eq(results["BB"]["hits"], 2, "Battery Ram still lands both hits")
	assert_gt(results["BB"]["drift"], 1.5 - 0.001, "A heavy finisher (Battery Ram) moves a lone target >= 1.5 m (%.2f)" % results["BB"]["drift"])
	assert_gt(results["B"]["drift"], 0.3, "Even a lone heavy opener is a visible shove")

# --- the tuning stays honest -----------------------------------------------------------------

func test_aa_m1_k1_dps_order_is_unchanged() -> void:
	# D3 (mash <= Tri-Cut < Launcher < Battery Ram) reads the ComboDef damage/duration only; the new
	# identity fields must not have moved them (test_batch_k pins the DPS maths itself).
	var tri: ComboDef = load(COMBO_TRI_CUT)
	var lau: ComboDef = load(COMBO_LAUNCHER)
	var ram: ComboDef = load(COMBO_BATTERY_RAM)
	assert_eq([tri.damage, lau.damage, ram.damage], [32.0, 40.0, 55.0], "Finisher damages stay 32 / 40 / 55")
	assert_eq([tri.duration, lau.duration, ram.duration], [0.6, 0.6, 0.8], "...and durations 0.6 / 0.6 / 0.8")
	assert_true(ram.commit_recovery_seconds < ram.duration * 0.4, "The vulnerable window sits inside the recovery (no extra time added)")
