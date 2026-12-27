class_name DayNightController
extends Node

## Controla o ciclo dia/noite dinâmico, sincronizando SunLight, lua/estrelas no céu,
## neblina, luz ambiente, shaders de grama/água, raios de sol e luzes das estruturas.

@export var sun_light: DirectionalLight3D
@export var world_environment: WorldEnvironment
@export var world_manager: WorldManager
@export var sun_rays: SunRaysController

@export_range(0.0, 1.0, 0.001) var time_of_day: float = 0.29 # 0.25=06h, 0.50=12h, 0.75=18h, 0.0=00h
@export var cycle_enabled: bool = true
@export_range(0.0, 10.0, 0.1) var cycle_speed: float = 1.0 # 1.0 = ~8 min/dia completo

var _night_factor: float = 0.0
var _weather_dim: float = 0.0
var _sky_mat: ShaderMaterial
var _update_accum: float = 0.0


func _ready() -> void:
	if world_environment != null and world_environment.environment != null and world_environment.environment.sky != null:
		_sky_mat = world_environment.environment.sky.sky_material as ShaderMaterial
	if GameState != null:
		cycle_enabled = bool(GameState.settings.get("day_cycle_enabled", true))
		cycle_speed = float(GameState.settings.get("day_cycle_speed", 1.0))
	_apply_lighting()


func set_weather_dim(dim: float) -> void:
	_weather_dim = clampf(dim, 0.0, 0.65)


func set_time_of_day(t: float) -> void:
	time_of_day = fposmod(t, 1.0)
	_apply_lighting()


func apply_cycle_settings(enabled: bool, speed_val: float) -> void:
	cycle_enabled = enabled
	cycle_speed = clampf(speed_val, 0.0, 10.0)


func get_night_factor() -> float:
	return _night_factor


func get_formatted_time() -> String:
	var total_mins: int = int(floor(fposmod(time_of_day, 1.0) * 1440.0))
	var hh: int = total_mins / 60
	var mm: int = total_mins % 60
	return "%02d:%02d" % [hh, mm]


func get_day_phase_icon() -> String:
	if time_of_day < 0.22 or time_of_day >= 0.80:
		return "🌙"
	if time_of_day < 0.30 or time_of_day >= 0.70:
		return "🌅"
	return "☀"


func _process(delta: float) -> void:
	if cycle_enabled and cycle_speed > 0.001:
		# 1.0 = ciclo completo em 480s (8 minutos reais).
		time_of_day = fposmod(time_of_day + (delta * cycle_speed) / 480.0, 1.0)

	_update_accum += delta
	if _update_accum >= 0.08:
		_update_accum = 0.0
		_apply_lighting()


func _apply_lighting() -> void:
	var angle: float = (time_of_day - 0.25) * TAU
	var sun_dir := Vector3(cos(angle) * 0.78, sin(angle), -0.46).normalized()
	var moon_dir: Vector3 = -sun_dir
	var sun_elev: float = sun_dir.y

	var day_t: float = smoothstep(-0.10, 0.24, sun_elev)
	var sunset_t: float = 1.0 - clampf(absf(sun_elev - 0.06) / 0.28, 0.0, 1.0)
	_night_factor = 1.0 - day_t

	if sun_light != null:
		var light_dir: Vector3 = sun_dir if sun_elev > -0.05 else moon_dir
		if absf(light_dir.dot(Vector3.UP)) > 0.98:
			light_dir = Vector3(0.2, 0.95, -0.22).normalized()
		sun_light.look_at_from_position(Vector3(0.0, 14.0, 0.0) + light_dir * 20.0, Vector3(0.0, 14.0, 0.0), Vector3.UP)

		var noon_col := Color(1.0, 0.95, 0.84)
		var sunset_col := Color(1.0, 0.58, 0.30)
		var moon_col := Color(0.50, 0.64, 0.88)
		var lcol: Color = noon_col.lerp(sunset_col, sunset_t * 0.85)
		lcol = moon_col.lerp(lcol, day_t)
		sun_light.light_color = lcol

		var base_energy: float = lerpf(0.28, 1.32, day_t) * (1.0 - _weather_dim * 0.52)
		sun_light.light_energy = base_energy

	var env: Environment = world_environment.environment if world_environment != null else null
	if env != null:
		var amb_day := Color(0.56, 0.72, 0.86)
		var amb_sunset := Color(0.68, 0.52, 0.48)
		var amb_night := Color(0.14, 0.19, 0.32)
		var amb_col: Color = amb_night.lerp(amb_day.lerp(amb_sunset, sunset_t * 0.6), day_t)
		env.ambient_light_color = amb_col
		env.ambient_light_energy = lerpf(0.36, 0.66, day_t) * (1.0 - _weather_dim * 0.25)

		var fog_day := Color(0.64, 0.81, 0.94)
		var fog_sunset := Color(0.86, 0.60, 0.44)
		var fog_night := Color(0.06, 0.10, 0.18)
		var fog_storm := Color(0.42, 0.48, 0.56)
		var fc: Color = fog_night.lerp(fog_day.lerp(fog_sunset, sunset_t * 0.72), day_t)
		env.fog_light_color = fc.lerp(fog_storm, _weather_dim * 0.7)

	if _sky_mat != null:
		var top_day := Color(0.11, 0.40, 0.82)
		var mid_day := Color(0.32, 0.64, 0.92)
		var hor_day := Color(0.68, 0.84, 0.95)
		var top_night := Color(0.02, 0.04, 0.12)
		var mid_night := Color(0.05, 0.09, 0.20)
		var hor_night := Color(0.10, 0.14, 0.26)
		var hor_sunset := Color(0.95, 0.58, 0.36)

		var top_c: Color = top_night.lerp(top_day, day_t).lerp(Color(0.28, 0.34, 0.42), _weather_dim * 0.7)
		var mid_c: Color = mid_night.lerp(mid_day, day_t).lerp(Color(0.36, 0.42, 0.50), _weather_dim * 0.7)
		var hor_c: Color = hor_night.lerp(hor_day.lerp(hor_sunset, sunset_t * 0.78), day_t).lerp(Color(0.44, 0.50, 0.56), _weather_dim * 0.7)

		_sky_mat.set_shader_parameter("sky_top_color", top_c)
		_sky_mat.set_shader_parameter("sky_mid_color", mid_c)
		_sky_mat.set_shader_parameter("sky_horizon_color", hor_c)
		_sky_mat.set_shader_parameter("moon_direction", moon_dir)
		_sky_mat.set_shader_parameter("star_intensity", clampf(_night_factor * 1.15 - _weather_dim * 0.8, 0.0, 1.2))
		_sky_mat.set_shader_parameter("sun_glow_strength", lerpf(0.0, 0.85 + sunset_t * 0.35, day_t) * (1.0 - _weather_dim * 0.7))

	if world_manager != null:
		world_manager.set_night_factor(_night_factor)
		if world_manager.grass_material != null:
			world_manager.grass_material.set_shader_parameter("sun_direction", sun_dir)
			var g_sun := Color(1.0, 0.92, 0.74).lerp(Color(1.0, 0.62, 0.36), sunset_t * 0.7).lerp(Color(0.35, 0.46, 0.70), _night_factor)
			var g_amb := Color(0.42, 0.56, 0.62).lerp(Color(0.14, 0.20, 0.32), _night_factor)
			world_manager.grass_material.set_shader_parameter("sun_tint", g_sun * (1.0 - _weather_dim * 0.35))
			world_manager.grass_material.set_shader_parameter("ambient_tint", g_amb)
		if world_manager.water_material != null:
			world_manager.water_material.set_shader_parameter("sun_direction", sun_dir)
			var w_sky := Color(0.55, 0.78, 0.96).lerp(Color(0.84, 0.56, 0.42), sunset_t * 0.65).lerp(Color(0.09, 0.14, 0.26), _night_factor)
			world_manager.water_material.set_shader_parameter("sky_reflect_color", w_sky)
			world_manager.water_material.set_shader_parameter("sun_glint_color", Color(1.0, 0.92, 0.72).lerp(Color(0.62, 0.74, 0.95), _night_factor))

	if sun_rays != null:
		var ray_factor: float = day_t * (1.0 - _weather_dim * 0.85)
		var ray_tint: Color = Color(1.0, 0.85, 0.52).lerp(Color(1.0, 0.56, 0.30), sunset_t * 0.75)
		sun_rays.set_day_factor(ray_factor, ray_tint, sunset_t > 0.22)
