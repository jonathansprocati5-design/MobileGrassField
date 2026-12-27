class_name GrassFieldSpawner
extends Node3D

## Distribui alta densidade de tufos de grama low-poly em chunks de MultiMeshInstance3D (GPU Instancing).
## Respeita o relevo e a margem do lago do PlainTerrain e permite ajustar física e densidade em tempo real.

@export var grass_material: ShaderMaterial
@export var explorer_node: Node3D

@export_range(16.0, 200.0, 2.0) var field_size: float = 96.0
@export_range(8.0, 32.0, 2.0) var chunk_size: float = 16.0
@export_range(100, 1400, 10) var tufts_per_chunk: int = 720
@export_range(20.0, 90.0, 1.0) var max_render_distance: float = 48.0
@export var random_seed: int = 42

@export_group("Forma da Grama")
@export_range(0.15, 1.2, 0.01) var min_height: float = 0.34
@export_range(0.20, 1.5, 0.01) var max_height: float = 0.74
@export_range(0.05, 0.25, 0.01) var blade_width: float = 0.12

var _tuft_mesh: ArrayMesh
var _chunk_nodes: Array[MultiMeshInstance3D] = []
var _chunk_max_counts: Array[int] = []
var _density_scale: float = 1.0

# Controle de simulação física da grama (pode rodar em FPS nativo ou taxa reduzida para economizar GPU/bateria).
var _physics_mode: int = 2
var _physics_rate_hz: float = 0.0 # 0.0 = fluido (taxa real de frames)
var _elapsed_time: float = 0.0
var _stepped_sim_time: float = 0.0
var _step_accumulator: float = 0.0


func _ready() -> void:
	rebuild_field()
	apply_physics_settings(_physics_mode, _physics_rate_hz, 0.22, 1.9, 0.80)


func _process(delta: float) -> void:
	if grass_material == null or _physics_mode == 0:
		return

	_elapsed_time += delta
	if _physics_rate_hz <= 0.0:
		_stepped_sim_time = _elapsed_time
		grass_material.set_shader_parameter("sim_time", _stepped_sim_time)
	else:
		var step_interval: float = 1.0 / _physics_rate_hz
		_step_accumulator += delta
		if _step_accumulator >= step_interval:
			var steps: int = int(_step_accumulator / step_interval)
			_step_accumulator -= float(steps) * step_interval
			_stepped_sim_time = _elapsed_time
			grass_material.set_shader_parameter("sim_time", _stepped_sim_time)

	if _physics_mode >= 2 and explorer_node != null:
		grass_material.set_shader_parameter("player_position", explorer_node.global_position)


func set_density_scale(scale_value: float) -> void:
	_density_scale = clampf(scale_value, 0.2, 1.0)
	for i in range(_chunk_nodes.size()):
		var mm: MultiMesh = _chunk_nodes[i].multimesh
		if mm != null:
			mm.visible_instance_count = maxi(0, int(round(float(_chunk_max_counts[i]) * _density_scale)))


func set_render_distance(distance_m: float) -> void:
	max_render_distance = clampf(distance_m, 20.0, 90.0)
	for chunk in _chunk_nodes:
		chunk.visibility_range_end = max_render_distance


func apply_physics_settings(
	mode: int,
	rate_hz: float,
	wind_strength_val: float,
	wind_speed_val: float,
	interaction_val: float
) -> void:
	_physics_mode = clampi(mode, 0, 2)
	_physics_rate_hz = maxf(rate_hz, 0.0)
	_step_accumulator = 0.0

	if grass_material == null:
		return

	grass_material.set_shader_parameter("physics_mode", _physics_mode)
	grass_material.set_shader_parameter("wind_strength", wind_strength_val)
	grass_material.set_shader_parameter("wind_speed", wind_speed_val)
	grass_material.set_shader_parameter("interaction_strength", interaction_val)


func rebuild_field() -> void:
	for child in get_children():
		child.queue_free()
	_chunk_nodes.clear()
	_chunk_max_counts.clear()

	if grass_material == null:
		var shader := load("res://shaders/stylized_grass.gdshader") as Shader
		if shader == null:
			push_error("Shader stylized_grass.gdshader nao encontrado.")
			return
		grass_material = ShaderMaterial.new()
		grass_material.shader = shader

	_tuft_mesh = _build_grass_tuft_mesh(blade_width)
	_build_chunks()


func _build_chunks() -> void:
	var chunks_per_axis: int = maxi(1, int(ceil(field_size / chunk_size)))
	var actual_chunk_size: float = field_size / float(chunks_per_axis)
	var half_field: float = field_size * 0.5

	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed

	for cz in range(chunks_per_axis):
		for cx in range(chunks_per_axis):
			var chunk_center := Vector3(
				-half_field + (float(cx) + 0.5) * actual_chunk_size,
				0.0,
				-half_field + (float(cz) + 0.5) * actual_chunk_size
			)
			var half_chunk: float = actual_chunk_size * 0.5

			var transforms: Array[Transform3D] = []
			transforms.reserve(tufts_per_chunk)

			for _i in range(tufts_per_chunk):
				var local_x: float = rng.randf_range(-half_chunk, half_chunk)
				var local_z: float = rng.randf_range(-half_chunk, half_chunk)
				var world_x: float = chunk_center.x + local_x
				var world_z: float = chunk_center.z + local_z

				# Evita grama dentro do lago ou na areia submersa da margem.
				var lake_sdf: float = PlainTerrain.get_lake_signed_distance(world_x, world_z)
				if lake_sdf < 0.08:
					continue

				var world_y: float = PlainTerrain.get_height_at(world_x, world_z)
				if world_y < PlainTerrain.WATER_LEVEL + 0.14:
					continue

				var rot_y: float = rng.randf_range(0.0, TAU)
				# Grama ligeiramente mais alta perto da margem do lago para visual mais natural.
				var shore_boost: float = 1.18 if lake_sdf < 0.30 else 1.0
				var scale_y: float = rng.randf_range(min_height, max_height) * shore_boost
				var scale_xz: float = rng.randf_range(0.85, 1.32)

				var basis := Basis(Vector3.UP, rot_y).scaled(Vector3(scale_xz, scale_y, scale_xz))
				transforms.append(Transform3D(basis, Vector3(local_x, world_y, local_z)))

			if transforms.is_empty():
				continue

			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.mesh = _tuft_mesh
			multimesh.instance_count = transforms.size()

			for i in range(transforms.size()):
				multimesh.set_instance_transform(i, transforms[i])

			var chunk_node := MultiMeshInstance3D.new()
			chunk_node.name = "GrassChunk_%d_%d" % [cx, cz]
			chunk_node.position = chunk_center
			chunk_node.multimesh = multimesh
			chunk_node.material_override = grass_material
			chunk_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			chunk_node.visibility_range_end = max_render_distance
			chunk_node.visibility_range_end_margin = 5.0
			chunk_node.extra_cull_margin = 2.0
			add_child(chunk_node)

			_chunk_nodes.append(chunk_node)
			_chunk_max_counts.append(transforms.size())

	set_density_scale(_density_scale)


func _build_grass_tuft_mesh(width: float) -> ArrayMesh:
	const BLADE_COUNT := 3
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	var half_w: float = width * 0.5

	for b in range(BLADE_COUNT):
		var angle: float = deg_to_rad(float(b) * 120.0 + 15.0)
		var rot := Basis(Vector3.UP, angle)
		var offset: Vector3 = rot * Vector3(0.0, 0.0, width * 0.35)
		var v_base: int = b * 5

		vertices.append(offset + rot * Vector3(-half_w, 0.0, 0.0))
		vertices.append(offset + rot * Vector3(half_w, 0.0, 0.0))
		vertices.append(offset + rot * Vector3(-half_w * 0.62, 0.52, 0.06))
		vertices.append(offset + rot * Vector3(half_w * 0.62, 0.52, 0.06))
		vertices.append(offset + rot * Vector3(0.0, 1.0, 0.16))

		uvs.append(Vector2(0.0, 0.0))
		uvs.append(Vector2(1.0, 0.0))
		uvs.append(Vector2(0.0, 0.52))
		uvs.append(Vector2(1.0, 0.52))
		uvs.append(Vector2(0.5, 1.0))

		for _n in range(5):
			normals.append(Vector3.UP)

		indices.append(v_base + 0)
		indices.append(v_base + 2)
		indices.append(v_base + 1)

		indices.append(v_base + 1)
		indices.append(v_base + 2)
		indices.append(v_base + 3)

		indices.append(v_base + 2)
		indices.append(v_base + 4)
		indices.append(v_base + 3)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
