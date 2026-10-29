extends HeadlinerState

func enter() -> void:
	# X2: the strike snap that releases the telegraph's wind-up (shared with the Enraged string).
	play_strike(self)

func exit() -> void:
	if boss.hitbox:
		boss.hitbox.is_active = false

func physics_update(delta: float) -> void:
	boss.apply_gravity(delta)
	boss.velocity.x = move_toward(boss.velocity.x, 0, 8.0 * delta)
	boss.velocity.z = move_toward(boss.velocity.z, 0, 8.0 * delta)
	boss.move_and_slide()

func on_beat(layer: String, beat_index: int) -> void:
	if layer != "primary":
		return
		
	# Transition to Recovery on beat 3
	if beat_index == 3:
		state_machine.transition_to("StateRecovery")
