extends Node

# Active meter layers.
# Each layer stores: beats_per_measure, beat_index (total beats), measure_index (total measures), and time_accumulator.
var layers: Dictionary = {
	"primary": {
		"beats_per_measure": 4,
		"beat_index": 0,
		"measure_index": 0,
		"time_accumulator": 0.0
	}
}

@export var bpm: float = 128.0
var target_bpm: float = 128.0
var bpm_ramp_rate: float = 20.0 # BPM change per second

# IntensityController hook stub. Preloaded by path so this autoload parses before the editor
# has registered the class_name.
const IntensityControllerScript := preload("res://_core/intensity_controller.gd")
var intensity_controller: Node = null
## The tempo the world rests at, captured from the exported `bpm` at startup (the Slice's
## ~128, not a canonical BPM). A new run returns here.
var _resting_bpm: float = 128.0

func _ready() -> void:
	target_bpm = bpm
	_resting_bpm = bpm
	SignalBus.run_started.connect(_on_run_started)
	intensity_controller = IntensityControllerScript.new()
	add_child(intensity_controller)

func _process(delta: float) -> void:
	var beat_dt := beat_delta(delta, Engine.time_scale, HitStop.is_stop_running(), HitStop.beat_factor())
	# Smoothly ramp BPM towards target BPM
	if bpm != target_bpm:
		var step := bpm_ramp_rate * beat_dt
		if absf(bpm - target_bpm) <= step:
			bpm = target_bpm
		else:
			bpm += signf(target_bpm - bpm) * step
		SignalBus.tempo_changed.emit(bpm)

	# Update all running meter layers
	for layer_name: String in layers.keys():
		var layer: Dictionary = layers[layer_name]
		var beat_duration := 60.0 / bpm
		layer.time_accumulator += beat_dt
		
		while layer.time_accumulator >= beat_duration:
			layer.time_accumulator -= beat_duration
			layer.beat_index += 1
			
			# 1-based index (e.g. 1, 2, 3, 4) for musical meter
			var beat_in_measure: int = ((int(layer.beat_index) - 1) % int(layer.beats_per_measure)) + 1
			
			SignalBus.beat.emit(layer_name, beat_in_measure)
			
			# If this is the downbeat (first beat of the measure), emit downbeat
			if beat_in_measure == 1:
				layer.measure_index += 1
				SignalBus.downbeat.emit(layer_name, layer.measure_index)

## Beat time to advance for a frame of scaled `delta`. Normal stops (factor 1.0) keep the beat
## in real time; momentazos advance it at `factor` of real time. With no stop running the plain
## (possibly test-sped-up) delta is used, so Engine.time_scale speed-ups (test_autoplay) still apply.
static func beat_delta(delta: float, time_scale: float, stop_running: bool, factor: float) -> float:
	if not stop_running or time_scale <= 0.0:
		return delta
	return (delta / time_scale) * factor

## The tempo the world rests at between set pieces (the authored starting bpm).
func get_resting_bpm() -> float:
	return _resting_bpm

## A new run must not inherit the previous run's tempo (e.g. a game over in the
## Headliner's 160 BPM phase 2) or its beat/measure counters.
func _on_run_started() -> void:
	bpm = _resting_bpm
	target_bpm = _resting_bpm
	var primary_meter: int = layers["primary"].beats_per_measure if layers.has("primary") else 4
	register_layer("primary", primary_meter)
	SignalBus.tempo_changed.emit(bpm)

## Register or configure a meter layer
func register_layer(layer_name: String, beats_per_measure: int = 4) -> void:
	layers[layer_name] = {
		"beats_per_measure": beats_per_measure,
		"beat_index": 0,
		"measure_index": 0,
		"time_accumulator": 0.0
	}

## Removes a meter layer (e.g. the Headliner's phase-2 polyrhythm once the fight ends).
## No-op if the layer doesn't exist or is "primary" (never remove the world clock).
func unregister_layer(layer_name: String) -> void:
	if layer_name == "primary":
		return
	layers.erase(layer_name)

## K3: the index of the beat edge nearest to now in `layer_name` (the last beat, or the next
## one past the half-beat) -- lets reward-only checks rate-limit per beat. -1 if no layer.
func nearest_beat_index(layer_name: String = "primary") -> int:
	if not layers.has(layer_name):
		return -1
	var layer: Dictionary = layers[layer_name]
	var beat_duration := 60.0 / bpm
	var past_half: bool = layer.time_accumulator > beat_duration * 0.5
	return int(layer.beat_index) + (1 if past_half else 0)

## Distance in seconds from the current position in `layer_name`'s beat cycle to the
## nearest beat edge (0 or the next beat). Used for reward-only beat-alignment checks
## (e.g. T1 dodge timing) — never for gating, per the "player is never beat-validated" rule.
func seconds_to_nearest_beat(layer_name: String = "primary") -> float:
	if not layers.has(layer_name):
		return INF
	var layer: Dictionary = layers[layer_name]
	var beat_duration := 60.0 / bpm
	var t: float = layer.time_accumulator
	return minf(t, beat_duration - t)
