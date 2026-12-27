class_name GrassFieldSpawner
extends Node3D

## Distribui milhares de tufos de grama low-poly em chunks de MultiMeshInstance3D (GPU Instancing).
## Custo zero de GDScript por frame: o culling de distância e frustum roda nativamente em C++.

@export var grass_material: ShaderMaterial
@export_range(16.0, 200.0, 2.0) var field_size: float = 96.0
@export_range(8.0, 32.0, 2.0) var chunk_size: float = 16.0
@export_range(40, 800, 10) var tufts_per_chunk: int = 280
@export_range(20.0, 90.0, 1.0) var max_render_distance: float = 46.0
@export var random_seed: int = 42

@export_group("Forma da Grama")
@export_range(0.15, 1.2, 0.01) var min_height: float = 0.36
@export_range(0.20, 1.5, 0.01) var max_height: float = 0.70
@export_range(0.05, 0.25, 0.01) var blade_width: float = 0.12

var _tuft_mesh: ArrayMesh


func _ready() -> void:
	rebuild_field()


func rebuild_field() -> void:
	for child in get_children():
		child.queue_free()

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

			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.mesh = _tuft_mesh
			multimesh.instance_count = tufts_per_chunk

			var half_chunk: float = actual_chunk_size * 0.5
			for i in range(tufts_per_chunk):
				var local_x: float = rng.randf_range(-half_chunk, half_chunk)
				var local_z: float = rng.randf_range(-half_chunk, half_chunk)
				var rot_y: float = rng.randf_range(0.0, TAU)
				var scale_y: float = rng.randf_range(min_height, max_height)
				var scale_xz: float = rng.randf_range(0.85, 1.28)

				var basis := Basis(Vector3.UP, rot_y).scaled(Vector3(scale_xz, scale_y, scale_xz))
				var xform := Transform3D(basis, Vector3(local_x, 0.0, local_z))
				multimesh.set_instance_transform(i, xform)

			var chunk_node := MultiMeshInstance3D.new()
			chunk_node.name = "GrassChunk_%d_%d" % [cx, cz]
			chunk_node.position = chunk_center
			chunk_node.multimesh = multimesh
			chunk_node.material_override = grass_material
			chunk_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			chunk_node.visibility_range_end = max_render_distance
			chunk_node.visibility_range_end_margin = 4.0
			chunk_node.extra_cull_margin = 1.5
			add_child(chunk_node)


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

		# 5 vertices por lamina (base, meio com curvatura suave e ponta)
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
