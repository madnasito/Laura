class_name ParryController
extends Node

## Opt-in parry component driven by ParrySettings and a child ParryWindowTimer.
## Add this node to any character whose AnimationTree includes parry_state_machine.tres.

signal parry_started
signal parry_succeeded(attacker: Node)
signal parry_ended

@export var settings: ParrySettings
@export var animator: CharacterAnimator

@onready var window_timer: Timer = $ParryWindowTimer

var is_parrying := false
var succeeded := false

func _unhandled_input(event: InputEvent) -> void:
	if settings and event.is_action_pressed(settings.input_action):
		request_parry()

func request_parry() -> void:
	if not settings or not animator:
		return
	if is_parrying or animator.is_dead or animator.is_hit or animator.is_dodging:
		return
	if settings.require_on_floor and not animator.is_on_floor:
		return
	if animator.playback:
		var current := animator.playback.get_current_node()
		if current == "block" or (not settings.allow_from_attack and current == "attack"):
			return
	is_parrying = true
	succeeded = false
	window_timer.start(settings.window_duration)
	parry_started.emit()

func is_window_active() -> bool:
	return is_parrying and not succeeded and not window_timer.is_stopped()

func try_consume_parry(attacker: Node = null) -> bool:
	if not is_window_active():
		return false
	succeeded = true
	window_timer.stop()
	parry_succeeded.emit(attacker)
	return true

func reset() -> void:
	if not is_parrying and not succeeded:
		return
	is_parrying = false
	succeeded = false
	window_timer.stop()
	parry_ended.emit()
