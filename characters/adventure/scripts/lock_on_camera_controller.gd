class_name LockOnCameraController
extends Node

## Coordinates two PhantomCamera3D rigs (free vs. focus) using a LockOnSettings resource.
## PhantomCameraHost automatically handles smooth tweening, FOV, and shoulder offsets.

@export var settings: LockOnSettings
@export var free_pcam: PhantomCamera3D
@export var focus_pcam: PhantomCamera3D
@export var target_detector: Area3D
@export var lock_on_indicator: Sprite3D
@export var camera: Camera3D

var current_target: Node3D = null
var _nearby_targets: Array[Node3D] = []
var _switch_timer := 0.0
var _initialized_priorities := false


func _ready() -> void:
	if target_detector:
		target_detector.body_entered.connect(_on_detector_body_entered)
		target_detector.body_exited.connect(_on_detector_body_exited)
		target_detector.area_entered.connect(_on_detector_area_entered)
		target_detector.area_exited.connect(_on_detector_area_exited)
	if lock_on_indicator:
		lock_on_indicator.visible = false
	_apply_priorities(false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("target"):
		if is_locked_on():
			clear_lock_on()
		else:
			acquire_nearest_target()


func _physics_process(delta: float) -> void:
	if not _initialized_priorities:
		_apply_priorities(is_locked_on())
		_initialized_priorities = true

	_switch_timer = maxf(_switch_timer - delta, 0.0)

	if not is_locked_on():
		if lock_on_indicator:
			lock_on_indicator.visible = false
		return

	if not _is_target_valid(current_target):
		clear_lock_on()
		return

	var cfg := _get_settings()
	var owner_body := get_parent() as Node3D
	if owner_body and owner_body.global_position.distance_to(current_target.global_position) > cfg.break_distance:
		clear_lock_on()
		return

	if cfg.allow_stick_switch and _switch_timer <= 0.0:
		var stick_x := Input.get_axis("camera_left", "camera_right")
		if absf(stick_x) >= cfg.switch_stick_threshold:
			_switch_target(1 if stick_x > 0.0 else -1)
			_switch_timer = cfg.switch_cooldown

	var target_pos := get_target_lock_position()
	if lock_on_indicator:
		lock_on_indicator.visible = true
		lock_on_indicator.global_position = target_pos

	_update_focus_camera_rotation(target_pos, delta)


func is_locked_on() -> bool:
	return is_instance_valid(current_target)


func get_target_lock_position(target: Node3D = current_target) -> Vector3:
	if not is_instance_valid(target):
		return Vector3.ZERO
	var cfg := _get_settings()
	var marker := target.get_node_or_null(cfg.lock_point_node_name) as Node3D
	if marker:
		return marker.global_position
	return target.global_position + Vector3(0.0, cfg.fallback_height, 0.0)


func acquire_nearest_target() -> void:
	var candidates := _collect_candidates()
	if candidates.is_empty():
		return

	var owner_body := get_parent() as Node3D
	if not owner_body:
		return

	var best: Node3D = null
	var best_score := INF
	var cam_forward := -camera.global_basis.z if camera else -owner_body.global_basis.z

	for c in candidates:
		var lock_pos := get_target_lock_position(c)
		var to_target := lock_pos - owner_body.global_position
		var dist := to_target.length()
		# Prefer targets closer to the camera's forward view while weighting distance
		var alignment := cam_forward.dot(to_target.normalized()) if dist > 0.01 else 1.0
		var score := dist * (1.25 - 0.5 * clampf(alignment, -1.0, 1.0))
		if score < best_score:
			best_score = score
			best = c

	if best:
		_set_target(best)


func clear_lock_on() -> void:
	if not is_instance_valid(current_target) and not _initialized_priorities:
		return
	# Sync free camera orientation to focus camera so unlocking never snaps back to an old angle
	if free_pcam and focus_pcam and is_pcam_ready(free_pcam) and is_pcam_ready(focus_pcam):
		free_pcam.set_third_person_rotation(focus_pcam.get_third_person_rotation())
	current_target = null
	if lock_on_indicator:
		lock_on_indicator.visible = false
	_apply_priorities(false)


func is_pcam_ready(pcam: PhantomCamera3D) -> bool:
	return is_instance_valid(pcam) and pcam.get_parent() is ShapeCast3D


func _set_target(target: Node3D) -> void:
	current_target = target
	if free_pcam and focus_pcam and is_pcam_ready(free_pcam) and is_pcam_ready(focus_pcam):
		focus_pcam.set_third_person_rotation(free_pcam.get_third_person_rotation())
	_apply_priorities(true)


func _apply_priorities(focused: bool) -> void:
	var cfg := _get_settings()
	if free_pcam:
		free_pcam.priority = cfg.free_priority
	if focus_pcam:
		focus_pcam.priority = cfg.focus_priority if focused else 0


func _update_focus_camera_rotation(target_pos: Vector3, delta: float) -> void:
	if not is_pcam_ready(focus_pcam):
		return
	var owner_body := get_parent() as Node3D
	if not owner_body:
		return
	var cfg := _get_settings()
	var pivot_origin := owner_body.global_position + focus_pcam.follow_offset
	var aim_pos := target_pos
	aim_pos.y = lerpf(target_pos.y, pivot_origin.y, cfg.aim_vertical_bias)
	var dir_to_target := (aim_pos - pivot_origin)
	if dir_to_target.length_squared() < 0.0001:
		return
	# PhantomCamera3D THIRD_PERSON puts the camera along +basis.z (behind the target)
	var cam_back := -dir_to_target.normalized()
	var desired_yaw := atan2(cam_back.x, cam_back.z)
	var desired_pitch := asin(clampf(-cam_back.y, -1.0, 1.0))
	desired_pitch = clampf(
		desired_pitch,
		deg_to_rad(cfg.pitch_limits_deg.x),
		deg_to_rad(cfg.pitch_limits_deg.y)
	)
	var cur := focus_pcam.get_third_person_rotation()
	var t := clampf(cfg.rotation_smooth * delta, 0.0, 1.0)
	cur.y = lerp_angle(cur.y, desired_yaw, t)
	cur.x = lerp_angle(cur.x, desired_pitch, t)
	cur.z = 0.0
	focus_pcam.set_third_person_rotation(cur)


func _switch_target(direction: int) -> void:
	if not camera:
		return
	var candidates := _collect_candidates()
	if candidates.size() < 2:
		return
	var cur_screen_x := camera.unproject_position(get_target_lock_position(current_target)).x
	var best: Node3D = null
	var best_dx := INF
	for c in candidates:
		if c == current_target:
			continue
		var lock_pos := get_target_lock_position(c)
		if camera.is_position_behind(lock_pos):
			continue
		var dx := camera.unproject_position(lock_pos).x - cur_screen_x
		if (direction > 0 and dx > 0.0) or (direction < 0 and dx < 0.0):
			if absf(dx) < best_dx:
				best_dx = absf(dx)
				best = c
	if best:
		current_target = best


func _collect_candidates() -> Array[Node3D]:
	var cfg := _get_settings()
	var owner_body := get_parent() as Node3D
	if not owner_body:
		return []
	var result: Array[Node3D] = []
	for t in _nearby_targets:
		if _is_target_valid(t) and t not in result:
			if owner_body.global_position.distance_to(t.global_position) <= cfg.max_distance:
				result.append(t)
	# Also support group-based enemies even if their collision layer is not on enemy_hurtbox yet
	for node in get_tree().get_nodes_in_group(cfg.target_group):
		if node is Node3D and node != owner_body and _is_target_valid(node) and node not in result:
			if owner_body.global_position.distance_to(node.global_position) <= cfg.max_distance:
				result.append(node)
	return result


func _is_target_valid(node: Node3D) -> bool:
	return is_instance_valid(node) and node.is_inside_tree()


func _resolve_enemy_root(node: Node) -> Node3D:
	if not is_instance_valid(node):
		return null
	var owner_body := get_parent() as Node3D
	var cfg := _get_settings()
	if node == owner_body:
		return null
	if node is Node3D and node.is_in_group(cfg.target_group):
		return node
	if node.owner is Node3D and node.owner != owner_body and node.owner.is_in_group(cfg.target_group):
		return node.owner
	var p := node.get_parent()
	if p is Node3D and p != owner_body and p.is_in_group(cfg.target_group):
		return p
	if node is Area3D and p is Node3D and p != owner_body:
		return p
	return null


func _on_detector_body_entered(body: Node3D) -> void:
	var root := _resolve_enemy_root(body)
	if root and root not in _nearby_targets:
		_nearby_targets.append(root)


func _on_detector_body_exited(body: Node3D) -> void:
	var root := _resolve_enemy_root(body)
	if root:
		_nearby_targets.erase(root)


func _on_detector_area_entered(area: Area3D) -> void:
	var root := _resolve_enemy_root(area)
	if root and root not in _nearby_targets:
		_nearby_targets.append(root)


func _on_detector_area_exited(area: Area3D) -> void:
	var root := _resolve_enemy_root(area)
	if root:
		_nearby_targets.erase(root)


func _get_settings() -> LockOnSettings:
	if settings:
		return settings
	settings = LockOnSettings.new()
	return settings
