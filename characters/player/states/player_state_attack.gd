extends PlayerState

## Route data lives in ComboDef resources (characters/player/combos/*.tres) — no magic
## numbers here. Keyed by their input_chain joined into a string ("AAA", "AAB", "ABB", "BB")
## so a full-chain match can look itself up directly.
const COMBO_RESOURCE_PATHS: Array[String] = [
	"res://characters/player/combos/combo_tri_cut.tres",
	"res://characters/player/combos/combo_launcher.tres",
	"res://characters/player/combos/combo_sweeper.tres",
	"res://characters/player/combos/combo_battery_ram.tres",
]

static var _combo_defs_by_chain: Dictionary = {}

## EMP Dash-Cancel (M5b): a partial spender. K2 (D22): during the ACTIVE window of a hit
## (hitbox live, before recovery) a dash input consumes 25 meter and cancels straight into
## StateDash -- paying buys the cancel before the recovery even starts.
const EMP_DASH_CANCEL_COST: float = 25.0
## Fraction of the current hit's total duration considered "active" (hitbox live). The
## remainder is recovery.
const ACTIVE_WINDOW_FRACTION: float = 0.6
## K2 (D22): the free dodge cancel -- the last player.tuning.free_cancel_recovery_fraction
## of the RECOVERY window, once the current hit connected (player.hit_connected), a dash/roll
## press cancels for no meter.

## T2: generic (unmatched/mashed) heavy hits pressure a shield at this multiple of their
## base amount instead of shattering it outright — only Battery Ram (ComboDef.is_shield_breaker)
## and Bass Drop actually zero a shield.
@export var generic_heavy_shield_multiplier: float = 2.0

var attack_timer: float = 0.0
var current_hit_duration: float = 0.0
var combo_step: int = 0
var max_combo_step: int = 2
## Generic (unmatched) hit windows, first / second / third hit, live in player.tuning (Q2):
## light hits use attack_durations; K1 (D3): generic heavies are slower
## (heavy_attack_durations) so the named routes out-damage heavy mashing. Matched routes use
## their ComboDef.duration.
const COMBO_WINDOW: float = 0.15
## Q4: the running hit's step-in toward the facing (player.tuning.attack_step_in /
## attack_step_in_seconds) -- seconds left and its speed.
var _step_in_timer: float = 0.0
var _step_in_speed: float = 0.0

# Presses landed before the combo window opens are buffered and consumed when
# it does — mashing chains combos instead of whiffing between windows.
var buffered_attack: bool = false
var buffered_heavy: bool = false
var current_sequence: Array[String] = []

## Bumped on every new hit and on exit(): a pending one-frame hitbox re-arm only fires if
## no newer hit started and the state wasn't left in between.
var _hitbox_token: int = 0

## AA-M1 (D43): the route identities of the running hit.
## _cancel_route: the free_cancel_any_hit route (Tri-Cut) the chain so far is a prefix of -- every
## hit of it, a whiff included, can be dodge-cancelled for free through its whole recovery.
## _commit_route: the finisher's committing route (Battery Ram) -- no free cancel, a vulnerable
## window in the last commit_recovery_seconds of the hit.
var _cancel_route: ComboDef = null
var _commit_route: ComboDef = null

func _ensure_combo_defs_loaded() -> void:
	if not _combo_defs_by_chain.is_empty():
		return
	for path in COMBO_RESOURCE_PATHS:
		var def: ComboDef = load(path)
		if def:
			_combo_defs_by_chain["".join(def.input_chain)] = def

## Every route (including Tri-Cut/Launcher) is gated through the Combo Skill Tree
## (GDD §5.2: "Nick must unlock basic chains before he can purchase advanced juggles or
## heavy sweeps") via PlayerProfile.unlocked_combos. Tri-Cut/Launcher are the 0-cost,
## no-prerequisite entries in the tree (see combo_unlock_tri_cut.tres/combo_unlock_launcher
## .tres) — SaveManager grants them to every profile on first load (see save_manager.gd)
## so a fresh save can still throw the two basic chains without a shop visit.
## Q3: GameManager.is_combo_unlocked() decides when it exists (a demo run unlocks every
## route without touching the profile); the profile read is the fallback.
func _is_combo_unlocked(seq: String) -> bool:
	var gm = player.get_node_or_null("/root/GameManager") if player else null
	if gm and gm.has_method("is_combo_unlocked"):
		return gm.is_combo_unlocked(seq)
	var sm = player.get_node_or_null("/root/SaveManager") if player else null
	if not sm or not sm.profile:
		return false
	return sm.profile.unlocked_combos.has(seq)

func enter() -> void:
	_ensure_combo_defs_loaded()
	combo_step = 0
	# A matched route caps the chain (see _start_attack); every fresh attack starts uncapped.
	max_combo_step = player.tuning.attack_durations.size() - 1
	current_sequence.clear()
	buffered_attack = false
	buffered_heavy = false
	if player.combo_component:
		player.combo_component.on_attack_started()
	# H3: the caller (take_buffered_attack) latched light/heavy before transitioning here.
	var is_heavy: bool = player.pending_attack_heavy
	player.pending_attack_heavy = false
	player.clear_attack_buffer() # this press started the chain
	# I3: swing where the stick points -- snap the facing (the hitboxes ride on the mesh)
	# before the hitbox arms. Side-scroll reads x only (get_movement_input zeroes y on a
	# rail); top-down any input, x first (same convention as Airborne/Roll).
	var input_dir: Vector2 = player.get_movement_input()
	player.face_direction(input_dir.x if input_dir.x != 0.0 else input_dir.y, true)
	_start_attack(is_heavy)

func _start_attack(is_heavy: bool) -> void:
	# Heavy is a free basic input (GDD §3.2/§3.3) — the Ability Bar is a reward meter,
	# never a cost gate on basic attacks. try_consume_ability_meter() stays available
	# for the real spenders (EMP Dash-Cancel, Bass Drop).
	current_sequence.append("B" if is_heavy else "A")

	var seq = "".join(current_sequence)
	var combo_def: ComboDef = _combo_defs_by_chain.get(seq)
	if combo_def and not _is_combo_unlocked(seq):
		# M8: combo tree gating (PlayerProfile.unlocked_combos). An unpurchased route
		# behaves like an unmatched sequence — generic mashed light/heavy values instead
		# of the route's tuned damage/knockback/flags.
		combo_def = null

	# A matched route ENDS the chain: Battery Ram (B-B) must not run into a generic third hit.
	if combo_def and current_sequence.size() == combo_def.input_chain.size():
		max_combo_step = combo_step

	_cancel_route = _any_hit_cancel_route()
	_commit_route = combo_def if (combo_def and combo_def.commits) else null
	# A new hit ends the previous hit's vulnerable window.
	player.set_commit_vulnerable(false)

	var generic_durations: Array[float] = player.tuning.heavy_attack_durations if is_heavy else player.tuning.attack_durations
	attack_timer = combo_def.duration if combo_def else generic_durations[combo_step]
	current_hit_duration = attack_timer
	# K2: a new hit has not connected yet (the free dodge cancel waits for it).
	player.hit_connected = false

	var active_hitbox: Area3D = player.bionic_arm_hitbox if is_heavy else player.katana_hitbox
	var inactive_hitbox: Area3D = player.katana_hitbox if is_heavy else player.bionic_arm_hitbox

	active_hitbox.scale = combo_def.hitbox_scale if combo_def else Vector3.ONE
	inactive_hitbox.scale = Vector3.ONE

	player.velocity.x = 0
	player.velocity.z = 0
	# Q4: a short step toward the facing so the previous hit's knockback cannot carry the
	# target out of this hit's reach.
	var step_ins: Array[float] = player.tuning.attack_step_in
	_step_in_speed = step_ins[mini(combo_step, step_ins.size() - 1)] if not step_ins.is_empty() else 0.0
	_step_in_timer = player.tuning.attack_step_in_seconds

	var anim_ctrl := _anim()
	if anim_ctrl:
		var anim = "attack_light"
		if is_heavy:
			anim = "attack_heavy"
		elif combo_step > 0:
			anim = "attack_combo"
		# Fit the clip to this hit's gameplay duration (clips run 1.0-3.5 s, hits 0.3-0.8 s).
		anim_ctrl.play_fitted(anim, attack_timer)

	if not active_hitbox.damage_info:
		active_hitbox.damage_info = DamageInfo.new()

	if combo_def:
		# Full route matched (Tri-Cut/Launcher/Sweeper/Battery Ram) — route data wins,
		# including whether this route is a genuine shield-breaker (only Battery Ram is).
		active_hitbox.damage_info.amount = combo_def.damage
		active_hitbox.damage_info.knockback = combo_def.knockback
		active_hitbox.damage_info.stun = combo_def.stun_time
		active_hitbox.damage_info.is_launcher = combo_def.is_launcher
		active_hitbox.damage_info.is_guard_breaking = combo_def.is_guard_breaking
		active_hitbox.damage_info.is_shield_breaker = combo_def.is_shield_breaker
		active_hitbox.damage_info.shield_damage_multiplier = 1.0
		active_hitbox.damage_info.meter_per_extra_target = combo_def.meter_per_extra_target
		active_hitbox.damage_info.launch_vulnerable_seconds = combo_def.launch_vulnerable_seconds
		active_hitbox.damage_info.launch_vulnerable_multiplier = combo_def.launch_vulnerable_multiplier
	else:
		# Unmatched/generic hit (mashing) — plain light/heavy basic-input values. A generic
		# heavy is NOT a shield-breaker (that's Battery Ram's identity alone); it only
		# pressures shields harder via shield_damage_multiplier, and it doesn't launch
		# (launching is the Launcher route's identity).
		# V10: the plain hit values live in player.tuning, not here.
		var tuning: PlayerTuning = player.tuning
		active_hitbox.damage_info.amount = tuning.heavy_damage if is_heavy else tuning.light_damage
		active_hitbox.damage_info.is_shield_breaker = false
		active_hitbox.damage_info.shield_damage_multiplier = generic_heavy_shield_multiplier if is_heavy else 1.0
		active_hitbox.damage_info.knockback = tuning.heavy_knockback if is_heavy else tuning.light_knockback
		active_hitbox.damage_info.stun = tuning.heavy_stun if is_heavy else tuning.light_stun
		active_hitbox.damage_info.is_launcher = false
		active_hitbox.damage_info.is_guard_breaking = false
		active_hitbox.damage_info.meter_per_extra_target = 0.0
		active_hitbox.damage_info.launch_vulnerable_seconds = 0.0
		active_hitbox.damage_info.launch_vulnerable_multiplier = 1.0

	active_hitbox.damage_info.source = player
	# AA-M1: every target this swing hits shares the id (Sweeper counts the extra ones).
	active_hitbox.damage_info.swing_id = player.next_swing_id()
	# Q4: a hit the chain can still follow up only flinches the target (reduced knockback in
	# EnemyCombatComponent); the finisher -- the capped last hit -- knocks back in full.
	active_hitbox.damage_info.is_chain_opener = combo_step < max_combo_step
	inactive_hitbox.is_active = false
	_hitbox_token += 1
	if combo_step == 0:
		active_hitbox.is_active = true
	else:
		# Chained hit: the box may still overlap the target from the previous hit, and
		# Area3D.area_entered only fires on a NEW overlap. Switch it off now and back on one
		# physics frame later so the physics server sees a fresh overlap (setting false and
		# true in the same frame collapses into a no-op — the shape toggle is deferred).
		active_hitbox.is_active = false
		_rearm_hitbox_next_physics_frame(active_hitbox, _hitbox_token)

func _rearm_hitbox_next_physics_frame(hitbox: Area3D, token: int) -> void:
	await get_tree().physics_frame
	if token != _hitbox_token or not is_instance_valid(hitbox):
		return # a newer hit started, or the state exited
	hitbox.is_active = true

func exit() -> void:
	_hitbox_token += 1
	_step_in_timer = 0.0
	_cancel_route = null
	_commit_route = null
	player.set_commit_vulnerable(false)
	player.katana_hitbox.is_active = false
	player.bionic_arm_hitbox.is_active = false
	if player.combo_component:
		player.combo_component.on_attack_ended()

## Consumes the EMP Dash-Cancel cost and transitions straight to StateDash, cancelling
## the remaining recovery frames. Returns false (no-op) if the player doesn't have
## enough meter. Exposed as its own method so it can be exercised directly in tests
## without depending on Input singleton event timing.
func _try_emp_dash_cancel() -> bool:
	if not player.try_consume_ability_meter(EMP_DASH_CANCEL_COST):
		return false
	transition_requested.emit("StateDash")
	return true


## True while the current hit is in its active window (the first ACTIVE_WINDOW_FRACTION of
## its duration); false once recovery starts.
func is_in_active_window() -> bool:
	return attack_timer > current_hit_duration * (1.0 - ACTIVE_WINDOW_FRACTION)

## AA-M1: the unlocked free_cancel_any_hit route (Tri-Cut) the chain so far is a prefix of
## ("A", "AA", "AAA"); null for every other sequence (a mashed heavy, A-A-B, B-B, ...).
func _any_hit_cancel_route() -> ComboDef:
	for def: ComboDef in _combo_defs_by_chain.values():
		if not def.free_cancel_any_hit or current_sequence.size() > def.input_chain.size():
			continue
		var prefix := true
		for i in current_sequence.size():
			if current_sequence[i] != def.input_chain[i]:
				prefix = false
				break
		if prefix and _is_combo_unlocked("".join(def.input_chain)):
			return def
	return null

## AA-M1: whether the free dodge cancel is open right now. A committing finisher (Battery Ram)
## never has one; the Tri-Cut route has it through the whole recovery whether or not the hit
## landed; every other hit keeps the K2 rule (connected, last share of recovery).
func can_free_cancel() -> bool:
	if _commit_route != null:
		return false
	if _cancel_route != null:
		return not is_in_active_window()
	return player.hit_connected and is_in_free_cancel_window()

## AA-M1: Nick is vulnerable (damage taken x commit_vulnerability_multiplier, low rim cue) in the
## last commit_recovery_seconds of a committing finisher.
func _update_commit_vulnerability() -> void:
	if _commit_route == null:
		return
	player.set_commit_vulnerable(attack_timer <= _commit_route.commit_recovery_seconds and attack_timer > 0.0, _commit_route.commit_vulnerability_multiplier)

## K2: true in the last tuning.free_cancel_recovery_fraction of the recovery window.
func is_in_free_cancel_window() -> bool:
	var recovery := current_hit_duration * (1.0 - ACTIVE_WINDOW_FRACTION)
	return attack_timer <= recovery * player.tuning.free_cancel_recovery_fraction

## K2 (D22): the attack's dodge cancels. `dash_pressed` = a dash press this frame.
## - EMP Dash-Cancel: a dash press in the ACTIVE window spends EMP_DASH_CANCEL_COST.
## - Free cancel: in the last tuning.free_cancel_recovery_fraction of recovery, once this hit
##   connected, the buffered dash/roll (this frame's press included, dodge cooldown
##   respected) fires for no meter.
## Returns true when it left the attack state.
func _try_dodge_cancel(dash_pressed: bool) -> bool:
	if dash_pressed and is_in_active_window():
		return _try_emp_dash_cancel()
	if can_free_cancel():
		var dodge_state := player.take_buffered_dodge()
		if dodge_state != "":
			transition_requested.emit(dodge_state)
			return true
	return false

## Q4: drives the step-in toward the facing for its first attack_step_in_seconds, then
## stops Nick again (the hit itself is planted).
func _apply_step_in(delta: float) -> void:
	if _step_in_timer <= 0.0:
		return
	_step_in_timer -= delta
	if _step_in_timer <= 0.0 or _step_in_speed <= 0.0:
		player.velocity.x = 0.0
		player.velocity.z = 0.0
		return
	var dir: Vector3 = player.get_path_direction(Vector2(1.0 if player.is_facing_right else -1.0, 0.0))
	player.velocity.x = dir.x * _step_in_speed
	player.velocity.z = dir.z * _step_in_speed

func physics_update(delta: float) -> void:
	player.apply_gravity(delta)
	_apply_step_in(delta)
	player.move_and_slide()

	attack_timer -= delta
	_update_commit_vulnerability()

	# Recovery: the tail end of the hit, after its active window closes. The hitbox
	# switches off.
	var in_recovery := not is_in_active_window()
	if in_recovery and (player.katana_hitbox.is_active or player.bionic_arm_hitbox.is_active):
		player.katana_hitbox.is_active = false
		player.bionic_arm_hitbox.is_active = false

	# K2: dodge cancels -- paid (EMP, active window) or free (recovery tail, hit connected).
	if not player.input_locked and _try_dodge_cancel(Input.is_action_just_pressed("dash")):
		return

	# Buffer any press during the attack; consume it once the window opens.
	if Input.is_action_just_pressed("attack_light") or Input.is_action_just_pressed("attack_heavy"):
		buffered_attack = true
		buffered_heavy = Input.is_action_just_pressed("attack_heavy")

	if buffered_attack and combo_step < max_combo_step and attack_timer < COMBO_WINDOW:
		combo_step += 1
		var is_heavy = buffered_heavy
		buffered_attack = false
		buffered_heavy = false
		player.clear_attack_buffer() # the chain used this press
		_start_attack(is_heavy)
		return

	if attack_timer <= 0:
		player.katana_hitbox.is_active = false
		player.bionic_arm_hitbox.is_active = false
		if not player.is_on_floor():
			transition_requested.emit("StateAirborne")
			return
		# F10: a dash/roll pressed during recovery fires the moment the attack ends.
		var dodge_state := player.take_buffered_dodge()
		if dodge_state != "":
			transition_requested.emit(dodge_state)
			return
		# H3: a press latched in the last hit recovery (the chain was capped, so the combo
		# window could not take it) starts a fresh chain instead of being dropped.
		if player.take_buffered_attack():
			exit()
			enter()
			return
		transition_requested.emit("StateIdle")
