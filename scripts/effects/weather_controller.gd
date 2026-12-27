class_name WeatherController
extends Node3D

## Clima dinâmico adaptado ao bioma atual: chuva (planície/floresta/pântano/cerejeira),
## neve (taiga/montanhas nevadas) e poeira (deserto/savana).

enum WeatherState { CLEAR, CLOUDY, PRECIPITATION }

@export var world_manager: WorldManager
@export var world_environment: WorldEnvironment
@export var day_night: DayNightController
@export var explorer_node: Node3D

var weather_enabled: bool = true
var weather_override: int = 0 # 0=Auto, 1=Limpo, 2=Nublado, 3=Chuva/Neve
var current_state: int = WeatherState.CLEAR

var _state_timer: float = 95.0
var _cloud_cov: float = 0.46
var _cloud_dark: float = 0.0
var _wind_mult: float = 1.0
var _sky_mat: ShaderMaterial

var _particles: CPUParticles3D
var _part_mesh: BoxMesh
var _part_mat: StandardMaterial3D


func _ready() -> void:
	if world_environment != null and world_environment.environment != null and world_environment.environment.sky != null:
		_sky_mat = world_environment.environment.sky.sky_material as ShaderMaterial

	if GameState != null:
		weather_enabled = bool(GameState.settings.get("weather_enabled", true))
		weather_override = int(GameState.settings.get("weather_override", 0))

	_build_particles()


func _build_particles() -> void:
	_particles = CPUParticles3D.new()
	_particles.name = "WeatherParticles"
	_particles.amount = 110
	_particles.lifetime = 1.6
	_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_particles.emission_box_extents = Vector3(18.0, 2.0, 18.0)
	_particles.direction = Vector3(0.15, -1.0, 0.08)
	_particles.spread = 8.0
	_particles.initial_velocity_min = 9.0
	_particles.initial_velocity_max = 12.0
	_particles.gravity = Vector3(0.0, -4.0, 0.0)
	_particles.emitting = false

	_part_mesh = BoxMesh.new()
	_part_mesh.size = Vector3(0.04, 0.55, 0.04)
	_part_mat = StandardMaterial3D.new()
	_part_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_part_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_part_mat.albedo_color = Color(0.75, 0.88, 1.0, 0.55)
	_part_mesh.material = _part_mat
	_particles.mesh = _part_mesh
	add_child(_particles)


func apply_weather_settings(enabled: bool, override_mode: int) -> void:
	weather_enabled = enabled
	weather_override = clampi(override_mode, 0, 3)


func get_weather_label() -> String:
	match current_state:
		WeatherState.CLOUDY:
			return "Nublado"
		WeatherState.PRECIPITATION:
			var b: int = _get_biome()
			if b == WorldGenerator.Biome.SNOWY or b == WorldGenerator.Biome.TAIGA:
				return "Nevando"
			if b == WorldGenerator.Biome.DESERT or b == WorldGenerator.Biome.SAVANNA:
				return "Poeira"
			return "Chuvoso"
		_:
			return "Limpo"


func is_precipitating() -> bool:
	return current_state == WeatherState.PRECIPITATION


func _get_biome() -> int:
	if world_manager != null and explorer_node != null:
		return world_manager.get_biome_at(explorer_node.global_position.x, explorer_node.global_position.z)
	return WorldGenerator.Biome.PLAINS


func _process(delta: float) -> void:
	if explorer_node != null:
		global_position = explorer_node.global_position + Vector3(0.0, 12.0, 0.0)

	if weather_override > 0:
		current_state = weather_override - 1
	elif not weather_enabled:
		current_state = WeatherState.CLEAR
	else:
		_state_timer -= delta
		if _state_timer <= 0.0:
			_pick_next_weather()

	var target_cov: float = 0.44
	var target_dark: float = 0.0
	var target_wind: float = 1.0
	match current_state:
		WeatherState.CLOUDY:
			target_cov = 0.68
			target_dark = 0.38
			target_wind = 1.25
		WeatherState.PRECIPITATION:
			target_cov = 0.86
			target_dark = 0.72
			target_wind = 1.75

	var k: float = 1.0 - exp(-0.8 * delta)
	_cloud_cov = lerpf(_cloud_cov, target_cov, k)
	_cloud_dark = lerpf(_cloud_dark, target_dark, k)
	_wind_mult = lerpf(_wind_mult, target_wind, k)

	if _sky_mat != null:
		_sky_mat.set_shader_parameter("cloud_coverage", _cloud_cov)
		_sky_mat.set_shader_parameter("cloud_darkness", _cloud_dark)
	if day_night != null:
		day_night.set_weather_dim(_cloud_dark * 0.65)
	if world_manager != null:
		world_manager.set_wind_multiplier(_wind_mult)

	var want_fx: bool = (current_state == WeatherState.PRECIPITATION)
	if _particles.emitting != want_fx:
		_particles.emitting = want_fx

	if want_fx:
		var b: int = _get_biome()
		if b == WorldGenerator.Biome.SNOWY or b == WorldGenerator.Biome.TAIGA:
			_part_mesh.size = Vector3(0.14, 0.14, 0.14)
			_part_mat.albedo_color = Color(0.95, 0.98, 1.0, 0.85)
			_particles.initial_velocity_min = 2.0
			_particles.initial_velocity_max = 3.6
			_particles.gravity = Vector3(0.8, -0.5, 0.3)
		elif b == WorldGenerator.Biome.DESERT or b == WorldGenerator.Biome.SAVANNA:
			_part_mesh.size = Vector3(0.16, 0.08, 0.16)
			_part_mat.albedo_color = Color(0.88, 0.72, 0.44, 0.48)
			_particles.initial_velocity_min = 4.0
			_particles.initial_velocity_max = 7.5
			_particles.direction = Vector3(1.0, -0.25, 0.35)
			_particles.gravity = Vector3(0.0, -0.8, 0.0)
		else:
			_part_mesh.size = Vector3(0.04, 0.62, 0.04)
			_part_mat.albedo_color = Color(0.76, 0.88, 1.0, 0.56)
			_particles.initial_velocity_min = 12.0
			_particles.initial_velocity_max = 16.0
			_particles.direction = Vector3(0.14, -1.0, 0.06)
			_particles.gravity = Vector3(0.0, -6.0, 0.0)

	if AudioManager != null and world_manager != null and explorer_node != null:
		var h: float = world_manager.get_height_at(explorer_node.global_position.x, explorer_node.global_position.z)
		var water_prox: float = clampf(1.0 - (h - world_manager.get_water_level()) / 4.5, 0.0, 1.0)
		var is_night: bool = day_night.get_night_factor() > 0.55 if day_night != null else false
		AudioManager.set_environment_state(_get_biome(), water_prox, (_wind_mult - 0.8), want_fx and _get_biome() != WorldGenerator.Biome.DESERT, is_night)


func _pick_next_weather() -> void:
	var r: float = randf()
	if r < 0.54:
		current_state = WeatherState.CLEAR
		_state_timer = randf_range(90.0, 150.0)
	elif r < 0.78:
		current_state = WeatherState.CLOUDY
		_state_timer = randf_range(45.0, 80.0)
	else:
		current_state = WeatherState.PRECIPITATION
		_state_timer = randf_range(40.0, 75.0)
