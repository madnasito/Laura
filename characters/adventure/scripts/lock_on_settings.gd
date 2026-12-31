class_name LockOnSettings
extends Resource

## Reusable tuning preset for the Phantom Camera enemy lock-on handler.
## Duplicate or save different .tres files for normal combat, dungeons, or boss fights.

@export_group("Targeting")
@export var target_group: StringName = &"lockable_enemies"
@export var max_distance := 14.0
@export var break_distance := 18.0
@export var lock_point_node_name: NodePath = ^"LockOnPoint"
@export var fallback_height := 1.4

@export_group("Phantom Camera Priorities")
@export var free_priority := 10
@export var focus_priority := 20

@export_group("Framing & Tracking")
@export var pitch_limits_deg := Vector2(-35.0, 45.0)
@export_range(1.0, 30.0) var rotation_smooth := 12.0
@export_range(0.0, 1.0) var aim_vertical_bias := 0.25

@export_group("Target Switching")
@export var allow_stick_switch := true
@export_range(0.2, 1.0) var switch_stick_threshold := 0.65
@export var switch_cooldown := 0.25
