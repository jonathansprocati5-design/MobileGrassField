class_name PlainTerrain
extends Node3D

## Gera a malha da planície com relevo suave nas bordas, depressão orgânica para o lago
## e algumas pedras low-poly na margem (também ajudam a recortar os raios de sol no cenário).

const FIELD_SIZE: float = 104.0
const GRID_RESOLUTION: int = 84
const LAKE_CENTER := Vector2(12.0, -18.0)
const LAKE_RADIUS_X: float = 12.5
const LAKE_RADIUS_Z: float = 9.5
const WATER_LEVEL: float = -0.22

@export var plain_material: ShaderMaterial
@export var water_material: ShaderMaterial


static func get_lake_signed_distance(x: float, z: float) -> float:
	var dx: float = x - LAKE_CENTER.x
	var dz: float = z - LAKE_CENTER.y
	var angle: float = atan2(dz, dx)
	# Deformação orgânica suave para a margem do lago não parecer um círculo artificial.
	var organic: float = 1.0 + 0.14 * sin(angle * 2.0 + 0.5) + 0.08 * cos(angle * 3.0 - 0.9) + 0.05 * sin(angle * 5.0 + 1.4)
	var nx: float = dx / (LAKE_RADIUS_X * organic)
	var nz: float = dz / (LAKE_RADIUS_Z * organic)
	return sqrt(nx * nx + nz * nz) - 1.0


static func get_height_at(x: float, z: float) -> float:
	# Planície levemente ondulada no centro e colinas suaves perto do horizonte para recortar luz e raios de sol.
	var gentle_roll: float = sin(x * 0.075) * cos(z * 0.068) * 0.38 + sin((x + z) * 0.042) * 0.25

	var dist_from_center: float = Vector2(x, z).length()
	var rim_factor: float = clampf((dist_from_center - 30.0) / 22.0, 0.0, 1.0)
	rim_factor = rim_factor * rim_factor * (3.0 - 2.0 * rim_factor)
	var rim_hills: float = rim_factor * (3.2 + 1.8 * sin(atan2(z, x) * 4.0 + 0.7) + 1.1 * cos(atan2(z, x) * 7.0 - 0.4))

	var base_height: float = gentle_roll + rim_hills

	# Bacia do lago: escava suavemente abaixo do nível da água.
	var lake_sdf: float = get_lake_signed_distance(x, z)
	if lake_sdf < 0.35:
		var t: float = clampf((0.35 - lake_sdf) / 1.35, 0.0, 1.0)
		var smooth_t: float = t * t * (3.0 - 2.0 * t)
		var lake_bed: float = lerpf(0.05, -1.75, clampf((-lake_sdf) / 0.85, 0.0, 1.0))
		base_height = lerpf(base_height, lake_bed, smooth_t)

	return base_height


static func get_normal_at(x: float, z: float) -> Vector3:
	const EPS: float = 0.35
	var h_l: float = get_height_at(x - EPS, z)
	var h_r: float = get_height_at(x + EPS, z)
	var h_d: float = get_height_at(x, z - EPS)
	var h_u: float = get_height_at(x, z + EPS)
	return Vector3(h_l - h_r, 2.0 * EPS, h_d - h_u).normalized()


func _ready() -> void:
	_build_ground_mesh()
	_build_water_mesh()
	_build_shore_rocks()


func _build_ground_mesh() -> void:
	if plain_material == null:
		var shader := load("res://shaders/stylized_plain.gdshader") as Shader
		plain_material = ShaderMaterial.new()
		plain_material.shader = shader

	var half: float = FIELD_SIZE * 0.5
	var step: float = FIELD_SIZE / float(GRID_RESOLUTION)
	var verts_per_side: int = GRID_RESOLUTION + 1

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	vertices.resize(verts_per_side * verts_per_side)
	normals.resize(verts_per_side * verts_per_side)
	uvs.resize(verts_per_side * verts_per_side)

	var idx: int = 0
	for gz in range(verts_per_side):
		var wz: float = -half + float(gz) * step
		var v_coord: float = float(gz) / float(GRID_RESOLUTION)
		for gx in range(verts_per_side):
			var wx: float = -half + float(gx) * step
			var u_coord: float = float(gx) / float(GRID_RESOLUTION)
			var wy: float = get_height_at(wx, wz)

			vertices[idx] = Vector3(wx, wy, wz)
			normals[idx] = get_normal_at(wx, wz)
			uvs[idx] = Vector2(u_coord, v_coord)
			idx += 1

	indices.resize(GRID_RESOLUTION * GRID_RESOLUTION * 6)
	var t_idx: int = 0
	for gz in range(GRID_RESOLUTION):
		for gx in range(GRID_RESOLUTION):
			var i0: int = gz * verts_per_side + gx
			var i1: int = i0 + 1
			var i2: int = i0 + verts_per_side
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
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var ground_mesh := ArrayMesh.new()
	ground_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var ground_node := MeshInstance3D.new()
	ground_node.name = "GroundSurface"
	ground_node.mesh = ground_mesh
	ground_node.material_override = plain_material
	ground_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(ground_node)


func _build_water_mesh() -> void:
	if water_material == null:
		var shader := load("res://shaders/stylized_water.gdshader") as Shader
		water_material = ShaderMaterial.new()
		water_material.shader = shader

	water_material.set_shader_parameter("lake_center", LAKE_CENTER)
	water_material.set_shader_parameter("lake_radii", Vector2(LAKE_RADIUS_X, LAKE_RADIUS_Z))

	var plane := PlaneMesh.new()
	plane.size = Vector2(LAKE_RADIUS_X * 2.8, LAKE_RADIUS_Z * 2.8)
	plane.subdivide_width = 24
	plane.subdivide_depth = 24

	var water_node := MeshInstance3D.new()
	water_node.name = "LakeWater"
	water_node.position = Vector3(LAKE_CENTER.x, WATER_LEVEL, LAKE_CENTER.y)
	water_node.mesh = plane
	water_node.material_override = water_material
	water_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water_node)


func _build_shore_rocks() -> void:
	# Algumas pedras estilizadas low-poly na margem do lago para dar escala e recortar raios de sol.
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.45, 0.46, 0.44)
	rock_mat.roughness = 0.92
	rock_mat.metallic = 0.0

	var rock_placements := [
		{ "pos": Vector2(21.5, -24.5), "scale": Vector3(2.4, 1.5, 2.0), "rot": 0.4 },
		{ "pos": Vector2(23.8, -22.2), "scale": Vector3(1.4, 1.0, 1.2), "rot": 1.3 },
		{ "pos": Vector2(4.2, -25.8), "scale": Vector3(2.8, 1.9, 2.1), "rot": 2.1 },
		{ "pos": Vector2(1.8, -14.2), "scale": Vector3(1.6, 0.9, 1.4), "rot": 0.9 },
		{ "pos": Vector2(22.2, -11.5), "scale": Vector3(1.9, 1.1, 1.5), "rot": 2.8 },
		{ "pos": Vector2(-14.0, -28.0), "scale": Vector3(3.4, 2.6, 2.8), "rot": 0.7 },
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
		rock.position = Vector3(p2.x, h + 0.15, p2.y)
		rock.rotation = Vector3(0.0, cfg["rot"], 0.0)
		rock.scale = cfg["scale"]
		rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(rock)


func _create_lowpoly_rock_mesh() -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 0.85
	sphere.height = 1.4
	sphere.radial_segments = 8
	sphere.rings = 5

	var st := SurfaceTool.new()
	st.create_from(sphere, 0)
	var mesh: ArrayMesh = st.commit()
	var mdt := MeshDataTool.new()
	mdt.create_from_surface(mesh, 0)

	for i in range(mdt.get_vertex_count()):
		var v: Vector3 = mdt.get_vertex(i)
		var n: float = sin(v.x * 3.7 + 0.5) * cos(v.z * 4.1 - 0.3) * 0.18 + sin(v.y * 5.2) * 0.10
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
