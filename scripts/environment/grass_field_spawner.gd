class_name GrassFieldSpawner
extends Node3D

## Alta densidade de grama low-poly (3 triângulos por tufo) em chunks de MultiMeshInstance3D
## com frustum culling explícito (não renderiza o que está fora do campo de visão da câmera)
## e LOD dinâmico de densidade por distância.

@export var grass_material: ShaderMaterial
@export var explorer_node: Node3D
@export var camera: Camera3D

@export_range(16.0, 200.0, 2.0) var field_size: float = 96.0
@export_range(8.0, 32.0, 2.0) var chunk_size: float = 16.0
@export_range(100, 1500, 10) var tufts_per_chunk: int = 860
@export_range(20.0, 90.0, 1.0) var max_render_distance: float = 44.0
@export var random_seed: int = 42

@export_group("Forma da Grama")
@export_range(0.15, 1.2, 0.01) var min_height: float = 0.34
@export_range(0.20, 1.5, 0.01) var max_height: float = 0.74
@export_range(0.05, 0.25, 0.01) var blade_width: float = 0.14

var visible_chunk_count: int = 0
var total_chunk_count: int = 0

var _tuft_mesh: ArrayMesh
var _chunk_nodes: Array[MultiMeshInstance3D] = []
var _chunk_centers: Array[Vector3] = []
var _chunk_radii: Array[float] = []
var _chunk_max_counts: Array[int] = []
var _density_scale: float = 1.0

var _physics_mode: int = 2
var _physics_rate_hz: float = 0.0
var _elapsed_time: float = 0.0
var _stepped_sim_time: float = 0.0
var _step_accumulator: float = 0.0


func _ready() -> void:
	rebuild_field()
	apply_physics_settings(_physics_mode, _physics_rate_hz, 0.22, 1.9, 0.80)


func _process(delta: float) -> void:
	_update_chunk_culling_and_lod()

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


func _update_chunk_culling_and_lod() -> void:
	var active_cam: Camera3D = camera if camera != null else get_viewport().get_camera_3d()
	if active_cam == null:
		return

	var cam_pos: Vector3 = active_cam.global_position
	var frustum: Array[Plane] = active_cam.get_frustum()
	var vis_count: int = 0

	for i in range(_chunk_nodes.size()):
		var chunk: MultiMeshInstance3D = _chunk_nodes[i]
		var center: Vector3 = _chunk_centers[i]
		var radius: float = _chunk_radii[i]

		var dx: float = center.x - cam_pos.x
		var dz: float = center.z - cam_pos.z
		var dist_sq: float = dx * dx + dz * dz
		var max_d: float = max_render_distance + radius

		if dist_sq > max_d * max_d:
			chunk.visible = false
			continue

		# Testa esfera envolvente do chunk contra os 6 planos do frustum da câmera.
		# Tudo que está atrás ou fora da visão do jogador fica visible = false.
		var in_frustum: bool = true
		for p in frustum:
			if p.distance_to(center) > radius:
				in_frustum = false
				break

		chunk.visible = in_frustum
		if not in_frustum:
			continue

		vis_count += 1

		# LOD dinâmico: 100% perto do jogador, 55% em média distância, 25% longe.
		var dist: float = sqrt(dist_sq)
		var lod_factor: float = 1.0
		if dist > 32.0:
			lod_factor = 0.26
		elif dist > 18.0:
			lod_factor = 0.56

		var mm: MultiMesh = chunk.multimesh
		if mm != null:
			var target_count: int = maxi(1, int(round(float(_chunk_max_counts[i]) * _density_scale * lod_factor)))
			if mm.visible_instance_count != target_count:
				mm.visible_instance_count = target_count

	visible_chunk_count = vis_count
	total_chunk_count = _chunk_nodes.size()


func set_density_scale(scale_value: float) -> void:
	_density_scale = clampf(scale_value, 0.2, 1.0)


func set_render_distance(distance_m: float) -> void:
	max_render_distance = clampf(distance_m, 18.0, 80.0)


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
	_chunk_centers.clear()
	_chunk_radii.clear()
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
	var chunk_radius: float = actual_chunk_size * 0.76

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
			var min_y: float = 999.0
			var max_y: float = -999.0

			for _i in range(tufts_per_chunk):
				var local_x: float = rng.randf_range(-half_chunk, half_chunk)
				var local_z: float = rng.randf_range(-half_chunk, half_chunk)
				var world_x: float = chunk_center.x + local_x
				var world_z: float = chunk_center.z + local_z

				# Mantém o lago totalmente livre de grama e respeita a faixa de areia da margem.
				var lake_sdf: float = PlainTerrain.get_lake_signed_distance(world_x, world_z)
				if lake_sdf < 0.10:
					continue

				var world_y: float = PlainTerrain.get_height_at(world_x, world_z)
				if world_y < PlainTerrain.WATER_LEVEL + 0.18:
					continue

				var rot_y: float = rng.randf_range(0.0, TAU)
				var shore_boost: float = 1.20 if lake_sdf < 0.30 else 1.0
				var scale_y: float = rng.randf_range(min_height, max_height) * shore_boost
				var scale_xz: float = rng.randf_range(0.90, 1.35)

				min_y = minf(min_y, world_y)
				max_y = maxf(max_y, world_y + scale_y)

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
			chunk_node.custom_aabb = AABB(
				Vector3(-half_chunk - 0.5, min_y - 0.2, -half_chunk - 0.5),
				Vector3(actual_chunk_size + 1.0, (max_y - min_y) + 0.8, actual_chunk_size + 1.0)
			)
			add_child(chunk_node)

			var world_center := Vector3(chunk_center.x, (min_y + max_y) * 0.5, chunk_center.z)
			_chunk_nodes.append(chunk_node)
			_chunk_centers.append(world_center)
			_chunk_radii.append(chunk_radius)
			_chunk_max_counts.append(transforms.size())

	total_chunk_count = _chunk_nodes.size()


func _build_grass_tuft_mesh(width: float) -> ArrayMesh:
	# 3 lâminas em triângulo único (apenas 3 triângulos por tufo — 3x menos vértices na GPU mobile).
	const BLADE_COUNT := 3
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	var half_w: float = width * 0.5

	for b in range(BLADE_COUNT):
		var angle: float = deg_to_rad(float(b) * 120.0 + 18.0)
		var rot := Basis(Vector3.UP, angle)
		var offset: Vector3 = rot * Vector3(0.0, 0.0, width * 0.30)
		var v_base: int = b * 3

		vertices.append(offset + rot * Vector3(-half_w, 0.0, 0.0))
		vertices.append(offset + rot * Vector3(half_w, 0.0, 0.0))
		vertices.append(offset + rot * Vector3(0.0, 1.0, 0.14))

		uvs.append(Vector2(0.0, 0.0))
		uvs.append(Vector2(1.0, 0.0))
		uvs.append(Vector2(0.5, 1.0))

		normals.append(Vector3.UP)
		normals.append(Vector3.UP)
		normals.append(Vector3.UP)

		indices.append(v_base + 0)
		indices.append(v_base + 2)
		indices.append(v_base + 1)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
