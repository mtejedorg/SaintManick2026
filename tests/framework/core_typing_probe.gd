extends SceneTree

## XC3: run by test_batch_x_code as a child process (`--headless --debug --script ...`).
## `--debug` is what makes the engine print GDScript warnings (they are only sent to an
## active debugger otherwise), and project.godot's directory_rules enable the typing warnings
## for res://_core only. This script loads every _core/*.gd so each one is compiled and its
## warnings land in the child's output; the parent test greps that output.

const CORE_DIR := "res://_core"

func _initialize() -> void:
	await process_frame # autoloads (SignalBus & co.) must exist before _core scripts compile
	var loaded := 0
	var failed := 0
	for path in _gd_files(CORE_DIR):
		var script: Resource = ResourceLoader.load(path)
		if script is GDScript:
			loaded += 1
		else:
			failed += 1
			print("CORE_TYPING_PROBE failed to load ", path)
	print("CORE_TYPING_PROBE loaded=%d failed=%d" % [loaded, failed])
	quit(0 if failed == 0 else 1)

static func _gd_files(dir_path: String) -> Array[String]:
	var found: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return found
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		var full := dir_path.path_join(entry)
		if dir.current_is_dir():
			found.append_array(_gd_files(full))
		elif entry.ends_with(".gd"):
			found.append(full)
		entry = dir.get_next()
	dir.list_dir_end()
	found.sort()
	return found
