extends "res://tests/framework/test_case.gd"

# Batch X-ui. XU1 inline theme overrides -> theme variations, XU2 the zone/boss card as a centred
# band with the eyebrow inside, XU3 the game-over stats grid + the device-aware prompt footer,
# XU4 the input lock while SceneTransition is busy.

const SceneTransition = preload("res://ui/transition/scene_transition.gd")
const PromptFooter = preload("res://ui/menus/prompt_footer.gd")
const FocusGrace = preload("res://ui/menus/focus_grace.gd")
const THEME_PATH := "res://ui/theme/neon_theme.tres"
const HUD_SCENE := "res://ui/hud/hud.tscn"
const CARD_SCENE := "res://ui/hud/zone_title_card.tscn"
const GAME_OVER_SCENE := "res://ui/menus/game_over_screen.tscn"
const RESULTS_SCENE := "res://ui/menus/run_results_screen.tscn"
const TITLE_SCENE := "res://ui/menus/title_screen.tscn"
const LOADOUT_SCENE := "res://ui/menus/demo_loadout.tscn"
const OPTIONS_SCENE := "res://ui/menus/options_menu.tscn"
const PAUSE_SCENE := "res://ui/menus/pause_menu.tscn"
const SHOP_SCENE := "res://ui/shop/karens_shop.tscn"
const SLICE_SCENE := "res://levels/slice/vertical_slice.tscn"
const UI_DIR := "res://ui/"
const CYAN := Color(0, 0.949, 1, 1)
const MAGENTA := Color(1, 0, 0.667, 1)

## XU1 allowlist: a `ui/**/*.tscn` may keep `theme_override_colors|font_sizes|styles` only when
## listed here as path -> reason. Empty on purpose: every colour, size and panel style the scenes
## used to carry inline is now a variation in ui/theme/neon_theme.tres. Layout constants
## (`theme_override_constants/separation`, margins) are not looks and are not scanned. Runtime
## overrides in .gd (the unaffordable shop cost, the ability-bar caption lit state, the hint chip
## frame padding) are state, not scene data, and are not scanned either.
const OVERRIDE_ALLOWLIST := {}
const LOOK_OVERRIDES := ["theme_override_colors/", "theme_override_font_sizes/", "theme_override_styles/"]

var _nodes: Array[Node] = []
var _requested: Array[String] = []

func before_each() -> void:
	GameManager.is_test = true
	GameManager.run_ended = false
	_requested.clear()
	PromptFooter.gamepad = false

func after_each() -> void:
	super.after_each()
	SceneTransition._busy = false
	PromptFooter.gamepad = false
	for n in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()
	GameManager.demo_boosters.clear()
	GameManager.start_new_run()

func _add(scene_path: String) -> Node:
	var n: Node = (load(scene_path) as PackedScene).instantiate()
	add_child(n)
	_nodes.append(n)
	return n

func _record(path: String) -> void:
	_requested.append(path)

func _tscn_files(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_tscn_files(dir_path.path_join(sub), out)
	for f in dir.get_files():
		if f.ends_with(".tscn"):
			out.append(dir_path.path_join(f))

func _joypad_press() -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.button_index = JOY_BUTTON_A
	ev.pressed = true
	return ev

func _key_press() -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_ENTER
	ev.keycode = KEY_ENTER
	ev.pressed = true
	return ev

# --- XU1 -----------------------------------------------------------------------------

func test_xu1_no_scene_carries_an_inline_look_override_outside_the_allowlist() -> void:
	var files: Array[String] = []
	_tscn_files(UI_DIR, files)
	assert_gt(files.size(), 10, "Found the ui/ scenes")
	var hits_by_file := {}
	for path in files:
		var hits: Array[String] = []
		for line in FileAccess.get_file_as_string(path).split("\n"):
			for prefix in LOOK_OVERRIDES:
				if line.begins_with(prefix):
					hits.append(line)
		if not hits.is_empty():
			hits_by_file[path] = hits
	for path in hits_by_file:
		assert_true(OVERRIDE_ALLOWLIST.has(path), "%s has inline look overrides (%s) and is not allowlisted" % [path, str(hits_by_file[path])])
	for path in OVERRIDE_ALLOWLIST:
		assert_true(hits_by_file.has(path), "%s is allowlisted but carries no override any more (drop the entry)" % path)
		assert_true(String(OVERRIDE_ALLOWLIST[path]) != "", "%s: an allowlist entry documents why" % path)

func test_xu1_the_named_variations_exist_and_resolve_a_base_type() -> void:
	var theme: Theme = load(THEME_PATH)
	for t in [&"HudCurrency", &"HudCurrencyCyan", &"HudCurrencyMagenta", &"HudCurrencyWhite", &"HudBossPanel", &"HudBeatRing", &"HudWarning", &"StatLine", &"EyebrowMagenta", &"HeroTitle"]:
		assert_true(theme.get_type_variation_base(t) != &"", "%s is a variation with a base type" % t)
	for t in [&"HudCurrencyCyan", &"HudCurrencyMagenta", &"HudCurrencyWhite"]:
		assert_eq(theme.get_type_variation_base(t), &"HudCurrency", "%s extends HudCurrency" % t)
	assert_eq(theme.get_stylebox(&"panel", &"HudBossPanel").get("border_color"), MAGENTA, "The boss panel keeps its magenta frame")
	assert_eq(theme.get_stylebox(&"panel", &"HudBeatRing").get("corner_radius_top_left"), 20, "The beat ring keeps its round frame")

func test_xu1_the_hud_labels_resolve_the_looks_they_used_to_override() -> void:
	var hud: CanvasLayer = _add(HUD_SCENE)
	assert_eq(hud.scrap_label.get_theme_color("font_color"), CYAN, "SCRAP reads cyan")
	assert_eq(hud.cells_label.get_theme_color("font_color"), MAGENTA, "CELLS reads magenta")
	assert_eq(hud.cores_label.get_theme_color("font_color"), Color(1, 1, 1, 1), "CORES reads white")
	for label in [hud.scrap_label, hud.cells_label, hud.cores_label]:
		assert_eq(label.get_theme_font_size("font_size"), 22, "%s at 22 px" % label.name)
		assert_eq(label.get_theme_constant("shadow_offset_x"), 1, "%s keeps its 1 px shadow" % label.name)
	assert_eq(hud.last_life_label.get_theme_color("font_color"), MAGENTA, "LAST LIFE is magenta")
	assert_eq(hud.last_life_label.get_theme_constant("outline_size"), 5, "...with its 5 px outline")
	assert_eq(hud.boss_bar_container.theme_type_variation, &"HudBossPanel", "The boss panel is a variation")
	assert_eq(hud.beat_pulse_node.theme_type_variation, &"HudBeatRing", "The beat ring is a variation")
	assert_eq(hud.get_node("ComboLabel").get_theme_font_size("font_size"), 32, "The combo pop keeps 32 px")

func test_xu1_end_screen_titles_and_stat_lines_resolve_their_sizes() -> void:
	var over: CanvasLayer = _add(GAME_OVER_SCENE)
	assert_eq(over.get_node("Root/CenterBox/TitleLabel").get_theme_font_size("font_size"), 80, "GAME OVER at 80 px")
	assert_eq(over.get_node("Root/CenterBox/EyebrowLabel").get_theme_color("font_color"), MAGENTA, "The eyebrow is magenta")
	var results: CanvasLayer = _add(RESULTS_SCENE)
	assert_eq(results.get_node("CenterBox/TitleLabel").get_theme_font_size("font_size"), 64, "RUN COMPLETE at 64 px")
	var value := results.stats_grid.get_child(1) as Label
	assert_eq(value.get_theme_font_size("font_size"), 26, "Stat values at 26 px")
	assert_eq(value.get_theme_color("font_color"), CYAN, "...in cyan")
	assert_eq((results.stats_grid.get_child(0) as Label).get_theme_font_size("font_size"), 26, "Stat keys at 26 px")

# --- XU2 -----------------------------------------------------------------------------

func _settled_card(eyebrow: String) -> Control:
	var card: Control = _add(CARD_SCENE)
	card.show_text("HEADLINER" if eyebrow != "" else "SECTOR 01 — STREET ENTRANCE", 5.0, eyebrow != "", eyebrow)
	await get_tree().create_timer(card.SLIDE_IN_TIME + 0.3).timeout
	return card

func test_xu2_the_card_is_a_centred_band_capped_at_1100_px() -> void:
	var card: Control = await _settled_card("LIVE ON AIR")
	var view: Vector2 = card.get_viewport_rect().size
	var band: Rect2 = card.band.get_global_rect()
	assert_almost_eq(band.size.x, 1100.0, 1.0, "The band is capped at 1100 px")
	assert_almost_eq(band.size.y, 92.0, 2.0, "...92 px tall")
	assert_almost_eq(band.get_center().x, view.x / 2.0, 1.0, "...and centred on the screen")
	assert_almost_eq(band.position.y, view.y * 0.14, 2.0, "...14 % down the screen")
	assert_gt(band.position.x, 0.0, "It is not a full-width strip")

func test_xu2_the_eyebrow_sits_inside_the_band_over_the_title() -> void:
	var card: Control = await _settled_card("LIVE ON AIR")
	var band: Rect2 = card.band.get_global_rect()
	var eyebrow: Rect2 = card.eyebrow_label.get_global_rect()
	var title: Rect2 = card.label.get_global_rect()
	assert_true(card.eyebrow_label.visible, "The boss card shows the eyebrow")
	assert_true(band.encloses(eyebrow), "The eyebrow is inside the band (%s in %s)" % [str(eyebrow), str(band)])
	assert_true(band.encloses(title), "...and so is the title")
	assert_lt(eyebrow.position.y, title.position.y, "The eyebrow is over the title")
	assert_eq(card.eyebrow_label.get_theme_font_size("font_size"), 20, "Eyebrow at 20 px")
	assert_eq(card.label.label_settings.font_size, 36, "Title at 36 px")
	assert_eq(card.eyebrow_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER, "Centre-aligned eyebrow")
	assert_eq(card.label.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER, "...and title")

func test_xu2_a_plain_zone_card_hides_the_eyebrow_and_stays_centred() -> void:
	var card: Control = await _settled_card("")
	assert_false(card.eyebrow_label.visible, "No eyebrow on a zone card")
	var band: Rect2 = card.band.get_global_rect()
	assert_almost_eq(band.get_center().x, card.get_viewport_rect().size.x / 2.0, 1.0, "Centred")
	assert_true(band.encloses(card.label.get_global_rect()), "The title is inside the band")

func test_xu2_show_text_keeps_its_signature_and_priority_logic() -> void:
	var card: Control = _add(CARD_SCENE)
	card.show_text("A", 0.1, true, "EYE")
	assert_true(card._priority_active, "A priority card holds off zone cards")
	SignalBus.zone_entered.emit("SECTOR 04 — X")
	assert_eq(card.label.text, "A", "A zone entry cannot cut it")
	assert_eq(card._queued_zone, "SECTOR 04 — X", "...it is queued")

# --- XU3 -----------------------------------------------------------------------------

func _grid_cells(grid: GridContainer) -> Array[String]:
	var cells: Array[String] = []
	for child in grid.get_children():
		cells.append((child as Label).text)
	return cells

func test_xu3_game_over_shows_the_stats_grid_for_a_full_run() -> void:
	GameManager.start_new_run()
	GameManager.run_time = 125.4
	GameManager.max_combo = 17
	GameManager.lives_lost = 3
	GameManager.checkpoint_zone = "SECTOR 07 — ENFORCER"
	GameManager.last_killer = "RUNNER"
	var screen: CanvasLayer = _add(GAME_OVER_SCENE)
	assert_eq(screen.stats_grid.columns, 2, "Two columns")
	assert_eq(_grid_cells(screen.stats_grid), [
		"TIME", "2:05", "ZONES REACHED", "7 / 10", "MAX COMBO", "x17", "LIVES LOST", "3", "DESTROYED BY", "RUNNER",
	] as Array[String], "Time, zones reached, max combo, lives lost, DESTROYED BY")
	assert_true(screen.stats_grid.is_visible_in_tree(), "The grid is on screen")
	assert_eq(String((screen.stats_grid.get_child(9) as Label).theme_type_variation), "StatLineMagenta", "The killer reads magenta")

func test_xu3_game_over_shows_the_stats_grid_for_a_demo_run() -> void:
	GameManager.start_new_run(true)
	GameManager.run_time = 61.0
	GameManager.last_killer = ""
	var screen: CanvasLayer = _add(GAME_OVER_SCENE)
	var cells := _grid_cells(screen.stats_grid)
	assert_eq(cells.size(), 10, "Five rows in a demo run too")
	assert_eq(cells[1], "1:01", "Run time")
	assert_eq(cells[3], "1 / 10", "Sector 1 when no zone was ever entered")
	assert_eq(cells[9], "-", "DESTROYED BY shows a dash with no killer")

func test_xu3_zones_reached_parses_the_sector_number() -> void:
	var screen: CanvasLayer = _add(GAME_OVER_SCENE)
	GameManager.checkpoint_zone = "SECTOR 10 — HEADLINER STAGE"
	assert_eq(screen.zones_reached(), 10)
	GameManager.checkpoint_zone = "SECTOR 03 — ROOFTOPS"
	assert_eq(screen.zones_reached(), 3)
	GameManager.checkpoint_zone = ""
	assert_eq(screen.zones_reached(), 1)

func test_xu3_the_footer_swaps_labels_on_a_joypad_event() -> void:
	var footer: Label = _add("res://ui/menus/prompt_footer.tscn")
	assert_eq(footer.text, "ENTER SELECT · ESC BACK", "Keyboard labels by default")
	footer._input(_joypad_press())
	assert_eq(footer.text, "A SELECT · B BACK", "A pad button swaps to the gamepad labels")
	footer._input(_key_press())
	assert_eq(footer.text, "ENTER SELECT · ESC BACK", "A key swaps back")
	var drift := InputEventJoypadMotion.new()
	drift.axis = JOY_AXIS_LEFT_X
	drift.axis_value = 0.2
	footer._input(drift)
	assert_false(PromptFooter.gamepad, "Stick drift below the threshold is not the pad")
	drift.axis_value = 0.9
	footer._input(drift)
	assert_eq(footer.text, "A SELECT · B BACK", "A deflected stick is")

func test_xu3_every_footer_follows_the_last_device_and_a_new_one_starts_on_it() -> void:
	var first: Label = _add("res://ui/menus/prompt_footer.tscn")
	var second: Label = _add("res://ui/menus/prompt_footer.tscn")
	first._input(_joypad_press())
	second._input(_joypad_press())
	assert_eq(second.text, "A SELECT · B BACK", "The second footer follows too")
	var late: Label = _add("res://ui/menus/prompt_footer.tscn")
	assert_eq(late.text, "A SELECT · B BACK", "A footer opened later starts on the pad labels")

func test_xu3_show_back_off_drops_the_back_prompt() -> void:
	assert_eq(PromptFooter.text_for(false, false), "ENTER SELECT")
	assert_eq(PromptFooter.text_for(true, false), "A SELECT")
	var footer: Label = _add("res://ui/menus/prompt_footer.tscn")
	footer.show_back = false
	assert_eq(footer.text, "ENTER SELECT", "The title footer has nothing to go back to")

func test_xu3_title_loadout_options_pause_and_shop_carry_the_footer() -> void:
	for path in [TITLE_SCENE, LOADOUT_SCENE, OPTIONS_SCENE, PAUSE_SCENE, SHOP_SCENE]:
		var scene: Node = _add(path)
		var footer := scene.find_child("PromptFooter", true, false) as Label
		assert_not_null(footer, "%s has a PromptFooter" % path)
		if footer:
			assert_eq(footer.get_script(), PromptFooter, "%s: it is the shared footer" % path)
	var title: Node = _nodes[0]
	assert_false((title.get_node("Root/PromptFooter") as Label).show_back, "The title footer shows no BACK")
	assert_true(title.get_node("Root/PromptFooter").visible, "...and is on screen")
	title.get_node("Root/ButtonContainer/OptionsButton").pressed.emit()
	assert_false(title.get_node("Root/PromptFooter").visible, "It hides while the options panel is open")
	title.options_menu.close()
	assert_true(title.get_node("Root/PromptFooter").visible, "...and returns with the column")

func test_xu3_the_shop_description_panel_fills_the_band_above_the_boosters() -> void:
	var shop: Control = _add(SHOP_SCENE)
	await get_tree().process_frame
	await get_tree().process_frame
	var panel := shop.description_label.get_parent().get_parent() as PanelContainer
	assert_not_null(panel, "The description sits in a panel")
	assert_eq(panel.size_flags_vertical, Control.SIZE_EXPAND_FILL, "...that expands vertically")
	assert_null(shop.find_child("DescriptionSpacer", true, false), "The dead spacer is gone")
	assert_gt(panel.size.y, 150.0, "The band is filled (%s)" % str(panel.size))
	assert_true(panel.get_global_rect().end.y <= shop.booster_button.get_global_rect().position.y + 1.0, "...above the booster row")
	assert_eq(panel.get_index(), shop.get_node("Background/Margin/VBox/HBox").get_index() + 1, "...right under the columns")

# --- XU4 -----------------------------------------------------------------------------

func test_xu4_a_second_go_while_busy_is_ignored() -> void:
	var tree := get_tree()
	assert_true(SceneTransition.is_instant(tree), "--headless: the real transition is instant")
	var before := tree.current_scene
	SceneTransition._busy = true
	SceneTransition.go(tree, OPTIONS_SCENE)
	await tree.process_frame
	await tree.process_frame
	assert_eq(tree.current_scene, before, "go() while busy changes nothing")
	assert_false(tree.root.get_children().any(func(n): return n.get_script() == SceneTransition), "...and adds no second cover layer")
	SceneTransition._busy = false

func test_xu4_the_start_handlers_refuse_while_busy() -> void:
	GameManager.start_new_run()
	var loadout: Control = _add(LOADOUT_SCENE)
	loadout.change_scene = _record
	var over: CanvasLayer = _add(GAME_OVER_SCENE)
	over.change_scene = _record
	var results: CanvasLayer = _add(RESULTS_SCENE)
	results.change_scene = _record
	var shop: Control = _add(SHOP_SCENE)
	shop.change_scene = _record
	GameManager.demo_mode = false
	SceneTransition._busy = true
	loadout.start_demo()
	over._on_retry_pressed()
	results._on_play_again()
	shop._on_start_run()
	assert_eq(_requested.size(), 0, "No loadout / retry / play-again / shop start reaches the scene seam during the fade")
	assert_false(GameManager.demo_mode, "...and none resets the run")
	SceneTransition._busy = false
	loadout.start_demo()
	assert_eq(_requested, [SLICE_SCENE] as Array[String], "Once the fade is over the same press starts the run")
	assert_true(GameManager.demo_mode)

func test_xu4_the_guard_path_exists_in_the_scenes_that_start_a_run() -> void:
	for path in ["res://ui/menus/demo_loadout.gd", "res://ui/menus/game_over_screen.gd", "res://ui/menus/run_results_screen.gd", "res://ui/shop/karens_shop.gd"]:
		assert_true(FileAccess.get_file_as_string(path).contains("SceneTransition.is_busy()"), "%s checks SceneTransition.is_busy()" % path)
	assert_true(FileAccess.get_file_as_string("res://ui/transition/scene_transition.gd").contains("if _busy:"), "go() carries the busy guard")

func test_xu4_the_real_cover_blocks_gui_input_while_busy() -> void:
	var tree := get_tree()
	var cover: CanvasLayer = SceneTransition.new()
	SceneTransition._busy = true
	cover.set("target_path", "")
	tree.root.add_child(cover)
	assert_true(tree.root.gui_disable_input, "GUI input is disabled while the cover is up")
	assert_true(SceneTransition.is_busy(), "...and the transition reports busy")
	tree.root.remove_child(cover)
	cover.free()
	assert_false(tree.root.gui_disable_input, "Removing the cover restores GUI input")
	SceneTransition._busy = false
