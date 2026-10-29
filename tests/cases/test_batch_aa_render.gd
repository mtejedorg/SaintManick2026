extends "res://tests/framework/test_case.gd"

# Batch AA-render (owner decisions D39 a, D40 a, D41 a, D53 a):
#   R1 graphics presets (GI / SSR / SSIL / fog) applied to the live Environment duplicate,
#   R2 the Factory look for Zones 1-4, R3 Zone 10 volumetric spotlights (shadowed, swinging on the
#   beat while the boss is active), R4 Zone 4 teaches Snipers and the Bruiser debuts in Zone 5.

# preload by path: a new class_name is not in the global class cache until the next import pass.
const Atmo = preload("res://levels/components/zone_atmosphere.gd")
const Gfx = preload("res://_core/graphics_settings.gd")
const SWING_SCRIPT := "res://levels/components/spot_swing.gd"
const SLICE_PATH := "res://levels/slice/vertical_slice.tscn"

var _nodes: Array[Node] = []

func before_each() -> void:
	GameManager.is_test = true

func after_each() -> void:
	super.after_each()
	for n in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()
	Gfx.apply(Gfx.DEFAULT_PRESET) # leaves the static preset and the root MSAA as the game ships them

func _keep(n: Node) -> Node:
	_nodes.append(n)
	return n

func _rig() -> Dictionary:
	var holder := WorldEnvironment.new()
	var env := Environment.new()
	env.volumetric_fog_enabled = true
	holder.environment = env
	var atmo = Atmo.new()
	holder.add_child(atmo)
	add_child(holder) # _ready: private Environment copy, registered with GraphicsSettings
	_keep(holder)
	return {"holder": holder, "atmo": atmo, "authored": env}

func _spawn_slice() -> Node3D:
	var slice: Node3D = (load(SLICE_PATH) as PackedScene).instantiate()
	add_child(slice)
	_keep(slice)
	return slice

# --- R1 (D39 a) ------------------------------------------------------------------------

func test_r1_high_turns_sdfgi_on_with_the_authored_settings() -> void:
	var env := Environment.new()
	Gfx.apply_to_environment(env, "high")
	assert_true(env.sdfgi_enabled, "SDFGI on")
	assert_eq(env.sdfgi_cascades, 4, "4 cascades")
	assert_almost_eq(env.sdfgi_min_cell_size, 0.5, 0.0001, "0.5 m cells")
	assert_true(env.sdfgi_use_occlusion, "occlusion")
	assert_almost_eq(env.sdfgi_bounce_feedback, 0.3, 0.0001, "bounce feedback 0.3")
	assert_almost_eq(env.sdfgi_energy, 0.8, 0.0001, "energy 0.8")
	assert_eq(env.sdfgi_y_scale, Environment.SDFGI_Y_SCALE_75_PERCENT, "75 % Y scale")
	assert_true(env.ssr_enabled and env.ssil_enabled and env.volumetric_fog_enabled, "SSR + SSIL + volumetric fog on")
	assert_almost_eq(env.ambient_light_energy, 0.8, 0.0001, "ambient dropped to 0.8 so SDFGI is not washed out")
	assert_almost_eq(env.volumetric_fog_gi_inject, 0.5, 0.0001, "fog injects GI at 0.5")
	assert_eq(Gfx.msaa_for("high"), Viewport.MSAA_4X, "high keeps the project's 4x MSAA")

func test_r1_medium_fakes_a_fill_without_sdfgi() -> void:
	var env := Environment.new()
	env.sdfgi_enabled = true
	Gfx.apply_to_environment(env, "medium")
	assert_false(env.sdfgi_enabled, "No SDFGI (a previous high is switched off)")
	assert_true(env.ssr_enabled and env.ssil_enabled and env.volumetric_fog_enabled, "SSR + SSIL + fog")
	assert_almost_eq(env.ssil_intensity, 2.0, 0.0001, "ssil_intensity raised to 2.0")
	assert_almost_eq(env.ssil_radius, 6.0, 0.0001, "ssil_radius raised to 6")
	assert_almost_eq(env.ambient_light_energy, 1.0, 0.0001, "ambient stays at 1.0")
	assert_almost_eq(env.volumetric_fog_gi_inject, 0.5, 0.0001, "fog GI inject on medium")

func test_r1_low_drops_gi_reflections_and_halves_the_fog() -> void:
	var env := Environment.new()
	Gfx.apply_to_environment(env, "low", 0.04)
	assert_false(env.sdfgi_enabled, "No SDFGI")
	assert_false(env.ssr_enabled, "No SSR")
	assert_false(env.ssil_enabled, "No SSIL")
	assert_true(env.volumetric_fog_enabled, "Fog stays on")
	assert_almost_eq(env.volumetric_fog_density, 0.02, 0.00001, "...at half density")
	assert_eq(Gfx.msaa_for("low"), Viewport.MSAA_2X, "MSAA 2x")
	var env_high := Environment.new()
	Gfx.apply_to_environment(env_high, "high", 0.04)
	assert_almost_eq(env_high.volumetric_fog_density, 0.04, 0.00001, "High leaves the density alone")
	var env_bad := Environment.new()
	Gfx.apply_to_environment(env_bad, "nonsense")
	assert_false(env_bad.sdfgi_enabled, "An unknown preset falls back to medium")
	assert_almost_eq(env_bad.ssil_intensity, 2.0, 0.0001, "...medium's SSIL")

func test_r1_the_live_duplicate_carries_the_preset_not_the_authored_environment() -> void:
	var rig := _rig()
	var atmo = rig["atmo"]
	var live: Environment = atmo.environment
	assert_true(live != rig["authored"], "ZoneAtmosphere drives a private copy")
	assert_false(live.sdfgi_enabled, "The default preset is medium (no SDFGI)")
	assert_almost_eq(live.ssil_intensity, 2.0, 0.0001, "...with medium's SSIL fill")
	Gfx.apply("high")
	assert_true(live.sdfgi_enabled, "apply(high) reaches the live duplicate")
	assert_almost_eq(live.ambient_light_energy, 0.8, 0.0001, "...ambient 0.8")
	assert_false((rig["authored"] as Environment).sdfgi_enabled, "The authored (cached) Environment is untouched")
	Gfx.apply("low")
	assert_false(live.sdfgi_enabled or live.ssr_enabled or live.ssil_enabled, "apply(low) switches them all off")
	assert_eq(Gfx.current_preset, "low", "The current preset is remembered")
	assert_eq(get_tree().root.msaa_3d, Viewport.MSAA_2X, "...and MSAA follows")

func test_r1_low_fog_scale_survives_a_zone_tween() -> void:
	var rig := _rig()
	var atmo = rig["atmo"]
	Gfx.apply("low")
	SignalBus.zone_entered.emit("SECTOR 05 - X")
	atmo.active_tween.custom_step(Atmo.TWEEN_TIME + 0.1)
	assert_almost_eq(atmo.environment.volumetric_fog_density, 0.048 * 0.5, 0.00001, "Zone 5 density is halved on low after the tween")
	assert_false(atmo.environment.ssr_enabled, "...and the tween did not bring SSR back")
	Gfx.apply("medium")
	assert_almost_eq(atmo.environment.volumetric_fog_density, 0.048, 0.00001, "Back on medium the full zone density returns")

func test_r1_freed_atmospheres_unregister() -> void:
	var rig := _rig()
	var holder: Node = rig["holder"]
	holder.free()
	_nodes.erase(holder)
	Gfx.apply("high") # must not touch the freed node
	assert_eq(Gfx.current_preset, "high", "apply with a freed atmosphere is safe")

func test_r1_the_default_preset_is_medium_without_a_game_manager_setting() -> void:
	assert_eq(Gfx.default_preset(), "medium", "Ship default is medium")

func test_r1_skylines_and_the_kill_wall_are_out_of_gi() -> void:
	var slice := _spawn_slice()
	var checked := 0
	for root_name in ["Skyline_Z1_2", "Skyline_Z7_9", "Skyline_Z10", "Skyline_Z1_2_Far", "Skyline_Z7_9_Far", "Skyline_Z10_Far"]:
		var root := slice.get_node(root_name)
		for child in root.get_children():
			var geo := child as GeometryInstance3D
			assert_not_null(geo, "%s/%s is a geometry instance" % [root_name, child.name])
			if geo != null:
				checked += 1
				assert_eq(geo.gi_mode, GeometryInstance3D.GI_MODE_DISABLED, "%s/%s has gi_mode Disabled" % [root_name, child.name])
	assert_gt(checked, 60, "Walked every skyline tower and strip (%d)" % checked)
	for mesh_name in ["WallMesh", "HotCore"]:
		var mesh := slice.get_node("EscapeSequence/EscapeKillWall/%s" % mesh_name) as GeometryInstance3D
		assert_eq(mesh.gi_mode, GeometryInstance3D.GI_MODE_DISABLED, "The kill wall %s has gi_mode Disabled" % mesh_name)

# --- R2 (D40 a) ------------------------------------------------------------------------

func test_r2_factory_rows_carry_the_sodium_key_and_steel_teal_rim() -> void:
	for zone in range(1, 5):
		var row: Dictionary = Atmo.TABLE[zone]
		assert_eq(row["sun_color"], Color(1.0, 0.55, 0.2), "Zone %d key is desaturated sodium" % zone)
		assert_almost_eq(float(row["sun_energy"]), 0.8, 0.0001, "Zone %d key energy 0.8" % zone)
		assert_eq(row["rim_color"], Color(0.35, 0.75, 0.8), "Zone %d rim is steel teal" % zone)
		assert_almost_eq(float(row["rim_energy"]), 0.25, 0.0001, "Zone %d rim energy 0.25" % zone)

func test_r2_zone_2_and_3_fog_are_toned_down() -> void:
	assert_true(float(Atmo.TABLE[2]["density"]) <= 0.03, "Zone 2 density <= 0.03 (%s)" % str(Atmo.TABLE[2]["density"]))
	var green: Color = Atmo.TABLE[2]["fog"]
	var old_green := Color("#0E3A18")
	assert_true(green.s < old_green.s, "Zone 2 fog is less saturated than the old green (%.2f < %.2f)" % [green.s, old_green.s])
	var brick: Color = Atmo.TABLE[3]["fog"]
	var old_red := Color("#3A0F0A")
	assert_true(brick.s < old_red.s, "Zone 3 fog is less saturated than the old maroon (%.2f < %.2f)" % [brick.s, old_red.s])
	assert_true(brick.r > brick.g and brick.r > brick.b, "...but still a brick red")

func test_r2_the_neon_district_is_untouched() -> void:
	for zone in range(5, 11):
		var row: Dictionary = Atmo.TABLE[zone]
		assert_almost_eq(float(row["sun_energy"]), 0.7, 0.0001, "Zone %d key energy unchanged" % zone)
		assert_almost_eq(float(row["rim_energy"]), 0.25, 0.0001, "Zone %d rim energy unchanged" % zone)
		assert_eq(row["rim_color"], Atmo.RIM_CYAN, "Zone %d rim stays cyan" % zone)
	assert_almost_eq(float(Atmo.TABLE[5]["density"]), 0.048, 0.00001, "Zone 5 density unchanged")
	assert_eq(Atmo.TABLE[5]["fog"], Color("#2A1A5A"), "Zone 5 fog unchanged")

# --- R3 (D41 a) ------------------------------------------------------------------------

func test_r3_the_zone_10_spots_are_shadowed_28_degree_cones_with_swing() -> void:
	var slice := _spawn_slice()
	for spot_name in ["Z10_SpotL", "Z10_SpotR"]:
		var spot = slice.get_node("Z10_Dressing/Truss/%s" % spot_name)
		assert_true(spot.shadow_enabled, "%s casts shadows" % spot_name)
		assert_almost_eq(spot.spot_angle, 28.0, 0.001, "%s cone angle 28" % spot_name)
		assert_almost_eq(spot.light_volumetric_fog_energy, 2.0, 0.001, "%s fog energy 2.0" % spot_name)
		assert_eq(spot.get_script().resource_path, SWING_SCRIPT, "%s carries the swing script" % spot_name)
	assert_true(slice.get_node("Z10_Dressing/Truss/Z10_SpotR").swing_direction < 0.0, "The right spot swings the mirror way")

func test_r3_two_cyan_and_magenta_fog_volumes_stand_behind_the_stage() -> void:
	var slice := _spawn_slice()
	var cyan := slice.get_node("Z10_Dressing/Z10_FogVolumeCyan") as FogVolume
	var magenta := slice.get_node("Z10_Dressing/Z10_FogVolumeMagenta") as FogVolume
	assert_not_null(cyan, "A cyan fog volume exists")
	assert_not_null(magenta, "A magenta fog volume exists")
	if cyan == null or magenta == null:
		return
	for volume in [cyan, magenta]:
		assert_eq(volume.shape, RenderingServer.FOG_VOLUME_SHAPE_BOX, "%s is a box" % volume.name)
		var mat := volume.material as FogMaterial
		assert_not_null(mat, "%s has a FogMaterial" % volume.name)
		if mat != null:
			assert_almost_eq(mat.density, 0.15, 0.0001, "%s density 0.15" % volume.name)
		assert_true(volume.global_position.z < slice.get_node("Headliner").global_position.z, "%s sits behind the Headliner" % volume.name)
	assert_true((cyan.material as FogMaterial).albedo.b > (cyan.material as FogMaterial).albedo.r, "Cyan albedo is cyan")
	assert_true((magenta.material as FogMaterial).albedo.r > (magenta.material as FogMaterial).albedo.g, "Magenta albedo is magenta")

func test_r3_the_environment_blooms_thin_trims_and_injects_gi_into_fog() -> void:
	var slice := _spawn_slice()
	var env: Environment = (slice.get_node("WorldEnvironment") as WorldEnvironment).environment
	assert_true(env.get_glow_level(1) > 0.0 and env.get_glow_level(2) > 0.0, "Glow levels 1 and 2 are on")
	assert_almost_eq(env.glow_bloom, 0.03, 0.0001, "glow_bloom 0.03")
	assert_almost_eq(env.volumetric_fog_gi_inject, 0.5, 0.0001, "volumetric_fog_gi_inject 0.5 on the shipped (medium) preset")

func _swing_spot(direction: float = 1.0):
	var spot = SpotLight3D.new()
	spot.set_script(load(SWING_SCRIPT))
	spot.swing_direction = direction
	spot.transform = Transform3D(Basis.looking_at(Vector3(0.0, -0.3, 1.0)), Vector3(3.0, 4.0, 5.0))
	add_child(spot) # _ready captures the authored transform and connects the bus signals
	_keep(spot)
	return spot

func test_r3_the_swing_starts_on_boss_spawned_and_not_before() -> void:
	var spot = _swing_spot()
	var authored: Transform3D = spot.transform
	assert_false(spot.swinging, "Dormant at start")
	SignalBus.beat.emit("primary", 1)
	assert_eq(spot.transform, authored, "A beat while dormant does not move the light")
	SignalBus.boss_spawned.emit("Headliner")
	assert_true(spot.swinging, "boss_spawned starts the swing")
	SignalBus.beat.emit("primary", 1)
	spot._tween.custom_step(2.0)
	assert_almost_eq(spot.swing_yaw, 12.0, 0.001, "First beat of the bar sweeps to +12 degrees")
	assert_false(spot.transform.basis.is_equal_approx(authored.basis), "...and the light is actually turned")
	assert_eq(spot.transform.origin, authored.origin, "The position never moves, only the aim")

func test_r3_the_swing_is_one_sine_cycle_per_bar_within_12_degrees() -> void:
	var spot = _swing_spot()
	SignalBus.boss_spawned.emit("Headliner")
	var seen: Array[float] = []
	for i in 4:
		SignalBus.beat.emit("primary", i + 1)
		spot._tween.custom_step(2.0)
		seen.append(spot.swing_yaw)
	assert_almost_eq(seen[0], 12.0, 0.001, "Beat 1 -> +12")
	assert_almost_eq(seen[1], 0.0, 0.001, "Beat 2 -> centre")
	assert_almost_eq(seen[2], -12.0, 0.001, "Beat 3 -> -12")
	assert_almost_eq(seen[3], 0.0, 0.001, "Beat 4 -> centre (the bar closes)")
	for v in seen:
		assert_true(absf(v) <= 12.001, "Never beyond +-12")
	var mirror = _swing_spot(-1.0)
	SignalBus.beat.emit("secondary", 1)
	SignalBus.boss_spawned.emit("Headliner")
	SignalBus.beat.emit("primary", 1)
	mirror._tween.custom_step(2.0)
	assert_almost_eq(mirror.swing_yaw, -12.0, 0.001, "The mirrored spot sweeps the other way")

func test_r3_the_swing_stops_and_restores_on_boss_died_boss_reset_and_respawn() -> void:
	for stopper in ["boss_died", "boss_reset", "player_respawned"]:
		var spot = _swing_spot()
		var authored: Transform3D = spot.transform
		SignalBus.boss_spawned.emit("Headliner")
		SignalBus.beat.emit("primary", 1)
		spot._tween.custom_step(2.0)
		assert_true(spot.swinging, "%s: swinging before the stop" % stopper)
		SignalBus.get(stopper).emit()
		assert_false(spot.swinging, "%s stops the swing" % stopper)
		assert_true(spot.transform.is_equal_approx(authored), "%s restores the authored aim" % stopper)
		SignalBus.beat.emit("primary", 2)
		assert_true(spot.transform.is_equal_approx(authored), "%s: later beats leave it alone" % stopper)
		spot.queue_free()

func test_r3_the_swing_leaves_the_dormant_foreshadow_aim_alone() -> void:
	var slice := _spawn_slice()
	var elevator: ElevatorEncounter = slice.get_node("ElevatorEncounter")
	var spot_l = slice.get_node("Z10_Dressing/Truss/Z10_SpotL")
	var authored: Transform3D = spot_l.transform
	elevator.begin_boss_foreshadow()
	var aimed: Transform3D = spot_l.transform
	assert_false(aimed.is_equal_approx(authored), "The foreshadow aimed the spot at the dormant Headliner")
	SignalBus.beat.emit("primary", 1)
	elevator.end_boss_foreshadow() # as a respawn / boss_spawned would: the swing must not fight it
	assert_false(spot_l.swinging, "The spot never swung during the foreshadow")
	assert_true(spot_l.transform.is_equal_approx(authored), "The elevator restored the authored aim (the swing did not interfere)")
	elevator.begin_boss_foreshadow()
	SignalBus.boss_spawned.emit("Headliner")
	assert_true(spot_l.swinging, "boss_spawned starts the swing")
	assert_false(elevator.is_foreshadowing(), "...and ends the foreshadow, as before")
	assert_true(spot_l.transform.is_equal_approx(authored), "...leaving the spot on its authored aim at yaw 0")

# --- R4 (D53 a) ------------------------------------------------------------------------

func _composition(wave: WaveDef) -> Dictionary:
	var out := {}
	for scene in wave.enemies:
		var key: String = (scene as PackedScene).resource_path.get_file().get_basename()
		out[key] = int(out.get(key, 0)) + 1
	return out

func test_r4_zone_4_is_four_runners_and_two_snipers_and_zone_5_debuts_the_bruiser() -> void:
	var slice := _spawn_slice()
	var z4: ZoneEncounter = slice.get_node("Z4_Encounter")
	assert_eq(z4.waves.size(), 1, "Zone 4 is one wave")
	assert_eq(_composition(z4.waves[0]), {"runner": 4, "sniper": 2}, "Zone 4: 4 Runners + 2 catwalk Snipers")
	var w4: WaveDef = z4.waves[0]
	for i in w4.enemies.size():
		var is_sniper: bool = (w4.enemies[i] as PackedScene).resource_path.get_file().begins_with("sniper")
		assert_eq(w4.is_blocking(i), not is_sniper, "Slot %d: Snipers are non-blocking" % i)
	var z5: ZoneEncounter = slice.get_node("Z5_Encounter")
	assert_eq(int(_composition(z5.waves[0]).get("bruiser", 0)), 1, "Zone 5's wave keeps its one Bruiser (the Bruiser's debut)")
	assert_eq(int(_composition(z5.waves[0]).get("sniper", 0)), 0, "...and no Snipers (Zone 4 owns that lesson)")

func test_r4_no_bruiser_spawns_before_zone_5() -> void:
	var slice := _spawn_slice()
	# Walk the WaveDefs in zone order: Z1, (Z2 is scene-placed), Z3, Z4, Z5 ...
	var order := ["Z1_Encounter", "Z3_Encounter", "Z4_Encounter", "Z5_Encounter"]
	var first_bruiser_zone := -1
	for node_name in order:
		var zone := int(node_name.substr(1, 1))
		for wave in (slice.get_node(node_name) as ZoneEncounter).waves:
			if _composition(wave).has("bruiser") and first_bruiser_zone < 0:
				first_bruiser_zone = zone
	assert_eq(first_bruiser_zone, 5, "The first WaveDef with a Bruiser is Zone 5")
	for enemy in slice.get_node("Z2_Enemies").get_children():
		assert_false(str(enemy.scene_file_path).contains("bruiser"), "Zone 2's scene-placed enemies include no Bruiser (%s)" % enemy.name)

func test_r4_docs_and_the_balance_tool_mirror_the_new_zone_4() -> void:
	var tool := FileAccess.get_file_as_string("res://Documents/tools/balance_tool.html")
	assert_true(tool.contains("{n:4, name:\"SECTOR 04 — SCAFFOLDING\",     cam:\"side\",     g:[{runner:4,sniper:2}]"), "The tool's Zone 4 row is 4 Runners + 2 Snipers")
