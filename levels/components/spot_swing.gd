extends SpotLight3D

## AA-R3 (D41): the Zone 10 truss spotlights sweep +-swing_degrees over one bar, on the beat,
## ONLY while the Headliner is active. The swing starts on `boss_spawned` and stops (aim restored)
## on `boss_died`, `boss_reset` and `player_respawned`. The dormant foreshadow aim
## (ElevatorEncounter.begin_boss_foreshadow) is untouched: nothing here runs before the boss spawns.
## The sweep is a yaw about the parent's up axis applied on top of the authored transform, so the
## elevator's own restore of the authored aim and this script never fight over a stale transform.
## No class_name on purpose (attached from the scene by path).

@export var swing_degrees: float = 12.0
## +1 sweeps one way, -1 the mirror (the two spots criss-cross).
@export var swing_direction: float = 1.0
@export var beats_per_bar: int = 4

var swinging: bool = false
## Current sweep offset in degrees; the setter re-poses the light from its authored transform.
var swing_yaw: float = 0.0:
	set(value):
		swing_yaw = value
		if _has_rest:
			transform = Transform3D(Basis(Vector3.UP, deg_to_rad(value)) * _rest_transform.basis, _rest_transform.origin)

var _rest_transform: Transform3D
var _has_rest: bool = false
var _beat_in_bar: int = 0
var _tween: Tween

func _ready() -> void:
	_rest_transform = transform
	_has_rest = true
	if not SignalBus.boss_spawned.is_connected(_on_boss_spawned):
		SignalBus.boss_spawned.connect(_on_boss_spawned)
	if not SignalBus.boss_died.is_connected(stop_swing):
		SignalBus.boss_died.connect(stop_swing)
	if not SignalBus.boss_reset.is_connected(stop_swing):
		SignalBus.boss_reset.connect(stop_swing)
	if not SignalBus.player_respawned.is_connected(stop_swing):
		SignalBus.player_respawned.connect(stop_swing)
	if not SignalBus.beat.is_connected(_on_beat):
		SignalBus.beat.connect(_on_beat)

func _on_boss_spawned(_boss_name: String) -> void:
	start_swing()

func start_swing() -> void:
	if swinging:
		return
	swinging = true
	_beat_in_bar = 0
	swing_yaw = 0.0

## Ends the sweep and puts the light back on its authored aim. A no-op when not swinging, so a
## respawn during the dormant foreshadow leaves the elevator's aim handling alone.
func stop_swing() -> void:
	if not swinging:
		return
	swinging = false
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
	swing_yaw = 0.0

func _on_beat(layer: String, _beat_index: int) -> void:
	if not swinging or layer != "primary" or beats_per_bar <= 0:
		return
	# One sine cycle per bar: +peak after beat 1, centre, -peak after beat 3, centre.
	var phase := float(_beat_in_bar + 1) / float(beats_per_bar)
	_beat_in_bar = (_beat_in_bar + 1) % beats_per_bar
	var target := sin(TAU * phase) * swing_degrees * swing_direction
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	var beat_seconds := 60.0 / maxf(Conductor.bpm, 1.0)
	_tween.tween_property(self, "swing_yaw", target, beat_seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
