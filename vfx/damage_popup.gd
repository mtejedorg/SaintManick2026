## AA-U5 (D57): a pooled floating damage number -- a Label3D (Share Tech Mono, outlined) that
## rises RISE_METERS over LIFETIME seconds while fading out. White for a light hit, amber for a
## heavy / finisher hit, steel for a blocked hit ("BLOCK"). VFXManager owns a pool of
## VFXManager.POOL_SIZE_POPUP of these; one is `busy` from popup() until its tween ends.
extends Label3D

signal finished

const RISE_METERS := 0.8
const LIFETIME := 0.5
const COLOR_LIGHT := Color(1.0, 1.0, 1.0, 1.0)
const COLOR_HEAVY := Color(1.0, 0.78, 0.15, 1.0)
const COLOR_BLOCK := Color(0.55, 0.65, 0.8, 1.0)

var busy: bool = false
var _tween: Tween = null

func _ready() -> void:
	top_level = true
	visible = false

## Shows `message` in `color` at `world_pos` and floats it up. Restarts cleanly when the slot is
## reused for the same hit (VFXManager re-anchors a popup once the hit position is known).
func popup(message: String, color: Color, world_pos: Vector3) -> void:
	if _tween:
		_tween.kill()
	text = message
	modulate = color
	global_position = world_pos
	visible = true
	busy = true
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "global_position:y", world_pos.y + RISE_METERS, LIFETIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "modulate:a", 0.0, LIFETIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.chain().tween_callback(_finish)

func _finish() -> void:
	visible = false
	busy = false
	finished.emit()
