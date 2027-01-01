# res://characters/character_animator.gd
class_name CharacterAnimator
extends AnimationTree

@export_group("Arcade Combat")
@export_range(0.0, 1.0) var attack_move_multiplier := 0.0
@export_range(0.0, 1.0) var air_attack_move_multiplier := 1.0

@export_group("Components")
@export var parry_controller: ParryController
@export var dodge_controller: DodgeController

var character: CharacterBody3D
var playback: AnimationNodeStateMachinePlayback
var focused_playback: AnimationNodeStateMachinePlayback
var _weapon_holder: WeaponHolder
var _prev_state: StringName = &""
var _prev_focused_state: StringName = &""

# character state vars
var is_on_floor := true
var is_jumping := false
var is_falling := false
var is_moving := false
var speed_ratio := 0.0
var vertical_speed := 0.0

# Action flags (input/combat)
var is_attacking := false
var combo_buffered := false
var is_focused := false
var move_input_2d := Vector2.ZERO
var move_direction := Vector3.ZERO
var facing_direction := Vector3.BACK
var is_hit := false
var is_dead := false

# Advance-expression bridge for optional ParryController / DodgeController nodes
var is_parrying: bool:
	get:
		return parry_controller != null and parry_controller.is_parrying

var parry_succeeded: bool:
	get:
		return parry_controller != null and parry_controller.succeeded

var is_dodging: bool:
	get:
		return dodge_controller != null and dodge_controller.is_dodging

# ── Combo Step (0 = Not attacking, 1 = Attack 1, 2 = Attack 2, 3 = Attack 3) ──
var combo_step := 0



func _ready() -> void:
	playback = get("parameters/Main/playback")
	focused_playback = get("parameters/Main/focused/playback")
	if get_parent():
		_weapon_holder = get_parent().find_child("WeaponHolder", false, false) as WeaponHolder

func _physics_process(_delta: float) -> void:
	if not character:
		return
	
	# detect ground
	is_on_floor = character.is_on_floor()
	vertical_speed = character.velocity.y
	
	# feeling high
	is_jumping = not is_on_floor and vertical_speed > 0.1
	is_falling = not is_on_floor and vertical_speed < -0.1
	
	# Horizontal movement
	var horizontal_velocity := Vector2(character.velocity.x, character.velocity.z)
	is_moving = horizontal_velocity.length() > 0.1
	var max_speed: float = character.get("move_speed") if "move_speed" in character else 8.0
	speed_ratio = clampf(horizontal_velocity.length() / max_speed, 0.0, 1.0)
	set("parameters/Main/movement/movement/blend_position", speed_ratio)
	if is_focused:
		set("parameters/Main/focused/movement/blend_position", move_input_2d)
	
	# ── STATE TRANSITION CLEANUP ──
	# Reset combo only when leaving "attack" so buffered clicks on landing are preserved
	if playback:
		var current_state := StringName(playback.get_current_node())
		if current_state != _prev_state:
			if _prev_state == &"attack":
				_deactivate_weapon_hitbox()
				combo_step = 0
				reset_attack()
			elif _prev_state == &"block" and parry_controller:
				parry_controller.reset()
			elif _prev_state == &"focused" and dodge_controller:
				dodge_controller.end_dodge()
			_prev_state = current_state
		if focused_playback:
			var current_focused := StringName(focused_playback.get_current_node()) if current_state == &"focused" else &""
			if current_focused != _prev_focused_state:
				if _prev_focused_state == &"dodge" and dodge_controller:
					dodge_controller.end_dodge()
				_prev_focused_state = current_focused
	

var movement_multiplier: float:
	get:
		if not playback:
			return 1.0
		var current = playback.get_current_node()
		if current == "movement" or current == "jumping" or current == "focused":
			return 1.0
		elif current == "attack":
			return attack_move_multiplier if is_on_floor else air_attack_move_multiplier
		return 0.0 # Block/parry, hit reactions, death = 0%

var can_turn: bool:
	get:
		return not is_dead and not is_hit


# ----- COMBAT ACTIONS -----

# Combat State Setters (called by Knight or Input)
func is_in_focused_dodge() -> bool:
	return (
		playback != null and playback.get_current_node() == "focused"
		and focused_playback != null and focused_playback.get_current_node() == "dodge"
	)

func request_attack() -> void:
	if is_dead or is_hit or is_parrying or is_dodging:
		return
	if not is_on_floor:
		if playback and playback.get_current_node() == "attack":
			return
		combo_step = 1
		is_attacking = true
		return
	# Increment combo step (capped at 3)
	combo_step = mini(combo_step + 1, 3)
	is_attacking = true

func notify_jump() -> void:
	is_jumping = true
	is_on_floor = false
	if character:
		vertical_speed = character.velocity.y
	if playback and playback.get_current_node() == "attack":
		_deactivate_weapon_hitbox()
		combo_step = 0
		reset_attack()
		playback.travel("jumping")

func _deactivate_weapon_hitbox() -> void:
	if _weapon_holder and _weapon_holder.current_weapon_instance:
		_weapon_holder.deactivate_hitbox()

func consume_combo_buffer() -> void:
	combo_buffered = false

func reset_attack() -> void:
	is_attacking = false
	combo_buffered = false

func trigger_hit() -> void:
	is_hit = true
	combo_step = 0

func reset_hit() -> void:
	is_hit = false
