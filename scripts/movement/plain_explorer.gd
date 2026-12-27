class_name PlainExplorer
extends Node3D

## Controlador modular de movimentação pela planície (sem personagem 3D nem animações).
## Pronto para evoluir com física, relevo ou anexar modelos 3D no futuro.

@export var joystick: FloatingJoystick
@export var look_area: TouchLookArea
@export var camera_pivot: Node3D

@export_group("Câmera")
@export var eye_height: float = 1.75
@export var initial_pitch_deg: float = -8.0
@export var min_pitch_deg: float = -45.0
@export var max_pitch_deg: float = 28.0

@export_group("Movimentação")
@export_range(1.0, 20.0, 0.5) var move_speed: float = 6.5
@export_range(1.0, 30.0, 0.5) var acceleration: float = 12.0
@export_range(1.0, 30.0, 0.5) var deceleration: float = 14.0
@export_range(10.0, 100.0, 1.0) var plain_half_extent: float = 45.0

var _velocity: Vector3 = Vector3.ZERO
var _yaw_deg: float = 0.0
var _pitch_deg: float = -8.0


func _ready() -> void:
	_yaw_deg = rotation_degrees.y
	_pitch_deg = clampf(initial_pitch_deg, min_pitch_deg, max_pitch_deg)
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

	# Em Godot, -basis.z aponta para frente e basis.x aponta para direita.
	var forward: Vector3 = -global_transform.basis.z
	var right: Vector3 = global_transform.basis.x
	var desired_dir: Vector3 = forward * input_vec.y + right * input_vec.x
	desired_dir.y = 0.0

	if desired_dir.length_squared() > 1.0:
		desired_dir = desired_dir.normalized()

	var target_velocity: Vector3 = desired_dir * move_speed
	var smoothing: float = acceleration if desired_dir.length_squared() > 0.001 else deceleration
	_velocity = _velocity.lerp(target_velocity, 1.0 - exp(-smoothing * delta))

	var next_pos: Vector3 = position + _velocity * delta
	next_pos.x = clampf(next_pos.x, -plain_half_extent, plain_half_extent)
	next_pos.z = clampf(next_pos.z, -plain_half_extent, plain_half_extent)
	next_pos.y = 0.0
	position = next_pos
