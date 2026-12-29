class_name WorldManager
extends Node3D

## Gerencia streaming infinito de chunks com WorkerThreadPool (até 8 chunks de raio!),
## Floating Origin, texturas dinâmicas via TextureLibrary, 3 níveis de polígonos,
## frustum culling, LODs, colisões, pontes, coleta e copas para folhas caindo.

signal world_regenerated(seed_text: String, seed_int: int, spawn_pos_local: Vector3)
signal origin_shifted(shift_delta: Vector3)
signal chunk_loaded(chunk_node: WorldChunk)
signal chunk_unloaded(coord: Vector2i)
signal polygon_quality_changed(tier: int)

const FLOATING_ORIGIN_THRESHOLD: float = 1600.0
const MAX_PARALLEL_TASKS: int = 3

@export var plain_material: ShaderMaterial
@export var water_material: ShaderMaterial
@export var grass_material: ShaderMaterial
@export var tree_material: ShaderMaterial
@export var flora_material: ShaderMaterial
@export var rock_material: Material

@export var explorer_node: Node3D
@export var camera: Camera3D
@export var world_environment: WorldEnvironment

@export var initial_seed: String = "2026"
@export_range(2, 8, 1) var chunk_render_radius: int = 4
@export_range(200, 1400, 50) var grass_tufts_per_chunk: int = 1050
@export_range(18.0, 90.0, 2.0) var max_grass_distance: float = 46.0
@export var is_menu_preview: bool = false

var visible_chunk_count: int = 0
var loaded_chunk_count: int = 0
var current_seed_text: String = "2026"
var current_seed_int: int = 2026
var world_origin_offset: Vector3 = Vector3.ZERO

var _generator: WorldGenerator
var _meshes: WorldMeshes
var _struct_meshes: StructureMeshes
var _materials: Dictionary = {}
var _loaded_chunks: Dictionary = {}
var _build_queue: Array[Vector2i] = []
var _last_center_chunk := Vector2i(999999, 999999)
var _spawn_xz := Vector2.ZERO

var _mutex := Mutex.new()
var _active_tasks: Array[int] = []
var _in_flight_coords: Dictionary = {}
var _completed_data: Array[Dictionary] = []
var _generation_id: int = 0

var _player_colliders: Array[Dictionary] = []
var _player_bridges: Array[Dictionary] = []
var _excavations: Array = []

var ore_material: StandardMaterial3D
var crystal_material: StandardMaterial3D

var _polygon_quality: int = 1
var _grass_density_scale: float = 0.90
var _shadows_enabled: bool = true
var _physics_mode: int = 2
var _physics_rate_hz: float = 0.0
var _wind_strength: float = 0.22
var _wind_multiplier: float = 1.0
var _wind_speed: float = 1.9
var _interaction_strength: float = 0.80
var _elapsed_time: float = 0.0
var _water_time: float = 0.0
var _water_wave_speed: float = 1.0
var _stepped_sim_time: float = 0.0
var _step_accumulator: float = 0.0
var _night_factor: float = 0.0


func _ready() -> void:
	if GameState != null:
		_polygon_quality = clampi(int(GameState.settings.get("polygon_quality", 1)), 0, 2)

	_generator = WorldGenerator.new()
	_meshes = WorldMeshes.new(_polygon_quality)
	_struct_meshes = StructureMeshes.new()
	_ensure_materials()
	_apply_textures_to_materials()

	if TextureLibrary != null:
		TextureLibrary.textures_updated.connect(_on_textures_updated)

	var boot_seed: String = initial_seed
	var boot_pos: Variant = null
	if not is_menu_preview and GameState != null:
		var w: Dictionary = GameState.ensure_active_world()
		boot_seed = str(w.get("seed_text", initial_seed))
		if bool(w.get("has_saved_pos", false)):
			var p_arr: Array = w.get("player_pos", [])
			if p_arr.size() >= 3:
				boot_pos = Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2]))
	set_seed_and_rebuild(boot_seed, not is_menu_preview, boot_pos)


func _exit_tree() -> void:
	_wait_all_tasks()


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
	if flora_material == null:
		flora_material = ShaderMaterial.new()
		flora_material.shader = load("res://shaders/stylized_flora.gdshader") as Shader
	if rock_material == null or not (rock_material is StandardMaterial3D):
		var rm := StandardMaterial3D.new()
		rm.vertex_color_use_as_albedo = true
		rm.roughness = 0.94
		rm.metallic = 0.0
		rock_material = rm
	if ore_material == null:
		ore_material = StandardMaterial3D.new()
		ore_material.vertex_color_use_as_albedo = true
		ore_material.roughness = 0.68
		ore_material.metallic = 0.28
	if crystal_material == null:
		crystal_material = StandardMaterial3D.new()
		crystal_material.vertex_color_use_as_albedo = true
		crystal_material.emission_enabled = true
		crystal_material.emission = Color(0.28, 0.86, 1.0)
		crystal_material.emission_energy_multiplier = 0.95
		crystal_material.roughness = 0.22
		crystal_material.metallic = 0.14

	_materials = {
		"plain": plain_material,
		"water": water_material,
		"grass": grass_material,
		"tree": tree_material,
		"flora": flora_material,
		"rock": rock_material,
		"ore": ore_material,
		"crystal": crystal_material,
	}


func _on_textures_updated(_tier: int) -> void:
	_apply_textures_to_materials()


func _apply_textures_to_materials() -> void:
	if TextureLibrary == null:
		return
	var q: int = TextureLibrary.get_quality()

	if plain_material != null:
		plain_material.set_shader_parameter("tex_grass", TextureLibrary.get_tex("terrain_grass"))
		plain_material.set_shader_parameter("tex_sand", TextureLibrary.get_tex("terrain_sand"))
		plain_material.set_shader_parameter("tex_rock", TextureLibrary.get_tex("terrain_rock"))
		plain_material.set_shader_parameter("tex_snow", TextureLibrary.get_tex("terrain_snow"))
		plain_material.set_shader_parameter("texture_quality_level", q)

	if tree_material != null:
		tree_material.set_shader_parameter("bark_tex", TextureLibrary.get_tex("bark"))
		tree_material.set_shader_parameter("leaf_tex", TextureLibrary.get_tex("leaf_card"))
		tree_material.set_shader_parameter("pine_tex", TextureLibrary.get_tex("pine_needle_card"))
		tree_material.set_shader_parameter("palm_tex", TextureLibrary.get_tex("palm_frond_card"))
		tree_material.set_shader_parameter("texture_quality_level", q)

	if flora_material != null:
		flora_material.set_shader_parameter("leaf_tex", TextureLibrary.get_tex("leaf_card"))

	if grass_material != null:
		grass_material.set_shader_parameter("blade_tex", TextureLibrary.get_tex("grass_blade"))
		grass_material.set_shader_parameter("texture_quality_level", q)

	if water_material != null:
		water_material.set_shader_parameter("water_normal_tex", TextureLibrary.get_tex("water_normal"))
		water_material.set_shader_parameter("texture_quality_level", q)

	if rock_material is StandardMaterial3D:
		(rock_material as StandardMaterial3D).albedo_texture = TextureLibrary.get_tex("terrain_rock")

	if ore_material != null:
		ore_material.albedo_texture = TextureLibrary.get_tex("ore_rock")

	if _struct_meshes != null:
		_struct_meshes.apply_textures()


func get_meshes() -> WorldMeshes:
	return _meshes


func get_structure_meshes() -> StructureMeshes:
	return _struct_meshes


func get_polygon_quality() -> int:
	return _polygon_quality


func get_effective_wind_strength() -> float:
	return clampf(_wind_strength * _wind_multiplier, 0.0, 0.9)


func get_wind_speed() -> float:
	return _wind_speed


func _get_grid_resolutions() -> Vector2i:
	match _polygon_quality:
		0:
			return Vector2i(8, 6)
		2:
			return Vector2i(22, 14)
		_:
			return Vector2i(14, 10)


func set_polygon_quality(tier: int) -> void:
	var clamped: int = clampi(tier, 0, 2)
	if clamped == _polygon_quality:
		return
	_polygon_quality = clamped
	_meshes.rebuild_for_polygon_quality(_polygon_quality)
	_rebuild_loaded_chunks_in_place()
	polygon_quality_changed.emit(_polygon_quality)


func _rebuild_loaded_chunks_in_place() -> void:
	_wait_all_tasks()
	_generation_id += 1
	for key in _loaded_chunks.keys():
		var chunk_node: WorldChunk = _loaded_chunks[key]
		if is_instance_valid(chunk_node):
			chunk_node.queue_free()
	_loaded_chunks.clear()
	_build_queue.clear()
	_in_flight_coords.clear()
	_mutex.lock()
	_completed_data.clear()
	_mutex.unlock()
	loaded_chunk_count = 0
	visible_chunk_count = 0

	var focus_w: Vector3 = local_to_world(_get_focus_position_local())
	var center_chunk: Vector2i = _world_to_chunk(focus_w.x, focus_w.z)
	_last_center_chunk = center_chunk

	var res: Vector2i = _get_grid_resolutions()
	var harvested_snap: Dictionary = _get_harvested_snapshot()
	var exc_snap: Array = _get_excavations_snapshot()
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var c := Vector2i(center_chunk.x + dx, center_chunk.y + dz)
			var data: Dictionary = WorldChunk.compute_chunk_data(c, _generator, _spawn_xz, grass_tufts_per_chunk, harvested_snap, res.x, res.y, exc_snap)
			_instantiate_chunk_data(data, harvested_snap)

	_refresh_chunk_window(center_chunk)


func local_to_world(local_pos: Vector3) -> Vector3:
	return local_pos + world_origin_offset


func world_to_local(world_pos: Vector3) -> Vector3:
	return world_pos - world_origin_offset


func set_seed_and_rebuild(raw_seed: String, teleport_explorer: bool = true, custom_spawn_world: Variant = null) -> Vector3:
	_wait_all_tasks()
	_generation_id += 1

	for key in _loaded_chunks.keys():
		var chunk_node: WorldChunk = _loaded_chunks[key]
		if is_instance_valid(chunk_node):
			chunk_node.queue_free()
	_loaded_chunks.clear()
	_build_queue.clear()
	_in_flight_coords.clear()
	_mutex.lock()
	_completed_data.clear()
	_mutex.unlock()

	_player_colliders.clear()
	_player_bridges.clear()
	_excavations.clear()
	if not is_menu_preview and GameState != null and not GameState.active_world.is_empty():
		var saved_exc: Variant = GameState.active_world.get("excavations", [])
		if saved_exc is Array:
			for ex in saved_exc:
				if ex is Dictionary:
					_excavations.append({
						"x": float(ex.get("x", 0.0)),
						"z": float(ex.get("z", 0.0)),
						"radius": float(ex.get("radius", 2.4)),
						"depth": float(ex.get("depth", 1.0)),
					})

	loaded_chunk_count = 0
	visible_chunk_count = 0
	world_origin_offset = Vector3.ZERO
	_push_origin_uniform()

	_generator.configure(raw_seed)
	current_seed_text = _generator.seed_text
	current_seed_int = _generator.world_seed

	var spawn_world: Vector3 = _generator.find_safe_spawn(0.0, 0.0)
	_spawn_xz = Vector2(spawn_world.x, spawn_world.z)

	var target_world: Vector3 = spawn_world
	if custom_spawn_world is Vector3:
		target_world = custom_spawn_world

	var snap_x: float = floor(target_world.x / WorldGenerator.CHUNK_SIZE) * WorldGenerator.CHUNK_SIZE
	var snap_z: float = floor(target_world.z / WorldGenerator.CHUNK_SIZE) * WorldGenerator.CHUNK_SIZE
	if absf(snap_x) > FLOATING_ORIGIN_THRESHOLD or absf(snap_z) > FLOATING_ORIGIN_THRESHOLD:
		world_origin_offset = Vector3(snap_x, 0.0, snap_z)
		_push_origin_uniform()

	var center_chunk: Vector2i = _world_to_chunk(target_world.x, target_world.z)
	_last_center_chunk = center_chunk

	var res: Vector2i = _get_grid_resolutions()
	var harvested_snap: Dictionary = _get_harvested_snapshot()
	var exc_snap: Array = _get_excavations_snapshot()
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var c := Vector2i(center_chunk.x + dx, center_chunk.y + dz)
			var data: Dictionary = WorldChunk.compute_chunk_data(c, _generator, _spawn_xz, grass_tufts_per_chunk, harvested_snap, res.x, res.y, exc_snap)
			_instantiate_chunk_data(data, harvested_snap)

	_refresh_chunk_window(center_chunk)
	_update_fog_and_camera()
	apply_physics_settings(_physics_mode, _physics_rate_hz, _wind_strength, _wind_speed, _interaction_strength)

	var target_local: Vector3 = world_to_local(target_world)
	if teleport_explorer and explorer_node != null:
		if explorer_node.has_method("teleport_to"):
			explorer_node.call("teleport_to", target_local)
		else:
			explorer_node.position = target_local

	world_regenerated.emit(current_seed_text, current_seed_int, target_local)
	return target_local


func _process(delta: float) -> void:
	_prune_finished_tasks()

	var focus_local: Vector3 = _get_focus_position_local()
	_check_floating_origin(focus_local)
	focus_local = _get_focus_position_local()
	var focus_world: Vector3 = local_to_world(focus_local)
	var center_chunk: Vector2i = _world_to_chunk(focus_world.x, focus_world.z)

	if center_chunk != _last_center_chunk:
		_last_center_chunk = center_chunk
		_refresh_chunk_window(center_chunk)

	while _active_tasks.size() < MAX_PARALLEL_TASKS and not _build_queue.is_empty():
		var next_coord: Vector2i = _build_queue.pop_front()
		if _loaded_chunks.has(next_coord) or _in_flight_coords.has(next_coord):
			continue
		_dispatch_chunk_task(next_coord)

	# Quando o alcance é alto (até 8 chunks), aplica até 2 chunks prontos por frame se houver fila.
	var max_apply: int = 2 if _completed_data.size() > 6 else 1
	for _a in range(max_apply):
		var ready_data: Dictionary = {}
		_mutex.lock()
		if not _completed_data.is_empty():
			ready_data = _completed_data.pop_front()
		_mutex.unlock()
		if ready_data.is_empty():
			break
		if int(ready_data.get("_gen_id", -1)) == _generation_id:
			var coord: Vector2i = ready_data["coord"]
			_in_flight_coords.erase(coord)
			if not _loaded_chunks.has(coord):
				_instantiate_chunk_data(ready_data, _get_harvested_snapshot())

	_update_culling_lod_and_anim(delta)
	_update_physics_uniforms(delta)


func _dispatch_chunk_task(coord: Vector2i) -> void:
	var gen_ref: WorldGenerator = _generator
	var spawn_copy: Vector2 = _spawn_xz
	var grass_max: int = grass_tufts_per_chunk
	var harv_snap: Dictionary = _get_harvested_snapshot()
	var exc_snap: Array = _get_excavations_snapshot()
	var gen_id_copy: int = _generation_id
	var res: Vector2i = _get_grid_resolutions()

	_in_flight_coords[coord] = true
	var tid: int = WorkerThreadPool.add_task(func() -> void:
		var data: Dictionary = WorldChunk.compute_chunk_data(coord, gen_ref, spawn_copy, grass_max, harv_snap, res.x, res.y, exc_snap)
		data["_gen_id"] = gen_id_copy
		_mutex.lock()
		_completed_data.append(data)
		_mutex.unlock()
	)
	_active_tasks.append(tid)


func _prune_finished_tasks() -> void:
	var remaining: Array[int] = []
	for tid in _active_tasks:
		if WorkerThreadPool.is_task_completed(tid):
			WorkerThreadPool.wait_for_task_completion(tid)
		else:
			remaining.append(tid)
	_active_tasks = remaining


func _wait_all_tasks() -> void:
	for tid in _active_tasks:
		WorkerThreadPool.wait_for_task_completion(tid)
	_active_tasks.clear()


func _instantiate_chunk_data(data: Dictionary, harvested_snap: Dictionary) -> void:
	var chunk := WorldChunk.new()
	add_child(chunk)
	chunk.apply_chunk_data(data, _meshes, _struct_meshes, _materials, world_origin_offset, harvested_snap)
	_loaded_chunks[chunk.chunk_coord] = chunk
	loaded_chunk_count = _loaded_chunks.size()
	chunk_loaded.emit(chunk)


func _check_floating_origin(focus_local: Vector3) -> void:
	if is_menu_preview:
		return
	if absf(focus_local.x) < FLOATING_ORIGIN_THRESHOLD and absf(focus_local.z) < FLOATING_ORIGIN_THRESHOLD:
		return
	var shift_x: float = floor(focus_local.x / WorldGenerator.CHUNK_SIZE) * WorldGenerator.CHUNK_SIZE
	var shift_z: float = floor(focus_local.z / WorldGenerator.CHUNK_SIZE) * WorldGenerator.CHUNK_SIZE
	var shift := Vector3(shift_x, 0.0, shift_z)
	world_origin_offset += shift
	_push_origin_uniform()
	for coord in _loaded_chunks.keys():
		var chunk: WorldChunk = _loaded_chunks[coord]
		if is_instance_valid(chunk):
			chunk.refresh_origin(world_origin_offset)
	origin_shifted.emit(shift)


func _push_origin_uniform() -> void:
	if plain_material != null:
		plain_material.set_shader_parameter("world_origin_offset", world_origin_offset)
	if water_material != null:
		water_material.set_shader_parameter("world_origin_offset", world_origin_offset)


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
		chunk_unloaded.emit(coord)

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
			if _loaded_chunks.has(coord) or _in_flight_coords.has(coord):
				continue
			candidates.append({ "coord": coord, "dist_sq": d_sq })

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dist_sq"]) < float(b["dist_sq"]))
	for item in candidates:
		_build_queue.append(item["coord"])

	loaded_chunk_count = _loaded_chunks.size()


func _update_culling_lod_and_anim(delta: float) -> void:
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
		chunk.update_lod(sqrt(dx * dx + dz * dz), _grass_density_scale, max_grass_distance, _shadows_enabled)
		chunk.update_animations(delta, _night_factor)

	visible_chunk_count = vis_count
	loaded_chunk_count = _loaded_chunks.size()


func _update_physics_uniforms(delta: float) -> void:
	_water_time += delta
	if water_material != null:
		water_material.set_shader_parameter("water_time", _water_time)
		water_material.set_shader_parameter("wave_speed", _water_wave_speed)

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
	if flora_material != null:
		flora_material.set_shader_parameter("sim_time", t)


func set_player_water_state(local_pos: Vector3, water_factor: float) -> void:
	if water_material != null:
		water_material.set_shader_parameter("player_position", local_pos)
		water_material.set_shader_parameter("player_water_factor", clampf(water_factor, 0.0, 1.0))


func set_water_bobber_state(active: bool, local_pos: Vector3, biting: bool) -> void:
	if water_material != null:
		water_material.set_shader_parameter("bobber_active", 1.0 if active else 0.0)
		water_material.set_shader_parameter("bobber_position", local_pos)
		water_material.set_shader_parameter("bobber_bite", 1.0 if biting else 0.0)


func get_water_wave_y(local_x: float, local_z: float) -> float:
	var wx: float = local_x + world_origin_offset.x
	var wz: float = local_z + world_origin_offset.z
	var bed_y: float = get_height_at(local_x, local_z)
	var depth_norm: float = clampf((WorldGenerator.WATER_LEVEL - bed_y) / 2.2, 0.0, 1.0)
	var amp_mask: float = lerpf(0.28, 1.0, smoothstep(0.0, 0.35, depth_norm))
	var t: float = _water_time * _water_wave_speed
	var p1: float = wx * 0.42 + wz * 0.26 + t * 1.45
	var p2: float = wx * -0.34 + wz * 0.52 + t * 1.85
	var p3: float = wx * 0.75 + wz * -0.58 + t * 2.40
	var p4: float = wx * -0.92 + wz * -0.68 + t * 2.95
	return (sin(p1) * 0.070 + sin(p2) * 0.048 + sin(p3) * 0.026 + sin(p4) * 0.015) * amp_mask


func _update_fog_and_camera() -> void:
	var max_world_dist: float = float(chunk_render_radius) * WorldGenerator.CHUNK_SIZE
	if world_environment != null and world_environment.environment != null:
		var env: Environment = world_environment.environment
		env.fog_depth_begin = maxf(max_world_dist * 0.56, 32.0)
		env.fog_depth_end = maxf(max_world_dist + 22.0, 80.0)
	if camera != null:
		camera.far = maxf(max_world_dist + 48.0, 124.0)


func _get_focus_position_local() -> Vector3:
	if explorer_node != null:
		return explorer_node.global_position
	if camera != null:
		return camera.global_position
	return Vector3.ZERO


func _world_to_chunk(wx: float, wz: float) -> Vector2i:
	return Vector2i(
		int(floor(wx / WorldGenerator.CHUNK_SIZE)),
		int(floor(wz / WorldGenerator.CHUNK_SIZE))
	)


func _get_harvested_snapshot() -> Dictionary:
	if is_menu_preview or GameState == null or GameState.active_world.is_empty():
		return {}
	var raw: Variant = GameState.active_world.get("harvested_keys", {})
	if raw is Dictionary:
		return raw.duplicate()
	return {}


func _get_excavations_snapshot() -> Array:
	var out: Array = []
	for ex in _excavations:
		out.append({
			"x": float(ex["x"]),
			"z": float(ex["z"]),
			"radius": float(ex["radius"]),
			"depth": float(ex["depth"]),
		})
	return out


func add_excavation(local_pos: Vector3, radius: float = 2.4, depth_add: float = 0.85) -> Dictionary:
	var wp: Vector3 = local_to_world(local_pos)
	var merged: bool = false
	var final_depth: float = depth_add
	var final_radius: float = radius

	for i in range(_excavations.size()):
		var ex: Dictionary = _excavations[i]
		var dx: float = wp.x - float(ex["x"])
		var dz: float = wp.z - float(ex["z"])
		if dx * dx + dz * dz <= 1.35 * 1.35:
			final_depth = minf(float(ex["depth"]) + depth_add, 6.2)
			final_radius = minf(maxf(float(ex["radius"]), radius) + 0.14, 3.8)
			ex["depth"] = final_depth
			ex["radius"] = final_radius
			merged = true
			break

	if not merged:
		_excavations.append({
			"x": wp.x,
			"z": wp.z,
			"radius": clampf(radius, 1.5, 3.8),
			"depth": clampf(depth_add, 0.35, 6.2),
		})
		if _excavations.size() > 180:
			_excavations.pop_front()

	if not is_menu_preview and GameState != null and not GameState.active_world.is_empty():
		GameState.active_world["excavations"] = _get_excavations_snapshot()

	_rebuild_chunks_in_radius(Vector2(wp.x, wp.z), final_radius + 3.2)

	return {
		"new_depth": final_depth,
		"world_y": get_height_at(local_pos.x, local_pos.z),
		"is_underground": is_dry_carve_at(local_pos.x, local_pos.z),
	}


func _rebuild_chunks_in_radius(world_xz: Vector2, rad: float) -> void:
	var c0: Vector2i = _world_to_chunk(world_xz.x - rad, world_xz.y - rad)
	var c1: Vector2i = _world_to_chunk(world_xz.x + rad, world_xz.y + rad)
	var need_wait: bool = false
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			if _in_flight_coords.has(Vector2i(cx, cz)):
				need_wait = true
				break
	if need_wait:
		_wait_all_tasks()

	var res: Vector2i = _get_grid_resolutions()
	var harvested_snap: Dictionary = _get_harvested_snapshot()
	var exc_snap: Array = _get_excavations_snapshot()
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			var coord := Vector2i(cx, cz)
			if not _loaded_chunks.has(coord):
				continue
			var old_chunk: WorldChunk = _loaded_chunks[coord]
			_loaded_chunks.erase(coord)
			if is_instance_valid(old_chunk):
				old_chunk.queue_free()
			var data: Dictionary = WorldChunk.compute_chunk_data(coord, _generator, _spawn_xz, grass_tufts_per_chunk, harvested_snap, res.x, res.y, exc_snap)
			_instantiate_chunk_data(data, harvested_snap)


func get_nearby_tree_canopies(local_pos: Vector3, max_dist: float = 30.0) -> Array[Dictionary]:
	var wp: Vector3 = local_to_world(local_pos)
	var center: Vector2i = _world_to_chunk(wp.x, wp.z)
	var out: Array[Dictionary] = []
	var d_sq_max: float = max_dist * max_dist
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var c := Vector2i(center.x + dx, center.y + dz)
			if not _loaded_chunks.has(c):
				continue
			var chunk: WorldChunk = _loaded_chunks[c]
			if not is_instance_valid(chunk):
				continue
			for cp in chunk.tree_canopies:
				var cpos: Vector3 = cp["world_pos"]
				var ddx: float = cpos.x - wp.x
				var ddz: float = cpos.z - wp.z
				if ddx * ddx + ddz * ddz <= d_sq_max:
					out.append(cp)
	return out


func get_height_at(local_x: float, local_z: float) -> float:
	if _generator == null:
		return 0.0
	return _generator.get_height(local_x + world_origin_offset.x, local_z + world_origin_offset.z, _excavations)


func get_walkable_height_at(local_x: float, local_z: float) -> float:
	var wx: float = local_x + world_origin_offset.x
	var wz: float = local_z + world_origin_offset.z
	var h: float = _generator.get_height(wx, wz, _excavations) if _generator != null else 0.0

	var center: Vector2i = _world_to_chunk(wx, wz)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var c := Vector2i(center.x + dx, center.y + dz)
			if not _loaded_chunks.has(c):
				continue
			var chunk: WorldChunk = _loaded_chunks[c]
			if not is_instance_valid(chunk):
				continue
			for bb in chunk.bridge_boxes:
				var deck_y: float = _eval_bridge_box(wx, wz, bb)
				if deck_y > h:
					h = deck_y

	for pb in _player_bridges:
		var deck_y: float = _eval_bridge_box(wx, wz, pb)
		if deck_y > h:
			h = deck_y

	return h


func _eval_bridge_box(wx: float, wz: float, bb: Dictionary) -> float:
	var bp: Vector3 = bb["world_pos"]
	var rel := Vector2(wx - bp.x, wz - bp.z)
	var yaw: float = float(bb["rot_y"])
	var c: float = cos(-yaw)
	var s: float = sin(-yaw)
	var lx: float = rel.x * c - rel.y * s
	var lz: float = rel.x * s + rel.y * c
	if absf(lx) <= float(bb["half_w"]) and absf(lz) <= float(bb["half_l"]):
		return float(bb["deck_y"])
	return -9999.0


func get_normal_at(local_x: float, local_z: float) -> Vector3:
	if _generator == null:
		return Vector3.UP
	return _generator.get_normal(local_x + world_origin_offset.x, local_z + world_origin_offset.z, _excavations)


func get_water_level() -> float:
	return WorldGenerator.WATER_LEVEL


func is_dry_carve_at(local_x: float, local_z: float) -> bool:
	if _generator == null:
		return false
	var wx: float = local_x + world_origin_offset.x
	var wz: float = local_z + world_origin_offset.z
	var caves: Array[Dictionary] = _generator.get_caves_near_box(wx, wx, wz, wz)
	return _generator.is_water_suppressed(wx, wz, caves, _excavations)


func has_water_at(local_x: float, local_z: float) -> bool:
	if _generator == null:
		return false
	if is_dry_carve_at(local_x, local_z):
		return false
	return get_height_at(local_x, local_z) < WorldGenerator.WATER_LEVEL - 0.12


func get_cave_ceiling_at(local_x: float, local_z: float) -> float:
	if _generator == null:
		return 9999.0
	var wx: float = local_x + world_origin_offset.x
	var wz: float = local_z + world_origin_offset.z
	var caves: Array[Dictionary] = _generator.get_caves_near_box(wx, wx, wz, wz)
	return _generator.get_cave_ceiling_at(wx, wz, caves)


func get_biome_at(local_x: float, local_z: float) -> int:
	if _generator == null:
		return WorldGenerator.Biome.PLAINS
	return _generator.get_dominant_biome(local_x + world_origin_offset.x, local_z + world_origin_offset.z)


func get_biome_name_at(local_x: float, local_z: float) -> String:
	return WorldGenerator.get_biome_name(get_biome_at(local_x, local_z))


func get_surface_at(local_x: float, local_z: float, player_local_y: float) -> String:
	var wx: float = local_x + world_origin_offset.x
	var wz: float = local_z + world_origin_offset.z
	var gh: float = _generator.get_height(wx, wz, _excavations) if _generator != null else 0.0
	var wh: float = get_walkable_height_at(local_x, local_z)
	if wh > gh + 0.15 and absf(player_local_y - wh) < 0.45:
		return "stone"
	var dry_carve: bool = is_dry_carve_at(local_x, local_z)
	var ny: float = _generator.get_normal(wx, wz, _excavations).y if _generator != null else 1.0
	return _generator.get_surface_type(wx, wz, gh, ny, dry_carve) if _generator != null else "grass"


func get_spawn_local() -> Vector3:
	if _generator == null:
		return Vector3.ZERO
	var h: float = _generator.get_height(_spawn_xz.x, _spawn_xz.y, _excavations)
	return world_to_local(Vector3(_spawn_xz.x, h, _spawn_xz.y))


func find_nearest_poi_world(world_x: float, world_z: float, max_cells: int = 3, exclude_id: String = "") -> Dictionary:
	if _generator == null:
		return {}
	return _generator.find_nearest_poi(world_x, world_z, max_cells, exclude_id)


func find_nearest_cave_world(world_x: float, world_z: float, max_cells: int = 3) -> Dictionary:
	if _generator == null:
		return {}
	return _generator.find_nearest_cave(world_x, world_z, max_cells)


func find_nearest_world_station(local_pos: Vector3, max_dist: float = 3.5) -> Dictionary:
	var wp: Vector3 = local_to_world(local_pos)
	var center: Vector2i = _world_to_chunk(wp.x, wp.z)
	var best: Dictionary = {}
	var best_d_sq: float = max_dist * max_dist
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var c := Vector2i(center.x + dx, center.y + dz)
			if not _loaded_chunks.has(c):
				continue
			var chunk: WorldChunk = _loaded_chunks[c]
			if not is_instance_valid(chunk):
				continue
			for st in chunk.station_anchors:
				var sp: Vector3 = st["world_pos"]
				var ddx: float = sp.x - wp.x
				var ddz: float = sp.z - wp.z
				var d_sq: float = ddx * ddx + ddz * ddz
				if d_sq < best_d_sq:
					best_d_sq = d_sq
					best = {
						"kind": str(st["kind"]),
						"world_pos": sp,
						"dist": sqrt(d_sq),
					}
	return best


func resolve_world_collisions(local_xz: Vector2, player_radius: float) -> Vector2:
	var world_xz := Vector2(local_xz.x + world_origin_offset.x, local_xz.y + world_origin_offset.z)
	var center: Vector2i = _world_to_chunk(world_xz.x, world_xz.y)
	var out_w: Vector2 = world_xz

	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var coord := Vector2i(center.x + dx, center.y + dz)
			if not _loaded_chunks.has(coord):
				continue
			var chunk: WorldChunk = _loaded_chunks[coord]
			if not is_instance_valid(chunk):
				continue
			var cols: PackedVector3Array = chunk.static_colliders
			for i in range(cols.size()):
				var entry: Vector3 = cols[i]
				if entry.z <= 0.01:
					continue
				var col_xz := Vector2(entry.x, entry.y)
				var min_dist: float = entry.z + player_radius
				var diff: Vector2 = out_w - col_xz
				var dist_sq: float = diff.length_squared()
				if dist_sq < min_dist * min_dist and dist_sq > 0.00001:
					var dist: float = sqrt(dist_sq)
					out_w = col_xz + (diff / dist) * min_dist

	for pc in _player_colliders:
		var cp: Vector2 = pc["world_xz"]
		var min_dist: float = float(pc["radius"]) + player_radius
		var diff: Vector2 = out_w - cp
		var dist_sq: float = diff.length_squared()
		if dist_sq < min_dist * min_dist and dist_sq > 0.00001:
			out_w = cp + (diff / sqrt(dist_sq)) * min_dist

	return Vector2(out_w.x - world_origin_offset.x, out_w.y - world_origin_offset.z)


func register_player_collider(world_xz: Vector2, radius: float) -> void:
	_player_colliders.append({ "world_xz": world_xz, "radius": radius })


func register_player_bridge(world_pos: Vector3, rot_y: float, half_w: float, half_l: float) -> void:
	_player_bridges.append({
		"world_pos": world_pos,
		"rot_y": rot_y,
		"half_w": half_w,
		"half_l": half_l,
		"deck_y": world_pos.y + 0.14,
	})


func find_nearest_harvestable(local_pos: Vector3, max_dist: float = 3.6) -> Dictionary:
	var wp: Vector3 = local_to_world(local_pos)
	var center: Vector2i = _world_to_chunk(wp.x, wp.z)
	var best: Dictionary = {}
	var best_d_sq: float = max_dist * max_dist
	var harv_done: Dictionary = _get_harvested_snapshot()

	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var c := Vector2i(center.x + dx, center.y + dz)
			if not _loaded_chunks.has(c):
				continue
			var chunk: WorldChunk = _loaded_chunks[c]
			if not is_instance_valid(chunk):
				continue
			for rec in chunk.harvestables:
				var hid: String = str(rec["id"])
				if bool(harv_done.get(hid, false)):
					continue
				var rp: Vector3 = rec["world_pos"]
				var ddx: float = rp.x - wp.x
				var ddz: float = rp.z - wp.z
				var d_sq: float = ddx * ddx + ddz * ddz
				if d_sq < best_d_sq:
					best_d_sq = d_sq
					best = rec.duplicate()
					best["coord"] = c
	return best


func harvest_item(coord: Vector2i, item_id: String) -> bool:
	if not _loaded_chunks.has(coord):
		return false
	var chunk: WorldChunk = _loaded_chunks[coord]
	if not is_instance_valid(chunk):
		return false
	return chunk.harvest_instance(item_id)


func get_loaded_chunks_values() -> Array:
	return _loaded_chunks.values()


func get_generator() -> WorldGenerator:
	return _generator


func set_chunk_render_radius(radius: int) -> void:
	var clamped: int = clampi(radius, 2, 8)
	if clamped == chunk_render_radius:
		return
	chunk_render_radius = clamped
	_update_fog_and_camera()
	var focus_w: Vector3 = local_to_world(_get_focus_position_local())
	_refresh_chunk_window(_world_to_chunk(focus_w.x, focus_w.z))


func set_grass_density_scale(scale_value: float) -> void:
	_grass_density_scale = clampf(scale_value, 0.2, 1.0)


func set_grass_render_distance(distance_m: float) -> void:
	max_grass_distance = clampf(distance_m, 18.0, 90.0)


func set_shadows_enabled(enabled: bool) -> void:
	_shadows_enabled = enabled


func set_wind_multiplier(mult: float) -> void:
	_wind_multiplier = clampf(mult, 0.3, 2.6)
	var eff: float = clampf(_wind_strength * _wind_multiplier, 0.0, 0.9)
	if grass_material != null:
		grass_material.set_shader_parameter("wind_strength", eff)
	if tree_material != null:
		tree_material.set_shader_parameter("wind_strength", eff)
	if flora_material != null:
		flora_material.set_shader_parameter("wind_strength", eff)


func set_night_factor(night_t: float) -> void:
	_night_factor = clampf(night_t, 0.0, 1.0)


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

	var eff_wind: float = clampf(_wind_strength * _wind_multiplier, 0.0, 0.9)
	if grass_material != null:
		grass_material.set_shader_parameter("physics_mode", _physics_mode)
		grass_material.set_shader_parameter("wind_strength", eff_wind)
		grass_material.set_shader_parameter("wind_speed", _wind_speed)
		grass_material.set_shader_parameter("interaction_strength", _interaction_strength)

	if tree_material != null:
		tree_material.set_shader_parameter("physics_mode", _physics_mode)
		tree_material.set_shader_parameter("wind_strength", eff_wind)
		tree_material.set_shader_parameter("wind_speed", _wind_speed)

	if flora_material != null:
		flora_material.set_shader_parameter("physics_mode", _physics_mode)
		flora_material.set_shader_parameter("wind_strength", eff_wind)
		flora_material.set_shader_parameter("wind_speed", _wind_speed)
