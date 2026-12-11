extends Node

## P6: graded hit-stop. Nick's landed hits freeze by weight (DamageInfo.amount): light
## (< DamageInfo.HEAVY_THRESHOLD), heavy, and finisher (>= FINISHER_THRESHOLD: Tri-Cut 32,
## Launcher 40, Battery Ram 55). Every kill (SignalBus.enemy_died) adds its own NORMAL stop
## on top through the same merge rule. Blocked / shield-absorbed hits never stop (they emit
## hit_blocked, or carry Hurtbox3D.SHIELD_ABSORBED_META on player_hit_landed).
##
## Two kinds of stop. A NORMAL stop (light/heavy hit, Nick taking damage) freezes the actors
## but the Conductor's beat and the music keep real time. A MOMENTAZO (finisher, wave-clearing kill
## requested by WaveSpawner, boss/miniboss death, Bass Drop, Headliner phase 2, Nick's death beat) also slows the beat and the music players to
## beat_factor() of real time (pitch_scale = factor) until the stop ends. SFX and ambience
## are never touched.
const LIGHT_STOP_DURATION := 0.04
const LIGHT_STOP_SCALE := 0.10
const HEAVY_STOP_DURATION := 0.07
const HEAVY_STOP_SCALE := 0.08
const FINISHER_STOP_DURATION := 0.11
const FINISHER_STOP_SCALE := 0.05
const KILL_STOP_DURATION := 0.12
const KILL_STOP_SCALE := 0.05
const FINISHER_THRESHOLD := 32.0
const KILL_SHAKE_STRENGTH := 0.12
const KILL_SHAKE_DURATION := 0.2
## The slowest the beat and the music may run during a momentazo.
const MOMENTAZO_BEAT_FLOOR := 0.30

var hit_stop_timer: float = 0.0
## True while the running stop is a momentazo. A merged stop is a momentazo if ANY request
## merged into it was one; a `replace` request sets the flag to exactly its own value (so
## cancel_death_beat's start_hit_stop(0.0, 1.0, true) clears it).
var _momentazo: bool = false
## The running stop's time_scale (1.0 when no stop runs).
var _stop_scale: float = 1.0

func _ready() -> void:
	# J12: keep ticking while the tree is paused -- a pause opened inside a stop would
	# otherwise hold Engine.time_scale at the stop's scale for the whole pause (and stretch
	# every scaled timer, e.g. the Resume grace). _process already works in real time.
	process_mode = Node.PROCESS_MODE_ALWAYS
	SignalBus.player_hit_landed.connect(_on_player_hit_landed)
	SignalBus.hit_stop_requested.connect(start_hit_stop)
	SignalBus.momentazo_requested.connect(start_momentazo)
	SignalBus.enemy_died.connect(_on_enemy_died)
	SignalBus.boss_died.connect(_on_boss_died)

func _process(delta: float) -> void:
	if hit_stop_timer > 0.0:
		var current_scale := Engine.time_scale
		if current_scale > 0.0:
			var real_delta := delta / current_scale
			hit_stop_timer -= real_delta
			if hit_stop_timer <= 0.0:
				Engine.time_scale = 1.0
				hit_stop_timer = 0.0
				_momentazo = false
				_stop_scale = 1.0
		else:
			# Safety fallback if time_scale is somehow 0
			hit_stop_timer = 0.0
			Engine.time_scale = 1.0
			_momentazo = false
			_stop_scale = 1.0
	if hit_stop_timer <= 0.0 and _momentazo:
		_momentazo = false
		_stop_scale = 1.0
	_sync_music_pitch()

func _on_player_hit_landed(damage_info: DamageInfo) -> void:
	if damage_info == null or damage_info.get_meta(Hurtbox3D.SHIELD_ABSORBED_META, false):
		return
	var stop := stop_for_amount(damage_info.amount)
	start_hit_stop(stop.x, stop.y, false, damage_info.amount >= FINISHER_THRESHOLD)

## (duration, time_scale) of the stop a landed hit of `amount` damage earns.
static func stop_for_amount(amount: float) -> Vector2:
	if amount >= FINISHER_THRESHOLD:
		return Vector2(FINISHER_STOP_DURATION, FINISHER_STOP_SCALE)
	if amount >= DamageInfo.HEAVY_THRESHOLD:
		return Vector2(HEAVY_STOP_DURATION, HEAVY_STOP_SCALE)
	return Vector2(LIGHT_STOP_DURATION, LIGHT_STOP_SCALE)

## The kill beat: an extra NORMAL stop merged over the killing hit's own, plus a short shake.
## A wave-clearing kill or a boss death upgrades it to a momentazo (see WaveSpawner, _on_boss_died).
func _on_enemy_died(_position: Vector3) -> void:
	start_hit_stop(KILL_STOP_DURATION, KILL_STOP_SCALE)
	SignalBus.camera_shake_requested.emit(KILL_SHAKE_STRENGTH, KILL_SHAKE_DURATION)

## A boss or miniboss death is a momentazo. It merges with that boss's own enemy_died kill stop
## whichever comes first (Headliner emits boss_died before enemy_died, Enforcer after); neither
## uses `replace`, so the momentazo flag survives the merge.
func _on_boss_died() -> void:
	start_momentazo(KILL_STOP_DURATION, KILL_STOP_SCALE)

## Overlapping requests (Nick hit while landing a hit) never shorten or weaken a stop that
## is already running: the longer remaining time and the deeper slow-down win. `replace`
## (K11 death beat) overrides a running stop with exactly this one instead.
## `momentazo` marks the stop as one that also slows the beat and the music (see the header);
## the flag merges as documented on `_momentazo`.
func start_hit_stop(duration: float, time_scale: float, replace: bool = false, momentazo: bool = false) -> void:
	if hit_stop_timer > 0.0 and not replace:
		Engine.time_scale = minf(Engine.time_scale, time_scale)
		hit_stop_timer = maxf(hit_stop_timer, duration)
		_stop_scale = minf(_stop_scale, time_scale)
		_momentazo = _momentazo or momentazo
	else:
		Engine.time_scale = time_scale
		hit_stop_timer = duration
		_stop_scale = time_scale
		_momentazo = momentazo
	_sync_music_pitch()

## A hit-stop that also slows the beat and the music (Bass Drop, wave-clearing kill, boss death, finisher, ...).
func start_momentazo(duration: float, time_scale: float, replace: bool = false) -> void:
	start_hit_stop(duration, time_scale, replace, true)

func is_stop_running() -> bool:
	return hit_stop_timer > 0.0

func is_momentazo() -> bool:
	return is_stop_running() and _momentazo

## The share of real time the Conductor's beat and the music advance during the current stop:
## 1.0 for no stop or a normal stop, max(stop scale, MOMENTAZO_BEAT_FLOOR) for a momentazo.
func beat_factor() -> float:
	if is_momentazo():
		return maxf(_stop_scale, MOMENTAZO_BEAT_FLOOR)
	return 1.0

## Keeps the music players' pitch_scale equal to beat_factor() (1.0 while the tree is paused).
func _sync_music_pitch() -> void:
	var desired := beat_factor()
	if is_inside_tree() and get_tree().paused:
		desired = 1.0
	if not is_equal_approx(AudioManager.get_music_pitch(), desired):
		AudioManager.set_music_pitch(desired)
