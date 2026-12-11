extends "res://tests/framework/test_case.gd"

## Audio sync step 1 (owner decision M2): normal stops keep the beat and music in real time,
## momentazos slow both to max(stop scale, HitStop.MOMENTAZO_BEAT_FLOOR); SFX/ambience never.

const MUSIC_PATHS := [
	"res://audio/music/zone_industrial.ogg",
	"res://audio/music/zone_corporate.ogg",
	"res://audio/music/zone_neon_market.ogg",
	"res://audio/music/boss_headliner.ogg",
]
const AMBIENCE_PATHS := [
	"res://audio/ambience/industrial_hum.ogg",
	"res://audio/ambience/corporate_interior.ogg",
	"res://audio/ambience/neon_market_crowd.ogg",
]
const FRAME := 0.016
const FLOOR := HitStop.MOMENTAZO_BEAT_FLOOR
const EPS := 0.001
const ZONE_BPM := 128
const BOSS_BPM := 160
const LOOP_BEAT_COUNT := 32
const BAR_BEATS := 4

var _music: AudioStreamPlayer
var _boss_a: AudioStreamPlayer
var _boss_b: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _saved: Array = []

func before_each() -> void:
	if not SignalBus.player_hit_landed.is_connected(HitStop._on_player_hit_landed):
		SignalBus.player_hit_landed.connect(HitStop._on_player_hit_landed)
	if not SignalBus.hit_stop_requested.is_connected(HitStop.start_hit_stop):
		SignalBus.hit_stop_requested.connect(HitStop.start_hit_stop)
	if not SignalBus.momentazo_requested.is_connected(HitStop.start_momentazo):
		SignalBus.momentazo_requested.connect(HitStop.start_momentazo)
	if not SignalBus.enemy_died.is_connected(HitStop._on_enemy_died):
		SignalBus.enemy_died.connect(HitStop._on_enemy_died)
	if not SignalBus.boss_died.is_connected(HitStop._on_boss_died):
		SignalBus.boss_died.connect(HitStop._on_boss_died)
	_saved = [AudioManager._music_player, AudioManager._ambience_player,
			AudioManager._boss_music_a, AudioManager._boss_music_b]
	_music = _make_player("MusicPlayer")
	_ambience = _make_player("AmbiencePlayer")
	_boss_a = _make_player("BossMusicA")
	_boss_b = _make_player("BossMusicB")
	AudioManager.register_scene_players(_music, _ambience)
	AudioManager.register_boss_music_players(_boss_a, _boss_b)

func after_each() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	HitStop.hit_stop_timer = 0.0
	HitStop.start_hit_stop(0.0, 1.0, true)
	AudioManager.set_music_pitch(1.0)
	AudioManager._music_player = _saved[0]
	AudioManager._ambience_player = _saved[1]
	AudioManager._boss_music_a = _saved[2]
	AudioManager._boss_music_b = _saved[3]
	for p in [_music, _ambience, _boss_a, _boss_b]:
		if is_instance_valid(p):
			p.queue_free()
	super.after_each()

func _make_player(player_name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = player_name
	add_child(p)
	return p

func _all_music_pitch_is(expected: float) -> bool:
	for p in [_music, _boss_a, _boss_b]:
		if absf(p.pitch_scale - expected) > EPS:
			return false
	return true

func _damage(amount: float) -> DamageInfo:
	var d := DamageInfo.new()
	d.amount = amount
	return d

func test_normal_stop_keeps_beat_and_music_real_time() -> void:
	HitStop.start_hit_stop(0.07, 0.08)
	assert_true(HitStop.is_stop_running(), "A stop runs")
	assert_false(HitStop.is_momentazo(), "A normal stop is not a momentazo")
	assert_eq(HitStop.beat_factor(), 1.0, "Normal stop: beat factor 1.0")
	assert_almost_eq(Conductor.beat_delta(FRAME * 0.08, FRAME, true, HitStop.beat_factor()), FRAME, EPS, "Beat keeps real time")
	assert_almost_eq(AudioManager.get_music_pitch(), 1.0, EPS, "Music pitch stays 1.0")
	assert_almost_eq(_music.pitch_scale, 1.0, EPS, "MusicPlayer pitch stays 1.0")

func test_momentazo_slows_beat_and_music_then_restores() -> void:
	HitStop.start_momentazo(0.12, 0.05)
	assert_true(HitStop.is_momentazo(), "Momentazo running")
	assert_almost_eq(HitStop.beat_factor(), FLOOR, EPS, "Factor is floored at 0.30")
	assert_almost_eq(Conductor.beat_delta(FRAME * 0.05, FRAME, true, HitStop.beat_factor()), FRAME * FLOOR, EPS, "Beat runs at the factor")
	assert_true(_all_music_pitch_is(FLOOR), "All three music players slowed to the factor")
	HitStop._process(1.0) # real_delta = 1.0 / 0.05 = 20 s, far past the 0.12 s stop
	assert_false(HitStop.is_stop_running(), "Stop ended")
	assert_eq(HitStop.beat_factor(), 1.0, "Factor back to 1.0")
	assert_true(_all_music_pitch_is(1.0), "Music pitch restored")
	assert_eq(Engine.time_scale, 1.0, "time_scale restored")

func test_start_of_stop_frame_does_not_lurch() -> void:
	# First frame of a stop: process delta is still unscaled, time_scale already 0.1.
	var real_dt := 1.0 / 60.0
	Engine.time_scale = 0.1
	var normal := Conductor.beat_delta(real_dt, real_dt, true, 1.0)
	assert_almost_eq(normal, real_dt, 0.00001, "Normal stop advances exactly real_dt")
	assert_true(normal <= real_dt * 1.0 + EPS, "Normal stop never lurches (not 1/6 s)")
	var momentazo := Conductor.beat_delta(real_dt, real_dt, true, FLOOR)
	assert_almost_eq(momentazo, real_dt * FLOOR, 0.00001, "Momentazo advances real_dt * 0.30")
	assert_true(momentazo <= real_dt * FLOOR + EPS, "Momentazo never lurches")

func test_end_of_stop_frame_keeps_real_time() -> void:
	# First frame after a stop: delta is still the scaled one, real time is used.
	var real_dt := 1.0 / 60.0
	assert_almost_eq(Conductor.beat_delta(real_dt * 0.05, real_dt, true, 1.0), real_dt, 0.00001, "End-of-stop frame advances 1/60")

func test_no_stop_uses_plain_delta() -> void:
	assert_almost_eq(Conductor.beat_delta(0.05, 0.016, false, 1.0), 0.05, 0.00001, "No stop: plain delta (autoplay speed-up preserved)")

func test_frame_selects_real_time_on_frame_after_stop() -> void:
	var saved_last: int = Conductor._last_ticks_usec
	var saved_was: bool = Conductor._stop_was_running
	Conductor._stop_was_running = false
	Conductor._last_ticks_usec = Time.get_ticks_usec() - 16000
	var during: float = Conductor._frame_beat_dt(0.5, true, 1.0)
	assert_true(during < 0.1, "During a stop the measured real time is used, not delta")
	assert_true(Conductor._stop_was_running, "Stop frame is remembered")
	Conductor._last_ticks_usec = Time.get_ticks_usec() - 16000
	var after: float = Conductor._frame_beat_dt(0.5, false, 1.0)
	assert_true(after < 0.1, "Frame after the stop still uses real time")
	assert_false(Conductor._stop_was_running, "Remembered flag cleared")
	Conductor._last_ticks_usec = Time.get_ticks_usec() - 16000
	assert_almost_eq(Conductor._frame_beat_dt(0.5, false, 1.0), 0.5, 0.00001, "Then plain delta again")
	Conductor._last_ticks_usec = saved_last
	Conductor._stop_was_running = saved_was

func test_floor_only_lifts_never_caps() -> void:
	HitStop.start_momentazo(0.12, 0.5)
	assert_almost_eq(HitStop.beat_factor(), 0.5, EPS, "A 0.5 stop gives factor 0.5")
	assert_true(_all_music_pitch_is(0.5), "Music at 0.5")

func test_sfx_and_ambience_untouched_by_momentazo() -> void:
	HitStop.start_momentazo(0.12, 0.05)
	for p in AudioManager._sfx_pool:
		assert_almost_eq(p.pitch_scale, 1.0, EPS, "SFX pool player stays at 1.0")
	assert_almost_eq(_ambience.pitch_scale, 1.0, EPS, "Ambience stays at 1.0")

func test_momentazo_flag_merges() -> void:
	HitStop.start_hit_stop(0.1, 0.1)
	HitStop.start_momentazo(0.05, 0.05)
	assert_true(HitStop.is_momentazo(), "A momentazo merged into a normal stop makes it one")
	HitStop.start_hit_stop(0.0, 1.0, true)
	HitStop.start_momentazo(0.1, 0.05)
	HitStop.start_hit_stop(0.05, 0.1)
	assert_true(HitStop.is_momentazo(), "A normal stop merged into a momentazo keeps it one")
	HitStop.start_hit_stop(0.0, 1.0, true)
	assert_false(HitStop.is_stop_running(), "Cancel ends the stop")
	assert_false(HitStop.is_momentazo(), "Cancel clears the flag")
	assert_true(_all_music_pitch_is(1.0), "Cancel restores the pitch")

func test_stop_sources() -> void:
	HitStop._on_player_hit_landed(_damage(40.0))
	assert_true(HitStop.is_momentazo(), "A finisher hit is a momentazo")
	HitStop.start_hit_stop(0.0, 1.0, true)
	HitStop._on_player_hit_landed(_damage(DamageInfo.HEAVY_THRESHOLD - 1.0))
	assert_true(HitStop.is_stop_running(), "A light hit stops")
	assert_false(HitStop.is_momentazo(), "A light hit is a normal stop")
	HitStop.start_hit_stop(0.0, 1.0, true)
	SignalBus.enemy_died.emit(Vector3.ZERO)
	assert_true(HitStop.is_stop_running(), "A kill stops")
	assert_false(HitStop.is_momentazo(), "A plain kill is a normal stop")
	assert_eq(HitStop.beat_factor(), 1.0, "A plain kill keeps the beat at real time")
	HitStop.start_hit_stop(0.0, 1.0, true)
	SignalBus.momentazo_requested.emit(0.12, 0.05)
	assert_true(HitStop.is_momentazo(), "momentazo_requested starts a momentazo")

func test_death_beat_is_a_momentazo_and_cancel_clears_it() -> void:
	GameManager.begin_death_beat()
	assert_true(HitStop.is_momentazo(), "The death beat is a momentazo")
	GameManager.cancel_death_beat()
	assert_false(HitStop.is_stop_running(), "Cancel ends the death beat stop")
	assert_almost_eq(AudioManager.get_music_pitch(), 1.0, EPS, "Cancel restores the music pitch")

func test_pause_restores_music_pitch() -> void:
	HitStop.start_momentazo(0.12, 0.05)
	assert_true(_all_music_pitch_is(FLOOR), "Precondition: slowed")
	get_tree().paused = true
	HitStop._process(0.0)
	var pitch := AudioManager.get_music_pitch()
	get_tree().paused = false
	assert_almost_eq(pitch, 1.0, EPS, "Pause puts the music back to 1.0")

func test_respawn_and_new_run_restore_music_pitch() -> void:
	AudioManager.set_music_pitch(FLOOR)
	AudioManager._on_player_respawned()
	assert_almost_eq(AudioManager.get_music_pitch(), 1.0, EPS, "Respawn restores the pitch")
	assert_true(_all_music_pitch_is(1.0), "...on the players too")
	AudioManager.set_music_pitch(FLOOR)
	AudioManager._on_run_started()
	assert_almost_eq(AudioManager.get_music_pitch(), 1.0, EPS, "A new run restores the pitch")

func test_ogg_imports_loop_and_carry_tempo() -> void:
	for path in MUSIC_PATHS + AMBIENCE_PATHS:
		var stream := load(path) as AudioStreamOggVorbis
		assert_not_null(stream, "%s loads" % path)
		if stream == null:
			continue
		assert_true(stream.loop, "%s loops" % path)
	var industrial := load(MUSIC_PATHS[0]) as AudioStreamOggVorbis
	var corporate := load(MUSIC_PATHS[1]) as AudioStreamOggVorbis
	var neon := load(MUSIC_PATHS[2]) as AudioStreamOggVorbis
	var boss := load(MUSIC_PATHS[3]) as AudioStreamOggVorbis
	for s in [industrial, corporate]:
		assert_eq(int(s.bpm), ZONE_BPM, "Zone track at 128 BPM")
		assert_eq(s.beat_count, LOOP_BEAT_COUNT, "Zone track beat_count")
		assert_eq(s.bar_beats, BAR_BEATS, "Zone track bar_beats")
	assert_eq(int(boss.bpm), BOSS_BPM, "Boss track at 160 BPM")
	assert_eq(boss.beat_count, LOOP_BEAT_COUNT, "Boss track beat_count")
	assert_eq(int(neon.bpm), 0, "Neon market has no tempo set")

# --- Owner decision: only the wave-clearing kill and boss deaths are momentazos ---------

const RUNNER_SCENE := "res://characters/enemies/runner/runner.tscn"
const SPAWNER_SCENE := "res://levels/components/wave_spawner.tscn"

func _make_spawner(count: int, staged: bool = false, blocking: Array[bool] = [] as Array[bool]) -> WaveSpawner:
	var spawner := (load(SPAWNER_SCENE) as PackedScene).instantiate() as WaveSpawner
	spawner.staged_entries = staged
	add_child(spawner)
	spawner.add_child(Marker3D.new())
	var def := WaveDef.new()
	var scenes: Array[PackedScene] = []
	for i in count:
		scenes.append(load(RUNNER_SCENE))
	def.enemies = scenes
	def.blocking = blocking
	spawner.spawn_wave(def)
	return spawner

func _kill(enemy: Node) -> void:
	var health := enemy.get_node("HealthComponent") as HealthComponent
	var d := DamageInfo.new()
	d.amount = health.max_health + health.max_shield + 1.0
	d.is_shield_breaker = true
	health.take_damage(d)

func _count_requests(counter: Dictionary) -> Callable:
	return func(_d: float, _s: float) -> void: counter["n"] += 1

func test_plain_kill_is_a_normal_stop() -> void:
	SignalBus.enemy_died.emit(Vector3.ZERO)
	assert_true(HitStop.is_stop_running(), "A kill stops")
	assert_false(HitStop.is_momentazo(), "A plain kill is not a momentazo")
	assert_almost_eq(HitStop.beat_factor(), 1.0, EPS, "Beat at real time")
	assert_true(_all_music_pitch_is(1.0), "Music pitch stays 1.0")

func test_wave_clearing_kill_is_one_merged_momentazo() -> void:
	var spawner := _make_spawner(2)
	var counter := {"n": 0}
	var request := _count_requests(counter)
	SignalBus.momentazo_requested.connect(request)
	var flags := {"cleared": 0}
	spawner.wave_cleared.connect(func(): flags["cleared"] += 1)
	assert_eq(spawner.active_enemies.size(), 2, "Two blocking runners")
	var first: Node = spawner.active_enemies[0]
	var second: Node = spawner.active_enemies[1]
	_kill(first)
	assert_true(HitStop.is_stop_running(), "The first kill stops")
	assert_false(HitStop.is_momentazo(), "A kill that leaves enemies alive is a normal stop")
	assert_eq(HitStop.beat_factor(), 1.0, "Beat at real time")
	assert_eq(counter["n"], 0, "No momentazo requested yet")
	HitStop.start_hit_stop(0.0, 1.0, true)
	HitStop._on_player_hit_landed(_damage(DamageInfo.HEAVY_THRESHOLD - 1.0))
	_kill(second)
	assert_true(HitStop.is_momentazo(), "The wave-clearing kill is a momentazo")
	assert_almost_eq(HitStop.beat_factor(), maxf(HitStop.KILL_STOP_SCALE, FLOOR), EPS, "Beat factor floored")
	assert_almost_eq(HitStop.hit_stop_timer, maxf(HitStop.LIGHT_STOP_DURATION, HitStop.KILL_STOP_DURATION), EPS, "One merged stop at the longer duration")
	assert_almost_eq(Engine.time_scale, minf(HitStop.LIGHT_STOP_SCALE, HitStop.KILL_STOP_SCALE), EPS, "Deepest scale wins")
	assert_eq(counter["n"], 1, "Exactly one momentazo request for the whole wave")
	assert_eq(flags["cleared"], 0, "wave_cleared has not fired in the kill frame")
	SignalBus.momentazo_requested.disconnect(request)
	spawner.reset()
	spawner.free()

func test_dying_enemy_without_a_kill_does_not_block_wave_momentazo() -> void:
	var spawner := _make_spawner(2)
	var counter := {"n": 0}
	var request := _count_requests(counter)
	SignalBus.momentazo_requested.connect(request)
	var first: Node = spawner.active_enemies[0]
	var second: Node = spawner.active_enemies[1]
	# A self-detonated Detonator: dying (death tween running) with HP above 0, still tracked.
	var combat := first.get_node_or_null("EnemyCombatComponent")
	assert_not_null(combat, "Precondition: the runner has its combat component")
	if combat:
		combat.set("is_dying", true)
	_kill(second)
	assert_eq(counter["n"], 1, "A dying enemy does not stop the last kill from clearing the wave")
	assert_true(HitStop.is_momentazo(), "The wave-clearing kill is a momentazo")
	SignalBus.momentazo_requested.disconnect(request)
	spawner.reset()
	spawner.free()

func test_pending_blocking_arrival_blocks_wave_momentazo() -> void:
	var spawner := _make_spawner(1)
	var counter := {"n": 0}
	var request := _count_requests(counter)
	SignalBus.momentazo_requested.connect(request)
	var enemy: Node = spawner.active_enemies[0]
	# Fake a staged wave with a blocking arrival still queued.
	spawner._queue_def = WaveDef.new()
	spawner._queue.append({"blocking": true})
	_kill(enemy)
	assert_eq(counter["n"], 0, "A pending blocking arrival means the kill does not clear the wave")
	assert_false(HitStop.is_momentazo(), "Normal stop only")
	spawner._queue.clear()
	spawner._queue.append({"blocking": false})
	spawner.active_enemies.append(enemy)
	spawner._on_enemy_killed(enemy)
	assert_eq(counter["n"], 1, "Only non-blocking arrivals left: the kill clears the wave")
	SignalBus.momentazo_requested.disconnect(request)
	spawner._queue.clear()
	spawner._queue_def = null
	spawner.reset()
	spawner.free()

func test_wave_cleared_without_a_kill_has_no_momentazo() -> void:
	var spawner := _make_spawner(1)
	var counter := {"n": 0}
	var request := _count_requests(counter)
	SignalBus.momentazo_requested.connect(request)
	var flags := {"cleared": 0}
	spawner.wave_cleared.connect(func(): flags["cleared"] += 1)
	var enemy: Node = spawner.active_enemies[0]
	enemy.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(flags["cleared"], 1, "The wave still clears")
	assert_eq(counter["n"], 0, "No kill, no momentazo")
	SignalBus.momentazo_requested.disconnect(request)
	spawner.free()

func test_boss_death_is_a_momentazo_in_either_order() -> void:
	SignalBus.boss_died.emit()
	SignalBus.enemy_died.emit(Vector3.ZERO)
	assert_true(HitStop.is_momentazo(), "boss_died then enemy_died: momentazo")
	assert_almost_eq(HitStop.beat_factor(), FLOOR, EPS, "Factor floored")
	assert_almost_eq(HitStop.hit_stop_timer, HitStop.KILL_STOP_DURATION, EPS, "One stop at the kill duration")
	HitStop.start_hit_stop(0.0, 1.0, true)
	SignalBus.enemy_died.emit(Vector3.ZERO)
	SignalBus.boss_died.emit()
	assert_true(HitStop.is_momentazo(), "enemy_died then boss_died: momentazo")
	assert_almost_eq(HitStop.beat_factor(), FLOOR, EPS, "Factor floored")
	assert_almost_eq(HitStop.hit_stop_timer, HitStop.KILL_STOP_DURATION, EPS, "One stop at the kill duration")
