class_name PlainExplorer
extends Node3D

## Controlador modular de exploração infinita (sem personagem 3D nem animações).
## Acompanha o relevo gerado pelo WorldManager, desvia de troncos e permite atravessar rios/lagos nadando.

@export var world_manager: WorldManager
@export var joystick: FloatingJoystick
@export var look_area: TouchLookArea
@export var camera_pivot: Node3D

@export_group("Câmera")
@export var eye_height: float = 1.95
@export var initial_pitch_deg: float = -6.0
@export var min_pitch_deg: float = -55.0
@export var max_pitch_deg: float = 55.0

@export_group("Movimentação")
@export_range(1.0, 24.0, 0.5) var move_speed: float = 7.5
@export_range(1.0, 30.0, 0.5) var acceleration: float = 12.0
@export_range(1.0, 30.0, 0.5) var deceleration: float = 14.0
@export_range(0.2, 1.0, 0.05) var player_radius: float = 0.48

var _velocity: Vector3 = Vector3.ZERO
var _yaw_deg: float = 0.0
var _pitch_deg: float = -6.0


func _ready() -> void:
	_yaw_deg = rotation_degrees.y
	_pitch_deg = clampf(initial_pitch_deg, min_pitch_deg, max_pitch_deg)
	if world_manager != null:
		var start_h: float = maxf(
			world_manager.get_height_at(position.x, position.z),
			world_manager.get_water_level() - 0.45
		)
		position.y = start_h
	_apply_camera_orientation()


func teleport_to(pos: Vector3) -> void:
	_velocity = Vector3.ZERO
	position = pos
	_apply_camera_orientation()


func _process(delta: float) -> void:
	_update_look()
	_update_movement(delta)


func _update_look() -> void:
	if look_area == null:
		return

	var look_delta: Vector2 = look_area.consume_look_delta()
	if look_delta.length_squared() <= 0.00001:
		return

	_yaw_deg -= look_delta.x
	_pitch_deg = clampf(_pitch_deg - look_delta.y, min_pitch_deg, max_pitch_deg)
	_apply_camera_orientation()


func _apply_camera_orientation() -> void:
	rotation_degrees = Vector3(0.0, _yaw_deg, 0.0)
	if camera_pivot != null:
		camera_pivot.position = Vector3(0.0, eye_height, 0.0)
		camera_pivot.rotation_degrees = Vector3(_pitch_deg, 0.0, 0.0)


func _update_movement(delta: float) -> void:
	var input_vec: Vector2 = joystick.get_move_vector() if joystick != null else Vector2.ZERO

	var forward: Vector3 = -global_transform.basis.z
	var right: Vector3 = global_transform.basis.x
	var desired_dir: Vector3 = forward * input_vec.y + right * input_vec.x
	desired_dir.y = 0.0

	if desired_dir.length_squared() > 1.0:
		desired_dir = desired_dir.normalized()

	var speed_mult: float = 1.0
	var water_level: float = world_manager.get_water_level() if world_manager != null else 0.0
	var current_ground: float = world_manager.get_height_at(position.x, position.z) if world_manager != null else 0.0
	if current_ground < water_level - 0.35:
		speed_mult = 0.68

	var target_velocity: Vector3 = desired_dir * (move_speed * speed_mult)
	var smoothing: float = acceleration if desired_dir.length_squared() > 0.001 else deceleration
	_velocity = _velocity.lerp(target_velocity, 1.0 - exp(-smoothing * delta))

	var next_xz := Vector2(position.x + _velocity.x * delta, position.z + _velocity.z * delta)
	if world_manager != null:
		next_xz = world_manager.resolve_tree_collisions(next_xz, player_radius)

	var next_ground: float = world_manager.get_height_at(next_xz.x, next_xz.y) if world_manager != null else 0.0
	# Em rios/lagos fundos, flutua com a câmera acima d'água para explorar outros biomas livremente.
	var target_y: float = maxf(next_ground, water_level - 0.45)
	var smoothed_y: float = lerpf(position.y, target_y, 1.0 - exp(-14.0 * delta))

	position = Vector3(next_xz.x, smoothed_y, next_xz.y)
