extends CharacterBody3D


@onready var animation_tree: AnimationTree = %Model/AnimationTree
@onready var anim_playback: AnimationNodeStateMachinePlayback = animation_tree["parameters/Main/playback"]

@onready var animator: CharacterAnimator = find_child("AnimationTree", true, false)

@export_group("Camera")
@export_range(0.0, 1.0) var mouse_sensitivity := 0.25
@export_range(0.1, 10.0) var controller_sensitivity := 2.5

@export_group("movement")
@export var move_speed := 8.0
@export var acceleration := 38.0
@export var deceleration := 45.0
@export var rotation_speed := 16.0
@export var jump_impulse := 25.0
@export var gravity := 35.0
@export var fall_gravity_multiplier := 1.6
@export_range(0.0, 1.0) var jump_cut_multiplier := 0.45
@export_range(0.0, 1.0) var air_control := 0.65 # Air steering acceleration multiplier
@export var coyote_time := 0.12
@export var jump_buffer_time := 0.12

@onready var _free_pcam: PhantomCamera3D = %FreePhantomCamera
@onready var _camera: Camera3D = %Camera3D
@onready var _lock_on: LockOnCameraController = %LockOnController
#@onready var _skin = %Model

var _camera_input_direction := Vector2.ZERO
var _last_movement_direction := Vector3.BACK
var _coyote_timer := 0.0
var _jump_buffer_timer := 0.0

func _ready() -> void:
	if animator:
		animator.character = self

func _physics_process(delta: float) -> void:
	_handle_movement(delta)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("left_click"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _unhandled_input(event: InputEvent) -> void:
	var is_camera_motion := (
		event is InputEventMouseMotion  and 
		Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED
	)
	if is_camera_motion:
		_camera_input_direction = event.get_screen_relative() * mouse_sensitivity
		_camera_input_direction.y *= -1
	
func _handle_movement(delta: float) -> void:
	var locked_on := _lock_on != null and _lock_on.is_locked_on()
	if not locked_on:
		var joy_camera := Input.get_vector("camera_left", "camera_right", "camera_up", "camera_down")
		if _free_pcam and (_lock_on == null or _lock_on.is_pcam_ready(_free_pcam)):
			var rot := _free_pcam.get_third_person_rotation()
			rot.x += (_camera_input_direction.y - joy_camera.y * controller_sensitivity) * delta
			rot.x = clampf(rot.x, -PI / 6.0, PI / 3.0)
			rot.y -= (_camera_input_direction.x + joy_camera.x * controller_sensitivity) * delta
			rot.z = 0.0
			_free_pcam.set_third_person_rotation(rot)
	_camera_input_direction = Vector2.ZERO
	
	var grounded := is_on_floor()
	if grounded:
		_coyote_timer = coyote_time
	else:
		_coyote_timer = maxf(_coyote_timer - delta, 0.0)
	
	if Input.is_action_just_pressed("jump"):
		_jump_buffer_timer = jump_buffer_time
	else:
		_jump_buffer_timer = maxf(_jump_buffer_timer - delta, 0.0)
	
	var raw_input := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down", 0.15)
	var input_strength := raw_input.length()
	if animator:
		animator.is_focused = locked_on
		animator.move_input_2d = Vector2(raw_input.x, -raw_input.y)
	
	var forward := _camera.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := _camera.global_basis.x
	right.y = 0.0
	right = right.normalized()
	
	var move_direction := forward * raw_input.y + right * raw_input.x
	if move_direction.length_squared() > 0.0:
		move_direction = move_direction.normalized()
	if animator:
		animator.move_direction = move_direction
		animator.facing_direction = _last_movement_direction
	
	var speed_factor: float = animator.movement_multiplier if animator else 1.0
	var target_speed := move_speed * speed_factor * input_strength
	
	var y_velocity := velocity.y
	velocity.y = 0.0
	var base_accel := acceleration if move_direction.length_squared() > 0.0 else deceleration
	var effective_accel := base_accel if grounded else acceleration * air_control
	velocity = velocity.move_toward(move_direction * target_speed, effective_accel * delta)
	
	var active_gravity := -gravity * (fall_gravity_multiplier if y_velocity < 0.0 else 1.0)
	if animator and animator.is_in_focused_dodge() and animator.dodge_controller:
		velocity = animator.dodge_controller.get_dash_velocity()
	velocity.y = y_velocity + active_gravity * delta
	
	if Input.is_action_just_released("jump") and velocity.y > 0.0:
		velocity.y *= jump_cut_multiplier
	
	if _jump_buffer_timer > 0.0 and _coyote_timer > 0.0:
		_jump_buffer_timer = 0.0
		_coyote_timer = 0.0
		velocity.y = jump_impulse
		if animator:
			animator.notify_jump()
	
	move_and_slide()
	
	var can_turn := (speed_factor > 0.0) or (animator != null and animator.can_turn)
	if can_turn:
		if locked_on:
			var to_target := _lock_on.get_target_lock_position() - global_position
			to_target.y = 0.0
			if to_target.length_squared() > 0.001:
				_last_movement_direction = to_target.normalized()
		elif move_direction.length() > 0.2:
			_last_movement_direction = move_direction
		var target_angle := Vector3.BACK.signed_angle_to(_last_movement_direction, Vector3.UP)
		$Model.global_rotation.y = lerp_angle($Model.global_rotation.y, target_angle, rotation_speed * delta)
