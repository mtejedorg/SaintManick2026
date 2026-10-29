class_name HeadlinerState
extends Node

var boss: HeadlinerBoss
var state_machine: HeadlinerStateMachine

func enter() -> void:
	pass

func exit() -> void:
	pass

func physics_update(_delta: float) -> void:
	pass

func on_beat(_layer: String, _beat_index: int) -> void:
	pass

const BodyFacingScript = preload("res://characters/shared/body_facing.gd")
## How long (s) a strike's hitbox stays live.
const STRIKE_ACTIVE_SECONDS := 0.25

## The tell shared by phase 1's StateTelegraph and phase 2's two-lunge string (AA-M2): shield and
## bubble down, white-hot rim, lean + wind-up for one beat, planted, footprint shown.
func play_telegraph_cue() -> void:
	boss.is_shield_active = false
	if boss.shield_bubble:
		boss.shield_bubble.visible = false
	if boss.character_visual:
		boss.character_visual.flash_telegraph()
		boss.character_visual.lean_forward(HeadlinerBoss.TELEGRAPH_LEAN_DEGREES, 60.0 / maxf(Conductor.bpm, 1.0))
		# X2: the static body winds up (squash + lift) for the beat; the strike snaps it tall.
		boss.character_visual.play_anticipation(60.0 / maxf(Conductor.bpm, 1.0))
	boss.velocity.x = 0
	boss.velocity.z = 0
	# U2: where the strike will land, until the hitbox arms (play_strike).
	boss.show_telegraph_zone()

## The lunge shared by StateMelee and the two-lunge string: snap, arm the hitbox, lunge at Nick,
## disarm after STRIKE_ACTIVE_SECONDS if `owner_state` is still the running state.
func play_strike(owner_state: HeadlinerState) -> void:
	boss.hide_telegraph_zone()
	if boss.character_visual:
		boss.character_visual.play_strike_snap()
	if boss.hitbox:
		boss.hitbox.damage_info.amount = boss.stats.damage
		boss.hitbox.damage_info.knockback = boss.stats.knockback
		boss.hitbox.damage_info.stun = boss.stats.stun
		boss.hitbox.damage_info.source = boss
		boss.hitbox.is_active = true
	if boss.player:
		var dir = (boss.player.global_position - boss.global_position).normalized()
		dir.y = 0
		# F8: target flattened to the body's height so the lunge never pitches the body.
		var target: Vector3 = BodyFacingScript.flat_target(boss, boss.player.global_position)
		if boss.global_position.distance_to(target) > 0.1:
			boss.look_at(target, Vector3.UP, true) # mesh faces +Z
		var lunge_speed = boss.stats.speed * 2.0 * boss.speed_multiplier
		boss.velocity.x = dir.x * lunge_speed
		boss.velocity.z = dir.z * lunge_speed
	# A tween on the boss (not a SceneTreeTimer): it dies with the boss, so a freed fight never calls back.
	var disarm := boss.create_tween()
	disarm.tween_interval(STRIKE_ACTIVE_SECONDS)
	disarm.tween_callback(func():
		if state_machine.current_state == owner_state and boss.hitbox:
			boss.hitbox.is_active = false
	)
