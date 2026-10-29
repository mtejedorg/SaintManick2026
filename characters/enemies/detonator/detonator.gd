extends CharacterBody3D

## AA-M2 (D45): the Detonator, an explosive grunt built on the Runner's body. It chases; within
## stats.fuse_trigger_range it lights a stats.fuse_beats-beat fuse (white-hot rim every fuse beat,
## a growing swell, the orange blast footprint on the floor) and bursts ON the beat the fuse runs
## out: stats.damage to everything inside stats.blast_radius -- Nick AND the other enemies, through
## the normal Hurtbox path (the Bass Drop pattern: the "player_hurtbox" / "enemy_hurtbox" groups).
## Killed before the fuse ends -> no burst. Knocking or launching it into its friends is the counter.
## It has no melee. (No class_name on purpose: the global class cache only refreshes on an editor
## scan; GameManager.killer_name falls back to the node name, "Detonator" -> "DETONATOR".)

@export var stats: EnemyStats
## H2: scene-placed Detonators that must not wake through walls (same contract as the Runner).
@export var wake_zone: String = ""

@onready var health_component: HealthComponent = $HealthComponent
## Never armed: it only lends its sphere to the telegraph footprint (the blast uses the groups).
@onready var hitbox: Hitbox3D = $Hitbox3D
@onready var mesh_instance: MeshInstance3D = $MeshInstance3D
@onready var character_visual: CharacterVisual = $MeshInstance3D
@onready var animator = get_node_or_null("EnemyAnimator")
var combat_comp: Node = null

const TelegraphZoneScript := preload("res://vfx/telegraph_zone.gd")
const ShockRingScript := preload("res://vfx/shock_ring.gd")
var telegraph_zone: Node3D = null

## Orange is the explosives accent (CLAUDE.md palette).
const ORANGE := Color(1.0, 0.55, 0.1, 1.0)
const FACING_TURN_WEIGHT := 0.2
const FACING_MIN_SPEED := 0.1
## Closer than this (m) the Detonator stops pushing into Nick and just waits for the fuse.
const STOP_DISTANCE := 0.8
## The fuse swell: on fuse beat k the body pulses to 1 + FUSE_SWELL_STEP * k and settles at
## 1 + FUSE_SETTLE_STEP * k, so the pulse visibly rises toward the burst.
const FUSE_SWELL_STEP := 0.10
const FUSE_SETTLE_STEP := 0.04
const SWELL_UP_SECONDS := 0.1
const SWELL_DOWN_SECONDS := 0.2
## The orange ring the burst leaves, and the shake that goes with it.
const RING_SECONDS := 0.35
const RING_NAME := "DetonatorRing"
const BURST_SHAKE_STRENGTH := 0.25
const BURST_SHAKE_DURATION := 0.25

var player: Node3D
var is_active: bool = false
## True from the beat the fuse is lit until it bursts or the Detonator dies.
var is_fusing: bool = false
## Fuse beats still to run (stats.fuse_beats when lit; the burst fires on the beat it reaches 0).
var fuse_beats_left: int = 0
var has_burst: bool = false
var _base_scale: Vector3 = Vector3.ONE
var _swell_tween: Tween = null
var _feet_offset: float = 0.0

func _ready() -> void:
	var combat_script = load("res://_core/components/enemy_combat_component.gd")
	if combat_script:
		combat_comp = combat_script.new()
		combat_comp.name = "EnemyCombatComponent"
		add_child(combat_comp)
		if animator:
			combat_comp.connect("stun_started", Callable(animator, "on_stun_started"))

	if not stats:
		stats = load("res://characters/enemies/detonator/detonator_stats.tres")

	health_component.max_health = stats.max_health
	health_component.current_health = stats.max_health
	health_component.died.connect(_on_died)

	hitbox.is_active = false
	telegraph_zone = TelegraphZoneScript.attach(self, hitbox, ORANGE)
	_base_scale = mesh_instance.scale
	player = get_tree().current_scene.get_node_or_null("Player")
	_feet_offset = EnemyStats.feet_offset_of(self)
	SignalBus.beat.connect(_on_beat)
	if wake_zone != "":
		SignalBus.zone_entered.connect(_on_zone_entered)

func _physics_process(delta: float) -> void:
	if _check_kill_plane():
		return
	if not is_on_floor():
		velocity += get_gravity() * delta

	if not combat_comp.is_stunned():
		if not is_active:
			velocity.x = move_toward(velocity.x, 0, 20 * delta)
			velocity.z = move_toward(velocity.z, 0, 20 * delta)
		elif player and is_on_floor():
			var dist := global_position.distance_to(player.global_position)
			if dist > STOP_DISTANCE:
				var dir := (player.global_position - global_position).normalized()
				dir.y = 0
				# H2/J11: never chase off a ledge; slide along the edge toward the player's depth.
				var move := EnemyStats.chase_direction(self, dir, _feet_offset, player.global_position.z - global_position.z)
				velocity.x = move.x * stats.speed
				velocity.z = move.z * stats.speed
			else:
				velocity.x = move_toward(velocity.x, 0, 10 * delta)
				velocity.z = move_toward(velocity.z, 0, 10 * delta)

	_update_facing()
	move_and_slide()

## Seconds the whole fuse lasts at the Conductor's current tempo.
func fuse_seconds() -> float:
	return float(stats.fuse_beats) * 60.0 / maxf(Conductor.bpm, 1.0)

func _on_beat(layer: String, _beat_index: int) -> void:
	if layer != "primary" or has_burst or health_component.current_health <= 0.0:
		return
	_update_aggro()
	if not is_active:
		return
	if is_fusing:
		# A stun does not defuse it: a knocked-back Detonator still goes off where it lands.
		fuse_beats_left -= 1
		if fuse_beats_left <= 0:
			_burst()
		else:
			_fuse_cue(stats.fuse_beats - fuse_beats_left + 1)
		return
	if combat_comp.is_stunned() or player == null or not is_instance_valid(player):
		return
	if global_position.distance_to(player.global_position) <= stats.fuse_trigger_range:
		_light_fuse()

func _light_fuse() -> void:
	is_fusing = true
	fuse_beats_left = stats.fuse_beats
	_fuse_cue(1)
	# The blast footprint fills in across the whole fuse.
	if telegraph_zone != null and is_instance_valid(telegraph_zone):
		telegraph_zone.show_telegraph(fuse_seconds())

## Fuse beat `step` (1 = lit): white-hot rim for the beat and a swell that rises with the step.
func _fuse_cue(step: int) -> void:
	character_visual.flash_telegraph()
	_swell(step)

func _swell(step: int) -> void:
	if _swell_tween and _swell_tween.is_valid():
		_swell_tween.kill()
	mesh_instance.scale = _base_scale
	_swell_tween = create_tween()
	_swell_tween.tween_property(mesh_instance, "scale", _base_scale * (1.0 + FUSE_SWELL_STEP * step), SWELL_UP_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_swell_tween.tween_property(mesh_instance, "scale", _base_scale * (1.0 + FUSE_SETTLE_STEP * step), SWELL_DOWN_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

## The burst: stats.damage to every hurtbox (Nick's and the enemies', itself excepted) within
## stats.blast_radius, an orange shock ring at the feet, then the Detonator is gone. No scrap --
## it spent itself.
func _burst() -> void:
	if has_burst:
		return
	has_burst = true
	is_fusing = false
	fuse_beats_left = 0
	TelegraphZoneScript.hide_zone(telegraph_zone)
	blast()
	SignalBus.camera_shake_requested.emit(BURST_SHAKE_STRENGTH, BURST_SHAKE_DURATION)
	if is_inside_tree():
		ShockRingScript.spawn(get_parent(), global_position - Vector3(0.0, _feet_offset, 0.0), stats.blast_radius, ORANGE, RING_SECONDS, RING_NAME)
	_die(false)

## The area damage on its own (tests drive it directly). Returns the hurtboxes it hit.
func blast() -> Array[Node]:
	var info := DamageInfo.new()
	info.amount = stats.damage
	info.knockback = stats.knockback
	info.stun = stats.stun
	info.source = self
	var hit: Array[Node] = []
	for group: String in ["player_hurtbox", "enemy_hurtbox"]:
		for hurtbox in get_tree().get_nodes_in_group(group):
			if not is_instance_valid(hurtbox) or hurtbox.owner == self:
				continue
			if global_position.distance_to((hurtbox as Node3D).global_position) <= stats.blast_radius:
				hurtbox.receive_hit(info)
				hit.append(hurtbox)
	return hit

func _update_facing() -> void:
	if not is_active or combat_comp.is_stunned():
		return
	var side := 0.0
	if absf(velocity.x) > FACING_MIN_SPEED:
		side = signf(velocity.x)
	elif player and is_instance_valid(player):
		side = signf(player.global_position.x - global_position.x)
	if side == 0.0:
		return
	mesh_instance.rotation.y = lerp_angle(mesh_instance.rotation.y, side * PI / 2.0, FACING_TURN_WEIGHT)

func _update_aggro() -> void:
	if is_active or wake_zone != "" or not player or not is_instance_valid(player):
		return
	if global_position.distance_to(player.global_position) <= stats.aggro_range:
		is_active = true

func _on_zone_entered(zone_name: String) -> void:
	if is_active or wake_zone == "":
		return
	if EnemyStats.zone_number(zone_name) == wake_zone.to_int():
		is_active = true

func _check_kill_plane() -> bool:
	if global_position.y < EnemyStats.KILL_PLANE_Y:
		queue_free()
		return true
	return false

## Killed (by Nick, a friend's burst, a hazard): the fuse dies with it -- no burst.
func _on_died() -> void:
	if has_burst:
		return
	_die(true)

## The shared exit: the fuse and footprint are cleared, the kill is announced, the body plays the
## death tween and frees. `award_scrap` is false for a self-detonation.
func _die(award_scrap: bool) -> void:
	is_fusing = false
	fuse_beats_left = 0
	if _swell_tween and _swell_tween.is_valid():
		_swell_tween.kill()
	TelegraphZoneScript.hide_zone(telegraph_zone)
	if award_scrap:
		GameManager.add_scrap(stats.scrap)
	SignalBus.enemy_died.emit(global_position)
	if animator:
		animator.on_died()
	if combat_comp:
		combat_comp.play_death_and_free(character_visual)
	else:
		queue_free()
