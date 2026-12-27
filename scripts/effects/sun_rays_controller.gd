class_name SunRaysController
extends ColorRect

## Atualiza a posição projetada do sol na tela e permite configurar os raios de sol em tempo real.

@export var camera: Camera3D
@export var sun_light: DirectionalLight3D

var rays_enabled: bool = true
var ray_intensity: float = 0.85
var ray_length: float = 0.85
var ray_spread: float = 0.95
var ray_density: float = 1.0
var ray_color: Color = Color(1.0, 0.85, 0.52)

var _shader_mat: ShaderMaterial


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shader_mat = material as ShaderMaterial
	if _shader_mat == null:
		var shader := load("res://shaders/sun_rays.gdshader") as Shader
		_shader_mat = ShaderMaterial.new()
		_shader_mat.shader = shader
		material = _shader_mat
	_push_parameters()


func _process(_delta: float) -> void:
	if not rays_enabled or camera == null or sun_light == null or _shader_mat == null:
		visible = false
		return

	# Em Godot, DirectionalLight3D ilumina em -Z, logo +Z aponta na direção do sol no céu.
	var sun_dir: Vector3 = sun_light.global_transform.basis.z.normalized()
	var cam_forward: Vector3 = -camera.global_transform.basis.z.normalized()
	var facing: float = cam_forward.dot(sun_dir)

	if facing <= 0.02:
		visible = false
		return

	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	if viewport_size.x <= 1.0 or viewport_size.y <= 1.0:
		visible = false
		return

	var sun_world_point: Vector3 = camera.global_position + sun_dir * 120.0
	var screen_px: Vector2 = camera.unproject_position(sun_world_point)
	var sun_uv: Vector2 = screen_px / viewport_size

	# Suaviza a saída quando o sol sai muito da tela ou o jogador vira de costas.
	var angle_fade: float = smoothstep(0.05, 0.42, facing)
	var edge_dist: float = maxf(absf(sun_uv.x - 0.5), absf(sun_uv.y - 0.5))
	var edge_fade: float = 1.0 - smoothstep(0.68, 1.35, edge_dist)
	var visibility_factor: float = angle_fade * edge_fade

	visible = visibility_factor > 0.005
	if visible:
		_shader_mat.set_shader_parameter("sun_screen_pos", sun_uv)
		_shader_mat.set_shader_parameter("sun_visibility", visibility_factor)


func apply_ray_settings(
	enabled_val: bool,
	intensity_val: float,
	length_val: float,
	spread_val: float,
	density_val: float,
	color_val: Color
) -> void:
	rays_enabled = enabled_val
	ray_intensity = clampf(intensity_val, 0.0, 2.5)
	ray_length = clampf(length_val, 0.2, 1.6)
	ray_spread = clampf(spread_val, 0.2, 1.6)
	ray_density = clampf(density_val, 0.2, 2.5)
	ray_color = color_val
	_push_parameters()


func _push_parameters() -> void:
	if _shader_mat == null:
		return
	_shader_mat.set_shader_parameter("ray_intensity", ray_intensity)
	_shader_mat.set_shader_parameter("ray_length", ray_length)
	_shader_mat.set_shader_parameter("ray_spread", ray_spread)
	_shader_mat.set_shader_parameter("ray_density", ray_density)
	_shader_mat.set_shader_parameter("ray_color", Vector3(ray_color.r, ray_color.g, ray_color.b))
	visible = rays_enabled
