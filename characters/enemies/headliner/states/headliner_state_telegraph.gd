extends HeadlinerState

func enter() -> void:
	boss.is_shield_active = false
	if boss.shield_bubble:
		boss.shield_bubble.visible = false
	if boss.character_visual:
		boss.character_visual.flash_telegraph()
		boss.character_visual.lean_forward(HeadlinerBoss.TELEGRAPH_LEAN_DEGREES, 60.0 / maxf(Conductor.bpm, 1.0))
		# X2: the static body winds up (squash + lift) for the beat; StateMelee snaps it tall.
		boss.character_visual.play_anticipation(60.0 / maxf(Conductor.bpm, 1.0))
	boss.velocity.x = 0
	boss.velocity.z = 0
	# U2: where the melee strike will land, until the hitbox arms (StateMelee).
	boss.show_telegraph_zone()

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
