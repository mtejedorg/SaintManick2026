## VFX Manager — lives as a Node in vertical_slice.tscn.
## Maintains pools of hit spark and enemy death particle bursts and dispatches
## them on SignalBus events so individual scenes never instantiate/free VFX nodes.
extends Node

const POOL_SIZE_SPARK: int = 12
const POOL_SIZE_DEATH: int = 8
## AA-U5 (D57): pooled floating damage numbers (vfx/damage_popup.gd).
const POOL_SIZE_POPUP: int = 12
## Where a popup starts above the hit while only the attacker is known (re-anchored on hit_landed).
const POPUP_LIFT := 0.4
const BLOCK_TEXT := "BLOCK"
## P7: shield-break burst.
const SHIELD_BREAK_SPARKS: int = 3
const SHIELD_BREAK_SHAKE_STRENGTH := 0.12
const SHIELD_BREAK_SHAKE_DURATION := 0.15

const HIT_SPARK_SCENE := preload("res://vfx/hit_spark.tscn")
const ENEMY_DEATH_SCENE := preload("res://vfx/enemy_death.tscn")
const DAMAGE_POPUP_SCENE := preload("res://vfx/damage_popup.tscn")
const DamagePopup := preload("res://vfx/damage_popup.gd")
## Batch U: the motion layer. Both are plain nodes this manager owns (no per-use instancing):
## Nick's katana trail / dash streak / landing dust, and the neon trim flicker.
const PlayerMotionFxScript := preload("res://vfx/player_motion_fx.gd")
const NeonFlickerScript := preload("res://vfx/neon_flicker.gd")

## Neon palette
const COLOR_CYAN    := Color(0.0,   0.961, 1.0,   1.0)  # #00F5FF  light attack
const COLOR_MAGENTA := Color(1.0,   0.0,   0.667, 1.0)  # #FF00AA  (enemy colour; no longer a spark colour)
const COLOR_AMBER   := Color(1.0,   0.7,   0.2,   1.0)  # heavy attack (X5: magenta clashed with the amber trail)
const COLOR_RED     := Color(1.0,   0.15,  0.1,   1.0)  # boss hits: amber core, red edge
const COLOR_WHITE   := Color(1.0,   1.0,   1.0,   1.0)
const COLOR_STEEL   := Color(0.55,  0.65,  0.8,   1.0)  # cold steel clink: blocked hit

var _spark_pool: Array[GPUParticles3D] = []
var _death_pool: Array[GPUParticles3D] = []
var _popup_pool: Array[DamagePopup] = []
var _spark_busy: Array[bool] = []
var _death_busy: Array[bool] = []
## V6: where the last enemy died (the boss death bursts land there).
var _last_death_position: Vector3 = Vector3.ZERO
var _has_death_position: bool = false
## V6: pooled bursts fired over a boss kill (on top of the one its enemy_died already gives).
const BOSS_DEATH_BURSTS: int = 3
var motion_fx: Node = null
var neon_flicker: Node = null
## X5: who swung last (set by player_hit_landed, which Hurtbox3D emits just before hit_blocked).
## Gives a hit_blocked spark a direction (hit_blocked carries only a position).
var _last_attacker: Node3D = null
var _last_attacker_frame: int = -1
## AA-U5: the amount popup spawned by this frame's player_hit_landed, re-anchored by hit_landed.
var _frame_popup: DamagePopup = null
var _frame_popup_frame: int = -1

func _ready() -> void:
	_build_pool(HIT_SPARK_SCENE, _spark_pool, _spark_busy, POOL_SIZE_SPARK)
	_build_pool(ENEMY_DEATH_SCENE, _death_pool, _death_busy, POOL_SIZE_DEATH)
	for i in POOL_SIZE_POPUP:
		var popup := DAMAGE_POPUP_SCENE.instantiate() as DamagePopup
		add_child(popup)
		_popup_pool.append(popup)

	SignalBus.hit_landed.connect(_on_hit_landed)
	SignalBus.player_hit_landed.connect(_on_player_hit_landed)
	SignalBus.hit_blocked.connect(_on_hit_blocked)
	SignalBus.enemy_died.connect(_on_enemy_died)
	SignalBus.shield_broken.connect(_on_shield_broken)
	SignalBus.boss_died.connect(_on_boss_died)

	motion_fx = PlayerMotionFxScript.new()
	motion_fx.name = "PlayerMotionFx"
	add_child(motion_fx)
	neon_flicker = NeonFlickerScript.new()
	neon_flicker.name = "NeonFlicker"
	add_child(neon_flicker)

func _build_pool(scene: PackedScene, pool: Array[GPUParticles3D], busy: Array[bool], count: int) -> void:
	for i in count:
		var inst := scene.instantiate() as GPUParticles3D
		add_child(inst)
		pool.append(inst)
		busy.append(false)
		# Use .bind(i) so the captured index is the value at loop time, not a reference.
		inst.burst_finished.connect(_on_burst_finished.bind(busy, i))

func _on_player_hit_landed(damage_info: DamageInfo) -> void:
	_last_attacker = damage_info.source as Node3D if damage_info != null else null
	_last_attacker_frame = Engine.get_process_frames()
	_spawn_amount_popup(damage_info)

## AA-U5: the hit's amount as a floating number -- white for a light hit, amber at or above
## DamageInfo.HEAVY_THRESHOLD (heavy / finisher). A shield-absorbed hit shows BLOCK instead (from
## hit_blocked). Its position is the attacker's until Hurtbox3D's hit_landed (same frame) gives
## the real one.
func _spawn_amount_popup(damage_info: DamageInfo) -> void:
	_frame_popup = null
	if damage_info == null or damage_info.get_meta(Hurtbox3D.SHIELD_ABSORBED_META, false):
		return
	var color := DamagePopup.COLOR_HEAVY if damage_info.amount >= DamageInfo.HEAVY_THRESHOLD else DamagePopup.COLOR_LIGHT
	var origin := Vector3.ZERO
	var attacker := damage_info.source as Node3D
	if attacker != null and attacker.is_inside_tree():
		origin = attacker.global_position + Vector3.UP * (POPUP_LIFT + 1.0)
	_frame_popup = _spawn_popup(str(roundi(damage_info.amount)), color, origin)
	_frame_popup_frame = Engine.get_process_frames()

## Moves this frame's amount popup onto the real hit position.
func _anchor_frame_popup(position: Vector3) -> void:
	if _frame_popup == null or _frame_popup_frame != Engine.get_process_frames() or not _frame_popup.busy:
		return
	_frame_popup.popup(_frame_popup.text, _frame_popup.modulate, position + Vector3.UP * POPUP_LIFT)
	_frame_popup = null

## Takes a free pooled popup (null when all POOL_SIZE_POPUP are in flight, or Reduce Flashes is on).
func _spawn_popup(message: String, color: Color, world_pos: Vector3) -> DamagePopup:
	if GameManager.reduce_flashes():
		return null
	for popup in _popup_pool:
		if not popup.busy:
			popup.popup(message, color, world_pos)
			return popup
	return null

## How many popups are currently on screen (tests).
func active_popups() -> Array[DamagePopup]:
	var active: Array[DamagePopup] = []
	for popup in _popup_pool:
		if popup.busy:
			active.append(popup)
	return active

## X5 palette. light: cyan/white. heavy: amber/cyan. boss target (Enforcer/Headliner): amber/red
## whatever the weight. Returns [primary, secondary].
static func palette_for(hit_type: String, boss: bool) -> Array:
	if boss:
		return [COLOR_AMBER, COLOR_RED]
	if hit_type == "light":
		return [COLOR_CYAN, COLOR_WHITE]
	return [COLOR_AMBER, COLOR_CYAN]

## hit_type: "light" / "heavy"; `normal` = attacker -> target (X5; zero = unknown -> omni burst).
func _on_hit_landed(position: Vector3, hit_type: String, normal: Vector3 = Vector3.ZERO) -> void:
	_anchor_frame_popup(position)
	var colors := palette_for(hit_type, _is_boss_hit_at(position))
	_fire_spark(position, colors[0], colors[1], normal)

## A shielded target absorbed the hit: white/steel clink, distinct from the coloured hits.
func _on_hit_blocked(position: Vector3) -> void:
	_spawn_popup(BLOCK_TEXT, DamagePopup.COLOR_BLOCK, position + Vector3.UP * POPUP_LIFT)
	_fire_spark(position, COLOR_WHITE, COLOR_STEEL, _fallback_normal(position))

## Attacker -> target for a hit_blocked spark, from the swing that produced it (same frame only).
func _fallback_normal(position: Vector3) -> Vector3:
	if _last_attacker == null or not is_instance_valid(_last_attacker) or not _last_attacker.is_inside_tree():
		return Vector3.ZERO
	if Engine.get_process_frames() != _last_attacker_frame:
		return Vector3.ZERO
	return (position - _last_attacker.global_position).normalized()

## True when the enemy hurtbox sitting at `position` belongs to the Enforcer or the Headliner.
func _is_boss_hit_at(position: Vector3) -> bool:
	for node in get_tree().get_nodes_in_group("enemy_hurtbox"):
		var hurtbox := node as Node3D
		if hurtbox == null or not hurtbox.global_position.is_equal_approx(position):
			continue
		var host: Node = hurtbox.owner
		if host != null and (host is EnforcerEnemy or host is HeadlinerBoss):
			return true
	return false

func _fire_spark(position: Vector3, primary: Color, secondary: Color, normal: Vector3 = Vector3.ZERO) -> void:
	var idx := _first_free(_spark_busy)
	if idx == -1:
		return  # All slots busy; skip this frame's spark rather than stutter
	_spark_busy[idx] = true
	var spark := _spark_pool[idx]
	spark.set_color(primary, secondary)
	spark.set_direction(normal)
	spark.burst(position)

## P7: a HealthComponent shield broke -- a white/steel burst (SHIELD_BREAK_SPARKS pooled
## sparks, slightly spread) and a short shake.
func _on_shield_broken(position: Vector3) -> void:
	for i in SHIELD_BREAK_SPARKS:
		var jitter := Vector3(randf_range(-0.3, 0.3), randf_range(0.0, 0.6), randf_range(-0.3, 0.3))
		_fire_spark(position + Vector3.UP + jitter, COLOR_WHITE, COLOR_STEEL)
	SignalBus.camera_shake_requested.emit(SHIELD_BREAK_SHAKE_STRENGTH, SHIELD_BREAK_SHAKE_DURATION)

## V6: a boss kill adds BOSS_DEATH_BURSTS pooled death bursts around where it fell. Deferred so
## the boss's own enemy_died (emitted just before or after boss_died) has set the position.
func _on_boss_died() -> void:
	call_deferred("_fire_boss_death_bursts")

func _fire_boss_death_bursts() -> void:
	if not _has_death_position:
		return
	for i in BOSS_DEATH_BURSTS:
		var jitter := Vector3(randf_range(-1.5, 1.5), randf_range(0.5, 2.5), randf_range(-0.5, 0.5))
		var idx := _first_free(_death_busy)
		if idx == -1:
			return
		_death_busy[idx] = true
		_death_pool[idx].burst(_last_death_position + jitter)

func _on_enemy_died(position: Vector3) -> void:
	_last_death_position = position
	_has_death_position = true
	var idx := _first_free(_death_busy)
	if idx == -1:
		return
	_death_busy[idx] = true
	_death_pool[idx].burst(position)

func _on_burst_finished(busy: Array[bool], idx: int) -> void:
	busy[idx] = false

func _first_free(busy: Array[bool]) -> int:
	for i in busy.size():
		if not busy[i]:
			return i
	return -1
