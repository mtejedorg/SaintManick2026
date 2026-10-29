## Audit capture driver (game-audit skill, Phase 1). Run with a REAL window (not --headless):
##   Godot_console.exe --path "<proj>" res://tools/capture/capture_scene.tscn -- --out=res://Captures/<name>/
## Optional --size=WxH (default 1920x1080) renders at another window size, e.g. --size=1280x720
## to check HUD legibility at 720p (the project stretches canvas_items from a 1920x1080 base).
## Loads the vertical slice with every autoload live, pauses the tree, then walks the REAL drone
## camera through every zone (side-scroll and top-down framings), a character lineup, the HUD, and
## every menu scene. Writes PNGs + inventory_desktop.json into --out. Always quits at the end.
## AA-R1: `--bench` skips all of that and instead renders Zone 5 and Zone 10 at the gameplay camera
## under each graphics preset (high / medium / low), 120 frames after a warm-up, and prints the
## average frame time (wall clock, vsync off) plus the GPU/CPU render time the viewport measures
## as `BENCH preset=... zone=... frame_ms=... gpu_ms=... cpu_ms=...` lines.
extends Node

const GraphicsSettingsScript := preload("res://_core/graphics_settings.gd")
const BENCH_WARMUP_FRAMES := 60
const BENCH_FRAMES := 120

const SLICE_PATH := "res://levels/slice/vertical_slice.tscn"
const SIDE_OFFSET := DroneCamera.SIDESCROLL_OFFSET
const TOP_OFFSET := DroneCamera.TOP_DOWN_OFFSET
const TOP_ROT := DroneCamera.TOP_DOWN_ROTATION

var out_dir := "res://Captures/audit_latest/"
var window_size := Vector2i(1920, 1080)
var slice: Node3D
var player: Node3D
var camera: Camera3D
## The rail Nick starts on: side shots keep it, top shots go off-rail (null) like the
## real top-down shift, so the K10 ground ring shows exactly where the game shows it.
var _side_path: Path3D = null
var _done := false
var _bench_mode := false

## Gameplay-camera shot list: real follow-camera framings at each zone's playable spot.
var zone_shots := [
	{"name": "mc_z01_street",        "pos": Vector3(12, 1.0, 0),    "mode": "side"},
	{"name": "mc_z02_pistons",       "pos": Vector3(52, 1.0, 0),    "mode": "side"},
	{"name": "mc_z03_security",      "pos": Vector3(110, 1.0, 0),   "mode": "top"},
	{"name": "mc_z03_security_side", "pos": Vector3(100, 1.0, 0),   "mode": "side"},
	{"name": "mc_z04_scaffold",      "pos": Vector3(147, 1.0, 0),   "mode": "side"},
	{"name": "mc_z05_market",        "pos": Vector3(180, 1.0, 0),   "mode": "side"},
	{"name": "mc_z06_plaza",         "pos": Vector3(225, -3.0, 0),  "mode": "top"},
	{"name": "mc_z07_enforcer",      "pos": Vector3(254, -3.0, 0),  "mode": "side"},
	{"name": "mc_z08_escape",        "pos": Vector3(360, -3.5, 0),  "mode": "side"},
	{"name": "mc_z09_elevator",      "pos": Vector3(409, -3.5, 0),  "mode": "side"},
	{"name": "mc_z10_headliner",     "pos": Vector3(420, 15.5, 0),  "mode": "side"},
	{"name": "mc_z10_headliner_top", "pos": Vector3(420, 15.5, 0),  "mode": "top"},
	{"name": "mc_z10_headliner_inside", "pos": Vector3(420, 15.5, 0), "mode": "inside"},
	{"name": "mc_z10_headliner_high", "pos": Vector3(422, 15.5, 0), "mode": "high"},
]

## Context-only overviews (free camera).
var overview_shots := [
	{"name": "ov_z01_z03", "from": Vector3(60, 30, 60),  "at": Vector3(60, 0, 0)},
	{"name": "ov_z04_z07", "from": Vector3(190, 35, 70), "at": Vector3(190, 0, 0)},
	{"name": "ov_z08_z10", "from": Vector3(360, 45, 90), "at": Vector3(360, 5, 0)},
	{"name": "ov_topdown_all", "from": Vector3(185, 160, 1), "at": Vector3(185, 0, 0)},
]

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
		elif arg == "--bench":
			_bench_mode = true
		elif arg.begins_with("--size="):
			var dims := arg.trim_prefix("--size=").split("x")
			if dims.size() == 2 and dims[0].is_valid_int() and dims[1].is_valid_int():
				window_size = Vector2i(dims[0].to_int(), dims[1].to_int())
	if not out_dir.ends_with("/"):
		out_dir += "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	# Safety net: never leave the window open.
	get_tree().create_timer(240.0).timeout.connect(func(): _finish("TIMEOUT"))
	_run()

func _run() -> void:
	var win := get_window()
	win.mode = Window.MODE_WINDOWED
	win.size = window_size
	win.position = Vector2i(0, 0)
	await _frames(2)

	slice = (load(SLICE_PATH) as PackedScene).instantiate()
	add_child(slice)
	await _frames(12)   # let autoloads, HUD, VCR, materials and the camera FSM settle

	player = slice.get_node("Player")
	camera = slice.get_node("DroneCamera")
	_side_path = player.get("current_path")
	var hud: CanvasLayer = slice.get_node("HUD")
	var vcr: CanvasLayer = slice.get_node("VcrOverlay")
	# L7: the slice auto-pauses on focus loss; a paused tree renders black frames here.
	slice.get_node("PauseMenu").set("auto_pause_on_focus_loss", false)

	_freeze_gameplay()
	var input_overlay: CanvasLayer = hud.get_node_or_null("InputOverlay")
	if _bench_mode:
		hud.visible = false
		vcr.visible = false
		await _bench()
		_finish("OK")
		return

	# HUD as shipped (debug controls overlay included), then with the overlay hidden and a
	# populated state (damage taken, shield partial, meter half, combo, boss bar) so every
	# HUD element is visible for the UI lens.
	_place(zone_shots[0]["pos"], "side")
	await _frames(3)
	_save("hud_z01_street")
	if input_overlay:
		input_overlay.visible = false
	SignalBus.player_health_changed.emit(70.0, 120.0)
	SignalBus.player_shield_changed.emit(18.0, 40.0)
	SignalBus.ability_meter_changed.emit(55.0, 100.0)
	SignalBus.combo_increased.emit(12)
	SignalBus.boss_spawned.emit("Headliner")
	SignalBus.boss_health_changed.emit(900, 1500)
	SignalBus.boss_shield_changed.emit(1.0, 1.0)
	# boss_spawned plays the priority card (it slides in from off-screen): let the slide-in
	# finish so the shot shows the card's text, not an empty band mid-slide (batch T1).
	await get_tree().create_timer(0.6).timeout
	await _frames(3)
	_save("hud_full_state")
	SignalBus.boss_reset.emit()

	# Gameplay camera, UI hidden.
	hud.visible = false
	vcr.visible = false
	if input_overlay:
		input_overlay.visible = false
	for shot in zone_shots:
		_place(shot["pos"], shot["mode"], int(str(shot["name"]).substr(4, 2)))
		await _frames(3)
		_save(shot["name"])

	# V7: a mid-swing frame per attack so the katana ribbon can be judged (light = cyan, heavy = amber).
	await _swing_shot("vfx_swing_light", false)
	await _swing_shot("vfx_swing_heavy", true)

	# D38 (a): Nick 0.3 s into his death dissolve.
	await _death_dissolve_shot()

	# VCR-only variant of one zone so the overlay can be judged in isolation.
	vcr.visible = true
	_place(zone_shots[4]["pos"], "side", 4)
	await _frames(3)
	_save("mc_z04_scaffold_vcr")
	vcr.visible = false

	# Overviews.
	for shot in overview_shots:
		camera.global_position = shot["from"]
		camera.look_at(shot["at"], Vector3.UP)
		await _frames(3)
		_save(shot["name"])

	# Character lineup: every archetype at real scale side by side, gameplay-camera distance.
	await _lineup()

	# Menus.
	slice.visible = false
	await _menu_shot("res://ui/menus/title_screen.tscn", "menu_title")
	await _menu_shot("res://ui/shop/karens_shop.tscn", "menu_shop")
	await _menu_shot("res://ui/menus/game_over_screen.tscn", "menu_game_over")
	await _menu_shot("res://ui/menus/run_results_screen.tscn", "menu_run_results")
	slice.visible = true
	hud.visible = true
	vcr.visible = true
	var pause: CanvasLayer = slice.get_node("PauseMenu")
	_place(zone_shots[4]["pos"], "side")
	pause.show()
	await _frames(3)
	_save("menu_pause")
	pause.hide()

	_write_inventory()
	_finish("OK")

## AA-R1: per preset, per zone (5 and 10), BENCH_FRAMES frames after a warm-up. Wall time is the
## gap between consecutive frame_post_draw callbacks with vsync off; GPU/CPU ms come from the
## viewport's own render-time measurement. Zone 10 includes the two shadowed truss spots.
func _bench() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var vp_rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	var targets := [
		{"zone": 5, "pos": Vector3(180, 1.0, 0)},
		{"zone": 10, "pos": Vector3(420, 15.5, 0)},
	]
	for preset in GraphicsSettingsScript.PRESETS:
		GraphicsSettingsScript.apply(preset)
		for target in targets:
			_place(target["pos"], "side", int(target["zone"]))
			await _frames(BENCH_WARMUP_FRAMES)
			var wall_total := 0.0
			var gpu_total := 0.0
			var cpu_total := 0.0
			var last := Time.get_ticks_usec()
			for i in BENCH_FRAMES:
				await RenderingServer.frame_post_draw
				var now := Time.get_ticks_usec()
				wall_total += float(now - last) / 1000.0
				last = now
				gpu_total += RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
				cpu_total += RenderingServer.viewport_get_measured_render_time_cpu(vp_rid)
			_save("bench_z%02d_%s" % [int(target["zone"]), preset])
			print("BENCH preset=%s zone=%d frame_ms=%.2f gpu_ms=%.2f cpu_ms=%.2f" % [preset, int(target["zone"]), wall_total / BENCH_FRAMES, gpu_total / BENCH_FRAMES, cpu_total / BENCH_FRAMES])
	RenderingServer.viewport_set_measure_render_time(vp_rid, false)

func _place(pos: Vector3, mode: String, zone: int = 0) -> void:
	# Apply the zone's atmosphere instantly (no zone_entered fires while frozen).
	if zone > 0:
		var atmo: Node = slice.find_child("ZoneAtmosphere", true, false)
		if atmo and atmo.has_method("apply_zone"):
			atmo.apply_zone(zone, true)
	player.global_position = pos
	player.velocity = Vector3.ZERO
	if "current_path" in player:
		player.current_path = null if mode == "top" else _side_path
	var offset := SIDE_OFFSET
	var rot := Vector3.ZERO
	match mode:
		"top":
			offset = TOP_OFFSET
			rot = TOP_ROT
		"inside":
			offset = Vector3(0, 3, 5.5)
		"high":
			offset = Vector3(0, 9, 11)
			rot = Vector3(-PI / 5.0, 0, 0)
	camera.base_position = pos + offset
	camera.global_position = pos + offset
	camera.rotation = rot
	# Keep Nick facing right so the lineup/zones are comparable.
	var mesh: Node3D = player.get_node("MeshInstance3D")
	mesh.rotation.y = PI / 2.0

## V7: wakes Nick for a moment, starts a light / heavy swing, steps 6 physics frames (mid-swing,
## the ribbon has 6 samples) and shoots from a close side camera; then freezes him again.
func _swing_shot(shot_name: String, heavy: bool) -> void:
	_place(zone_shots[0]["pos"], "side", 1)
	var pos: Vector3 = zone_shots[0]["pos"]
	camera.base_position = pos + Vector3(0.0, 1.3, 4.2)
	camera.global_position = pos + Vector3(0.0, 1.3, 4.2)
	camera.rotation = Vector3.ZERO
	player.process_mode = Node.PROCESS_MODE_INHERIT
	await _frames(2)
	player.global_position = pos
	player.velocity = Vector3.ZERO
	player.set("pending_attack_heavy", heavy)
	player.state_machine.transition_to("StateAttack")
	for i in 6:
		await get_tree().physics_frame
	await _frames(1)
	_save(shot_name)
	player.state_machine.transition_to("StateIdle")
	# Let the idle pose settle before freezing him again (the lineup close-ups reuse this body).
	for i in 40:
		await get_tree().physics_frame
	player.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(2)

## D38 (a): wakes Nick, runs the lethal-hit path (flash + dissolve, no GameManager side effects),
## shoots 0.3 s of real time later from the close side camera, then restores him and freezes him again.
func _death_dissolve_shot() -> void:
	_place(zone_shots[0]["pos"], "side", 1)
	var pos: Vector3 = zone_shots[0]["pos"]
	camera.base_position = pos + Vector3(0.0, 1.3, 4.2)
	camera.global_position = pos + Vector3(0.0, 1.3, 4.2)
	camera.rotation = Vector3.ZERO
	player.process_mode = Node.PROCESS_MODE_INHERIT
	await _frames(2)
	player.global_position = pos
	player.velocity = Vector3.ZERO
	player.call("_on_died")
	await get_tree().create_timer(0.3, true, false, true).timeout
	await _frames(1)
	_save("death_dissolve")
	player.call("_on_player_respawned")
	for i in 40:
		await get_tree().physics_frame
	player.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(2)

func _lineup() -> void:
	var rig := Node3D.new()
	rig.name = "Lineup"
	rig.position = Vector3(0, 400, 0)
	slice.add_child(rig)
	var floor := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(40, 1, 10)
	floor.mesh = box
	floor.position = Vector3(10, -0.5, 0)
	rig.add_child(floor)
	var light := OmniLight3D.new()
	light.light_energy = 2.0
	light.omni_range = 40.0
	light.position = Vector3(10, 6, 4)
	rig.add_child(light)
	var scenes := [
		["res://characters/enemies/runner/runner.tscn", 0.0, 0.9],
		["res://characters/enemies/detonator/detonator.tscn", 2.0, 0.9],
		["res://characters/enemies/bruiser/bruiser.tscn", 4.0, 1.1],
		["res://characters/enemies/sniper/sniper.tscn", 8.0, 0.9],
		["res://characters/enemies/enforcer/enforcer.tscn", 13.0, 1.5],
		["res://characters/enemies/headliner/headliner.tscn", 21.0, 3.0],
	]
	for s in scenes:
		var inst: Node3D = (load(s[0]) as PackedScene).instantiate()
		rig.add_child(inst)
		inst.global_position = rig.global_position + Vector3(s[1], s[2], 0)
		if (s[0] as String).ends_with("bruiser.tscn"):
			# AA-M4: one hit (half the shield) so the health bar under his feet is on screen.
			var hit := DamageInfo.new()
			hit.amount = 50.0
			(inst.get("health_component") as HealthComponent).take_damage(hit)
		inst.process_mode = Node.PROCESS_MODE_DISABLED
	# Nick stands at the left of the lineup.
	player.global_position = rig.global_position + Vector3(-4, 1.0, 0)
	player.get_node("MeshInstance3D").rotation.y = PI / 2.0
	await _frames(6)
	camera.global_position = rig.global_position + Vector3(8, 4, 18)
	camera.look_at(rig.global_position + Vector3(8, 2, 0), Vector3.UP)
	await _frames(3)
	_save("lineup_all")
	# Close-ups: 4 angles of Nick, one of each enemy.
	var nick_pos: Vector3 = player.global_position
	var angles := {"front": Vector3(0, 1, 5), "back": Vector3(0, 1, -5), "left": Vector3(-5, 1, 0), "right": Vector3(5, 1, 0)}
	for key in angles.keys():
		camera.global_position = nick_pos + angles[key]
		camera.look_at(nick_pos + Vector3(0, 0.2, 0), Vector3.UP)
		await _frames(2)
		_save("closeup_nick_%s" % key)
	var names := ["runner", "detonator", "bruiser", "sniper", "enforcer", "headliner"]
	for i in scenes.size():
		var p: Vector3 = rig.global_position + Vector3(scenes[i][1], scenes[i][2], 0)
		var dist: float = 5.0 + scenes[i][2] * 1.5
		camera.global_position = p + Vector3(dist * 0.6, dist * 0.35, dist)
		camera.look_at(p, Vector3.UP)
		await _frames(2)
		_save("closeup_%s" % names[i])
	# X1: Nick half hidden behind a pillar - the x-ray silhouette should still show him.
	var pillar := MeshInstance3D.new()
	var pillar_mesh := BoxMesh.new()
	pillar_mesh.size = Vector3(1.0, 3.0, 0.4)
	pillar.mesh = pillar_mesh
	rig.add_child(pillar)
	pillar.global_position = nick_pos + Vector3(0.0, 0.5, 1.6)
	camera.global_position = nick_pos + Vector3(0.0, 1.0, 6.0)
	camera.look_at(nick_pos + Vector3(0.0, 0.2, 0.0), Vector3.UP)
	await _frames(3)
	_save("xray_nick_behind_pillar")
	pillar.queue_free()

func _menu_shot(path: String, shot_name: String) -> void:
	var inst: Node = (load(path) as PackedScene).instantiate()
	add_child(inst)
	await _frames(4)
	_save(shot_name)
	inst.queue_free()
	await _frames(1)

func _save(shot_name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var path := out_dir + shot_name + ".png"
	var err := img.save_png(path)
	print("CAPTURE %s %s %dx%d" % [("OK" if err == OK else "FAIL"), path, img.get_width(), img.get_height()])

func _frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func _write_inventory() -> void:
	var inv := {
		"godot": Engine.get_version_info()["string"],
		"renderer": RenderingServer.get_current_rendering_method(),
		"viewport": [get_viewport().size.x, get_viewport().size.y],
		"msaa_3d": get_viewport().msaa_3d,
		"screen_space_aa": get_viewport().screen_space_aa,
		"scaling_3d_scale": get_viewport().scaling_3d_scale,
		"camera": {"fov": camera.fov, "near": camera.near, "far": camera.far, "projection": camera.projection},
		"environment": {}, "lights": [], "meshes": [], "csg": [],
	}
	var we: WorldEnvironment = slice.get_node("WorldEnvironment")
	var env: Environment = we.environment
	inv["environment"] = {
		"background_mode": env.background_mode, "background_color": str(env.background_color),
		"ambient_source": env.ambient_light_source, "ambient_color": str(env.ambient_light_color),
		"ambient_energy": env.ambient_light_energy, "tonemap_mode": env.tonemap_mode,
		"tonemap_exposure": env.tonemap_exposure, "glow": env.glow_enabled,
		"glow_intensity": env.glow_intensity, "glow_bloom": env.glow_bloom,
		"glow_hdr_threshold": env.glow_hdr_threshold, "ssao": env.ssao_enabled, "ssil": env.ssil_enabled,
		"sdfgi": env.sdfgi_enabled, "fog": env.fog_enabled, "volumetric_fog": env.volumetric_fog_enabled,
	}
	_walk(slice, inv)
	var f := FileAccess.open(out_dir + "inventory_desktop.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(inv, "  "))
	f.close()
	print("INVENTORY written: %d meshes, %d csg, %d lights" % [inv["meshes"].size(), inv["csg"].size(), inv["lights"].size()])

func _walk(node: Node, inv: Dictionary) -> void:
	if node.name == "Lineup":
		return
	if node is Light3D:
		inv["lights"].append({"path": str(slice.get_path_to(node)), "type": node.get_class(),
			"color": str(node.light_color), "energy": node.light_energy, "shadow": node.shadow_enabled,
			"range": node.omni_range if node is OmniLight3D else 0.0})
	elif node is CSGBox3D:
		var mat: Material = node.material
		inv["csg"].append({"path": str(slice.get_path_to(node)), "size": str(node.size),
			"collision": node.use_collision, "material": (mat.get_class() if mat else "none"),
			"albedo": (str(mat.albedo_color) if mat is StandardMaterial3D else ""),
			"emission": (str(mat.emission) if (mat is StandardMaterial3D and mat.emission_enabled) else "")})
	elif node is MeshInstance3D and node.mesh:
		var tris := 0
		for s in node.mesh.get_surface_count():
			var arrays: Array = node.mesh.surface_get_arrays(s)
			var idx = arrays[Mesh.ARRAY_INDEX]
			var verts = arrays[Mesh.ARRAY_VERTEX]
			tris += (idx.size() / 3) if idx else ((verts.size() / 3) if verts else 0)
		inv["meshes"].append({"path": str(slice.get_path_to(node)), "mesh": node.mesh.get_class(),
			"surfaces": node.mesh.get_surface_count(), "tris": tris, "aabb_size": str(node.get_aabb().size),
			"override": (node.material_override.get_class() if node.material_override else ""),
			"overlay": (node.material_overlay.get_class() if node.material_overlay else ""),
			"visible": node.is_visible_in_tree(), "cast_shadow": node.cast_shadow})
	for c in node.get_children():
		_walk(c, inv)

## Freeze the player, the camera FSM and every scene-placed enemy so teleports stick and
## nothing chases; everything still renders. (Pausing the whole tree left CSG and the
## camera unbuilt → black frames.)
func _freeze_gameplay() -> void:
	player.process_mode = Node.PROCESS_MODE_DISABLED
	camera.process_mode = Node.PROCESS_MODE_DISABLED
	for body in slice.find_children("*", "CharacterBody3D", true, false):
		body.process_mode = Node.PROCESS_MODE_DISABLED

func _finish(status: String) -> void:
	if _done:
		return
	_done = true
	print("CAPTURE_RUN_DONE ", status)
	get_tree().quit()
