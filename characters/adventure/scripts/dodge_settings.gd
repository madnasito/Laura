class_name DodgeSettings
extends Resource

## Reusable tuning preset for a character's dodge.
## Duplicate or save different .tres files per character or combat style.

@export_group("Input & Feel")
@export var input_action: StringName = &"dodge"
@export_range(1.0, 40.0) var dash_speed := 12.0
@export_range(0.0, 2.0) var cooldown := 0.15
@export var neutral_input := Vector2(0, -1)

@export_group("Rules")
@export var require_on_floor := true
@export var require_move_input := true
