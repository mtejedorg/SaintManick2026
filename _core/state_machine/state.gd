class_name State
extends Node

@warning_ignore("unused_signal") # emitted by the concrete states in characters/
signal transition_requested(new_state_name: String)

func enter() -> void:
	pass

func exit() -> void:
	pass

func physics_update(_delta: float) -> void:
	pass

func update(_delta: float) -> void:
	pass

func handle_input(_event: InputEvent) -> void:
	pass
