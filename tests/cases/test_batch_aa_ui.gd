extends "res://tests/framework/test_case.gd"

# Batch AA-ui (owner decisions D47-D50, D57, D39 front end): AA-U1 the title plate, AA-U2 START
# RUN hidden in the demo build, AA-U3 the amber ability meter, AA-U4 the demo call to action,
# AA-U5 pooled damage popups, AA-U6 the GRAPHICS options row.

const TITLE_SCENE := "res://ui/menus/title_screen.tscn"
const OPTIONS_SCENE := "res://ui/menus/options_menu.tscn"
const ABILITY_SCENE := "res://ui/hud/ability_bar.tscn"
const RESULTS_SCENE := "res://ui/menus/run_results_screen.tscn"
const GAME_OVER_SCENE := "res://ui/menus/game_over_screen.tscn"
const THEME_PATH := "res://ui/theme/neon_theme.tres"
const PLATE_PATH := "res://ui/menus/art/title_bg.png"
const RunResultsScreen = preload("res://ui/menus/run_results_screen.gd")
const GraphicsPreset = preload("res://ui/menus/graphics_preset.gd")
const VfxManagerScript = preload("res://vfx/vfx_manager.gd")
const AMBER := Color(1.0, 0.78, 0.15, 1.0)

var _nodes: Array[Node] = []
var _demo_before: bool = false
var _flashes_before: bool = false
var _preset_before: String = "medium"

func before_each() -> void:
	GameManager.is_test = true
	_demo_before = GameManager.demo_mode
	_flashes_before = SaveManager.profile.reduce_flashes
	_preset_before = SaveManager.profile.graphics_preset

func after_each() -> void:
	super.after_each()
	for n in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()
	GameManager.demo_mode = _demo_before
	SaveManager.profile.reduce_flashes = _flashes_before
	SaveManager.profile.graphics_preset = _preset_before

func _add(scene_path: String, before_ready: Callable = Callable()) -> Node:
	var n: Node = (load(scene_path) as PackedScene).instantiate()
	if before_ready.is_valid():
		before_ready.call(n)
	add_child(n)
	_nodes.append(n)
	return n

# --- AA-U1: the title plate ----------------------------------------------------------------

func test_aau1_the_plate_lives_in_an_exported_folder_and_loads() -> void:
	assert_true(ResourceLoader.exists(PLATE_PATH), "ui/menus/art/title_bg.png is importable (exported folder)")
	var tex := load(PLATE_PATH) as Texture2D
	assert_not_null(tex, "The plate loads as a texture")
	if tex:
		assert_true(tex.get_width() >= 1920 and tex.get_height() >= 1080, "At least 1920x1080")

func test_aau1_plate_sits_under_the_logo_with_a_055_dim_and_the_vcr_on_top() -> void:
	var title := _add(TITLE_SCENE)
	var root: Control = title.get_node("Root")
	var plate := root.get_node("TitlePlate") as TextureRect
	var dim := root.get_node("TitleDim") as ColorRect
	var logo := root.get_node("Logo")
	assert_not_null(plate.texture, "The plate has its texture")
	assert_lt(plate.get_index(), dim.get_index(), "The dim is over the plate")
	assert_lt(dim.get_index(), logo.get_index(), "...and both are under the logo")
	assert_almost_eq(dim.color.a, 0.55, 0.001, "A 0.55 dim")
	assert_eq(title.get_child(title.get_child_count() - 1).name, &"VcrOverlay", "The VCR overlay stays on top")

func test_aau1_the_plate_drifts_by_at_most_12_px_on_a_sine() -> void:
	var title := _add(TITLE_SCENE)
	var plate: TextureRect = title.title_plate
	var margin: float = title.PLATE_MARGIN
	var xs: Array[float] = []
	for i in 32:
		title._drift_plate(TAU * float(i) / 32.0)
		xs.append(plate.offset_left + margin)
	assert_almost_eq(xs.max(), 12.0, 0.01, "Drifts +12 px at the crest")
	assert_almost_eq(xs.min(), -12.0, 0.01, "...and -12 px at the trough")
	assert_not_null(title._drift_tween, "A looping tween drives it")
	assert_gt(margin, title.DRIFT_X, "The overscan margin exceeds the drift so no edge shows")

func test_aau1_start_run_sub_label_is_out_of_the_column_flow() -> void:
	var title := _add(TITLE_SCENE)
	var group: Control = title.start_run_group
	assert_false(group is Container, "The START RUN group is a plain Control, not a stacking box")
	assert_eq(group.custom_minimum_size.y, title.start_demo_button.custom_minimum_size.y, "It is exactly one button tall")
	var sub := group.get_node("StartRunSubLabel")
	assert_eq(sub.get_parent(), group, "The sub-label hangs off the group, in the gap under the button")

# --- AA-U2: START RUN hidden in the demo build ---------------------------------------------

func test_aau2_dev_builds_keep_start_run() -> void:
	var title := _add(TITLE_SCENE, func(t): t.has_feature = func(_tag): return false)
	assert_false(title.is_demo_build(), "No demo feature in the editor")
	assert_true(title.start_run_group.visible, "START RUN is shown")
	assert_eq(title.menu_buttons().size(), 4, "Four buttons in the chain")

func test_aau2_the_demo_feature_hides_start_run_and_rechains_focus() -> void:
	var asked: Array = []
	var title := _add(TITLE_SCENE, func(t): t.has_feature = func(tag):
		asked.append(tag)
		return tag == "demo")
	assert_true(asked.has("demo"), "The `demo` feature tag is the one asked")
	assert_true(title.is_demo_build())
	assert_false(title.start_run_group.visible, "The START RUN group (button + sub-label) is hidden")
	assert_eq(title.menu_buttons(), [title.start_demo_button, title.options_button, title.quit_button], "Chain: START DEMO, OPTIONS, QUIT")
	var demo: Button = title.start_demo_button
	var options: Button = title.options_button
	var quit: Button = title.quit_button
	assert_eq(demo.get_node(demo.focus_neighbor_bottom), options, "START DEMO -> OPTIONS (skips START RUN)")
	assert_eq(options.get_node(options.focus_neighbor_top), demo, "OPTIONS <- START DEMO")
	assert_eq(options.get_node(options.focus_neighbor_bottom), quit, "OPTIONS -> QUIT")
	assert_eq(quit.get_node(quit.focus_neighbor_bottom), demo, "QUIT wraps to START DEMO")
	assert_eq(demo.get_node(demo.focus_neighbor_top), quit, "START DEMO wraps up to QUIT")

func test_aau2_the_autostart_arg_still_runs_a_demo_in_the_demo_build() -> void:
	var seen: Array[String] = []
	var title := _add(TITLE_SCENE, func(t):
		t.has_feature = func(_tag): return true
		t.change_scene = func(path): seen.append(path))
	assert_true(title.wants_autostart(PackedStringArray(["--start-run"])), "--start-run is still parsed")
	title._autostart_run()
	assert_eq(seen, ["res://levels/slice/vertical_slice.tscn"], "...and goes straight to the slice")
	assert_true(GameManager.demo_mode, "...as a demo run")

func test_aau2_the_windows_preset_carries_the_demo_feature_tag() -> void:
	var f := FileAccess.open("res://export_presets.cfg", FileAccess.READ)
	assert_not_null(f, "export_presets.cfg opens")
	if f:
		assert_true(f.get_as_text().contains("custom_features=\"demo\""), "The Windows Desktop preset is tagged `demo`")
		f.close()

# --- AA-U3: the amber ability meter --------------------------------------------------------

func test_aau3_cells_and_caption_are_amber_theme_variations() -> void:
	var theme: Theme = load(THEME_PATH)
	var lit := theme.get_stylebox(&"panel", &"HudSegmentAmber") as StyleBoxFlat
	assert_eq(lit.bg_color, AMBER, "Lit cells are amber (1.0, 0.78, 0.15)")
	var empty := theme.get_stylebox(&"panel", &"HudSegmentAmberEmpty") as StyleBoxFlat
	assert_eq(Color(empty.bg_color, 1.0), AMBER, "The empty track is the same amber, dim")
	assert_lt(empty.bg_color.a, 0.3, "...at low alpha")
	var bar := _add(ABILITY_SCENE)
	SignalBus.ability_meter_changed.emit(50.0, 100.0)
	var cells: Array = bar.segments.get_children()
	assert_eq(cells[0].theme_type_variation, &"HudSegmentAmber", "A lit cell uses the amber variation")
	assert_eq(cells[9].theme_type_variation, &"HudSegmentAmberEmpty", "An unlit cell uses the amber empty variation")
	assert_eq(bar.caption.theme_type_variation, &"HudCaptionAmber", "The BASS DROP caption is the amber variation")
	var c: Color = bar.caption.get_theme_color("font_color")
	assert_eq([c.r, c.g, c.b], [AMBER.r, AMBER.g, AMBER.b], "...in the amber colour")

func test_aau3_hp_and_shield_stay_cyan() -> void:
	var theme: Theme = load(THEME_PATH)
	var hp := theme.get_stylebox(&"panel", &"HudSegment") as StyleBoxFlat
	assert_eq(hp.bg_color, Color(0, 0.961, 1, 1), "HudSegment (the battery) is still cyan")

func test_aau3_a_full_meter_flickers_white_on_the_beat_and_armed_holds_white() -> void:
	var bar := _add(ABILITY_SCENE)
	SignalBus.ability_meter_changed.emit(100.0, 100.0)
	assert_eq(bar.segments.get_child(0).theme_type_variation, &"HudSegmentAmber", "Full, before any beat: amber")
	SignalBus.beat.emit("primary", 0)
	assert_eq(bar.segments.get_child(0).theme_type_variation, &"HudSegmentHot", "Beat 1: the cells flash white")
	SignalBus.beat.emit("primary", 1)
	assert_eq(bar.segments.get_child(0).theme_type_variation, &"HudSegmentAmber", "Beat 2: back to amber (a flicker)")
	SignalBus.beat.emit("secondary", 2)
	assert_eq(bar.segments.get_child(0).theme_type_variation, &"HudSegmentAmber", "Only the primary layer flickers")
	SignalBus.bass_drop_armed.emit(true)
	for cell in bar.segments.get_children():
		assert_eq(cell.theme_type_variation, &"HudSegmentHot", "Armed: the existing white cue (%s)" % cell.name)
	assert_true(bar.caption_lit(), "...and the caption lights white")
	assert_eq(bar.caption.get_theme_color("font_color"), Color(1, 1, 1, 1))
	SignalBus.bass_drop_armed.emit(false)
	var c: Color = bar.caption.get_theme_color("font_color")
	assert_eq([c.r, c.g, c.b], [AMBER.r, AMBER.g, AMBER.b], "Disarmed: the caption goes back to amber")

# --- AA-U4: the demo-end call to action ----------------------------------------------------

func test_aau4_an_empty_url_renders_one_line_and_a_url_adds_a_second() -> void:
	assert_eq(RunResultsScreen.DEMO_CTA_URL, "", "The owner has not supplied the link yet")
	assert_eq(RunResultsScreen.DEMO_CTA_TEXT, "THANKS FOR PLAYING THE DEMO — WISHLIST / FEEDBACK:")
	assert_eq(RunResultsScreen.thanks_text().split("\n").size(), 1, "Empty URL -> one line")
	assert_eq(RunResultsScreen.thanks_text(), RunResultsScreen.DEMO_CTA_TEXT, "...the text alone")
	var two: PackedStringArray = RunResultsScreen.thanks_text("TEXT", "https://example.com/saint-manick").split("\n")
	assert_eq(two.size(), 2, "URL set -> two lines")
	assert_eq(two[1], "https://example.com/saint-manick", "The URL is on its own line")

func test_aau4_results_and_game_over_show_the_line_in_a_demo_run_only() -> void:
	GameManager.demo_mode = true
	var results := _add(RESULTS_SCENE)
	assert_true(results.demo_thanks_label.visible, "Results shows the CTA in a demo")
	assert_eq(results.demo_thanks_label.text, RunResultsScreen.DEMO_CTA_TEXT, "...as the CTA text")
	var over := _add(GAME_OVER_SCENE)
	assert_true(over.cta_label.visible, "The demo Game Over shows it too")
	assert_eq(over.cta_label.text, RunResultsScreen.thanks_text(), "...the same lines")
	GameManager.demo_mode = false
	var over_full := _add(GAME_OVER_SCENE)
	assert_false(over_full.cta_label.visible, "A full run's Game Over has no CTA")

# --- AA-U5: damage popups ------------------------------------------------------------------

func _vfx() -> Node:
	var vfx: Node = VfxManagerScript.new()
	add_child(vfx)
	_nodes.append(vfx)
	return vfx

func _hit(amount: float) -> DamageInfo:
	var d := DamageInfo.new()
	d.amount = amount
	return d

func test_aau5_a_light_hit_spawns_one_white_popup_with_the_amount() -> void:
	var vfx := _vfx()
	SignalBus.player_hit_landed.emit(_hit(12.0))
	var active: Array = vfx.active_popups()
	assert_eq(active.size(), 1, "One popup")
	if active.size() == 1:
		assert_eq(active[0].text, "12", "Its text is the amount")
		assert_eq(active[0].modulate, Color(1, 1, 1, 1), "White for a light hit")
		assert_true(active[0] is Label3D, "A Label3D")

func test_aau5_heavy_and_finisher_hits_are_amber() -> void:
	var vfx := _vfx()
	SignalBus.player_hit_landed.emit(_hit(28.0))
	SignalBus.player_hit_landed.emit(_hit(32.0))
	var active: Array = vfx.active_popups()
	assert_eq(active.size(), 2, "Two popups")
	for p in active:
		assert_eq(p.modulate, AMBER, "Amber (%s)" % p.text)

func test_aau5_hit_landed_anchors_the_popup_on_the_hit_and_it_rises() -> void:
	var vfx := _vfx()
	var at := Vector3(4.0, 1.0, -2.0)
	SignalBus.player_hit_landed.emit(_hit(12.0))
	SignalBus.hit_landed.emit(at, "light", Vector3.ZERO)
	var active: Array = vfx.active_popups()
	assert_eq(active.size(), 1, "Still one popup (re-anchored, not doubled)")
	if active.size() == 1:
		var p: Label3D = active[0]
		assert_almost_eq(p.global_position.x, at.x, 0.001, "On the hit (x)")
		assert_almost_eq(p.global_position.y, at.y + vfx.POPUP_LIFT, 0.001, "Just above it (y)")
		assert_almost_eq(p.RISE_METERS, 0.8, 0.0001, "Rises 0.8 m")
		assert_almost_eq(p.LIFETIME, 0.5, 0.0001, "...over 0.5 s")

func test_aau5_a_blocked_hit_spawns_a_steel_block_popup() -> void:
	var vfx := _vfx()
	SignalBus.hit_blocked.emit(Vector3(1, 1, 0))
	var active: Array = vfx.active_popups()
	assert_eq(active.size(), 1, "One popup")
	if active.size() == 1:
		assert_eq(active[0].text, "BLOCK", "It says BLOCK")
		assert_eq(active[0].modulate, Color(0.55, 0.65, 0.8, 1.0), "In steel")

func test_aau5_a_shield_absorbed_hit_shows_block_not_the_amount() -> void:
	var vfx := _vfx()
	var d := _hit(12.0)
	d.set_meta(Hurtbox3D.SHIELD_ABSORBED_META, true)
	SignalBus.player_hit_landed.emit(d)
	assert_eq(vfx.active_popups().size(), 0, "No amount popup for an absorbed hit")
	SignalBus.hit_blocked.emit(Vector3.ZERO)
	assert_eq(vfx.active_popups().size(), 1, "Only the BLOCK popup")

func test_aau5_the_pool_is_twelve_and_a_full_pool_skips() -> void:
	var vfx := _vfx()
	assert_eq(vfx.POOL_SIZE_POPUP, 12, "Pool of 12")
	for i in 14:
		SignalBus.hit_blocked.emit(Vector3(float(i), 0, 0))
	assert_eq(vfx.active_popups().size(), 12, "A 13th popup is skipped, not allocated")
	assert_eq(vfx._popup_pool.size(), 12, "The pool never grows")

func test_aau5_a_popup_returns_to_the_pool_when_it_finishes() -> void:
	var vfx := _vfx()
	SignalBus.hit_blocked.emit(Vector3.ZERO)
	var p = vfx.active_popups()[0]
	p._finish()
	assert_false(p.busy, "Free again")
	assert_false(p.visible, "...and hidden")
	assert_eq(vfx.active_popups().size(), 0)

func test_aau5_reduce_flashes_spawns_no_popups() -> void:
	SaveManager.profile.reduce_flashes = true
	var vfx := _vfx()
	SignalBus.player_hit_landed.emit(_hit(28.0))
	SignalBus.hit_blocked.emit(Vector3.ZERO)
	assert_eq(vfx.active_popups().size(), 0, "Off under Reduce Flashes")

# --- AA-U6: the GRAPHICS row ---------------------------------------------------------------

func test_aau6_the_profile_defaults_to_medium_and_the_getter_reads_it() -> void:
	assert_eq(PlayerProfile.new().graphics_preset, "medium", "Medium by default")
	SaveManager.profile.graphics_preset = "low"
	assert_eq(GameManager.graphics_preset(), "low", "The getter returns the stored value")
	SaveManager.profile.graphics_preset = "high"
	assert_eq(GameManager.graphics_preset(), "high")

func test_aau6_the_row_cycles_high_medium_low_and_persists() -> void:
	var menu := _add(OPTIONS_SCENE)
	var p: PlayerProfile = SaveManager.profile
	p.graphics_preset = "medium"
	menu._refresh_labels()
	assert_eq(menu.graphics_button.text, "GRAPHICS: MEDIUM", "Starts at MEDIUM")
	menu.cycle_graphics(1)
	assert_eq([p.graphics_preset, menu.graphics_button.text], ["low", "GRAPHICS: LOW"], "-> LOW")
	menu.cycle_graphics(1)
	assert_eq([p.graphics_preset, menu.graphics_button.text], ["high", "GRAPHICS: HIGH"], "...wraps to HIGH")
	menu.cycle_graphics(1)
	assert_eq(p.graphics_preset, "medium", "-> MEDIUM")
	menu.cycle_graphics(-1)
	assert_eq(p.graphics_preset, "high", "...and steps back")
	var saved := ResourceLoader.load(SaveManager.save_path, "", ResourceLoader.CACHE_MODE_IGNORE) as PlayerProfile
	assert_not_null(saved, "The profile was written")
	if saved:
		assert_eq(saved.graphics_preset, "high", "The pick persists")
	menu.graphics_button.pressed.emit()
	assert_eq(p.graphics_preset, "medium", "The button itself steps forward (high -> medium)")

func test_aau6_the_row_is_in_the_focus_chain_before_back() -> void:
	var menu := _add(OPTIONS_SCENE)
	var g: Button = menu.graphics_button
	assert_eq(g.get_node(g.focus_neighbor_top), menu.hud_size_button, "Under HUD SIZE")
	assert_eq(g.get_node(g.focus_neighbor_bottom), menu.back_button, "Over BACK")
	assert_eq(g.get_node(g.focus_neighbor_left), g, "Left/right never leave the row")

func test_aau6_an_unknown_stored_value_reads_as_medium() -> void:
	assert_eq(GraphicsPreset.normalized("ultra"), "medium", "Garbage -> medium")
	assert_eq(GraphicsPreset.stepped("ultra", 1), "low", "...and steps from medium")

func test_aau6_apply_is_guarded_and_never_errors_without_the_render_class() -> void:
	# GraphicsSettings.apply(preset) is called only when res://_core/graphics_settings.gd exists
	# and exposes `apply`; either way the call returns cleanly.
	var applied := GraphicsPreset.apply("medium")
	assert_eq(applied, GraphicsPreset.settings_available(), "Applied exactly when the render batch's script exists")
	assert_false(GraphicsPreset.apply_saved(), "The saved-preset hook is a no-op inside the test runner")
