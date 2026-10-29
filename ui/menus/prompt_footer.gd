extends Label
## XU3: the device-aware prompt footer shared by the title, loadout, options, pause and shop.
## "A SELECT · B BACK" once the last input came from a gamepad, "ENTER SELECT · ESC BACK" from
## the keyboard or mouse. The device logic mirrors ui/hud/hud_hints.gd (joypad button, stick past
## JOY_AXIS_THRESHOLD, key / mouse button); the last device is a static so a footer that opens
## later (the pause menu, the next screen) starts on the device the player is already using.
## A screen with nothing to go back to (the title) sets `show_back` off.

const KEYBOARD_SELECT := "ENTER SELECT"
const KEYBOARD_BACK := "ESC BACK"
const GAMEPAD_SELECT := "A SELECT"
const GAMEPAD_BACK := "B BACK"
const SEPARATOR := " · "
## Stick deflection that counts as "the player is on a gamepad".
const JOY_AXIS_THRESHOLD := 0.5

## True once the last relevant input event came from a gamepad (shared by every footer).
static var gamepad: bool = false

@export var show_back: bool = true:
	set(value):
		show_back = value
		if is_node_ready():
			_refresh()

var _shown_gamepad: bool = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_refresh()

func _input(event: InputEvent) -> void:
	var pad := gamepad
	if event is InputEventJoypadButton:
		pad = true
	elif event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) >= JOY_AXIS_THRESHOLD:
			pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		pad = false
	gamepad = pad
	if _shown_gamepad != gamepad:
		_refresh()

## The footer text for a device, without touching any state.
static func text_for(on_gamepad: bool, with_back: bool = true) -> String:
	var select: String = GAMEPAD_SELECT if on_gamepad else KEYBOARD_SELECT
	if not with_back:
		return select
	return select + SEPARATOR + (GAMEPAD_BACK if on_gamepad else KEYBOARD_BACK)

func _refresh() -> void:
	_shown_gamepad = gamepad
	text = text_for(gamepad, show_back)
