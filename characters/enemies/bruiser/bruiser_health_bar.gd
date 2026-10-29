extends Node3D

## AA-M4 (D51): the thin health bar under the Bruiser's feet (no other enemy has one). Two stacked
## billboard quads of the same full width: the shield segment (steel-white) above the HP bar
## (magenta). Hidden until the first damage, held while hits keep landing and faded out
## hold_seconds after the last one. Driven by HealthComponent.health_changed / shield_changed;
## only a DROP in either value counts as a hit (shield regeneration must not keep it alive).
## (No class_name on purpose: the global class cache only refreshes on an editor scan.)

## Full bar width (m) -- the quads shrink from their left edge.
@export var bar_width: float = 1.2
## Height (m) of each quad.
@export var bar_height: float = 0.06
## Lift (m) of the HP quad above the floor under the feet; the shield quad sits one bar_height
## (+ quad_gap) above it.
@export var floor_lift: float = 0.1
@export var quad_gap: float = 0.015
## Seconds the bar stays at full strength after the last hit, then the fade-out.
@export var hold_seconds: float = 2.0
@export var fade_seconds: float = 0.4

@onready var hp_quad: MeshInstance3D = $HpQuad
@onready var shield_quad: MeshInstance3D = $ShieldQuad

var _health: HealthComponent = null
var _last_health: float = 0.0
var _last_shield: float = 0.0
var _hold: float = 0.0
var _alpha: float = 0.0
var _hp_material: StandardMaterial3D = null
var _shield_material: StandardMaterial3D = null
var _hp_color: Color
var _shield_color: Color

func _ready() -> void:
	visible = false
	set_process(false)
	# Per-instance meshes and materials (the scene's sub-resources are shared by every Bruiser).
	for quad: MeshInstance3D in [hp_quad, shield_quad]:
		quad.mesh = quad.mesh.duplicate()
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hp_material = (hp_quad.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
	_shield_material = (shield_quad.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
	hp_quad.material_override = _hp_material
	shield_quad.material_override = _shield_material
	_hp_color = _hp_material.albedo_color
	_shield_color = _shield_material.albedo_color
	var owner_body := get_parent() as Node3D
	position.y = floor_lift - (EnemyStats.feet_offset_of(owner_body) if owner_body else 0.0)
	shield_quad.position.y = bar_height + quad_gap
	_set_width(hp_quad, 1.0)
	_set_width(shield_quad, 1.0)

## Follows `health` (the Bruiser's own component, already configured with its HP and shield).
func bind(health: HealthComponent) -> void:
	_health = health
	_last_health = health.current_health
	_last_shield = health.current_shield
	health.health_changed.connect(_on_health_changed)
	health.shield_changed.connect(_on_shield_changed)
	_refresh()

func _on_health_changed(current: float, _max_health: float) -> void:
	var dropped := current < _last_health
	_last_health = current
	_refresh()
	if dropped:
		_touch()

func _on_shield_changed(current: float, _max_shield: float) -> void:
	var dropped := current < _last_shield
	_last_shield = current
	_refresh()
	if dropped:
		_touch()

## A hit landed: show the bar at full strength and restart the hold.
func _touch() -> void:
	_hold = hold_seconds
	_alpha = 1.0
	_apply_alpha()
	visible = true
	set_process(true)

## Hides the bar at once (the Bruiser died, or the fade finished).
func hide_now() -> void:
	_hold = 0.0
	_alpha = 0.0
	visible = false
	set_process(false)

func _process(delta: float) -> void:
	if _hold > 0.0:
		_hold -= delta
		return
	_alpha = maxf(_alpha - delta / maxf(fade_seconds, 0.001), 0.0)
	_apply_alpha()
	if _alpha <= 0.0:
		hide_now()

## Width fractions of the two quads (health / max_health, shield / max_shield).
func hp_fraction() -> float:
	return _fraction(_health.current_health, _health.max_health) if _health else 0.0

func shield_fraction() -> float:
	return _fraction(_health.current_shield, _health.max_shield) if _health else 0.0

static func _fraction(value: float, maximum: float) -> float:
	return clampf(value / maximum, 0.0, 1.0) if maximum > 0.0 else 0.0

func _refresh() -> void:
	if _health == null:
		return
	_set_width(hp_quad, hp_fraction())
	_set_width(shield_quad, shield_fraction())

## Current drawn width (m) of a quad (tests).
func quad_width(quad: MeshInstance3D) -> float:
	return (quad.mesh as QuadMesh).size.x

## Resizes the quad to `fraction` of the full width, keeping its LEFT edge fixed.
func _set_width(quad: MeshInstance3D, fraction: float) -> void:
	var width := bar_width * fraction
	var quad_mesh := quad.mesh as QuadMesh
	quad_mesh.size = Vector2(width, bar_height)
	quad_mesh.center_offset = Vector3(-bar_width * 0.5 + width * 0.5, 0.0, 0.0)
	quad.visible = width > 0.0

func _apply_alpha() -> void:
	if _hp_material:
		_hp_material.albedo_color = Color(_hp_color.r, _hp_color.g, _hp_color.b, _alpha)
	if _shield_material:
		_shield_material.albedo_color = Color(_shield_color.r, _shield_color.g, _shield_color.b, _alpha)

func is_showing() -> bool:
	return visible
