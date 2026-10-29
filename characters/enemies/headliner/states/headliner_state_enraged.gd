extends HeadlinerState

## AA-M2 (D45): the Enraged two-lunge string, on the primary beats of the 160 BPM boss tempo:
##   beat 1 telegraph -> beat 2 melee -> beat 3 telegraph -> beat 4 melee -> 3 recovery beats
## (the beats after the second lunge: the boss stands open, damage taken x1.5 through
## HeadlinerHurtbox.is_vulnerable, blue rim), then it chases again. Every telegraph is the
## white-hot tell (headliner_state.gd play_telegraph_cue). The string starts on a measure's beat 1
## once Nick is within string_range.

const BodyFacing = preload("res://characters/shared/body_facing.gd")

enum Step { CHASE, TELEGRAPH_1, MELEE_1, TELEGRAPH_2, MELEE_2, RECOVERY }

## Start the string when Nick is this close (m) on a beat 1.
@export var string_range: float = 4.0
## Beats the boss stays open after the second lunge.
@export var recovery_beats: int = 3

var step: int = Step.CHASE
var recovery_beats_left: int = 0

func enter() -> void:
	step = Step.CHASE
	recovery_beats_left = 0
	boss.speed_multiplier = 1.2
	boss.is_shield_active = false
	if boss.shield_bubble:
		boss.shield_bubble.visible = false
	if boss.character_visual:
		boss.character_visual.update_rim_strength(HeadlinerBoss.ENRAGED_RIM_STRENGTH)

	# Shift camera back to 2.5D sidescroll along Path_Z10
	SignalBus.camera_shift_requested.emit(false, boss.path_z10, 2.0)

func exit() -> void:
	_close_recovery()
	boss.hide_telegraph_zone()
	if boss.hitbox:
		boss.hitbox.is_active = false
	step = Step.CHASE

func physics_update(delta: float) -> void:
	boss.apply_gravity(delta)
	match step:
		Step.CHASE:
			_chase(delta)
		Step.MELEE_1, Step.MELEE_2:
			boss.velocity.x = move_toward(boss.velocity.x, 0, 8.0 * delta)
			boss.velocity.z = move_toward(boss.velocity.z, 0, 8.0 * delta)
		_:
			boss.velocity.x = move_toward(boss.velocity.x, 0, 10.0 * delta)
			boss.velocity.z = move_toward(boss.velocity.z, 0, 10.0 * delta)
	boss.move_and_slide()

func _chase(delta: float) -> void:
	if boss.player:
		# F8: ease the yaw toward Nick (mesh faces +Z) instead of snapping; never pitch.
		BodyFacing.turn_toward(boss, boss.player.global_position, HeadlinerBoss.TURN_RATE, delta)

		var dist = boss.global_position.distance_to(boss.player.global_position)
		if dist > 3.0:
			var dir = (boss.player.global_position - boss.global_position).normalized()
			dir.y = 0
			var speed = boss.stats.speed * boss.speed_multiplier
			boss.velocity.x = dir.x * speed
			boss.velocity.z = dir.z * speed
		else:
			boss.velocity.x = move_toward(boss.velocity.x, 0, 10.0 * delta)
			boss.velocity.z = move_toward(boss.velocity.z, 0, 10.0 * delta)
	else:
		boss.velocity.x = move_toward(boss.velocity.x, 0, 10.0 * delta)
		boss.velocity.z = move_toward(boss.velocity.z, 0, 10.0 * delta)

func on_beat(layer: String, beat_index: int) -> void:
	if layer != "primary":
		return
	match step:
		Step.CHASE:
			if beat_index == 1 and boss.player:
				var dist = boss.global_position.distance_to(boss.player.global_position)
				if dist <= string_range:
					step = Step.TELEGRAPH_1
					play_telegraph_cue()
		Step.TELEGRAPH_1:
			step = Step.MELEE_1
			play_strike(self)
		Step.MELEE_1:
			step = Step.TELEGRAPH_2
			play_telegraph_cue()
		Step.TELEGRAPH_2:
			step = Step.MELEE_2
			play_strike(self)
		Step.MELEE_2:
			step = Step.RECOVERY
			recovery_beats_left = recovery_beats
			_open_recovery()
		Step.RECOVERY:
			recovery_beats_left -= 1
			if recovery_beats_left <= 0:
				_close_recovery()
				step = Step.CHASE

## The boss stands open after the second lunge (the hurtbox reads is_vulnerable: x1.5).
func _open_recovery() -> void:
	if boss.hitbox:
		boss.hitbox.is_active = false
	boss.is_vulnerable = true
	boss.velocity.x = 0
	boss.velocity.z = 0
	if boss.character_visual:
		boss.character_visual.update_rim_color(CharacterVisual.VULNERABLE_RIM_COLOR)

func _close_recovery() -> void:
	if not boss.is_vulnerable:
		return
	boss.is_vulnerable = false
	if boss.character_visual:
		boss.character_visual.update_rim_color(boss.get_resting_rim_color())
