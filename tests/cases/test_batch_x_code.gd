extends "res://tests/framework/test_case.gd"

# Batch X (code): XC3 the static-typing gate on _core/, XC4 the small QA leftovers
# (RunBooster.validate, GameManager.ZONE_COUNT). The autoplay and respawn-matrix cases live in
# test_autoplay.gd / test_respawn_matrix.gd.

const PROBE := "res://tests/framework/core_typing_probe.gd"
const RunBoosterRes := preload("res://_core/persistence/run_booster.gd")

# --- XC3 -------------------------------------------------------------------------------

## GDScript warnings are only printed when a debugger is attached, so the gate spawns the same
## engine binary with `--debug` over a probe script that compiles every _core/*.gd. project.godot
## turns untyped_declaration / unsafe_method_access / unsafe_property_access on for res://_core
## only (debug/gdscript/warnings/directory_rules); this test fails on ANY warning or error the
## child prints for a _core file.
func test_xc3_core_scripts_compile_without_warnings() -> void:
	var output: Array = []
	var args := PackedStringArray([
		"--headless", "--debug",
		"--path", ProjectSettings.globalize_path("res://"),
		"--script", PROBE,
	])
	var exit_code := OS.execute(OS.get_executable_path(), args, output, true)
	assert_eq(exit_code, 0, "The typing probe child process exits 0")
	var text := ""
	for chunk in output:
		text += String(chunk)
	var lines := text.split("\n")
	var core_files := _count_core_scripts("res://_core")
	var loaded_line := ""
	var offenders: Array[String] = []
	for i in lines.size():
		var line := lines[i].strip_edges()
		if line.begins_with("CORE_TYPING_PROBE loaded="):
			loaded_line = line
		var is_diagnostic := line.begins_with("WARNING") or line.begins_with("SCRIPT ERROR") or line.begins_with("ERROR")
		if not is_diagnostic:
			continue
		# The location sits on the next line ("at: GDScript::reload (res://_core/x.gd:12)").
		var location := lines[i + 1].strip_edges() if i + 1 < lines.size() else ""
		if location.contains("res://_core/") or line.contains("res://_core/"):
			offenders.append("%s %s" % [line, location])
	assert_true(loaded_line != "", "The probe reported how many _core scripts it compiled (it really ran)")
	assert_eq(loaded_line, "CORE_TYPING_PROBE loaded=%d failed=0" % core_files, "...and it compiled every _core/*.gd")
	assert_true(offenders.is_empty(), "_core/ compiles with zero warnings (typed declarations, no unsafe access): %s" % str(offenders.slice(0, 5)))

func test_xc3_the_typing_warnings_are_on_for_core_and_off_elsewhere() -> void:
	for key in ["untyped_declaration", "unsafe_method_access", "unsafe_property_access"]:
		assert_eq(int(ProjectSettings.get_setting("debug/gdscript/warnings/" + key, 0)), 1, "%s warns" % key)
	var rules: Dictionary = ProjectSettings.get_setting("debug/gdscript/warnings/directory_rules", {})
	assert_eq(int(rules.get("res://_core", -1)), 1, "res://_core is included in the warning rules")
	assert_eq(int(rules.get("res://", -1)), 0, "everything else is excluded (the smoke logs stay quiet)")

func _count_core_scripts(dir_path: String) -> int:
	var n := 0
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return 0
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if dir.current_is_dir():
			n += _count_core_scripts(dir_path.path_join(entry))
		elif entry.ends_with(".gd"):
			n += 1
		entry = dir.get_next()
	dir.list_dir_end()
	return n

# --- XC4 -------------------------------------------------------------------------------

func _booster(id: String, value: float) -> RunBoosterRes:
	var booster: RunBoosterRes = RunBoosterRes.new()
	booster.id = id
	booster.display_name = "Test " + id
	booster.value = value
	return booster

func test_xc4_run_booster_validate_flags_an_empty_id_and_a_non_positive_value() -> void:
	assert_true(_booster("tempo", 1.5).validate().is_empty(), "A healthy booster has no problems")
	assert_eq(_booster("", 1.5).validate().size(), 1, "An empty id is one problem")
	assert_eq(_booster("x", 0.0).validate().size(), 1, "A zero value is one problem")
	assert_eq(_booster("x", -2.0).validate().size(), 1, "A negative value is one problem")
	assert_eq(_booster("", 0.0).validate().size(), 2, "Both defects are both reported")

func test_xc4_the_shipped_catalog_validates_and_ids_are_unique() -> void:
	assert_gt(GameManager.RUN_BOOSTERS.size(), 0, "The catalog is not empty")
	for booster in GameManager.RUN_BOOSTERS:
		assert_true(booster.validate().is_empty(), "%s validates" % booster.display_name)
	assert_true(GameManager.catalog_problems().is_empty(), "The catalog check GameManager runs at boot finds nothing")

func test_xc4_the_catalog_check_reports_a_bad_booster_and_a_duplicate_id() -> void:
	var problems := _booster("", -1.0).validate()
	assert_eq(problems.size(), 2, "A broken booster would surface two lines at boot")
	assert_true(String(problems[0]).contains("id is empty"), "...naming the empty id")
	assert_true(String(problems[1]).contains("must be > 0"), "...and the bad value")
	var catalog: Array[RunBoosterRes] = [_booster("a", 1.0), _booster("a", 2.0), _booster("b", 0.0)]
	var found := GameManager.catalog_problems(catalog)
	assert_eq(found.size(), 2, "A duplicate id and a zero value are both reported")
	assert_true(String(found[0]).contains("duplicate id"), "...the duplicate by id")
	assert_true(String(found[1]).contains("must be > 0"), "...the zero value by booster")

func test_xc4_zone_count_is_the_single_source_of_ten_zones() -> void:
	assert_eq(GameManager.ZONE_COUNT, 10, "The slice has ten zones")
