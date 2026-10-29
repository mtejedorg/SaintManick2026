extends HeadlinerState

func enter() -> void:
	# The tell is shared with the Enraged two-lunge string (headliner_state.gd).
	play_telegraph_cue()

func exit() -> void:
	boss.hide_telegraph_zone()

func physics_update(delta: float) -> void:
	boss.apply_gravity(delta)
	boss.velocity.x = move_toward(boss.velocity.x, 0, 10.0 * delta)
	boss.velocity.z = move_toward(boss.velocity.z, 0, 10.0 * delta)
	boss.move_and_slide()

func on_beat(layer: String, beat_index: int) -> void:
	if layer != "primary":
		return
		
	# On beat 2, transition to Melee strike execution state
	if beat_index == 2:
		state_machine.transition_to("StateMelee")
