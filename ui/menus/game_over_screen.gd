extends CanvasLayer
## Game over. XU3: the run's stats grid (time, zone reached, max combo, lives lost, DESTROYED BY)
## sits under the sub-line for demo and full runs alike, built by the same RunStatsGrid helper
## the results screen uses; the summary line keeps only the banked scrap.

const FocusGrace = preload("res://ui/menus/focus_grace.gd")
const SceneTransition = preload("res://ui/transition/scene_transition.gd")
const RunStatsGrid = preload("res://ui/menus/run_stats_grid.gd")
const RunResultsScreen = preload("res://ui/menus/run_results_screen.gd")
const SLICE_SCENE := "res://levels/slice/vertical_slice.tscn"
## Shown in DESTROYED BY when nothing killed Nick (a run abandoned into a game over, say).
const NO_KILLER_TEXT := "-"

## Batch O: a demo run returns to the title and banked nothing.
const DEMO_RETURN_TEXT := "RETURN TO TITLE"
const DEMO_SUB_TEXT := "Karen is recalling the drone.\nDemo run — nothing banked."

@onready var retry_button: Button = $Root/CenterBox/RetryButton
@onready var return_button: Button = $Root/CenterBox/ReturnButton
@onready var summary_label: Label = $Root/CenterBox/RunSummaryLabel
@onready var sub_label: Label = $Root/CenterBox/SubLabel
@onready var stats_grid: GridContainer = $Root/CenterBox/StatsGrid
## AA-U4 (D50): the demo call to action under the stats grid (demo runs only).
@onready var cta_label: Label = $Root/CenterBox/DemoCtaLabel

## Scene-change hook (path) -> void; a seam so tests can observe navigation.
var change_scene: Callable = _change_scene_to

func _ready() -> void:
	retry_button.pressed.connect(FocusGrace.guard(retry_button, _on_retry_pressed))
	return_button.pressed.connect(FocusGrace.guard(return_button, _on_return_pressed))
	var demo: bool = GameManager.demo_mode
	# Q3: a demo game over offers RETRY first (same loadout), then the title.
	retry_button.visible = demo
	cta_label.visible = demo
	cta_label.text = RunResultsScreen.thanks_text()
	if demo:
		return_button.text = DEMO_RETURN_TEXT
		sub_label.text = DEMO_SUB_TEXT
		retry_button.focus_neighbor_bottom = retry_button.get_path_to(return_button)
		retry_button.focus_neighbor_top = retry_button.get_path_to(return_button)
		return_button.focus_neighbor_top = return_button.get_path_to(retry_button)
		return_button.focus_neighbor_bottom = return_button.get_path_to(retry_button)
	summary_label.text = _build_summary()
	summary_label.visible = summary_label.text != ""
	RunStatsGrid.fill(stats_grid, stat_rows())
	# Gamepad navigation: the primary button takes focus once the input grace is over (U2).
	FocusGrace.arm(primary_button(), FocusGrace.END_SCREEN_GRACE)
	if demo:
		FocusGrace.arm(return_button, FocusGrace.END_SCREEN_GRACE, false)

## RETRY in a demo run, otherwise the only button.
func primary_button() -> Button:
	return retry_button if GameManager.demo_mode else return_button

## Q3: a fresh demo run with the same loadout (GameManager.demo_boosters), straight back in.
func _on_retry_pressed() -> void:
	if SceneTransition.is_busy():
		return # XU4: no second run while the fade is up
	GameManager.start_new_run(true)
	change_scene.call(SLICE_SCENE)

func _on_return_pressed() -> void:
	change_scene.call(GameManager.post_run_scene())

func _change_scene_to(path: String) -> void:
	SceneTransition.go(get_tree(), path)

## "SCRAP BANKED +N" on a full run (the I6 DESTROYED BY line now lives in the stats grid).
func _build_summary() -> String:
	var banked: int = 0 if GameManager.demo_mode else _banked_scrap()
	return "SCRAP BANKED +%d" % banked if banked > 0 else ""

## [label, value, tone] for every grid row, in order.
func stat_rows() -> Array:
	var gm := GameManager
	var killer: String = gm.last_killer if gm.last_killer != "" else NO_KILLER_TEXT
	return [
		["TIME", RunStatsGrid.format_time(gm.run_time), RunStatsGrid.TONE_CYAN],
		["ZONES REACHED", "%d / %d" % [zones_reached(), GameManager.ZONE_COUNT], RunStatsGrid.TONE_CYAN],
		["MAX COMBO", "x%d" % gm.max_combo, RunStatsGrid.TONE_CYAN],
		["LIVES LOST", str(gm.lives_lost), RunStatsGrid.TONE_CYAN],
		["DESTROYED BY", killer, RunStatsGrid.TONE_MAGENTA],
	]

## The sector number of the last checkpoint zone ("SECTOR 07 - ENFORCER" -> 7); sector 1 when
## no zone was ever entered.
func zones_reached() -> int:
	var digits := ""
	for ch in GameManager.checkpoint_zone:
		if ch >= "0" and ch <= "9":
			digits += ch
		elif digits != "":
			break
	return clampi(int(digits), 1, GameManager.ZONE_COUNT) if digits != "" else 1

## The run's scrap as it was banked. GameManager.respawn_or_game_over() banks it into the
## profile but leaves the volatile GameManager.scrap untouched on the game-over path (only
## abandon_run() zeroes it), so it still holds the banked amount here. A dedicated
## `last_run_scrap` var, if GameManager ever gains one, wins.
func _banked_scrap() -> int:
	if "last_run_scrap" in GameManager:
		return int(GameManager.get("last_run_scrap"))
	return GameManager.scrap
