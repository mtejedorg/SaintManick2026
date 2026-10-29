## Hit spark burst — GPUParticles3D one-shot.
## Color is set via set_color() before restart() is called by the pool.
extends GPUParticles3D

signal burst_finished

## X5: the pooled impact flash (white -> primary, ~1 m billboard, 0.06 s) and the small
## expanding ring. Both are children of hit_spark.tscn, so they ride the same pool slot.
const FLASH_SECONDS := 0.06
const RING_SECONDS := 0.14
const RING_START_SCALE := 0.25
const RING_END_SCALE := 1.0
const HDR := 3.0
## Burst cone half-angle (degrees) around the hit normal, and the omni fallback.
const DIRECTED_SPREAD := 55.0
const OMNI_SPREAD := 180.0

var _timer: float = 0.0
var _active: bool = false
var _owns_material: bool = false
var _flash: MeshInstance3D = null
var _ring: MeshInstance3D = null
var _flash_material: StandardMaterial3D = null
var _ring_material: StandardMaterial3D = null
var _fx_tween: Tween = null
var _primary: Color = Color.WHITE

func _ready() -> void:
	one_shot = true
	emitting = false
	_flash = get_node_or_null("Flash") as MeshInstance3D
	_ring = get_node_or_null("Ring") as MeshInstance3D
	# Per-slot materials: the scene's sub-resources are shared by every pooled instance.
	if _flash and _flash.material_override is StandardMaterial3D:
		_flash_material = _flash.material_override.duplicate() as StandardMaterial3D
		_flash.material_override = _flash_material
		_flash.visible = false
	if _ring and _ring.material_override is StandardMaterial3D:
		_ring_material = _ring.material_override.duplicate() as StandardMaterial3D
		_ring.material_override = _ring_material
		_ring.visible = false

## The process material is duplicated once per slot, then reused (no per-hit allocation).
func _own_material() -> ParticleProcessMaterial:
	var mat := process_material as ParticleProcessMaterial
	if mat and not _owns_material:
		mat = mat.duplicate() as ParticleProcessMaterial
		process_material = mat
		_owns_material = true
	return mat

## X5: aim the burst along `normal` (attacker -> target) in a DIRECTED_SPREAD cone; a zero
## normal restores the omni burst.
func set_direction(normal: Vector3) -> void:
	var mat := _own_material()
	if mat == null:
		return
	if normal.length() > 0.001:
		mat.direction = normal.normalized()
		mat.spread = DIRECTED_SPREAD
	else:
		mat.direction = Vector3.UP
		mat.spread = OMNI_SPREAD

func set_color(primary: Color, secondary: Color) -> void:
	_primary = primary
	var mat := _own_material()
	if mat:
		mat.color = primary
		# Gradient: primary → secondary → transparent
		var grad := GradientTexture1D.new()
		var g := Gradient.new()
		g.set_color(0, primary)
		g.add_point(0.6, secondary)
		g.add_point(1.0, Color(secondary.r, secondary.g, secondary.b, 0.0))
		grad.gradient = g
		mat.color_ramp = grad

func burst(pos: Vector3) -> void:
	global_position = pos
	restart()
	emitting = true
	_timer = lifetime + 0.1
	_active = true
	_play_flash()

## X5: flash (white -> primary over FLASH_SECONDS) + ring (expands and fades over RING_SECONDS).
func _play_flash() -> void:
	if _fx_tween and _fx_tween.is_valid():
		_fx_tween.kill()
	if not is_inside_tree() or (_flash_material == null and _ring_material == null):
		return
	_fx_tween = create_tween().set_parallel(true)
	if _flash_material:
		_flash.visible = true
		_flash_material.albedo_color = Color(HDR, HDR, HDR, 1.0)
		_fx_tween.tween_property(_flash_material, "albedo_color", Color(_primary.r * HDR, _primary.g * HDR, _primary.b * HDR, 0.0), FLASH_SECONDS)
		_fx_tween.tween_callback(_flash.set_visible.bind(false)).set_delay(FLASH_SECONDS)
	if _ring_material:
		_ring.visible = true
		_ring.scale = Vector3.ONE * RING_START_SCALE
		_ring_material.albedo_color = Color(_primary.r * HDR, _primary.g * HDR, _primary.b * HDR, 1.0)
		_fx_tween.tween_property(_ring, "scale", Vector3.ONE * RING_END_SCALE, RING_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_fx_tween.tween_property(_ring_material, "albedo_color:a", 0.0, RING_SECONDS)
		_fx_tween.tween_callback(_ring.set_visible.bind(false)).set_delay(RING_SECONDS)

## True while the flash quad is showing (tests).
func is_flash_visible() -> bool:
	return _flash != null and _flash.visible

func _process(delta: float) -> void:
	if not _active:
		return
	_timer -= delta
	if _timer <= 0.0:
		_active = false
		emitting = false
		burst_finished.emit()
