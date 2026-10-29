extends "res://tests/framework/test_case.gd"

# Batch Z (owner decisions D38 a, D52 b): Z1 Nick's death dissolve (procedural-noise discard with a hot
# cyan edge, one white flash, real-time tween), Z2 the elevator's quiet last leg foreshadows the boss
# (Zone 10 spots on and aimed at the dormant Headliner, music under a low-pass).

const PLAYER_SCENE := "res://characters/player/player.tscn"
const SLICE_PATH := "res://levels/slice/vertical_slice.tscn"
const DISSOLVE_SHADER := "res://assets/shaders/death_dissolve.gdshader"
const RIM_SHADER := "res://assets/shaders/neon_rim.gdshader"

var _nodes: Array[Node] = []
var _reduce_before: bool

func before_each() -> void:
	GameManager.is_test = true
	_reduce_before = SaveManager.profile.reduce_flashes

func after_each() -> void:
	super.after_each()
	SaveManager.profile.reduce_flashes = _reduce_before
	AudioManager.set_music_lowpass(false)
	Engine.time_scale = 1.0
	for n in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()
	GameManager.has_checkpoint = false
	GameManager.checkpoint_path = null
	GameManager.checkpoint_top_down = true

func _keep(n: Node) -> Node:
	_nodes.append(n)
	return n

func _player(z: float) -> PlayerController:
	var player: PlayerController = load(PLAYER_SCENE).instantiate()
	player.position = Vector3(0.0, 200.0, z)
	add_child(player)
	_keep(player)
	return player

func _uniform_names(shader: Shader) -> Array[String]:
	var names: Array[String] = []
	for u in shader.get_shader_uniform_list():
		names.append(u["name"])
	return names

# --- Z1 (D38 a) ----------------------------------------------------------------------

func test_z1_both_shaders_carry_the_dissolve_uniform() -> void:
	var dissolve_shader := load(DISSOLVE_SHADER) as Shader
	var rim_shader := load(RIM_SHADER) as Shader
	assert_not_null(dissolve_shader, "death_dissolve.gdshader loads")
	assert_true(_uniform_names(dissolve_shader).has("dissolve"), "death_dissolve has the dissolve uniform")
	assert_true(_uniform_names(rim_shader).has("dissolve"), "The rim overlay has the dissolve uniform")
	var player := _player(15000.0)
	var rim: ShaderMaterial = player.character_visual._rim_material_instance
	assert_almost_eq(float(rim.get_shader_parameter("dissolve")), 0.0, 0.0001, "Nick starts whole")
	assert_almost_eq(player.character_visual.get_dissolve(), 0.0, 0.0001, "...and reports 0")

func test_z1_the_lethal_hit_flashes_once_and_the_dissolve_reaches_one() -> void:
	SaveManager.profile.reduce_flashes = false
	var player := _player(15040.0)
	var visual: CharacterVisual = player.character_visual
	var flashes: Array[Vector2] = []
	SignalBus.screen_flash_requested.connect(func(alpha: float, seconds: float): flashes.append(Vector2(alpha, seconds)))
	player._on_died()
	assert_eq(flashes, [Vector2(0.5, 0.05)] as Array[Vector2], "One white flash (0.5, 0.05) on the lethal hit")
	assert_true(visual.is_dissolving(), "The dissolve materials are on")
	assert_lt(PlayerController.DEATH_DISSOLVE_SECONDS, GameManager.DEATH_BEAT_SECONDS, "The dissolve finishes inside the 0.9 s beat")
	# Step the visual's own tween instead of waiting on the wall clock (deterministic under load).
	var tween := visual.get_dissolve_tween()
	assert_true(tween != null and tween.is_valid(), "The dissolve runs on the visual's own tween")
	tween.custom_step(0.3)
	assert_gt(visual.get_dissolve(), 0.2, "Mid-beat it is well under way")
	assert_lt(visual.get_dissolve(), 0.9, "...and not finished at 0.3 s")
	tween.custom_step(0.45)
	assert_almost_eq(visual.get_dissolve(), 1.0, 0.0001, "Gone after the death beat")
	assert_almost_eq(float(visual._rim_material_instance.get_shader_parameter("dissolve")), 1.0, 0.0001, "The rim overlay vanishes with it")
	var body: MeshInstance3D = visual.skinned_meshes[0]
	var mat := body.get_surface_override_material(0) as ShaderMaterial
	assert_not_null(mat, "The body runs on the dissolve stand-in")
	assert_almost_eq(float(mat.get_shader_parameter("dissolve")), 1.0, 0.0001, "...at dissolve 1")
	assert_null(visual._rim_material_instance.next_pass, "The x-ray silhouette is dropped so it cannot outlive the body")

func test_z1_the_dissolve_runs_in_real_time_through_the_hit_stop() -> void:
	var player := _player(15080.0)
	var visual: CharacterVisual = player.character_visual
	Engine.time_scale = 0.2 # the death hit-stop
	visual.play_dissolve(0.3)
	# Bounded frame poll on real time (not a fixed wait): an unscaled 0.3 s tween is done well inside the
	# 1.2 s deadline, a scaled one would need 0.3 / 0.2 = 1.5 s. Time scale is restored in after_each too.
	var start_ms := Time.get_ticks_msec()
	while visual.get_dissolve() < 1.0 and Time.get_ticks_msec() - start_ms < 1200:
		await get_tree().process_frame
	Engine.time_scale = 1.0
	assert_almost_eq(visual.get_dissolve(), 1.0, 0.0001, "The tween ignores the time scale")

func test_z1_a_respawn_restores_nick() -> void:
	var player := _player(15120.0)
	var visual: CharacterVisual = player.character_visual
	var body: MeshInstance3D = visual.skinned_meshes[0]
	var original := body.get_surface_override_material(0)
	assert_true(original is StandardMaterial3D, "Precondition: Nick's own StandardMaterial3D")
	player._on_died()
	await get_tree().create_timer(0.2).timeout
	assert_true(body.get_surface_override_material(0) is ShaderMaterial, "Precondition: dissolving")
	player._on_player_respawned()
	assert_almost_eq(visual.get_dissolve(), 0.0, 0.0001, "The respawn resets the dissolve to 0")
	assert_almost_eq(float(visual._rim_material_instance.get_shader_parameter("dissolve")), 0.0, 0.0001, "...on the rim overlay too")
	assert_eq(body.get_surface_override_material(0), original, "...and gives Nick his own material back")
	assert_false(visual.is_dissolving(), "No stand-ins linger")
	assert_true(visual.has_xray_pass(), "The x-ray silhouette is back")
	await get_tree().create_timer(0.5).timeout
	assert_almost_eq(visual.get_dissolve(), 0.0, 0.0001, "The killed tween cannot push it back up")

func test_z1_a_new_run_also_restores_nick() -> void:
	var player := _player(15160.0)
	var visual: CharacterVisual = player.character_visual
	player._on_died()
	visual.play_dissolve(0.0) # straight to 1
	assert_almost_eq(visual.get_dissolve(), 1.0, 0.0001, "Precondition: gone")
	player._on_run_started()
	assert_almost_eq(visual.get_dissolve(), 0.0, 0.0001, "A new run starts on a whole Nick")
	assert_true(visual.has_xray_pass(), "...with his x-ray pass")

func test_z1_reduce_flashes_skips_the_flash_but_keeps_the_dissolve() -> void:
	SaveManager.profile.reduce_flashes = true
	var player := _player(15200.0)
	var flashes: Array[Vector2] = []
	SignalBus.screen_flash_requested.connect(func(alpha: float, seconds: float): flashes.append(Vector2(alpha, seconds)))
	player._on_died()
	assert_eq(flashes.size(), 0, "Reduce Flashes: no white flash on the lethal hit")
	assert_true(player.character_visual.is_dissolving(), "...the dissolve still plays")

func test_z1_enemy_death_is_unchanged() -> void:
	var visual: CharacterVisual = load("res://characters/shared/character_visual.tscn").instantiate()
	add_child(visual)
	_keep(visual)
	var tween := visual.play_death(0.1)
	assert_not_null(tween, "play_death still returns the shrink tween")
	assert_false(visual.is_dissolving(), "...and never touches the dissolve")
	assert_eq(visual.get_current_rim_color(), Color.WHITE, "...white-hot rim as before")

# --- Z2 (D52 b) ----------------------------------------------------------------------

func _dummy_scene() -> PackedScene:
	var dummy := Node3D.new()
	var scene := PackedScene.new()
	scene.pack(dummy)
	dummy.free()
	return scene

func _wave() -> WaveDef:
	var wave := WaveDef.new()
	var enemies: Array[PackedScene] = [_dummy_scene()]
	wave.enemies = enemies
	wave.stagger_beats = 0.5
	wave.entry = "drop"
	return wave

func _ride() -> Dictionary:
	var platform: AnimatableBody3D = _keep(AnimatableBody3D.new())
	platform.sync_to_physics = false
	platform.position.y = -4.5
	var spawner: WaveSpawner = _keep(WaveSpawner.new())
	spawner.add_child(Marker3D.new())
	var spot_l: SpotLight3D = _keep(SpotLight3D.new())
	var spot_r: SpotLight3D = _keep(SpotLight3D.new())
	var headliner: Node3D = _keep(Node3D.new())
	var elevator: ElevatorEncounter = _keep(ElevatorEncounter.new())
	elevator.platform = platform
	elevator.spawner = spawner
	elevator.target_y = 14.5
	elevator.speed = 2.0
	elevator.wave_cooldown = 0.0
	elevator.cells_reward = 0
	var waves: Array[WaveDef] = [_wave(), _wave()]
	elevator.waves = waves
	elevator.exit_path = _keep(Path3D.new())
	elevator.foreshadow_spot_left = spot_l
	elevator.foreshadow_spot_right = spot_r
	elevator.foreshadow_target = headliner
	add_child(platform)
	add_child(spawner)
	for n in [spot_l, spot_r, headliner]:
		add_child(n)
	spot_l.position = Vector3(-10.0, 14.0, 3.0)
	spot_r.position = Vector3(10.0, 14.0, 3.0)
	spot_l.visible = false # the authored state the foreshadow must switch on and restore
	spot_r.visible = false
	headliner.position = Vector3(5.0, 18.0, 0.0)
	add_child(elevator)
	return {"elevator": elevator, "platform": platform, "spawner": spawner, "spot_l": spot_l, "spot_r": spot_r, "headliner": headliner}

func _clear_wave(spawner: WaveSpawner) -> void:
	for enemy in spawner.active_enemies.duplicate():
		spawner._on_enemy_defeated(enemy)

func _climb(elevator: ElevatorEncounter) -> void:
	for i in 20:
		elevator._physics_process(0.5)

## Runs the ride to the start of the last leg (both waves dead, the platform still climbing).
func _to_last_leg(r: Dictionary) -> void:
	var elevator: ElevatorEncounter = r.elevator
	elevator.start_encounter()
	_climb(elevator)
	_clear_wave(r.spawner)
	_climb(elevator)
	_clear_wave(r.spawner)

func _aims_at(spot: SpotLight3D, target: Vector3) -> bool:
	var forward := -spot.global_transform.basis.z
	return forward.dot((target - spot.global_position).normalized()) > 0.999

func test_z2_the_last_leg_lights_the_boss_and_ducks_the_music() -> void:
	var r := _ride()
	var elevator: ElevatorEncounter = r.elevator
	var spot_l: SpotLight3D = r.spot_l
	var spot_r: SpotLight3D = r.spot_r
	elevator.start_encounter()
	_climb(elevator)
	assert_false(spot_l.visible or spot_r.visible, "Wave 1 is fought with the spots as authored")
	assert_false(AudioManager.is_music_lowpass_active(), "...and the music open")
	_clear_wave(r.spawner)
	_climb(elevator)
	assert_false(elevator.is_foreshadowing(), "Wave 2 (enemies alive) is not the quiet leg")
	_clear_wave(r.spawner)
	assert_true(elevator.is_foreshadowing(), "The last leg starts once wave 2 is dead")
	assert_true(spot_l.visible and spot_r.visible, "Both spots are on")
	assert_true(_aims_at(spot_l, r.headliner.global_position), "SpotL aims at the dormant Headliner")
	assert_true(_aims_at(spot_r, r.headliner.global_position), "SpotR aims at the dormant Headliner")
	assert_true(AudioManager.is_music_lowpass_active(), "The Music bus carries a low-pass")
	await get_tree().create_timer(0.65).timeout
	assert_almost_eq(AudioManager.music_lowpass_cutoff_hz(), 800.0, 1.0, "...swept down to 800 Hz over 0.5 s")
	_climb(elevator)
	assert_true(elevator.completed, "The dock handover still completes the ride")
	assert_true(elevator.is_foreshadowing(), "...and the foreshadow holds until the boss spawns")

func test_z2_boss_spawned_clears_the_foreshadow() -> void:
	var r := _ride()
	var spot_l: SpotLight3D = r.spot_l
	var authored: Transform3D = spot_l.transform
	_to_last_leg(r)
	assert_true(AudioManager.is_music_lowpass_active(), "Precondition: ducked")
	SignalBus.boss_spawned.emit("Headliner")
	assert_false(r.elevator.is_foreshadowing(), "boss_spawned ends the foreshadow")
	assert_false(AudioManager.is_music_lowpass_active(), "...the filter is removed")
	assert_eq(AudioManager.music_lowpass_cutoff_hz(), 0.0, "...cutoff reads 0")
	assert_eq(spot_l.transform, authored, "...the spot returns to its authored aim")
	assert_false(spot_l.visible, "...and its authored state")

func test_z2_a_respawn_clears_the_foreshadow_even_after_completion() -> void:
	var r := _ride()
	var elevator: ElevatorEncounter = r.elevator
	_to_last_leg(r)
	_climb(elevator)
	assert_true(elevator.completed, "Precondition: ride complete, Nick on the dock")
	assert_true(AudioManager.is_music_lowpass_active(), "Precondition: ducked")
	SignalBus.player_respawned.emit()
	assert_false(elevator.is_foreshadowing(), "A respawn ends the foreshadow")
	assert_false(AudioManager.is_music_lowpass_active(), "...the filter is removed")
	assert_false(r.spot_l.visible or r.spot_r.visible, "...the spots return to their authored state")

func test_z2_a_death_mid_last_leg_resets_the_ride_and_the_foreshadow() -> void:
	var r := _ride()
	var elevator: ElevatorEncounter = r.elevator
	_to_last_leg(r)
	assert_true(elevator.is_foreshadowing(), "Precondition: last leg")
	SignalBus.player_respawned.emit()
	assert_false(elevator.is_foreshadowing(), "Cleared")
	assert_false(AudioManager.is_music_lowpass_active(), "...filter off")
	assert_false(elevator.is_active, "...and the ride re-arms as before")

func test_z2_audio_manager_clears_its_own_duck() -> void:
	AudioManager.set_music_lowpass(true)
	AudioManager.set_music_lowpass(true)
	assert_true(AudioManager.is_music_lowpass_active(), "On (idempotent)")
	var bus := AudioServer.get_bus_index("Music")
	var count := AudioServer.get_bus_effect_count(bus)
	AudioManager._on_player_respawned()
	assert_false(AudioManager.is_music_lowpass_active(), "A respawn clears it")
	AudioManager.set_music_lowpass(true)
	AudioManager._on_boss_spawned("Enforcer")
	assert_false(AudioManager.is_music_lowpass_active(), "boss_spawned clears it")
	AudioManager.set_music_lowpass(true)
	AudioManager._on_run_started()
	assert_false(AudioManager.is_music_lowpass_active(), "A new run clears it")
	assert_eq(AudioServer.get_bus_effect_count(bus), count - 1, "Exactly one effect was added and removed again")

func test_z2_the_slice_elevator_is_wired_to_the_zone_10_spots_and_the_headliner() -> void:
	var slice: Node3D = (load(SLICE_PATH) as PackedScene).instantiate()
	add_child(slice)
	_keep(slice)
	var elevator: ElevatorEncounter = slice.get_node("ElevatorEncounter")
	assert_eq(elevator.foreshadow_spot_left, slice.get_node("Z10_Dressing/Truss/Z10_SpotL"), "Left spot wired")
	assert_eq(elevator.foreshadow_spot_right, slice.get_node("Z10_Dressing/Truss/Z10_SpotR"), "Right spot wired")
	assert_eq(elevator.foreshadow_target, slice.get_node("Headliner"), "...aimed at the dormant Headliner")
	elevator.begin_boss_foreshadow()
	var headliner: Node3D = slice.get_node("Headliner")
	assert_true(_aims_at(elevator.foreshadow_spot_left, headliner.global_position), "The real left spot lands on the Headliner")
	assert_true(_aims_at(elevator.foreshadow_spot_right, headliner.global_position), "The real right spot lands on the Headliner")
	elevator.end_boss_foreshadow()
	assert_eq(slice.get_node("Z10_Dressing/Truss/Z10_SpotL").global_position, Vector3(415.0, 14.0, -3.0), "Ending it keeps the spot where it was")
	assert_false(elevator.is_foreshadowing(), "Ended")
