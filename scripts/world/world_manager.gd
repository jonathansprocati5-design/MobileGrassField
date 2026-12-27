class_name WorldManager
extends Node3D

## Gerencia streaming infinito de chunks ao redor do jogador por seed (estilo Minecraft),
## frustum culling (6 planos da câmera), LOD de grama e física compartilhada de vento.

signal world_regenerated(seed_text: String, seed_int: int, spawn_pos: Vector3)

@export var plain_material: ShaderMaterial
@export var water_material: ShaderMaterial
@export var grass_material: ShaderMaterial
@export var tree_material: ShaderMaterial
@export var rock_material: Material

@export var explorer_node: Node3D
@export var camera: Camera3D
@export var world_environment: WorldEnvironment

@export var initial_seed: String = "2026"
@export_range(2, 5, 1) var chunk_render_radius: int = 3
@export_range(200, 1400, 50) var grass_tufts_per_chunk: int = 1050
@export_range(18.0, 90.0, 2.0) var max_grass_distance: float = 46.0

var visible_chunk_count: int = 0
var loaded_chunk_count: int = 0
var current_seed_text: String = "2026"
var current_seed_int: int = 2026

var _generator: WorldGenerator
var _meshes: WorldMeshes
var _materials: Dictionary = {}
var _loaded_chunks: Dictionary = {}
var _build_queue: Array[Vector2i] = []
var _last_center_chunk := Vector2i(999999, 999999)
var _spawn_xz := Vector2.ZERO

var _grass_density_scale: float = 1.0
var _physics_mode: int = 2
var _physics_rate_hz: float = 0.0
var _wind_strength: float = 0.22
var _wind_speed: float = 1.9
var _interaction_strength: float = 0.80
var _elapsed_time: float = 0.0
var _stepped_sim_time: float = 0.0
var _step_accumulator: float = 0.0


func _ready() -> void:
	_generator = WorldGenerator.new()
	_meshes = WorldMeshes.new()
	_ensure_materials()
	set_seed_and_rebuild(initial_seed)


func _ensure_materials() -> void:
	if plain_material == null:
		plain_material = ShaderMaterial.new()
		plain_material.shader = load("res://shaders/stylized_plain.gdshader") as Shader
	if water_material == null:
		water_material = ShaderMaterial.new()
		water_material.shader = load("res://shaders/stylized_water.gdshader") as Shader
	if grass_material == null:
		grass_material = ShaderMaterial.new()
		grass_material.shader = load("res://shaders/stylized_grass.gdshader") as Shader
	if tree_material == null:
		tree_material = ShaderMaterial.new()
		tree_material.shader = load("res://shaders/stylized_tree.gdshader") as Shader
	if rock_material == null:
		var rm := StandardMaterial3D.new()
		rm.vertex_color_use_as_albedo = true
		rm.roughness = 0.94
		rm.metallic = 0.0
		rock_material = rm

	_materials = {
		"plain": plain_material,
		"water": water_material,
		"grass": grass_material,
		"tree": tree_material,
		"rock": rock_material
	}


func set_seed_and_rebuild(raw_seed: String) -> Vector3:
	for key in _loaded_chunks.keys():
		var chunk_node: WorldChunk = _loaded_chunks[key]
		if is_instance_valid(chunk_node):
			chunk_node.queue_free()
	_loaded_chunks.clear()
	_build_queue.clear()
	loaded_chunk_count = 0
	visible_chunk_count = 0

	_generator.configure(raw_seed)
	current_seed_text = _generator.seed_text
	current_seed_int = _generator.world_seed

	var spawn_pos: Vector3 = _generator.find_safe_spawn(0.0, 0.0)
	_spawn_xz = Vector2(spawn_pos.x, spawn_pos.z)
	var center_chunk: Vector2i = _world_to_chunk(spawn_pos.x, spawn_pos.z)
	_last_center_chunk = center_chunk

	# Constrói imediatamente a área 3x3 ao redor do spawn para o jogador nunca nascer no vazio.
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			_create_chunk_sync(Vector2i(center_chunk.x + dx, center_chunk.y + dz))

	_refresh_chunk_window(center_chunk)
	_update_fog_and_camera()
	apply_physics_settings(_physics_mode, _physics_rate_hz, _wind_strength, _wind_speed, _interaction_strength)

	if explorer_node != null:
		if explorer_node.has_method("teleport_to"):
			explorer_node.call("teleport_to", spawn_pos)
		else:
			explorer_node.position = spawn_pos

	world_regenerated.emit(current_seed_text, current_seed_int, spawn_pos)
	return spawn_pos


func _process(delta: float) -> void:
	var focus_pos: Vector3 = _get_focus_position()
	var center_chunk: Vector2i = _world_to_chunk(focus_pos.x, focus_pos.z)

	if center_chunk != _last_center_chunk:
		_last_center_chunk = center_chunk
		_refresh_chunk_window(center_chunk)

	# Streaming suave: constrói no máximo 1 chunk por frame (o mais próximo da câmera).
	if not _build_queue.is_empty():
		var next_coord: Vector2i = _build_queue.pop_front()
		if not _loaded_chunks.has(next_coord):
			_create_chunk_sync(next_coord)

	_update_culling_and_lod()
	_update_physics_uniforms(delta)


func _refresh_chunk_window(center: Vector2i) -> void:
	var unload_dist: float = float(chunk_render_radius) + 1.25
	var to_remove: Array[Vector2i] = []

	for coord in _loaded_chunks.keys():
		var dx: float = float(coord.x - center.x)
		var dz: float = float(coord.y - center.y)
		if sqrt(dx * dx + dz * dz) > unload_dist:
			to_remove.append(coord)

	for coord in to_remove:
		var chunk: WorldChunk = _loaded_chunks[coord]
		_loaded_chunks.erase(coord)
		if is_instance_valid(chunk):
			chunk.queue_free()

	_build_queue.clear()
	var r: int = chunk_render_radius
	var r_sq: float = (float(r) + 0.5) * (float(r) + 0.5)
	var candidates: Array[Dictionary] = []

	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var d_sq: float = float(dx * dx + dz * dz)
			if d_sq > r_sq:
				continue
			var coord := Vector2i(center.x + dx, center.y + dz)
			if _loaded_chunks.has(coord):
				continue
			candidates.append({ "coord": coord, "dist_sq": d_sq })

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["dist_sq"] < b["dist_sq"])
	for item in candidates:
		_build_queue.append(item["coord"])

	loaded_chunk_count = _loaded_chunks.size()


func _create_chunk_sync(coord: Vector2i) -> void:
	var chunk := WorldChunk.new()
	add_child(chunk)
	chunk.build(coord, _generator, _meshes, _materials, _spawn_xz, grass_tufts_per_chunk)
	_loaded_chunks[coord] = chunk
	loaded_chunk_count = _loaded_chunks.size()


func _update_culling_and_lod() -> void:
	var active_cam: Camera3D = camera if camera != null else get_viewport().get_camera_3d()
	if active_cam == null:
		return

	var cam_pos: Vector3 = active_cam.global_position
	var frustum: Array[Plane] = active_cam.get_frustum()
	var vis_count: int = 0

	for coord in _loaded_chunks.keys():
		var chunk: WorldChunk = _loaded_chunks[coord]
		if not is_instance_valid(chunk):
			continue

		var in_frustum: bool = true
		var center: Vector3 = chunk.bounding_center
		var radius: float = chunk.bounding_radius
		for p in frustum:
			if p.distance_to(center) > radius:
				in_frustum = false
				break

		chunk.visible = in_frustum
		if not in_frustum:
			continue

		vis_count += 1
		var dx: float = center.x - cam_pos.x
		var dz: float = center.z - cam_pos.z
		chunk.update_grass_lod(sqrt(dx * dx + dz * dz), _grass_density_scale, max_grass_distance)

	visible_chunk_count = vis_count
	loaded_chunk_count = _loaded_chunks.size()


func _update_physics_uniforms(delta: float) -> void:
	if _physics_mode > 0:
		_elapsed_time += delta
		if _physics_rate_hz <= 0.0:
			_stepped_sim_time = _elapsed_time
			_push_sim_time(_stepped_sim_time)
		else:
			var step_interval: float = 1.0 / _physics_rate_hz
			_step_accumulator += delta
			if _step_accumulator >= step_interval:
				var steps: int = int(_step_accumulator / step_interval)
				_step_accumulator -= float(steps) * step_interval
				_stepped_sim_time = _elapsed_time
				_push_sim_time(_stepped_sim_time)

	if _physics_mode >= 2 and explorer_node != null and grass_material != null:
		grass_material.set_shader_parameter("player_position", explorer_node.global_position)


func _push_sim_time(t: float) -> void:
	if grass_material != null:
		grass_material.set_shader_parameter("sim_time", t)
	if tree_material != null:
		tree_material.set_shader_parameter("sim_time", t)


func _update_fog_and_camera() -> void:
	var max_world_dist: float = float(chunk_render_radius) * WorldGenerator.CHUNK_SIZE
	if world_environment != null and world_environment.environment != null:
		var env: Environment = world_environment.environment
		env.fog_depth_begin = maxf(max_world_dist * 0.56, 30.0)
		env.fog_depth_end = maxf(max_world_dist + 18.0, 74.0)
	if camera != null:
		camera.far = maxf(max_world_dist + 36.0, 108.0)


func _get_focus_position() -> Vector3:
	if explorer_node != null:
		return explorer_node.global_position
	if camera != null:
		return camera.global_position
	return Vector3.ZERO


func _world_to_chunk(x: float, z: float) -> Vector2i:
	return Vector2i(
		int(floor(x / WorldGenerator.CHUNK_SIZE)),
		int(floor(z / WorldGenerator.CHUNK_SIZE))
	)


func get_height_at(x: float, z: float) -> float:
	if _generator == null:
		return 0.0
	return _generator.get_height(x, z)


func get_water_level() -> float:
	return WorldGenerator.WATER_LEVEL


func get_biome_name_at(x: float, z: float) -> String:
	if _generator == null:
		return ""
	return WorldGenerator.get_biome_name(_generator.get_dominant_biome(x, z))


func resolve_tree_collisions(pos_xz: Vector2, player_radius: float) -> Vector2:
	var center: Vector2i = _world_to_chunk(pos_xz.x, pos_xz.y)
	var out_pos: Vector2 = pos_xz

	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var coord := Vector2i(center.x + dx, center.y + dz)
			if not _loaded_chunks.has(coord):
				continue
			var chunk: WorldChunk = _loaded_chunks[coord]
			if not is_instance_valid(chunk):
				continue
			var cols: PackedVector3Array = chunk.tree_colliders
			for i in range(cols.size()):
				var entry: Vector3 = cols[i]
				var tree_xz := Vector2(entry.x, entry.y)
				var min_dist: float = entry.z + player_radius
				var diff: Vector2 = out_pos - tree_xz
				var dist_sq: float = diff.length_squared()
				if dist_sq < min_dist * min_dist and dist_sq > 0.00001:
					var dist: float = sqrt(dist_sq)
					out_pos = tree_xz + (diff / dist) * min_dist

	return out_pos


func set_chunk_render_radius(radius: int) -> void:
	var clamped: int = clampi(radius, 2, 5)
	if clamped == chunk_render_radius:
		return
	chunk_render_radius = clamped
	_update_fog_and_camera()
	var focus: Vector3 = _get_focus_position()
	_refresh_chunk_window(_world_to_chunk(focus.x, focus.z))


func set_grass_density_scale(scale_value: float) -> void:
	_grass_density_scale = clampf(scale_value, 0.2, 1.0)


func set_grass_render_distance(distance_m: float) -> void:
	max_grass_distance = clampf(distance_m, 18.0, 90.0)


func apply_physics_settings(
	mode: int,
	rate_hz: float,
	wind_strength_val: float,
	wind_speed_val: float,
	interaction_val: float
) -> void:
	_physics_mode = clampi(mode, 0, 2)
	_physics_rate_hz = maxf(rate_hz, 0.0)
	_wind_strength = wind_strength_val
	_wind_speed = wind_speed_val
	_interaction_strength = interaction_val
	_step_accumulator = 0.0

	if grass_material != null:
		grass_material.set_shader_parameter("physics_mode", _physics_mode)
		grass_material.set_shader_parameter("wind_strength", _wind_strength)
		grass_material.set_shader_parameter("wind_speed", _wind_speed)
		grass_material.set_shader_parameter("interaction_strength", _interaction_strength)

	if tree_material != null:
		tree_material.set_shader_parameter("physics_mode", _physics_mode)
		tree_material.set_shader_parameter("wind_strength", _wind_strength)
		tree_material.set_shader_parameter("wind_speed", _wind_speed)
