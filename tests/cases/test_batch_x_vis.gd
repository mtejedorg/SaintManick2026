extends "res://tests/framework/test_case.gd"

# Batch X-vis: the x-ray silhouette (X1), procedural anticipation for static bodies (X2), the
# kit-bashed Bruiser/Runner silhouettes (X3), skyline windows + panel normals (X4), directional
# sparks / impact flash / role palette (X5) and the shared telegraph-zone helper (X6).

const PLAYER_SCENE := "res://characters/player/player.tscn"
const RUNNER_SCENE := "res://characters/enemies/runner/runner.tscn"
const BRUISER_SCENE := "res://characters/enemies/bruiser/bruiser.tscn"
const SNIPER_SCENE := "res://characters/enemies/sniper/sniper.tscn"
const ENFORCER_SCENE := "res://characters/enemies/enforcer/enforcer.tscn"
const HEADLINER_SCENE := "res://characters/enemies/headliner/headliner.tscn"
const SLICE_PATH := "res://levels/slice/vertical_slice.tscn"
const VISUAL_SCRIPT := preload("res://characters/shared/character_visual.gd")
const VfxManagerScript := preload("res://vfx/vfx_manager.gd")
const TelegraphZoneScript := preload("res://vfx/telegraph_zone.gd")

var _nodes: Array[Node] = []

func after_each() -> void:
	super.after_each()
	for n in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()

func _keep(n: Node) -> Node:
	_nodes.append(n)
	return n

func _spawn(scene_path: String, pos: Vector3) -> Node3D:
	var n: Node3D = _keep((load(scene_path) as PackedScene).instantiate())
	n.position = pos
	add_child(n)
	return n

## A bare CharacterVisual with a unit Pivot; `animated` parents it under a host that carries an
## EnemyAnimator node (the rigged Runner/Bruiser layout).
func _bare_visual(animated: bool, hover: float = 0.0) -> CharacterVisual:
	var host: Node3D = _keep(Node3D.new())
	if animated:
		var animator := Node.new()
		animator.name = "EnemyAnimator"
		host.add_child(animator)
	var visual := MeshInstance3D.new()
	visual.set_script(VISUAL_SCRIPT)
	visual.hover_amplitude = hover
	var pivot := Node3D.new()
	pivot.name = "Pivot"
	pivot.position = Vector3(0.0, 0.5, 0.0)
	visual.add_child(pivot)
	host.add_child(visual)
	add_child(host)
	return visual as CharacterVisual

# --- X1 ------------------------------------------------------------------------------------

func test_x1_the_xray_shader_draws_without_the_depth_test_at_low_alpha() -> void:
	var shader := load("res://assets/shaders/neon_rim_xray.gdshader") as Shader
	assert_not_null(shader, "neon_rim_xray.gdshader loads")
	assert_true(shader.code.contains("depth_test_disabled"), "Depth test off: it shows through occluders")
	assert_true(shader.code.contains("blend_mix") and not shader.code.contains("blend_add"), "Mixed, never additive (no bloom blow-out)")
	assert_true(shader.code.contains("0.25"), "Alpha ~0.25")

func test_x1_the_player_visual_has_the_xray_pass_and_enemies_do_not() -> void:
	var player: PlayerController = _spawn(PLAYER_SCENE, Vector3(0.0, 200.0, 5000.0))
	var nick := player.get_node("MeshInstance3D/CharacterVisual") as CharacterVisual
	assert_true(nick.xray_when_occluded, "nick_visual.tscn turns it on")
	assert_true(nick.has_xray_pass(), "The player's rim overlay chains the x-ray pass")
	var overlay := nick.skinned_meshes[0].material_overlay as ShaderMaterial
	assert_true(overlay.next_pass is ShaderMaterial, "...as its next_pass")
	assert_eq((overlay.next_pass as ShaderMaterial).shader, load("res://assets/shaders/neon_rim_xray.gdshader"), "...running the x-ray shader")
	var runner: Node3D = _spawn(RUNNER_SCENE, Vector3(0.0, 200.0, 5010.0))
	var bruiser: Node3D = _spawn(BRUISER_SCENE, Vector3(4.0, 200.0, 5010.0))
	var enforcer: Node3D = _spawn(ENFORCER_SCENE, Vector3(8.0, 200.0, 5010.0))
	for enemy in [runner, bruiser, enforcer]:
		var v := enemy.get_node("MeshInstance3D") as CharacterVisual
		assert_false(v.xray_when_occluded, "%s does not opt in" % enemy.name)
		assert_false(v.has_xray_pass(), "%s has no x-ray pass" % enemy.name)

# --- X2 ------------------------------------------------------------------------------------

func test_x2_a_static_visual_squashes_lifts_and_returns_to_rest() -> void:
	var v := _bare_visual(false)
	var base_scale: Vector3 = v.pivot.scale
	var base_y: float = v.pivot.position.y
	var tween := v.play_anticipation(0.4)
	assert_not_null(tween, "The scale tween runs on a static visual")
	assert_true(v.is_anticipating(), "...and holds until the strike")
	await get_tree().create_timer(0.33).timeout   # past the 70 % wind-up (0.28 s)
	assert_almost_eq(v.pivot.scale.y, 0.94, 0.01, "Squash Y to 0.94")
	assert_almost_eq(v.pivot.scale.x, 1.04, 0.01, "Bulge X to 1.04")
	assert_almost_eq(v.pivot.scale.z, 1.04, 0.01, "Bulge Z to 1.04")
	assert_almost_eq(v.pivot.position.y, base_y + 0.15, 0.01, "Lifted 0.15 m")
	var snap := v.play_strike_snap()
	assert_not_null(snap, "The strike snap runs")
	assert_false(v.is_anticipating(), "The strike releases the hold")
	await get_tree().create_timer(0.085).timeout
	assert_true(v.pivot.scale.y > 1.0, "Snapped tall (%f)" % v.pivot.scale.y)
	await get_tree().create_timer(0.35).timeout
	assert_almost_eq(v.pivot.scale.y, base_scale.y, 0.001, "Scale returns to rest")
	assert_almost_eq(v.pivot.position.y, base_y, 0.001, "The pivot returns to rest")

func test_x2_an_animated_body_gets_no_procedural_anticipation() -> void:
	var animated := _bare_visual(true)
	assert_true(animated.has_enemy_animator(), "Precondition: it has an EnemyAnimator")
	assert_null(animated.play_anticipation(0.4), "No wind-up tween on a rigged body")
	assert_null(animated.play_strike_snap(), "...no strike snap")
	assert_null(animated.play_recoil(), "...no recoil")
	assert_eq(animated.pivot.scale, Vector3.ONE, "Its pivot is untouched")
	var static_v := _bare_visual(false)
	assert_not_null(static_v.play_recoil(), "The same call runs on a static body")

func test_x2_an_unstruck_wind_up_lets_go_by_itself() -> void:
	var v := _bare_visual(false)
	v.play_anticipation(0.1)
	await get_tree().create_timer(0.1 * VISUAL_SCRIPT.ANTICIPATION_TIMEOUT_BEATS + 0.3).timeout
	assert_false(v.is_anticipating(), "A cancelled telegraph does not leave the body crouched")
	assert_almost_eq(v.pivot.scale.y, 1.0, 0.001, "Back at rest")
	assert_almost_eq(v.pivot.position.y, 0.5, 0.001, "...and on the ground")

func test_x2_the_beat_pulse_yields_to_a_held_wind_up() -> void:
	var v := _bare_visual(false)
	v.play_anticipation(0.4)
	v.beat_pulse(0.05, 0.2)
	await get_tree().create_timer(0.33).timeout
	assert_almost_eq(v.pivot.scale.y, 0.94, 0.01, "The beat squash did not fight the crouch")

func test_x2_the_enforcer_and_headliner_telegraph_wind_up_and_their_strike_snaps() -> void:
	var enforcer: EnforcerEnemy = _spawn(ENFORCER_SCENE, Vector3(0.0, 300.0, 15600.0))
	enforcer.state_machine.transition_to("StateTelegraph")
	assert_true(enforcer.character_visual.is_anticipating(), "Enforcer telegraph: wind-up")
	enforcer.state_machine.transition_to("State3HitBurst")
	assert_false(enforcer.character_visual.is_anticipating(), "Enforcer attack: the snap releases it")
	var boss: HeadlinerBoss = _spawn(HEADLINER_SCENE, Vector3(0.0, 300.0, 15700.0))
	boss.state_machine.transition_to("StateTelegraph")
	assert_true(boss.character_visual.is_anticipating(), "Headliner telegraph: wind-up")
	boss.state_machine.transition_to("StateMelee")
	assert_false(boss.character_visual.is_anticipating(), "Headliner melee: the snap releases it")

func test_x2_the_sniper_kicks_back_when_it_fires() -> void:
	var sniper := _spawn(SNIPER_SCENE, Vector3(0.0, 300.0, 15800.0))
	assert_true(sniper.character_visual.pivot != null, "Precondition: the drone has a Pivot")
	sniper.is_active = true
	sniper.is_cycle_armed = true
	sniper._on_beat("primary", 1)
	assert_true(sniper.laser_hitbox.is_active, "Precondition: the shot fired")
	await get_tree().create_timer(0.04).timeout
	assert_true(sniper.character_visual.pivot.scale.y < sniper.character_visual._pivot_base_scale.y, "The drone squashes on the shot")

# --- X3 ------------------------------------------------------------------------------------

func _attachment(root: Node, path: String) -> BoneAttachment3D:
	return root.get_node_or_null("MeshInstance3D/Body/Skeleton3D/" + path) as BoneAttachment3D

func test_x3_the_bruiser_kit_bash_attachments_resolve_their_bones() -> void:
	var bruiser: BruiserEnemy = _spawn(BRUISER_SCENE, Vector3(0.0, 200.0, 5100.0))
	for pair in [["ShoulderPadLeft", "mixamorig_LeftShoulder"], ["ShoulderPadRight", "mixamorig_RightShoulder"], ["ShieldSlab", "mixamorig_LeftHand"]]:
		var att := _attachment(bruiser, pair[0])
		assert_not_null(att, "Bruiser has %s" % pair[0])
		if att == null:
			continue
		assert_eq(att.bone_name, pair[1], "%s rides %s" % [pair[0], pair[1]])
		assert_true(att.get_bone_idx() >= 0, "%s resolves its bone (idx %d)" % [pair[0], att.get_bone_idx()])
		assert_true(att.get_child_count() >= 3, "%s carries slab + magenta edge meshes" % pair[0])
	var visual := bruiser.character_visual
	for sm in visual.skinned_meshes:
		assert_false(sm.get_parent() is BoneAttachment3D, "The rim/tint pass skips the kit-bash meshes")

func test_x3_the_runner_kit_bash_attachments_resolve_their_bones() -> void:
	var runner: RunnerEnemy = _spawn(RUNNER_SCENE, Vector3(0.0, 200.0, 5200.0))
	for pair in [["Hood", "mixamorig_Head"], ["CoatTails", "mixamorig_Hips"]]:
		var att := _attachment(runner, pair[0])
		assert_not_null(att, "Runner has %s" % pair[0])
		if att == null:
			continue
		assert_eq(att.bone_name, pair[1])
		assert_true(att.get_bone_idx() >= 0, "%s resolves its bone" % pair[0])
	assert_eq(_attachment(runner, "CoatTails").get_child_count(), 4, "Two coat tails + two hem lines")
	assert_true(_attachment(runner, "Hood").get_child(0).mesh is CylinderMesh, "A narrow hood cone")
	var bruiser: Node3D = _spawn(BRUISER_SCENE, Vector3(4.0, 200.0, 5200.0))
	assert_null(_attachment(bruiser, "Hood"), "The Bruiser is not the Runner")

func test_x3_the_shield_slab_exists_only_while_the_shield_holds() -> void:
	var bruiser: BruiserEnemy = _spawn(BRUISER_SCENE, Vector3(0.0, 200.0, 5300.0))
	assert_true(bruiser.health_component.current_shield > 0.0, "Precondition: shielded at spawn")
	assert_true(bruiser.shield_slab.visible, "Shield up: slab shown")
	bruiser.health_component.current_shield = 0.0
	bruiser._on_shield_changed(0.0, bruiser.health_component.max_shield)
	assert_false(bruiser.shield_slab.visible, "Shield at 0: slab hidden")
	bruiser._on_shield_changed(30.0, bruiser.health_component.max_shield)
	assert_true(bruiser.shield_slab.visible, "Shield regenerates: slab back")

# --- X4 ------------------------------------------------------------------------------------

func _png_size(path: String) -> Vector2i:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	return Vector2i(img.get_width(), img.get_height()) if img else Vector2i.ZERO

func test_x4_both_procedural_textures_exist_at_the_right_size() -> void:
	assert_eq(_png_size("res://assets/textures/skyline_windows.png"), Vector2i(1024, 2048), "Window atlas 1024 x 2048")
	assert_eq(_png_size("res://assets/textures/panel_normal.png"), Vector2i(512, 512), "Panel normal 512 x 512")
	var img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/textures/skyline_windows.png"))
	var lit := 0
	for y in range(0, 2048, 8):
		for x in range(0, 1024, 8):
			if img.get_pixel(x, y).get_luminance() > 0.1:
				lit += 1
	var share := float(lit) / float(256 * 128)
	assert_true(share > 0.03 and share < 0.25, "Mostly dark with a few lit windows (%f lit)" % share)

func test_x4_the_materials_reference_the_textures() -> void:
	var sky := load("res://assets/materials/skyline_dark.tres") as StandardMaterial3D
	assert_true(sky.emission_enabled and sky.emission_texture != null, "skyline_dark emits the window grid")
	assert_eq(sky.emission_texture.resource_path, "res://assets/textures/skyline_windows.png")
	assert_almost_eq(sky.emission_energy_multiplier, 1.5, 0.01, "Emission energy 1.5")
	assert_true(sky.uv1_triplanar, "Triplanar on the tower bodies")
	assert_almost_eq(sky.uv1_scale.x * 48.0, 1.0, 0.02, "~1 m windows across (48 per tile)")
	assert_almost_eq(sky.uv1_scale.y * 96.0, 1.0, 0.02, "~1 m windows up (96 per tile)")
	for path in ["wall_dark", "floor_wet"]:
		var m := load("res://assets/materials/%s.tres" % path) as StandardMaterial3D
		assert_true(m.normal_enabled, "%s has the normal map on" % path)
		assert_eq(m.normal_texture.resource_path, "res://assets/textures/panel_normal.png", "%s uses the panel normal" % path)
		assert_almost_eq(m.normal_scale, 0.6, 0.0001, "%s normal_scale 0.6" % path)
		assert_true(m.uv1_triplanar, "%s is triplanar" % path)
	var floor_mat := load("res://assets/materials/floor_wet.tres") as StandardMaterial3D
	assert_almost_eq(floor_mat.roughness, 0.1, 0.0001, "The wet floor keeps its reflections")
	assert_almost_eq(floor_mat.metallic, 0.3, 0.0001)

func test_x4_the_slice_has_window_towers_signs_and_a_far_layer() -> void:
	var slice: Node3D = _keep((load(SLICE_PATH) as PackedScene).instantiate())
	var signs := 0
	for group in ["Skyline_Z1_2", "Skyline_Z7_9", "Skyline_Z10"]:
		var near := slice.get_node(group)
		var far := slice.get_node_or_null(group + "_Far") as Node3D
		assert_not_null(far, "%s has a far haze layer" % group)
		if far == null:
			continue
		assert_eq(far.position.z, -90.0, "Far layer at z -90")
		assert_almost_eq(far.scale.x, 1.6, 0.0001, "...scaled 1.6")
		var near_towers := 0
		for n in near.get_children():
			if String(n.name).contains("StripSign"):
				signs += 1
				assert_true(n is CSGBox3D and n.size.y > n.size.x * 4.0, "%s is a vertical sign" % n.name)
			elif not String(n.name).contains("Strip"):
				near_towers += 1
		var far_towers := 0
		for n in far.get_children():
			far_towers += 1
			var box := n as CSGBox3D
			assert_false(box.use_collision, "%s/%s: no collision" % [far.name, n.name])
			assert_eq(box.gi_mode, GeometryInstance3D.GI_MODE_DISABLED, "...gi disabled")
			assert_eq(box.material.resource_path, "res://assets/materials/skyline_far.tres", "...hazed material")
		assert_eq(far_towers, near_towers, "Every near tower has a far twin in %s" % group)
	assert_true(signs >= 6 and signs <= 9, "2-3 rung strips per group became vertical signs (%d)" % signs)
	var far_mat := load("res://assets/materials/skyline_far.tres") as StandardMaterial3D
	var near_mat := load("res://assets/materials/skyline_dark.tres") as StandardMaterial3D
	assert_true(far_mat.albedo_color.get_luminance() < near_mat.albedo_color.get_luminance(), "The far layer is darker")

# --- X5 ------------------------------------------------------------------------------------

## Emits hit_landed with its normal (Y1: the bus signal always carries one).
func _emit_hit(position: Vector3, hit_type: String, normal: Vector3) -> void:
	SignalBus.hit_landed.emit(position, hit_type, normal)

func _vfx() -> Node:
	var vfx: Node = _keep(VfxManagerScript.new())
	add_child(vfx)
	return vfx

func _busy_spark(vfx: Node) -> GPUParticles3D:
	for i in vfx._spark_busy.size():
		if vfx._spark_busy[i]:
			return vfx._spark_pool[i]
	return null

func test_x5_the_spark_burst_is_aimed_along_the_hit_normal() -> void:
	var vfx := _vfx()
	vfx._on_hit_landed(Vector3(5.0, 1.0, 0.0), "light", Vector3(1.0, 0.0, 0.0))
	var spark := _busy_spark(vfx)
	assert_not_null(spark, "A spark fired")
	var mat := spark.process_material as ParticleProcessMaterial
	assert_true(mat.direction.is_equal_approx(Vector3(1.0, 0.0, 0.0)), "direction = the hit normal (%s)" % str(mat.direction))
	assert_almost_eq(mat.spread, 55.0, 0.001, "spread 55")
	assert_eq(spark.amount, 18, "amount 24 -> 18")

func test_x5_a_blocked_hit_borrows_the_swings_direction_and_a_normal_less_hit_bursts_omni() -> void:
	var vfx := _vfx()
	var attacker: Node3D = _keep(Node3D.new())
	add_child(attacker)
	attacker.global_position = Vector3(-2.0, 1.0, 0.0)
	var info := DamageInfo.new()
	info.source = attacker
	vfx._on_player_hit_landed(info)
	vfx._on_hit_blocked(Vector3(0.0, 1.0, 0.0))
	var spark := _busy_spark(vfx)
	var mat := spark.process_material as ParticleProcessMaterial
	assert_true(mat.direction.is_equal_approx(Vector3(1.0, 0.0, 0.0)), "Attacker -> target is +X (%s)" % str(mat.direction))
	var vfx2 := _vfx()
	vfx2._on_hit_blocked(Vector3(3.0, 1.0, 0.0))
	var mat2 := _busy_spark(vfx2).process_material as ParticleProcessMaterial
	assert_almost_eq(mat2.spread, 180.0, 0.001, "No direction known: the old omni burst")
	var vfx3 := _vfx()
	vfx3._on_hit_landed(Vector3(3.0, 1.0, 0.0), "light")
	var mat3 := _busy_spark(vfx3).process_material as ParticleProcessMaterial
	assert_almost_eq(mat3.spread, 180.0, 0.001, "A hit_landed without a normal is omni")

func test_x5_the_hit_landed_signal_reaches_the_manager_with_its_direction() -> void:
	var vfx := _vfx()
	_emit_hit(Vector3(2.0, 1.0, 0.0), "heavy", Vector3(0.0, 0.0, 1.0))
	var spark := _busy_spark(vfx)
	assert_not_null(spark, "The bus event fired a spark")

func test_x5_the_spark_carries_a_pooled_flash_and_a_ring() -> void:
	var vfx := _vfx()
	var spark: GPUParticles3D = vfx._spark_pool[0]
	var flash := spark.get_node_or_null("Flash") as MeshInstance3D
	var ring := spark.get_node_or_null("Ring") as MeshInstance3D
	assert_not_null(flash, "Flash quad is a child of hit_spark.tscn")
	assert_not_null(ring, "Ring quad is a child of hit_spark.tscn")
	assert_eq((flash.mesh as QuadMesh).size, Vector2(1.0, 1.0), "Flash ~1 m")
	assert_eq((flash.material_override as StandardMaterial3D).billboard_mode, BaseMaterial3D.BILLBOARD_ENABLED, "Billboard")
	assert_false(spark.is_flash_visible(), "Hidden until a hit")
	vfx._on_hit_landed(Vector3.ZERO, "light", Vector3.RIGHT)
	assert_true(spark.is_flash_visible(), "A hit shows the flash...")
	assert_true(ring.visible, "...and the ring")
	# Deterministic: step the spark's own effect tween past FLASH_SECONDS / RING_SECONDS (no wall clock).
	assert_true(spark._fx_tween != null and spark._fx_tween.is_valid(), "The flash runs on the spark's own tween")
	spark._fx_tween.custom_step(1.0)
	assert_false(spark.is_flash_visible(), "...for ~0.06 s")
	assert_false(ring.visible, "The ring hides once it has expanded")
	assert_true(vfx._spark_pool[1].get_node("Flash").material_override != flash.material_override, "Each pooled slot owns its flash material")

func test_x5_the_palette_follows_the_hit_type() -> void:
	var light: Array = VfxManagerScript.palette_for("light", false)
	assert_true(light[0].is_equal_approx(VfxManagerScript.COLOR_CYAN) and light[1].is_equal_approx(VfxManagerScript.COLOR_WHITE), "light: cyan / white")
	var heavy: Array = VfxManagerScript.palette_for("heavy", false)
	assert_true(heavy[0].is_equal_approx(VfxManagerScript.COLOR_AMBER) and heavy[1].is_equal_approx(VfxManagerScript.COLOR_CYAN), "heavy: amber / cyan (not magenta)")
	var boss: Array = VfxManagerScript.palette_for("light", true)
	assert_true(boss[0].is_equal_approx(VfxManagerScript.COLOR_AMBER) and boss[1].is_equal_approx(VfxManagerScript.COLOR_RED), "boss: amber / red")
	assert_true(VfxManagerScript.palette_for("heavy", true)[1].is_equal_approx(VfxManagerScript.COLOR_RED), "...whatever the weight")
	var vfx := _vfx()
	vfx._on_hit_landed(Vector3(9.0, 1.0, 0.0), "heavy", Vector3.RIGHT)
	var mat := _busy_spark(vfx).process_material as ParticleProcessMaterial
	assert_true(mat.color.is_equal_approx(VfxManagerScript.COLOR_AMBER), "A heavy hit paints amber sparks")
	var vfx2 := _vfx()
	vfx2._on_hit_blocked(Vector3(9.0, 1.0, 0.0))
	var blocked := _busy_spark(vfx2).process_material as ParticleProcessMaterial
	assert_true(blocked.color.is_equal_approx(VfxManagerScript.COLOR_WHITE), "A blocked hit stays white/steel")

func test_x5_a_hit_on_a_boss_hurtbox_paints_amber_and_red() -> void:
	var boss: EnforcerEnemy = _spawn(ENFORCER_SCENE, Vector3(0.0, 300.0, 15900.0))
	var vfx := _vfx()
	var at: Vector3 = boss.get_node("Hurtbox3D").global_position
	assert_true(vfx._is_boss_hit_at(at), "The Enforcer hurtbox is a boss target")
	vfx._on_hit_landed(at, "light", Vector3.RIGHT)
	var mat := _busy_spark(vfx).process_material as ParticleProcessMaterial
	assert_true(mat.color.is_equal_approx(VfxManagerScript.COLOR_AMBER), "Boss hit: amber core")
	var runner: Node3D = _spawn(RUNNER_SCENE, Vector3(0.0, 300.0, 16000.0))
	assert_false(vfx._is_boss_hit_at(runner.get_node("Hurtbox3D").global_position), "A Runner is not a boss")

# --- X6 ------------------------------------------------------------------------------------

func test_x6_the_telegraph_zone_helper_serves_all_four_enemies() -> void:
	var enemies: Array[Node3D] = [
		_spawn(RUNNER_SCENE, Vector3(0.0, 200.0, 5400.0)),
		_spawn(BRUISER_SCENE, Vector3(4.0, 200.0, 5400.0)),
		_spawn(ENFORCER_SCENE, Vector3(8.0, 200.0, 5400.0)),
		_spawn(HEADLINER_SCENE, Vector3(16.0, 200.0, 5400.0)),
	]
	for e in enemies:
		var zone := e.telegraph_zone as MeshInstance3D
		assert_not_null(zone, "%s has a zone" % e.name)
		TelegraphZoneScript.show_for_beat(zone)
		assert_true(zone.visible, "%s: helper shows the zone" % e.name)
		assert_almost_eq(zone.current_alpha(), 0.15, 0.0001, "...fading in from 0.15")
		TelegraphZoneScript.hide_zone(zone)
		assert_false(zone.visible, "%s: helper hides it" % e.name)
		var src := FileAccess.get_file_as_string((e.get_script() as Script).resource_path)
		assert_false(src.contains("show_telegraph(60.0"), "%s no longer carries its own copy of the beat maths" % e.name)
		assert_true(src.contains("TelegraphZoneScript.show_for_beat"), "%s calls the shared helper" % e.name)
	TelegraphZoneScript.show_for_beat(null)
	TelegraphZoneScript.hide_zone(null)
	assert_true(true, "The helper is null-safe")
