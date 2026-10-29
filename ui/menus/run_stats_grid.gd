extends RefCounted
## XU3: the two-column stats grid shared by the run-results and game-over screens (dim key left,
## value right in Share Tech Mono). Rows are [key, value, tone]; the tone is a theme variation
## from ui/theme/neon_theme.tres (StatLine cyan, StatLineMagenta, StatLineWhite) so no label
## carries an inline colour or size.
##
## Usage: const RunStatsGrid = preload("res://ui/menus/run_stats_grid.gd")
##        RunStatsGrid.fill(grid, [["TIME", "2:05", RunStatsGrid.TONE_CYAN]])

const KEY_VARIATION := &"StatLineKey"
const TONE_CYAN := &"StatLine"
const TONE_MAGENTA := &"StatLineMagenta"
const TONE_WHITE := &"StatLineWhite"

## "m:ss" (seconds in).
static func format_time(seconds: float) -> String:
	var total: int = maxi(int(seconds), 0)
	return "%d:%02d" % [int(total / 60.0), total % 60]

## Replaces the grid's children with one key/value label pair per row.
static func fill(grid: GridContainer, rows: Array) -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	for row in rows:
		var key := Label.new()
		key.theme_type_variation = KEY_VARIATION
		key.text = row[0]
		key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(key)
		var value := Label.new()
		value.theme_type_variation = row[2]
		value.text = row[1]
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(value)
