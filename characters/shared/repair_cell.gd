extends Area3D

## AA-M3 (D46): the Repair Cell, a small pooled pickup the Bruiser and the Enforcer drop on death.
## Walking Nick over it restores heal_amount HP (one battery segment) through
## HealthComponent.heal() and announces SignalBus.repair_cell_collected for the HUD/VFX. Bobs on
## the primary beat, vanishes after lifetime_seconds. A cell stays on the floor while Nick is at
## full HP (it is not wasted). Pooled through _core/pool/object_pool.gd: drop_at() finds or builds
## the "RepairCellPool" under the tree root and acquires one.
## (No class_name on purpose: the global class cache only refreshes on an editor scan.)

const SCENE_PATH := "res://characters/shared/repair_cell.tscn"
const POOL_NAME := "RepairCellPool"
## Cells live at once rarely exceed a couple (two Bruisers + an Enforcer per zone at most).
const POOL_SIZE := 3
## Lift above the dead enemy's feet.
const DROP_LIFT := 0.7
## The beat bob: the capsule rises this far on the beat and settles back over one beat.
const BOB_HEIGHT := 0.25
const SPIN_SPEED := 2.0

@export var heal_amount: float = 10.0
@export var lifetime_seconds: float = 20.0

@onready var visual: Node3D = get_node_or_null("Visual") as Node3D

var _active: bool = false
var _life: float = 0.0
var _bob_tween: Tween = null
var _visual_base_y: float = 0.0

## Drops one cell at `enemy`'s feet. Deferred: an enemy's death runs inside a physics flush
## (Hitbox area_entered), where building Area3Ds or flipping monitoring is not allowed.
static func drop_at(enemy: Node3D) -> void:
	if enemy == null or not enemy.is_inside_tree():
		return
	# The pool lives under the tree root, not the level: it survives a respawn / scene change (a cell
	# expires on its own 20 s timer) and is not counted as a projectile pool of the slice.
	var host: Node = enemy.get_tree().root
	var feet := enemy.global_position - Vector3(0.0, EnemyStats.feet_offset_of(enemy), 0.0)
	_drop_now.bind(host, feet + Vector3(0.0, DROP_LIFT, 0.0)).call_deferred()

## `host` is untyped on purpose: a typed Node parameter cannot take an object freed since the call was
## queued (the scene changed between the kill and the deferred drop).
static func _drop_now(host, position: Vector3) -> void:
	if not is_instance_valid(host) or not (host as Node).is_inside_tree():
		return
	var pool := (host as Node).get_node_or_null(POOL_NAME) as ObjectPool
	if pool == null:
		pool = ObjectPool.new()
		pool.name = POOL_NAME
		pool.template = load(SCENE_PATH) as PackedScene
		pool.initial_pool_size = POOL_SIZE
		(host as Node).add_child(pool)
	var cell := pool.acquire()
	if cell != null:
		(cell as Node3D).global_position = position

func _ready() -> void:
	add_to_group("repair_cell")
	if visual:
		_visual_base_y = visual.position.y
	body_entered.connect(_on_body_entered)
	SignalBus.beat.connect(_on_beat)

## ObjectPool hooks.
func on_acquire() -> void:
	_active = true
	_life = lifetime_seconds

func on_release() -> void:
	_active = false
	if _bob_tween and _bob_tween.is_valid():
		_bob_tween.kill()
	_bob_tween = null
	if visual:
		visual.position.y = _visual_base_y

func is_active_cell() -> bool:
	return _active

func _physics_process(delta: float) -> void:
	if not _active:
		return
	_life -= delta
	if visual:
		visual.rotate_y(SPIN_SPEED * delta)
	if _life <= 0.0:
		_return_to_pool()

func _on_beat(layer: String, _beat_index: int) -> void:
	if layer != "primary" or not _active or visual == null or not is_inside_tree():
		return
	if _bob_tween and _bob_tween.is_valid():
		_bob_tween.kill()
	var beat_seconds := 60.0 / maxf(Conductor.bpm, 1.0)
	visual.position.y = _visual_base_y
	_bob_tween = create_tween()
	_bob_tween.tween_property(visual, "position:y", _visual_base_y + BOB_HEIGHT, beat_seconds * 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_bob_tween.tween_property(visual, "position:y", _visual_base_y, beat_seconds * 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func _on_body_entered(body: Node3D) -> void:
	if _active and body.is_in_group("player"):
		collect(body)

## Heals `body` (Nick) through its HealthComponent. Returns the HP restored; 0 leaves the cell
## where it is (full health, a dead Nick, no HealthComponent).
func collect(body: Node) -> float:
	if not _active:
		return 0.0
	var hc := body.get("health_component") as HealthComponent
	if hc == null:
		return 0.0
	var healed := hc.heal(heal_amount)
	if healed <= 0.0:
		return 0.0
	SignalBus.repair_cell_collected.emit(global_position, healed)
	_return_to_pool.call_deferred()
	return healed

func _return_to_pool() -> void:
	var pool := get_parent() as ObjectPool
	if pool:
		pool.release(self)
	else:
		on_release()
		queue_free()
