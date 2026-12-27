class_name PlainTerrain
extends Node3D

## Terreno da planície dividido em chunks (4x4) para frustum culling eficiente:
## o que está atrás da câmera não é renderizado.
## O lago fica centralizado em (0, 0) e aparece por completo com margem natural de areia.

const FIELD_SIZE: float = 104.0
const TERRAIN_CHUNKS_PER_AXIS: int = 4
const CELLS_PER_CHUNK: int = 18

const LAKE_CENTER := Vector2(0.0, 0.0)
const LAKE_RADIUS_X: float = 12.5
const LAKE_RADIUS_Z: float = 10.5
const WATER_LEVEL: float = -0.25

@export var plain_material: ShaderMaterial
@export var water_material: ShaderMaterial


static func get_lake_signed_distance(x: float, z: float) -> float:
	var dx: float = x - LAKE_CENTER.x
	var dz: float = z - LAKE_CENTER.y
	var angle: float = atan2(dz, dx)
	# Contorno orgânico suave mantendo o lago totalmente centralizado e visível.
	var organic: float = 1.0 + 0.10 * sin(angle * 2.0 + 0.4) + 0.06 * cos(angle * 3.0 - 0.8) + 0.04 * sin(angle * 5.0 + 1.2)
	var nx: float = dx / (LAKE_RADIUS_X * organic)
	var nz: float = dz / (LAKE_RADIUS_Z * organic)
	return sqrt(nx * nx + nz * nz) - 1.0


static func get_height_at(x: float, z: float) -> float:
	var dist_from_center: float = Vector2(x, z).length()

	# Área plana suave ao redor do lago; colinas só aparecem longe nas bordas (> 30m)
	# para nunca cortar nem esconder nenhuma parte do lago.
	var gentle_roll: float = sin(x * 0.07) * cos(z * 0.065) * 0.22
	var lake_flat_mask: float = clampf((dist_from_center - 15.0) / 10.0, 0.0, 1.0)
	var base_height: float = 0.22 + gentle_roll * lake_flat_mask

	var rim_factor: float = clampf((dist_from_center - 31.0) / 20.0, 0.0, 1.0)
	rim_factor = rim_factor * rim_factor * (3.0 - 2.0 * rim_factor)
	var rim_hills: float = rim_factor * (3.0 + 1.4 * sin(atan2(z, x) * 4.0 + 0.6) + 0.8 * cos(atan2(z, x) * 6.0 - 0.5))
	base_height += rim_hills

	# Bacia completa do lago: desce suavemente da margem (sdf=0.22) até o fundo (-1.9m).
	var lake_sdf: float = get_lake_signed_distance(x, z)
	if lake_sdf < 0.28:
		var shore_t: float = clampf((0.28 - lake_sdf) / 0.68, 0.0, 1.0)
		shore_t = shore_t * shore_t * (3.0 - 2.0 * shore_t)
		var deep_t: float = clampf((-lake_sdf) / 0.75, 0.0, 1.0)
		var bed_y: float = lerpf(-0.35, -1.90, deep_t)
		base_height = lerpf(base_height, bed_y, shore_t)

	return base_height


static func get_normal_at(x: float, z: float) -> Vector3:
	const EPS: float = 0.4
	var h_l: float = get_height_at(x - EPS, z)
	var h_r: float = get_height_at(x + EPS, z)
	var h_d: float = get_height_at(x, z - EPS)
	var h_u: float = get_height_at(x, z + EPS)
	return Vector3(h_l - h_r, 2.0 * EPS, h_d - h_u).normalized()


func _ready() -> void:
	_build_ground_chunks()
	_build_water_mesh()
	_build_shore_rocks()


func _build_ground_chunks() -> void:
	if plain_material == null:
		var shader := load("res://shaders/stylized_plain.gdshader") as Shader
		plain_material = ShaderMaterial.new()
		plain_material.shader = shader

	var half: float = FIELD_SIZE * 0.5
	var chunk_world_size: float = FIELD_SIZE / float(TERRAIN_CHUNKS_PER_AXIS)
	var step: float = chunk_world_size / float(CELLS_PER_CHUNK)
	var verts_side: int = CELLS_PER_CHUNK + 1

	for cz in range(TERRAIN_CHUNKS_PER_AXIS):
		for cx in range(TERRAIN_CHUNKS_PER_AXIS):
			var start_x: float = -half + float(cx) * chunk_world_size
			var start_z: float = -half + float(cz) * chunk_world_size

			var vertices := PackedVector3Array()
			var normals := PackedVector3Array()
			var indices := PackedInt32Array()

			vertices.resize(verts_side * verts_side)
			normals.resize(verts_side * verts_side)

			var idx: int = 0
			for gz in range(verts_side):
				var wz: float = start_z + float(gz) * step
				for gx in range(verts_side):
					var wx: float = start_x + float(gx) * step
					var wy: float = get_height_at(wx, wz)
					vertices[idx] = Vector3(wx - start_x, wy, wz - start_z)
					normals[idx] = get_normal_at(wx, wz)
					idx += 1

			indices.resize(CELLS_PER_CHUNK * CELLS_PER_CHUNK * 6)
			var t_idx: int = 0
			for gz in range(CELLS_PER_CHUNK):
				for gx in range(CELLS_PER_CHUNK):
					var i0: int = gz * verts_side + gx
					var i1: int = i0 + 1
					var i2: int = i0 + verts_side
					var i3: int = i2 + 1

					indices[t_idx + 0] = i0
					indices[t_idx + 1] = i1
					indices[t_idx + 2] = i2
					indices[t_idx + 3] = i1
					indices[t_idx + 4] = i3
					indices[t_idx + 5] = i2
					t_idx += 6

			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = vertices
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_INDEX] = indices

			var chunk_mesh := ArrayMesh.new()
			chunk_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

			var chunk_node := MeshInstance3D.new()
			chunk_node.name = "GroundChunk_%d_%d" % [cx, cz]
			chunk_node.position = Vector3(start_x, 0.0, start_z)
			chunk_node.mesh = chunk_mesh
			chunk_node.material_override = plain_material
			chunk_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(chunk_node)


func _build_water_mesh() -> void:
	if water_material == null:
		var shader := load("res://shaders/stylized_water.gdshader") as Shader
		water_material = ShaderMaterial.new()
		water_material.shader = shader

	water_material.set_shader_parameter("lake_center", LAKE_CENTER)
	water_material.set_shader_parameter("lake_radii", Vector2(LAKE_RADIUS_X, LAKE_RADIUS_Z))

	# Disco oval exato cobrindo toda a bacia do lago com folga limpa para se encaixar sob a margem.
	var plane := PlaneMesh.new()
	plane.size = Vector2(LAKE_RADIUS_X * 2.55, LAKE_RADIUS_Z * 2.55)
	plane.subdivide_width = 16
	plane.subdivide_depth = 16

	var water_node := MeshInstance3D.new()
	water_node.name = "LakeWater"
	water_node.position = Vector3(LAKE_CENTER.x, WATER_LEVEL, LAKE_CENTER.y)
	water_node.mesh = plane
	water_node.material_override = water_material
	water_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water_node)


func _build_shore_rocks() -> void:
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.46, 0.47, 0.44)
	rock_mat.roughness = 0.94
	rock_mat.metallic = 0.0

	# Pedras distribuídas na margem do lago centralizado (0, 0), criando silhuetas bonitas para os raios de sol.
	var rock_placements := [
		{ "pos": Vector2(-11.5, -8.5), "scale": Vector3(2.3, 1.5, 1.9), "rot": 0.5 },
		{ "pos": Vector2(-13.2, -6.4), "scale": Vector3(1.3, 0.9, 1.2), "rot": 1.6 },
		{ "pos": Vector2(10.8, -9.2), "scale": Vector3(2.6, 1.8, 2.0), "rot": 2.2 },
		{ "pos": Vector2(13.4, 3.8), "scale": Vector3(1.8, 1.0, 1.5), "rot": 0.9 },
		{ "pos": Vector2(-12.6, 6.2), "scale": Vector3(1.7, 1.0, 1.4), "rot": 2.7 },
	]

	var rock_mesh := _create_lowpoly_rock_mesh()
	for i in range(rock_placements.size()):
		var cfg: Dictionary = rock_placements[i]
		var p2: Vector2 = cfg["pos"]
		var h: float = get_height_at(p2.x, p2.y)

		var rock := MeshInstance3D.new()
		rock.name = "ShoreRock_%d" % i
		rock.mesh = rock_mesh
		rock.material_override = rock_mat
		rock.position = Vector3(p2.x, h + 0.1, p2.y)
		rock.rotation = Vector3(0.0, cfg["rot"], 0.0)
		rock.scale = cfg["scale"]
		rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(rock)


func _create_lowpoly_rock_mesh() -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 0.85
	sphere.height = 1.4
	sphere.radial_segments = 7
	sphere.rings = 4

	var st := SurfaceTool.new()
	st.create_from(sphere, 0)
	var mesh: ArrayMesh = st.commit()
	var mdt := MeshDataTool.new()
	mdt.create_from_surface(mesh, 0)

	for i in range(mdt.get_vertex_count()):
		var v: Vector3 = mdt.get_vertex(i)
		var n: float = sin(v.x * 3.7 + 0.5) * cos(v.z * 4.1 - 0.3) * 0.16 + sin(v.y * 5.2) * 0.09
		v *= (1.0 + n)
		if v.y < 0.0:
			v.y *= 0.55
		mdt.set_vertex(i, v)

	mesh.clear_surfaces()
	mdt.commit_to_surface(mesh)

	var flat_st := SurfaceTool.new()
	flat_st.create_from(mesh, 0)
	flat_st.generate_normals()
	return flat_st.commit()
