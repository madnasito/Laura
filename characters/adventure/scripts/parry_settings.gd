class_name ParrySettings
extends Resource

## Reusable tuning preset for a character's parry block.
## Duplicate or save different .tres files per character or combat style.

@export_group("Input & Window")
@export var input_action: StringName = &"block"
@export_range(0.05, 1.0) var window_duration := 0.2

@export_group("Rules")
@export var require_on_floor := true
@export var allow_from_attack := false
