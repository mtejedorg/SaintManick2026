class_name PlayerController
extends CharacterBody3D

@export var max_speed: float = 8.0
@export var acceleration: float = 40.0
@export var friction: float = 60.0
@export var jump_force: float = 18.0
@export var gravity_multiplier: float = 3.0

## Q2: dodge / attack / Bass Drop / fall / death-beat tuning (player_tuning.tres; the states
## read player.tuning.*). T1: the shared dash/roll cooldown (tuning.dodge_cooldown) starts
## when a dodge state EXITS, so dash->roll->dash cannot chain into permanent i-frames; the
## EMP Dash-Cancel bypasses can_dodge() but still starts it on its own StateDash exit. The
## beat alignment (tuning.beat_align_window) is reward-only, never a gate.
@export var tuning: PlayerTuning = preload("res://characters/player/player_tuning.tres")
@export var beat_aligned_dodge_meter: float = 4.0
## K3 (D6): the aligned-dodge meter reward fires at most once per this many primary beats.
const BEAT_DODGE_METER_EVERY_BEATS := 2
## K3 (D6): the aligned-dodge cue -- a short cyan rim flash (plus SignalBus.beat_dodge_landed
## for the audio tick).
const BEAT_DODGE_RIM_COLOR := Color(0.0, 0.85, 1.0)
const BEAT_DODGE_RIM_STRENGTH := 5.0
const BEAT_DODGE_RIM_SECONDS := 0.15
var _dodge_cooldown_timer: float = 0.0
## Primary beat index of the last aligned dodge that paid meter (K3 rate limit).
var _last_meter_beat: int = -1000

## F10 input forgiveness. Coyote time: a ground jump is still allowed this long after
## walking off a ledge. Jump buffer: a jump pressed this long before landing fires on
## landing. Dodge buffer: a dash/roll pressed during attack recovery or the dodge cooldown
## fires as soon as it is allowed, if within this window.
@export var coyote_time: float = 0.10
@export var jump_buffer_time: float = 0.12
@export var dodge_buffer_time: float = 0.15
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _dodge_buffer_timer: float = 0.0
## The dodge state the buffered press asks for ("StateDash"/"StateRoll"; "" = none).
var _buffered_dodge_state: String = ""
## H3: attack latching. A light/heavy press is held this long so one pressed during a
## dash/roll, in the air or in the last combo hit recovery fires as soon as it can.
@export var attack_buffer_time: float = 0.15
var _attack_buffer_timer: float = 0.0
var _buffered_attack_heavy: bool = false
## H3: light (false) / heavy (true) for the NEXT StateAttack.enter(). Set by
## take_buffered_attack() right before the transition, read (and reset) by the state.
var pending_attack_heavy: bool = false
## I1: the stunning hit the NEXT StateHurt.enter() applies (knockback + stagger length).
## Set by _enter_hurt() right before the transition, read (and reset) by the state.
var pending_hurt: DamageInfo = null
## K2 (D22): the current attack hit registered at least one target (a landed or a
## shield-absorbed hit). StateAttack resets it on every new hit; the free dodge cancel
## waits for it.
var hit_connected: bool = false
## AA-M1 (D43): Nick is inside a committing finisher's vulnerable recovery (StateAttack sets it);
## HealthComponent.damage_taken_multiplier carries the number.
var commit_vulnerable: bool = false
## AA-M1: one id per swing (StateAttack stamps it on the hit's DamageInfo); _on_player_hit_landed
## counts the distinct targets of the current swing with it.
var _swing_counter: int = 0
var _swing_id: int = -1
var _swing_hits: int = 0
## K11 (D20): true during the death beat -- no press is recorded and movement input reads
## zero until the respawn (StateDead holds the death clip meanwhile).
var input_locked: bool = false
## K8 (D17): Nick passes through enemy bodies (this collision layer) only while the
## dash/roll i-frames run.
const ENEMY_BODY_LAYER := 3

## The rail Nick is plane-locked to (null = free top-down movement). Switching to a new
## rail eases him onto it over rail_blend_time instead of hard-snapping in one frame (the
## Zone 7 -> 8 hand-off alone is up to 25 m).
@export var current_path: Path3D:
	set(value):
		if value != null and value != current_path:
			_rail_blend = 0.0
		current_path = value
		_update_ground_ring()
## Seconds to ease onto a newly assigned rail.
@export var rail_blend_time: float = 0.3
## 0 -> 1 progress of the ease onto the current rail; 1 = locked (snap every frame).
var _rail_blend: float = 1.0

## Y below which the player is considered to have fallen out of the world. Below every
## legitimate floor in the slice (lowest arena floor ~ -4.5); the elevator rises well above 0.
const FALL_KILL_Y: float = -15.0
## F14: floors that must never become the fall-return point (the Zone 8 collapsing
## platform drops away — returning Nick over the void would chain fall damage).
const UNSAFE_FLOOR_GROUP := &"unsafe_floor"
## J4: the fall cue. Its HP cost and the short grace after a survivable fall (the life-loss
## respawn grants its own, longer one) are tuning.fall_damage / tuning.fall_grace.
const FALL_BANNER := "SIGNAL LOST  -%d HP"
const FALL_BANNER_HOLD := 1.0
## J3: a zero-stun hit's flinch -- hit_react (0.77 s) fitted to this, resting states only.
const FLINCH_SECONDS := 0.22

var can_double_jump: bool = true
var double_jump_unlocked: bool = false
var is_facing_right: bool = true
var is_jump_enabled: bool = true
var ability_meter: float = 0.0
const MAX_ABILITY_METER: float = 100.0

## GDD §3.3: the bar charges by landing combo hits (~+4% per light hit, +9% per heavy
## hit) — classified via DamageInfo.HEAVY_THRESHOLD, NOT a raw damage*scale formula, so
## fill rates stay tunable independent of combo damage balancing.
@export var meter_per_light_hit: float = 4.0
@export var meter_per_heavy_hit: float = 9.0
## Seconds of no landed hits before out-of-combat decay kicks in (mirrors the combo
## component's 2s out-of-combat timeout notion).
@export var meter_decay_delay: float = 2.0
## Meter drained per second once decay starts, encouraging aggression.
@export var meter_decay_rate: float = 5.0
var _meter_decay_timer: float = 0.0
## Last grounded position; a fall returns Nick here instead of reloading the level.
var last_safe_position: Vector3 = Vector3.ZERO

## Bass Drop (M5b, GDD §3.3 full-bar ultimate): a screen-clearing AoE that detonates on
## the next downbeat once armed. Meter must be completely full to arm; input action is
## a temporary binding (see signal_bus.gd _register_input) until M9 lands a real input map.
## K6 (D8): radius / damage are tuning.bass_drop_radius / bass_drop_damage (the ring grows
## to the radius; the Zone 10 dock is 25 x 14 m).
@export var bass_drop_knockback: float = 16.0
@export var bass_drop_stun: float = 1.0
var bass_drop_armed: bool = false

## F6: damage feedback — a short hit-stop, a camera shake and a white-hot rim flash on any
## HP or shield loss.
const DAMAGE_HIT_STOP_DURATION := 0.06
const DAMAGE_HIT_STOP_SCALE := 0.05
const DAMAGE_SHAKE_STRENGTH := 0.15
const DAMAGE_SHAKE_DURATION := 0.2
const DAMAGE_FLASH_STRENGTH := 6.0
const DAMAGE_FLASH_SECONDS := 0.15
## F6: rim while invincible (dash/roll i-frames, respawn grace): pale cyan, dimmed.
const INVINCIBLE_RIM_COLOR := Color(0.6, 1.0, 1.0)
const INVINCIBLE_RIM_STRENGTH := 2.0
## AA-M1 (D43): the low rim while a committing finisher (Battery Ram) leaves Nick open -- the same
## blue the vulnerable enemies show (CharacterVisual.VULNERABLE_RIM_COLOR), dimmed.
const COMMIT_RIM_STRENGTH := 2.0
## F6: below this HP fraction the rim pulses toward magenta on every primary beat.
const LOW_HP_FRACTION := 0.25
const LOW_HP_PULSE_COLOR := Color(1.0, 0.0, 0.666667)
const LOW_HP_PULSE_STRENGTH := 4.0
const LOW_HP_PULSE_SECONDS := 0.25
## F9: Bass Drop cue — rim held white-hot while armed; detonation hit-stop and a magenta
## shock ring that grows from ShockRing.START_SCALE to tuning.bass_drop_radius at Nick's feet.
const BASS_DROP_ARMED_RIM_STRENGTH := 5.0
const BASS_DROP_HIT_STOP_DURATION := 0.12
const BASS_DROP_HIT_STOP_SCALE := 0.05
const BASS_DROP_RING_COLOR := Color(1.0, 0.0, 0.666667)
const BASS_DROP_RING_SECONDS := 0.3
## P10: the detonation's white screen flash (ComboFlash plays it: peak alpha, fade seconds).
const BASS_DROP_FLASH_ALPHA := 0.35
const BASS_DROP_FLASH_SECONDS := 0.05
## D38 (a): the lethal hit's one white screen flash, then Nick dissolves over DEATH_DISSOLVE_SECONDS
## of real time under the DESTROYED BY card (the death beat is 0.9 s).
const DEATH_FLASH_ALPHA := 0.5
const DEATH_FLASH_SECONDS := 0.05
const DEATH_DISSOLVE_SECONDS := 0.6
const ShockRingScript := preload("res://vfx/shock_ring.gd")
const BodySlideOff := preload("res://_core/components/body_slide_off.gd")
## Capsule half-height: Nick's origin is the capsule centre, his feet are this far below.
const FEET_OFFSET := 1.0
## K10 (D21): the subtle cyan ring under Nick, shown only off-rail (top-down).
const GROUND_RING_NODE := "TopDownRing"

@onready var state_machine: StateMachine = $StateMachine
@onready var mesh: MeshInstance3D = $MeshInstance3D
@onready var katana_hitbox: Area3D = $MeshInstance3D/KatanaHitbox
@onready var bionic_arm_hitbox: Area3D = $MeshInstance3D/BionicArmHitbox
@onready var health_component: HealthComponent = $HealthComponent
@onready var animation_controller: PlayerAnimationController = $PlayerAnimationController
@onready var character_visual: CharacterVisual = get_node_or_null("MeshInstance3D/CharacterVisual")
var combo_component: Node = null
## Which resting rim is applied right now ("" = not yet resolved) — see _update_rest_rim().
var _rest_rim_key: String = ""

func _ready() -> void:
	# Lookup handle for systems outside the slice root (e.g. ElevatorEncounter's checkpoint).
	add_to_group("player")
	if tuning == null:
		push_error("PlayerController: no PlayerTuning assigned (characters/player/player_tuning.tres).")
	else:
		tuning.validate()
	double_jump_unlocked = is_double_jump_available()
	can_double_jump = double_jump_unlocked
	var combo_script = load("res://characters/player/player_combo_component.gd")
	if combo_script:
		combo_component = combo_script.new()
		combo_component.name = "PlayerComboComponent"
		add_child(combo_component)
	health_component.is_player = true
	# Face right from frame 1 (is_facing_right starts true): the visual's authored yaw is 0
	# (+Z, toward the camera), so an attack before the first move used to swing at the lens.
	mesh.rotation.y = PI / 2.0

	var gm = get_node_or_null("/root/GameManager")
	if gm:
		health_component.max_health = gm.max_hp
		health_component.current_health = gm.current_hp
		health_component.max_shield = gm.max_shield
		health_component.current_shield = gm.current_shield
	health_component.died.connect(_on_died)
	health_component.damaged.connect(_on_damaged)
	SignalBus.player_hit_landed.connect(_on_player_hit_landed)
	SignalBus.downbeat.connect(_on_downbeat)
	SignalBus.beat.connect(_on_beat)
	SignalBus.player_respawned.connect(_on_player_respawned)
	SignalBus.run_started.connect(_on_run_started)
	SignalBus.player_life_lost.connect(_on_player_life_lost)
	SignalBus.hit_blocked.connect(_on_hit_blocked)
	last_safe_position = global_position
	_update_ground_ring()

	# Apply run booster speed multiplier if GameManager set one
	if gm and gm.run_speed_multiplier != 1.0:
		max_speed *= gm.run_speed_multiplier
		
	# Delay emitting the initial ability meter slightly so HUD is ready
	call_deferred("_emit_initial_ability_meter")

func _emit_initial_ability_meter() -> void:
	SignalBus.ability_meter_changed.emit(ability_meter, MAX_ABILITY_METER)

func _on_player_hit_landed(dmg_info: DamageInfo) -> void:
	if dmg_info.source == self and not dmg_info.is_ability_hit:
		hit_connected = true
		var is_heavy_hit = dmg_info.amount >= DamageInfo.HEAVY_THRESHOLD
		add_hit_meter(meter_per_heavy_hit if is_heavy_hit else meter_per_light_hit)
		# AA-M1 (Sweeper): every enemy this swing hits beyond the first pays extra meter.
		if dmg_info.swing_id != _swing_id:
			_swing_id = dmg_info.swing_id
			_swing_hits = 0
		_swing_hits += 1
		if _swing_hits > 1 and dmg_info.meter_per_extra_target > 0.0:
			add_hit_meter(dmg_info.meter_per_extra_target)
		_meter_decay_timer = meter_decay_delay

## K2: a hit absorbed by a boss shield still connected (only Nick's hits emit hit_blocked).
func _on_hit_blocked(_position: Vector3) -> void:
	hit_connected = true

## K9 (D28): a lost life empties the ability meter (the Bass Drop disarm happens on the
## respawn). Not on the game-over emission -- that run is over anyway.
func _on_player_life_lost(_current_lives: int) -> void:
	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.run_ended:
		return
	ability_meter = 0.0
	_meter_decay_timer = 0.0
	SignalBus.ability_meter_changed.emit(ability_meter, MAX_ABILITY_METER)

func add_ability_meter(amount: float) -> void:
	ability_meter = clamp(ability_meter + amount, 0.0, MAX_ABILITY_METER)
	SignalBus.ability_meter_changed.emit(ability_meter, MAX_ABILITY_METER)

## AA-M3 (D46): the combo payoff -- hit-sourced meter gains scale with the running combo
## (tuning.combo_meter_tier_hits / combo_meter_tier_multipliers: x1.25 at 10 hits, x1.5 at 25).
## Bass Drop refunds, the beat-dodge reward and the decay use add_ability_meter directly.
func combo_meter_multiplier() -> float:
	var count: int = int(combo_component.get("combo_count")) if combo_component else 0
	var mult := 1.0
	for i in tuning.combo_meter_tier_hits.size():
		if count >= tuning.combo_meter_tier_hits[i]:
			mult = tuning.combo_meter_tier_multipliers[i]
	return mult

## Meter earned by landing a hit (never a refund / dodge reward): scaled by combo_meter_multiplier().
func add_hit_meter(amount: float) -> void:
	add_ability_meter(amount * combo_meter_multiplier())

## AA-M1: a fresh swing id for StateAttack to stamp on a hit's DamageInfo.
func next_swing_id() -> int:
	_swing_counter += 1
	return _swing_counter

## AA-M1 (D43): the committing finisher's open recovery -- damage taken x `multiplier` and the low
## rim cue while on; off restores 1.0. No-ops when nothing changes.
func set_commit_vulnerable(on: bool, multiplier: float = 1.0) -> void:
	var wanted := multiplier if on else 1.0
	if on == commit_vulnerable and is_equal_approx(health_component.damage_taken_multiplier, wanted):
		return
	commit_vulnerable = on
	health_component.damage_taken_multiplier = wanted
	_update_rest_rim()

func can_dodge() -> bool:
	return _dodge_cooldown_timer <= 0.0

## K3: `beat_aligned` = the dodge landed on the beat, so tuning.beat_aligned_cooldown_refund of
## the cooldown is refunded.
func start_dodge_cooldown(beat_aligned: bool = false) -> void:
	var share: float = (1.0 - tuning.beat_aligned_cooldown_refund) if beat_aligned else 1.0
	_dodge_cooldown_timer = tuning.dodge_cooldown * share

## K8 (D17): the dash/roll i-frames -- invincible AND passing through enemy bodies; both
## end together (normal exit, the roll i-frame end, any early exit). The respawn grace
## is separate (HealthComponent.grace_invincible) and never touches the mask.
func set_dodge_iframes(active: bool) -> void:
	if health_component:
		health_component.is_invincible = active
	set_collision_mask_value(ENEMY_BODY_LAYER, not active)

## Reward-only: true if a dash/roll begins within tuning.beat_align_window of a primary-layer beat
## edge -- the caller then refunds part of its cooldown (start_dodge_cooldown(true)). K3: the
## meter reward pays at most once per BEAT_DODGE_METER_EVERY_BEATS beats; every aligned
## dodge flashes the cyan rim and emits SignalBus.beat_dodge_landed. Returns false (no
## reward, no side effects) without a Conductor (bare-player tests).
func try_beat_aligned_dodge_reward() -> bool:
	var conductor = get_node_or_null("/root/Conductor")
	if not conductor:
		return false
	if conductor.seconds_to_nearest_beat("primary") > tuning.beat_align_window:
		return false
	var beat: int = conductor.nearest_beat_index("primary")
	var gap: int = beat - _last_meter_beat
	# gap < 0: the beat counter restarted (a new run) -- pay again.
	if gap >= BEAT_DODGE_METER_EVERY_BEATS or gap < 0:
		_last_meter_beat = beat
		add_ability_meter(beat_aligned_dodge_meter)
	# Settle the i-frame resting rim first so the flash plays on top of it (a rest-rim
	# change kills a running flash).
	_update_rest_rim()
	if character_visual:
		character_visual.flash_rim(BEAT_DODGE_RIM_COLOR, BEAT_DODGE_RIM_STRENGTH, BEAT_DODGE_RIM_SECONDS)
	SignalBus.beat_dodge_landed.emit()
	return true

func _process(delta: float) -> void:
	_update_rest_rim()
	if _dodge_cooldown_timer > 0.0:
		_dodge_cooldown_timer -= delta
	if ability_meter <= 0.0:
		return
	if _meter_decay_timer > 0.0:
		_meter_decay_timer -= delta
		if _meter_decay_timer > 0.0:
			return
		# The delay boundary fell inside this frame (large delta / low framerate) — only
		# decay for the leftover time past the boundary, not the whole frame.
		var overshoot = -_meter_decay_timer
		_meter_decay_timer = 0.0
		if overshoot <= 0.0:
			return
		delta = overshoot
	# Out of combat: slowly drain the bar to encourage aggression (GDD §3.3).
	add_ability_meter(-meter_decay_rate * delta)

func try_consume_ability_meter(amount: float) -> bool:
	if ability_meter >= amount:
		ability_meter -= amount
		SignalBus.ability_meter_changed.emit(ability_meter, MAX_ABILITY_METER)
		return true
	return false

func _unhandled_input(event: InputEvent) -> void:
	if input_locked:
		return
	if event.is_action_pressed("ability_ultimate"):
		try_arm_bass_drop()

## Arms Bass Drop if the meter is completely full. Does not consume the meter yet —
## it detonates (and only then zeroes the meter) on the next downbeat.
func try_arm_bass_drop() -> bool:
	if bass_drop_armed:
		return false
	if ability_meter < MAX_ABILITY_METER:
		return false
	bass_drop_armed = true
	SignalBus.bass_drop_armed.emit(true)
	_update_rest_rim()
	return true

func _on_downbeat(_layer: String, _measure_index: int) -> void:
	if not bass_drop_armed:
		return
	_detonate_bass_drop()

func _detonate_bass_drop() -> void:
	bass_drop_armed = false
	SignalBus.bass_drop_armed.emit(false)
	_update_rest_rim()
	ability_meter = 0.0
	SignalBus.ability_meter_changed.emit(ability_meter, MAX_ABILITY_METER)

	var dmg_info := DamageInfo.new()
	dmg_info.amount = tuning.bass_drop_damage
	dmg_info.knockback = bass_drop_knockback
	dmg_info.stun = bass_drop_stun
	dmg_info.is_shield_breaker = true
	dmg_info.is_guard_breaking = true
	dmg_info.is_ability_hit = true
	dmg_info.source = self

	for hurtbox in get_tree().get_nodes_in_group("enemy_hurtbox"):
		if not is_instance_valid(hurtbox):
			continue
		if global_position.distance_to(hurtbox.global_position) <= tuning.bass_drop_radius:
			hurtbox.receive_hit(dmg_info)

	SignalBus.camera_shake_requested.emit(0.3, 0.4)
	SignalBus.momentazo_requested.emit(BASS_DROP_HIT_STOP_DURATION, BASS_DROP_HIT_STOP_SCALE)
	SignalBus.screen_flash_requested.emit(BASS_DROP_FLASH_ALPHA, BASS_DROP_FLASH_SECONDS)
	_spawn_bass_drop_ring()

## F9: one-shot shock ring at Nick's feet (Bass Drop fires at most once per full meter, so
## it is created and freed rather than pooled). Parented to Nick's parent so it stays where
## the drop landed while he moves.
## P10: the ring itself is vfx/shock_ring.gd (HDR, fades over its last 40 %), shared with
## the Headliner's phase-2 slam.
func _spawn_bass_drop_ring() -> MeshInstance3D:
	if not is_inside_tree():
		return null
	return ShockRingScript.spawn(get_parent(), global_position - Vector3(0.0, FEET_OFFSET, 0.0), tuning.bass_drop_radius, BASS_DROP_RING_COLOR, BASS_DROP_RING_SECONDS, "BassDropRing")

## H3: a checkpoint respawn hands Nick back in a clean state -- Idle, idle clip, no stale
## buffers, no armed Bass Drop, no dodge cooldown, at rest. GameManager has already
## teleported him and granted the grace (HealthComponent.grace_invincible -- I2: a dodge
## state exit() only clears its own i-frames, so it cannot cancel the grace).
func _on_player_respawned() -> void:
	# State first: a dodge state exit() starts the cooldown.
	if state_machine:
		state_machine.transition_to("StateIdle")
	pending_hurt = null
	set_commit_vulnerable(false)
	input_locked = false # K11: the death beat is over
	set_dodge_iframes(false) # K8: never respawn with the enemy-pass mask
	velocity = Vector3.ZERO
	consume_jump_buffer()
	clear_coyote_time()
	clear_dodge_buffer()
	clear_attack_buffer()
	pending_attack_heavy = false
	_dodge_cooldown_timer = 0.0
	bass_drop_armed = false
	SignalBus.bass_drop_armed.emit(false)
	if animation_controller:
		animation_controller.play("idle")
	if character_visual:
		character_visual.reset_dissolve() # D38 (a): whole again
	_update_rest_rim()

## D38 (a): a new run never starts on a dissolved Nick.
func _on_run_started() -> void:
	if character_visual:
		character_visual.reset_dissolve()

## K11 (D20): the death beat. Input locks at once (no press is recorded, movement reads
## zero) and Nick enters StateDead, which holds the death clip until the respawn
## (_on_player_respawned) -- GameManager.begin_death_beat times the 0.9 s. The transition
## is deferred: a lethal Hitbox overlap lands here inside the physics flush, and leaving a
## dodge state restores the body mask.
func _on_died() -> void:
	input_locked = true
	clear_dodge_buffer()
	clear_attack_buffer()
	consume_jump_buffer()
	pending_attack_heavy = false
	pending_hurt = null
	set_commit_vulnerable(false)
	# D38 (a): one white flash on the lethal hit (skipped under Reduce Flashes), then the body
	# dissolves in real time under the death card.
	if not GameManager.reduce_flashes():
		SignalBus.screen_flash_requested.emit(DEATH_FLASH_ALPHA, DEATH_FLASH_SECONDS)
	if character_visual:
		character_visual.play_dissolve(DEATH_DISSOLVE_SECONDS)
	if state_machine and state_machine.get_node_or_null("StateDead"):
		state_machine.transition_to.call_deferred("StateDead")
	elif animation_controller:
		animation_controller.play_once("death")

func _on_damaged(info: DamageInfo) -> void:
	# I1: a stunning hit staggers Nick (StateHurt plays hit_react fitted to the stagger);
	# a zero-stun hit only flinches, with no state change (J3: see _play_flinch).
	var staggers := is_staggered_by(info)
	if not staggers:
		_play_flinch()
	SignalBus.player_damaged.emit(info)
	# F6: make every hit taken read — HP and shield losses alike.
	SignalBus.hit_stop_requested.emit(DAMAGE_HIT_STOP_DURATION, DAMAGE_HIT_STOP_SCALE)
	SignalBus.camera_shake_requested.emit(DAMAGE_SHAKE_STRENGTH, DAMAGE_SHAKE_DURATION)
	if character_visual:
		character_visual.flash_rim(Color.WHITE, DAMAGE_FLASH_STRENGTH, DAMAGE_FLASH_SECONDS)
	if staggers:
		_enter_hurt(info)

## I1: a hit that got through (i-frames and the respawn grace never reach here) staggers
## Nick when it carries stun, he survives it, and it is not his own fall damage.
func is_staggered_by(info: DamageInfo) -> bool:
	if info == null or info.stun <= 0.0 or info.source == self:
		return false
	return health_component != null and health_component.current_health > 0.0

## J3: the zero-stun flinch plays only in a resting state (a PlayerState with an anim_key:
## Idle/Run/Airborne) -- never over a live swing or a dodge clip -- fitted to FLINCH_SECONDS,
## then back to the state's own clip.
func _play_flinch() -> void:
	if animation_controller == null or state_machine == null:
		return
	var state: Variant = state_machine.get("current_state")
	if not (state is PlayerState) or (state as PlayerState).anim_key == "":
		return
	animation_controller.play_once_fitted("hit_react", FLINCH_SECONDS)

## I1: hands the hit to StateHurt. A second stagger while already hurt restarts it.
func _enter_hurt(info: DamageInfo) -> void:
	if state_machine == null:
		return
	var hurt: Node = state_machine.get_node_or_null("StateHurt")
	if hurt == null:
		return
	pending_hurt = info
	if state_machine.current_state == hurt:
		hurt.enter()
	else:
		state_machine.transition_to("StateHurt")

## F6: below LOW_HP_FRACTION the rim pulses toward magenta on every primary beat.
func _on_beat(layer: String, _beat_index: int) -> void:
	if layer != "primary" or character_visual == null:
		return
	if is_low_health():
		character_visual.flash_rim(LOW_HP_PULSE_COLOR, LOW_HP_PULSE_STRENGTH, LOW_HP_PULSE_SECONDS)

func is_low_health() -> bool:
	var hc := health_component
	return hc.max_health > 0.0 and hc.current_health > 0.0 and hc.current_health / hc.max_health < LOW_HP_FRACTION

## The rim Nick rests at: white-hot while Bass Drop is armed (F9), pale cyan while
## invincible, otherwise his authored cyan. Flashes (damage, low-HP pulse) play on top and
## return to it.
func _update_rest_rim() -> void:
	if character_visual == null:
		return
	var key := "default"
	if bass_drop_armed:
		key = "bass_drop_armed"
	elif commit_vulnerable:
		key = "commit_vulnerable"
	elif health_component.is_invincible:
		key = "invincible"
	if key == _rest_rim_key:
		return
	_rest_rim_key = key
	match key:
		"bass_drop_armed":
			character_visual.update_rim_color(Color.WHITE)
			character_visual.update_rim_strength(BASS_DROP_ARMED_RIM_STRENGTH)
		"commit_vulnerable":
			character_visual.update_rim_color(CharacterVisual.VULNERABLE_RIM_COLOR)
			character_visual.update_rim_strength(COMMIT_RIM_STRENGTH)
		"invincible":
			character_visual.update_rim_color(INVINCIBLE_RIM_COLOR)
			character_visual.update_rim_strength(INVINCIBLE_RIM_STRENGTH)
		_:
			character_visual.update_rim_color(character_visual.get_default_rim_color())
			character_visual.update_rim_strength(character_visual.rim_strength)

## F10: ticks the forgiveness windows and records this frame's jump/dodge presses. Runs
## from _physics_process, before the StateMachine child's physics step (parent first), so
## states always see the press of the current frame through the buffers.
func _tick_input_buffers(delta: float) -> void:
	_coyote_timer = maxf(0.0, _coyote_timer - delta)
	_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)
	_dodge_buffer_timer = maxf(0.0, _dodge_buffer_timer - delta)
	if _dodge_buffer_timer <= 0.0:
		_buffered_dodge_state = ""
	_attack_buffer_timer = maxf(0.0, _attack_buffer_timer - delta)
	if input_locked:
		return # K11: the death beat records no press
	if Input.is_action_just_pressed("jump"):
		buffer_jump()
	if Input.is_action_just_pressed("dash"):
		buffer_dodge("StateDash")
	elif Input.is_action_just_pressed("roll"):
		buffer_dodge("StateRoll")
	if Input.is_action_just_pressed("attack_heavy"):
		buffer_attack(true)
	elif Input.is_action_just_pressed("attack_light"):
		buffer_attack(false)

## H3: latch an attack press (heavy wins over light in the same frame).
func buffer_attack(heavy: bool) -> void:
	_buffered_attack_heavy = heavy
	_attack_buffer_timer = attack_buffer_time

func has_buffered_attack() -> bool:
	return _attack_buffer_timer > 0.0

## Uses up the buffered attack: true if there was one, and pending_attack_heavy now says
## which (StateAttack.enter() reads it).
func take_buffered_attack() -> bool:
	if not has_buffered_attack():
		return false
	pending_attack_heavy = _buffered_attack_heavy
	clear_attack_buffer()
	return true

func clear_attack_buffer() -> void:
	_attack_buffer_timer = 0.0
	_buffered_attack_heavy = false

func buffer_jump() -> void:
	_jump_buffer_timer = jump_buffer_time

func has_buffered_jump() -> bool:
	return _jump_buffer_timer > 0.0

## Uses up the buffered jump; returns whether there was one.
func consume_jump_buffer() -> bool:
	var had := has_buffered_jump()
	_jump_buffer_timer = 0.0
	return had

func start_coyote_time() -> void:
	_coyote_timer = coyote_time

func has_coyote_time() -> bool:
	return _coyote_timer > 0.0

func clear_coyote_time() -> void:
	_coyote_timer = 0.0

func buffer_dodge(state_name: String) -> void:
	_buffered_dodge_state = state_name
	_dodge_buffer_timer = dodge_buffer_time

## The buffered dodge state to enter now ("" if none is buffered or the cooldown still
## runs). Consumes the buffer when it returns a state.
func take_buffered_dodge() -> String:
	if _dodge_buffer_timer <= 0.0 or _buffered_dodge_state == "" or not can_dodge():
		return ""
	var state_name := _buffered_dodge_state
	clear_dodge_buffer()
	return state_name

func clear_dodge_buffer() -> void:
	_dodge_buffer_timer = 0.0
	_buffered_dodge_state = ""

func _physics_process(delta: float) -> void:
	_tick_input_buffers(delta)
	if current_path and current_path.curve:
		# Snap the player X and Z to the closest point on the path to prevent drifting —
		# eased over rail_blend_time right after a rail switch.
		var local_pos = current_path.to_local(global_position)
		var closest_pt = current_path.to_global(current_path.curve.get_closest_point(local_pos))
		if _rail_blend < 1.0:
			_rail_blend = minf(1.0, _rail_blend + delta / maxf(rail_blend_time, 0.001))
			global_position.x = lerpf(global_position.x, closest_pt.x, _rail_blend)
			global_position.z = lerpf(global_position.z, closest_pt.z, _rail_blend)
		else:
			global_position.x = closest_pt.x
			global_position.z = closest_pt.z

	var sliding_off := _slide_off_enemy(delta)

	# Remember the last solid ground so a fall can return Nick there — never a floor that
	# can vanish under him (F14), nor a spot he is being pushed off an enemy from.
	if not sliding_off and is_on_floor() and _is_standing_on_safe_floor():
		last_safe_position = global_position

	# Fell out of the world -> snap back to the last safe ground and pay HP (shield absorbs first;
	# if the bar empties the HealthComponent's universal rule costs a life). No infinite fall, no
	# full level reset.
	if global_position.y < FALL_KILL_Y:
		fall_back_to_safe_ground()

## BL-064: an enemy body is solid, so Nick can land on one and stand there. He is pushed off it
## until gravity brings him down; the states see a normal floor contact and then a fall.
## True on a physics step that pushed him.
func _slide_off_enemy(delta: float) -> bool:
	if not is_on_floor():
		return false
	for body in BodySlideOff.floor_contacts(self):
		if BodySlideOff.is_enemy_body(body):
			BodySlideOff.slide_off(self, body, delta, tuning.slide_off_speed, current_path != null)
			return true
	return false

## J4: the fall contract -- back to the last safe ground for tuning.fall_damage. The cost ignores
## dash/roll i-frames (DamageInfo.ignores_iframes: a dash off the edge still pays) but not
## the respawn grace, so a respawn-fall loop cannot double-charge. A survivable fall shows
## the SIGNAL LOST cue and grants a short grace; a fall that costs a life leaves the grace to
## the life-loss respawn.
func fall_back_to_safe_ground() -> void:
	global_position = last_safe_position
	velocity = Vector3.ZERO
	can_double_jump = double_jump_unlocked
	if health_component.current_health <= 0.0:
		return # K11: already dead (the death beat) -- just stop the fall
	if health_component.grace_invincible:
		return # still inside a grace: no charge, and the running grace is not shortened
	var fall_hit := DamageInfo.new()
	fall_hit.amount = tuning.fall_damage
	fall_hit.source = self
	fall_hit.ignores_iframes = true
	health_component.take_damage(fall_hit)
	SignalBus.banner_requested.emit(FALL_BANNER % int(tuning.fall_damage), FALL_BANNER_HOLD)
	if health_component.current_health > 0.0:
		var gm = get_node_or_null("/root/GameManager")
		if gm:
			gm.grant_respawn_grace(health_component, tuning.fall_grace)

## K10 (D21): the ground ring shows only while Nick is off-rail (top-down). Called by the
## current_path setter too, so it may run before the ring child exists.
func _update_ground_ring() -> void:
	var ring := get_node_or_null(GROUND_RING_NODE) as Node3D
	if ring:
		ring.visible = current_path == null

## F14: false when anything underfoot is an unsafe floor or an enemy body (it moves and dies --
## never a fall-return point; checked here, not in is_unsafe_floor(), which is about level
## geometry), and when nothing is underfoot at all (a stale is_on_floor()).
func _is_standing_on_safe_floor() -> bool:
	var contacts := BodySlideOff.floor_contacts(self)
	for body in contacts:
		if is_unsafe_floor(body) or BodySlideOff.is_enemy_body(body):
			return false
	return not contacts.is_empty()

## A floor body Nick must not respawn on after a fall: in the unsafe_floor group, or (until
## the level tags it) the PlatformBody of an EscapeCollapsingHazard.
static func is_unsafe_floor(body: Node) -> bool:
	if body == null:
		return false
	if body.is_in_group(UNSAFE_FLOOR_GROUP):
		return true
	return body is StaticBody3D and body.get_parent() is EscapeCollapsingHazard

## Q3: whether Nick has the Double Jump. GameManager decides when it can (a demo run grants
## it without touching the profile); otherwise the profile's unlock.
func is_double_jump_available() -> bool:
	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("double_jump_available"):
		return gm.double_jump_available()
	var sm = get_node_or_null("/root/SaveManager")
	return sm != null and sm.profile != null and sm.profile.double_jump_unlocked

## K11 (D20) / Q2: the death beat length from the tuning resource. GameManager.begin_death_beat
## reads it (V13) through the "player" group; its DEATH_BEAT_SECONDS is only the fallback.
func death_beat_seconds() -> float:
	return tuning.death_beat_seconds

func apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * gravity_multiplier * delta
	else:
		can_double_jump = double_jump_unlocked

func get_movement_input() -> Vector2:
	if input_locked:
		return Vector2.ZERO # K11: the death beat
	# The real gameplay actions (A/D, arrows, D-pad, left stick) — not the ui_* menu ones.
	var x := Input.get_axis("move_left", "move_right")
	# GDD §3.1: while plane-locked to a Path3D (side-scroll), up/down do nothing — they
	# must not flip facing or enter StateRun while Nick stands still.
	if current_path != null:
		return Vector2(x, 0.0)
	return Vector2(x, Input.get_axis("move_up", "move_down"))

func get_path_direction(input_dir: Vector2) -> Vector3:
	if not current_path or not current_path.curve:
		return Vector3(input_dir.x, 0, input_dir.y).normalized() * input_dir.length()
		
	var local_pos = current_path.to_local(global_position)
	var offset = current_path.curve.get_closest_offset(local_pos)
	
	# Sample a point slightly ahead to get the tangent direction
	var current_pt = current_path.to_global(current_path.curve.sample_baked(offset))
	var next_pt = current_path.to_global(current_path.curve.sample_baked(offset + 0.1))
	
	var dir = (next_pt - current_pt).normalized()
	dir.y = 0
	# For Path3D, only the X input moves us along the path
	return dir * input_dir.x

## `snap` turns at once instead of easing (I3: an attack must swing where the stick points,
## and the hitboxes ride on the mesh).
func face_direction(direction: float, snap: bool = false) -> void:
	if direction == 0:
		return
	is_facing_right = direction > 0
	# Smooth rotation for the 3D MeshInstance3D parent to face left/right.
	# This correctly propagates rotation to both the KatanaHitbox and the CharacterVisual.
	var target_rotation = PI / 2.0 if is_facing_right else -PI / 2.0
	mesh.rotation.y = target_rotation if snap else lerp_angle(mesh.rotation.y, target_rotation, 0.2)
