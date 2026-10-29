extends RefCounted
## AA-U6 (D39): the front end of the GRAPHICS option. The profile stores one of STEPS
## (PlayerProfile.graphics_preset, "medium" by default); the options row cycles them and the
## title / slice HUD re-apply the saved one at load. The render batch owns the actual settings
## (res://_core/graphics_settings.gd -> GraphicsSettings.apply(preset)); this helper reaches it
## through a guarded load so the UI works whether or not that script has landed yet.

const STEPS: Array[String] = ["high", "medium", "low"]
const DEFAULT_PRESET := "medium"
const SETTINGS_SCRIPT_PATH := "res://_core/graphics_settings.gd"

## "HIGH" / "MEDIUM" / "LOW".
static func label(preset: String) -> String:
	return preset.to_upper()

## `preset` when it is one of STEPS, otherwise the default.
static func normalized(preset: String) -> String:
	return preset if STEPS.has(preset) else DEFAULT_PRESET

## The step `step` away from `current` in STEPS, wrapping.
static func stepped(current: String, step: int) -> String:
	var idx := STEPS.find(normalized(current))
	var count := STEPS.size()
	return STEPS[((idx + step) % count + count) % count]

## True when the render batch's GraphicsSettings script exists and exposes `apply`.
static func settings_available() -> bool:
	return _settings_script() != null

static func _settings_script() -> Script:
	if not ResourceLoader.exists(SETTINGS_SCRIPT_PATH):
		return null
	var script := load(SETTINGS_SCRIPT_PATH) as Script
	if script == null or not script.has_method(&"apply"):
		return null
	return script

## Calls GraphicsSettings.apply(preset) when the class exists; returns whether it did.
static func apply(preset: String) -> bool:
	var script := _settings_script()
	if script == null:
		return false
	script.call(&"apply", normalized(preset))
	return true

## Applies the saved preset (title and slice HUD at load). A no-op inside the test runner so a
## scene instanced by a test never reconfigures the shared viewport.
static func apply_saved() -> bool:
	if GameManager == null or GameManager.is_test:
		return false
	return apply(GameManager.graphics_preset())
