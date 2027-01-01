class_name DodgeController
extends Node

## Opt-in focused dodge component driven by DodgeSettings and a child CooldownTimer.
## Add this node to any character whose AnimationTree includes Main/focused/dodge.

signal dodge_started(blend_direction: Vector2)
signal dodge_ended

@export var settings: DodgeSettings
@export var animator: CharacterAnimator

@onready var cooldown_timer: Timer = $CooldownTimer

var is_dodging := false
var _dash_direction := Vector3.BACK

func _unhandled_input(event: InputEvent) -> void:
	if settings and event.is_action_pressed(settings.input_action):
		if request_dodge():
			get_viewport().set_input_as_handled()

func request_dodge() -> bool:
	if not settings or not animator:
		return false
	if is_dodging or not cooldown_timer.is_stopped():
		return false
	if not animator.is_focused or animator.is_dead or animator.is_hit or animator.is_parrying:
		return false
	if settings.require_on_floor and not animator.is_on_floor:
		return false
	if animator.playback and animator.playback.get_current_node() != "focused":
		return false
	if animator.focused_playback and animator.focused_playback.get_current_node() == "dodge":
		return false

	var has_input := animator.move_input_2d.length_squared() > 0.01
	if settings.require_move_input and not has_input:
		return false
	var blend_dir := animator.move_input_2d.normalized() if has_input else settings.neutral_input.normalized()
	if has_input and animator.move_direction.length_squared() > 0.001:
		_dash_direction = animator.move_direction.normalized()
	else:
		var facing := animator.facing_direction
		facing.y = 0.0
		facing = facing.normalized() if facing.length_squared() > 0.001 else Vector3.BACK
		var right := facing.cross(Vector3.UP)
		_dash_direction = (facing * blend_dir.y + right * blend_dir.x).normalized()

	animator.set("parameters/Main/focused/dodge/blend_position", blend_dir)
	is_dodging = true
	dodge_started.emit(blend_dir)
	return true

func get_dash_velocity() -> Vector3:
	if not settings or not is_dodging:
		return Vector3.ZERO
	return _dash_direction * settings.dash_speed

func end_dodge() -> void:
	if not is_dodging:
		return
	is_dodging = false
	if settings and settings.cooldown > 0.0:
		cooldown_timer.start(settings.cooldown)
	dodge_ended.emit()
