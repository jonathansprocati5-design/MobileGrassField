class_name PlainExplorer
extends Node3D

## Controlador completo do explorador: câmera alternável 1ª/3ª pessoa, personagem 3D animado,
## gravidade, pulo (com coyote time), corrida com stamina, natação, limite de inclinação,
## suporte a pontes, sons de passo e Floating Origin.

signal camera_mode_changed(is_third_person: bool)

@export var world_manager: WorldManager
@export var joystick: FloatingJoystick
@export var look_area: TouchLookArea
@export var camera_pivot: Node3D
@export var main_camera: Camera3D

@export_group("Câmera")
@export var eye_height: float = 1.65
@export var third_person_distance: float = 5.2
@export var initial_pitch_deg: float = -8.0
@export var min_pitch_deg: float = -55.0
@export var max_pitch_deg: float = 55.0

@export_group("Movimentação")
@export_range(1.0, 24.0, 0.5) var move_speed: float = 6.8
@export_range(1.0, 28.0, 0.5) var sprint_speed: float = 10.6
@export_range(1.0, 30.0, 0.5) var acceleration: float = 12.0
@export_range(1.0, 30.0, 0.5) var deceleration: float = 14.0
@export_range(0.2, 1.0, 0.05) var player_radius: float = 0.45

var is_third_person: bool = true
var max_stamina: float = 100.0
var stamina: float = 100.0
var is_sprinting: bool = false
var is_grounded: bool = true
var is_swimming: bool = false
var distance_walked_delta: float = 0.0

var _avatar: ExplorerAvatar
var _velocity := Vector3.ZERO
var _vertical_vel: float = 0.0
var _yaw_deg: float = 0.0
var _pitch_deg: float = -8.0
var _coyote_timer: float = 0.0
var _jump_queued: bool = false
var _sprint_held: bool = false
var _step_accum: float = 0.0
var _swing_timer: float = 0.0
var _bob_phase: float = 0.0
var _current_cam_dist: float = 5.2


func _ready() -> void:
	_yaw_deg = rotation_degrees.y
	_pitch_deg = clampf(initial_pitch_deg, min_pitch_deg, max_pitch_deg)

	_avatar = ExplorerAvatar.new()
	_avatar.name = "ExplorerAvatar"
	add_child(_avatar)

	if GameState != null:
		is_third_person = bool(GameState.settings.get("third_person_default", true))
		GameState.settings_changed.connect(_on_settings_changed)

	if world_manager != null:
		world_manager.origin_shifted.connect(_on_origin_shifted)
		var start_h: float = world_manager.get_walkable_height_at(position.x, position.z)
		if world_manager.has_water_at(position.x, position.z):
			start_h = maxf(start_h, world_manager.get_water_level() - 0.45)
		position.y = start_h

	set_third_person(is_third_person)
	_apply_camera_orientation(0.0)


func _on_settings_changed() -> void:
	if _avatar != null and GameState != null:
		_avatar.apply_style(
			int(GameState.settings.get("outfit_color_index", 0)),
			int(GameState.settings.get("hat_style_index", 1))
		)


func _on_origin_shifted(shift_delta: Vector3) -> void:
	position -= shift_delta


func teleport_to(pos_local: Vector3, yaw_deg_override: Variant = null) -> void:
	_velocity = Vector3.ZERO
	_vertical_vel = 0.0
	position = pos_local
	if yaw_deg_override != null:
		_yaw_deg = float(yaw_deg_override)
	_apply_camera_orientation(0.0)


func get_yaw_deg() -> float:
	return _yaw_deg


func get_world_position() -> Vector3:
	if world_manager != null:
		return world_manager.local_to_world(global_position)
	return global_position


func get_look_direction() -> Vector3:
	return (-global_transform.basis.z).normalized()


func set_third_person(enabled: bool) -> void:
	is_third_person = enabled
	if _avatar != null:
		_avatar.visible = is_third_person
	camera_mode_changed.emit(is_third_person)


func set_polygon_quality(tier: int) -> void:
	if _avatar != null:
		_avatar.set_polygon_quality(tier)


func set_tool_mode(mode: String) -> void:
	if _avatar != null:
		_avatar.set_tool_mode(mode)


func set_fishing_pose(active: bool) -> void:
	if _avatar != null:
		_avatar.set_fishing_pose(active)


func get_rod_tip_global_position() -> Vector3:
	if is_third_person and _avatar != null:
		return _avatar.get_rod_tip_global_position()
	if camera_pivot != null:
		return camera_pivot.global_position + global_transform.basis.x * 0.42 - global_transform.basis.z * 1.10 - Vector3(0.0, 0.14, 0.0)
	return global_position + Vector3(0.0, 1.5, 0.0)


func toggle_camera_mode() -> void:
	set_third_person(not is_third_person)


func set_sprint_held(held: bool) -> void:
	_sprint_held = held


func request_jump() -> void:
	_jump_queued = true


func trigger_action_swing() -> void:
	_swing_timer = 0.34


func restore_stamina(amount: float) -> void:
	stamina = clampf(stamina + amount, 0.0, max_stamina)


func _process(delta: float) -> void:
	if Input.is_key_pressed(KEY_SPACE):
		_jump_queued = true
	var key_sprint: bool = Input.is_key_pressed(KEY_SHIFT)

	_update_look()
	_update_movement(delta, _sprint_held or key_sprint)
	_apply_camera_orientation(delta)


func _update_look() -> void:
	if look_area == null:
		return
	var look_delta: Vector2 = look_area.consume_look_delta()
	if look_delta.length_squared() <= 0.00001:
		return
	_yaw_deg -= look_delta.x
	_pitch_deg = clampf(_pitch_deg - look_delta.y, min_pitch_deg, max_pitch_deg)


func _apply_camera_orientation(delta: float) -> void:
	rotation_degrees = Vector3(0.0, _yaw_deg, 0.0)
	if camera_pivot == null:
		return

	var bob_y: float = 0.0
	if not is_third_person and is_grounded:
		var spd: float = Vector2(_velocity.x, _velocity.z).length()
		if spd > 0.3:
			_bob_phase += delta * (11.5 if is_sprinting else 8.0)
			bob_y = sin(_bob_phase) * 0.045 * clampf(spd / move_speed, 0.0, 1.3)

	camera_pivot.position = Vector3(0.0, eye_height + bob_y, 0.0)
	camera_pivot.rotation_degrees = Vector3(_pitch_deg, 0.0, 0.0)

	if main_camera != null:
		if is_third_person:
			var desired_dist: float = third_person_distance
			var back_dir: Vector3 = camera_pivot.global_transform.basis.z.normalized()
			var target_world: Vector3 = camera_pivot.global_position + back_dir * desired_dist
			if world_manager != null:
				var min_cam_y: float = world_manager.get_height_at(target_world.x, target_world.z) + 0.65
				if target_world.y < min_cam_y:
					var raise_frac: float = clampf((min_cam_y - target_world.y) / maxf(desired_dist, 0.1), 0.0, 0.65)
					desired_dist *= (1.0 - raise_frac * 0.85)
				var player_ceil: float = world_manager.get_cave_ceiling_at(position.x, position.z)
				var cam_ceil: float = world_manager.get_cave_ceiling_at(target_world.x, target_world.z)
				if player_ceil < 900.0 or cam_ceil < 900.0:
					desired_dist = minf(desired_dist, 3.25)
			_current_cam_dist = lerpf(_current_cam_dist, desired_dist, 1.0 - exp(-12.0 * maxf(delta, 0.016)))
			main_camera.position = Vector3(0.0, 0.42, _current_cam_dist)
			if world_manager != null:
				var ground_cam: float = world_manager.get_height_at(main_camera.global_position.x, main_camera.global_position.z) + 0.55
				if main_camera.global_position.y < ground_cam:
					main_camera.global_position.y = ground_cam
				var ceil_lim: float = world_manager.get_cave_ceiling_at(main_camera.global_position.x, main_camera.global_position.z)
				if ceil_lim < 900.0 and main_camera.global_position.y > ceil_lim - 0.45:
					main_camera.global_position.y = maxf(ground_cam, ceil_lim - 0.45)
		else:
			main_camera.position = Vector3.ZERO


func _update_movement(delta: float, want_sprint: bool) -> void:
	var input_vec: Vector2 = joystick.get_move_vector() if joystick != null else Vector2.ZERO

	var forward: Vector3 = -global_transform.basis.z
	var right: Vector3 = global_transform.basis.x
	var desired_dir: Vector3 = forward * input_vec.y + right * input_vec.x
	desired_dir.y = 0.0
	if desired_dir.length_squared() > 1.0:
		desired_dir = desired_dir.normalized()

	var moving: bool = desired_dir.length_squared() > 0.02
	is_sprinting = want_sprint and moving and stamina > 4.0 and not is_swimming
	if is_sprinting:
		stamina = maxf(0.0, stamina - 20.0 * delta)
	else:
		stamina = minf(max_stamina, stamina + 14.0 * delta)

	var water_level: float = world_manager.get_water_level() if world_manager != null else 0.0
	var ground_y: float = world_manager.get_walkable_height_at(position.x, position.z) if world_manager != null else 0.0
	var cur_has_water: bool = world_manager.has_water_at(position.x, position.z) if world_manager != null else false
	var cur_wave_y: float = world_manager.get_water_wave_y(position.x, position.z) if (world_manager != null and cur_has_water) else 0.0
	is_swimming = cur_has_water and (ground_y < water_level - 0.55) and (position.y <= water_level + cur_wave_y - 0.25)

	var cur_speed: float = sprint_speed if is_sprinting else move_speed
	if is_swimming:
		cur_speed *= 0.66

	# Reduz velocidade ao tentar escalar encostas muito íngremes.
	if world_manager != null and moving and not is_swimming:
		var probe_xz := Vector2(position.x + desired_dir.x * 0.7, position.z + desired_dir.z * 0.7)
		var probe_y: float = world_manager.get_walkable_height_at(probe_xz.x, probe_xz.y)
		if probe_y > ground_y + 0.55:
			var n: Vector3 = world_manager.get_normal_at(probe_xz.x, probe_xz.y)
			if n.y < 0.60:
				cur_speed *= 0.25

	var target_velocity: Vector3 = desired_dir * cur_speed
	var smoothing: float = acceleration if moving else deceleration
	_velocity = _velocity.lerp(target_velocity, 1.0 - exp(-smoothing * delta))

	var old_xz := Vector2(position.x, position.z)
	var next_xz := Vector2(position.x + _velocity.x * delta, position.z + _velocity.z * delta)
	if world_manager != null:
		next_xz = world_manager.resolve_world_collisions(next_xz, player_radius)

	var step_dist: float = next_xz.distance_to(old_xz)
	distance_walked_delta += step_dist

	var floor_y: float = world_manager.get_walkable_height_at(next_xz.x, next_xz.y) if world_manager != null else 0.0
	var next_has_water: bool = world_manager.has_water_at(next_xz.x, next_xz.y) if world_manager != null else false
	var next_wave_y: float = world_manager.get_water_wave_y(next_xz.x, next_xz.y) if (world_manager != null and next_has_water) else 0.0
	var swim_floor: float = water_level + next_wave_y - 0.65
	var support_y: float = maxf(floor_y, swim_floor) if next_has_water else floor_y

	var was_grounded: bool = is_grounded
	if is_grounded:
		_coyote_timer = 0.12
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)

	if _jump_queued:
		_jump_queued = false
		if is_swimming:
			_vertical_vel = 5.4
			is_grounded = false
			if AudioManager != null:
				AudioManager.play_sfx("step_water")
		elif _coyote_timer > 0.0:
			_vertical_vel = 8.4
			is_grounded = false
			_coyote_timer = 0.0
			if AudioManager != null:
				AudioManager.play_sfx("jump")

	if is_swimming and next_has_water:
		_vertical_vel = lerpf(_vertical_vel, (swim_floor - position.y) * 5.2, 1.0 - exp(-6.5 * delta))
		var next_y: float = clampf(position.y + _vertical_vel * delta, swim_floor - 0.15, water_level + next_wave_y + 2.5)
		position = Vector3(next_xz.x, next_y, next_xz.y)
		is_grounded = false
	else:
		is_swimming = false
		_vertical_vel -= 22.0 * delta
		var next_y: float = position.y + _vertical_vel * delta
		if next_y <= support_y + 0.04:
			if not was_grounded and _vertical_vel < -5.5 and AudioManager != null:
				AudioManager.play_sfx("land")
			next_y = support_y
			_vertical_vel = 0.0
			is_grounded = true
		else:
			is_grounded = false
		position = Vector3(next_xz.x, next_y, next_xz.y)

	# Atualiza anéis interativos na água ao caminhar na margem ou nadar
	if world_manager != null:
		var water_factor: float = 0.0
		if is_swimming:
			water_factor = 1.0
		elif next_has_water and position.y < water_level + 0.28:
			water_factor = clampf((water_level + 0.28 - position.y) / 0.65, 0.25, 0.95)
		world_manager.set_player_water_state(position, water_factor)

	# Passos
	var horiz_speed: float = Vector2(_velocity.x, _velocity.z).length()
	var surface: String = world_manager.get_surface_at(position.x, position.z, position.y) if world_manager != null else "grass"
	if is_swimming:
		surface = "water"

	if horiz_speed > 0.8 and (is_grounded or is_swimming):
		_step_accum += step_dist
		var stride: float = 2.7 if is_sprinting else 2.2
		if _step_accum >= stride:
			_step_accum -= stride
			if AudioManager != null:
				AudioManager.play_footstep(surface)

	if _swing_timer > 0.0:
		_swing_timer = maxf(0.0, _swing_timer - delta)

	if _avatar != null:
		var swing_norm: float = 1.0 - (_swing_timer / 0.34) if _swing_timer > 0.0 else 0.0
		_avatar.update_animation(
			delta,
			clampf(horiz_speed / move_speed, 0.0, 1.5),
			is_sprinting,
			is_grounded,
			is_swimming,
			swing_norm,
			surface
		)
