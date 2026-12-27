class_name WorldChunk
extends Node3D

## Representa um chunk quadrado de terreno infinito (24x24 m).
## Agrupa terreno, água sob demanda, grama instanciada, árvores por bioma e pedras ocasionais.

const GROUND_CELLS: int = 14
const WATER_CELLS: int = 10
const TREE_GRID: int = 5

var chunk_coord: Vector2i = Vector2i.ZERO
var bounding_center: Vector3 = Vector3.ZERO
var bounding_radius: float = 20.0
var tree_colliders: PackedVector3Array = PackedVector3Array()

var _grass_node: MultiMeshInstance3D
var _grass_max_count: int = 0


func build(
	coord: Vector2i,
	gen: WorldGenerator,
	meshes: WorldMeshes,
	mats: Dictionary,
	spawn_xz: Vector2,
	grass_tufts_max: int
) -> void:
	chunk_coord = coord
	var size: float = WorldGenerator.CHUNK_SIZE
	var origin_x: float = float(coord.x) * size
	var origin_z: float = float(coord.y) * size
	position = Vector3(origin_x, 0.0, origin_z)
	name = "Chunk_%d_%d" % [coord.x, coord.y]

	var bounds_y: Vector2 = _build_ground_mesh(gen, mats["plain"], origin_x, origin_z, size)
	var min_y: float = bounds_y.x
	var max_y: float = bounds_y.y

	if min_y < WorldGenerator.WATER_LEVEL + 0.25:
		_build_water_mesh(gen, mats["water"], origin_x, origin_z, size)
		min_y = minf(min_y, WorldGenerator.WATER_LEVEL)
		max_y = maxf(max_y, WorldGenerator.WATER_LEVEL)

	_build_grass(gen, meshes.grass_tuft_mesh, mats["grass"], origin_x, origin_z, size, grass_tufts_max)
	var tree_top_y: float = _build_trees(gen, meshes, mats["tree"], origin_x, origin_z, size, spawn_xz)
	_build_rocks(gen, meshes.rock_mesh, mats["rock"], origin_x, origin_z, size, spawn_xz)

	max_y = maxf(max_y, tree_top_y)
	var half: float = size * 0.5
	var center_y: float = (min_y + max_y) * 0.5
	bounding_center = Vector3(origin_x + half, center_y, origin_z + half)
	var half_h: float = maxf((max_y - min_y) * 0.5 + 1.0, 2.0)
	bounding_radius = sqrt(half * half + half * half + half_h * half_h)


func update_grass_lod(dist_to_cam: float, density_scale: float, max_grass_dist: float) -> void:
	if _grass_node == null or _grass_max_count <= 0:
		return

	if dist_to_cam > max_grass_dist + 16.0:
		_grass_node.visible = false
		return

	_grass_node.visible = true
	var lod_factor: float = 1.0
	if dist_to_cam > 42.0:
		lod_factor = 0.26
	elif dist_to_cam > 24.0:
		lod_factor = 0.56

	var mm: MultiMesh = _grass_node.multimesh
	if mm != null:
		var target_count: int = maxi(0, int(round(float(_grass_max_count) * density_scale * lod_factor)))
		if mm.visible_instance_count != target_count:
			mm.visible_instance_count = target_count


func _build_ground_mesh(
	gen: WorldGenerator,
	mat: Material,
	origin_x: float,
	origin_z: float,
	size: float
) -> Vector2:
	var verts_side: int = GROUND_CELLS + 1
	var step: float = size / float(GROUND_CELLS)

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	vertices.resize(verts_side * verts_side)
	normals.resize(verts_side * verts_side)
	colors.resize(verts_side * verts_side)

	var min_y: float = 9999.0
	var max_y: float = -9999.0
	var idx: int = 0

	for gz in range(verts_side):
		var local_z: float = float(gz) * step
		var wz: float = origin_z + local_z
		for gx in range(verts_side):
			var local_x: float = float(gx) * step
			var wx: float = origin_x + local_x
			var wy: float = gen.get_height(wx, wz)
			var n: Vector3 = gen.get_normal(wx, wz)

			min_y = minf(min_y, wy)
			max_y = maxf(max_y, wy)

			vertices[idx] = Vector3(local_x, wy, local_z)
			normals[idx] = n
			colors[idx] = gen.get_ground_color_srgb(wx, wz, wy, n.y).srgb_to_linear()
			idx += 1

	indices.resize(GROUND_CELLS * GROUND_CELLS * 6)
	var t_idx: int = 0
	for gz in range(GROUND_CELLS):
		for gx in range(GROUND_CELLS):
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
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var node := MeshInstance3D.new()
	node.name = "GroundMesh"
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

	return Vector2(min_y, max_y)


func _build_water_mesh(
	gen: WorldGenerator,
	mat: Material,
	origin_x: float,
	origin_z: float,
	size: float
) -> void:
	var verts_side: int = WATER_CELLS + 1
	var step: float = size / float(WATER_CELLS)

	var grid_h := PackedFloat32Array()
	grid_h.resize(verts_side * verts_side)
	var idx: int = 0
	for gz in range(verts_side):
		var wz: float = origin_z + float(gz) * step
		for gx in range(verts_side):
			var wx: float = origin_x + float(gx) * step
			grid_h[idx] = gen.get_height(wx, wz)
			idx += 1

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	var water_y: float = WorldGenerator.WATER_LEVEL
	var cutoff: float = water_y + 0.35

	for gz in range(WATER_CELLS):
		var lz0: float = float(gz) * step
		var lz1: float = lz0 + step
		for gx in range(WATER_CELLS):
			var h00: float = grid_h[gz * verts_side + gx]
			var h10: float = grid_h[gz * verts_side + gx + 1]
			var h01: float = grid_h[(gz + 1) * verts_side + gx]
			var h11: float = grid_h[(gz + 1) * verts_side + gx + 1]

			# Omite células completamente secas para zero overdraw fora de lagos/rios.
			if h00 >= cutoff and h10 >= cutoff and h01 >= cutoff and h11 >= cutoff:
				continue

			var lx0: float = float(gx) * step
			var lx1: float = lx0 + step
			var v_base: int = vertices.size()

			vertices.append(Vector3(lx0, water_y, lz0))
			vertices.append(Vector3(lx1, water_y, lz0))
			vertices.append(Vector3(lx0, water_y, lz1))
			vertices.append(Vector3(lx1, water_y, lz1))

			uvs.append(Vector2(clampf((water_y - h00) / 2.2, 0.0, 1.0), 0.0))
			uvs.append(Vector2(clampf((water_y - h10) / 2.2, 0.0, 1.0), 0.0))
			uvs.append(Vector2(clampf((water_y - h01) / 2.2, 0.0, 1.0), 0.0))
			uvs.append(Vector2(clampf((water_y - h11) / 2.2, 0.0, 1.0), 0.0))

			for _n in range(4):
				normals.append(Vector3.UP)

			indices.append(v_base + 0)
			indices.append(v_base + 1)
			indices.append(v_base + 2)
			indices.append(v_base + 1)
			indices.append(v_base + 3)
			indices.append(v_base + 2)

	if vertices.is_empty():
		return

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var node := MeshInstance3D.new()
	node.name = "WaterMesh"
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _build_grass(
	gen: WorldGenerator,
	tuft_mesh: ArrayMesh,
	mat: Material,
	origin_x: float,
	origin_z: float,
	size: float,
	tufts_max: int
) -> void:
	var rng: RandomNumberGenerator = gen.get_chunk_rng(chunk_coord.x, chunk_coord.y, 101)
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var min_y: float = 9999.0
	var max_y: float = -9999.0

	for _i in range(tufts_max):
		var lx: float = rng.randf_range(0.0, size)
		var lz: float = rng.randf_range(0.0, size)
		var wx: float = origin_x + lx
		var wz: float = origin_z + lz

		var wy: float = gen.get_height(wx, wz)
		if wy < WorldGenerator.WATER_LEVEL + 0.22:
			continue

		var n: Vector3 = gen.get_normal(wx, wz)
		if n.y < 0.78:
			continue

		var info: Dictionary = gen.get_grass_info(wx, wz, wy, n.y)
		var density: float = info["density"]
		if density <= 0.01 or rng.randf() > density:
			continue

		var rot_y: float = rng.randf_range(0.0, TAU)
		var scale_y: float = rng.randf_range(0.32, 0.72)
		var scale_xz: float = rng.randf_range(0.88, 1.32)

		var basis := Basis(Vector3.UP, rot_y).scaled(Vector3(scale_xz, scale_y, scale_xz))
		transforms.append(Transform3D(basis, Vector3(lx, wy, lz)))

		var base_c: Color = info["color_srgb"]
		var tint_shift: float = rng.randf_range(-0.04, 0.04)
		var varied := Color(
			clampf(base_c.r + tint_shift * 0.8, 0.0, 1.0),
			clampf(base_c.g + tint_shift, 0.0, 1.0),
			clampf(base_c.b + tint_shift * 0.4, 0.0, 1.0),
			1.0
		)
		colors.append(varied.srgb_to_linear())

		min_y = minf(min_y, wy)
		max_y = maxf(max_y, wy + scale_y)

	if transforms.is_empty():
		return

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = tuft_mesh
	mm.instance_count = transforms.size()

	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_color(i, colors[i])

	var node := MultiMeshInstance3D.new()
	node.name = "GrassMultiMesh"
	node.multimesh = mm
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(
		Vector3(-0.5, min_y - 0.2, -0.5),
		Vector3(size + 1.0, maxf(max_y - min_y, 0.5) + 0.8, size + 1.0)
	)
	add_child(node)

	_grass_node = node
	_grass_max_count = transforms.size()


func _build_trees(
	gen: WorldGenerator,
	meshes: WorldMeshes,
	mat: Material,
	origin_x: float,
	origin_z: float,
	size: float,
	spawn_xz: Vector2
) -> float:
	var rng: RandomNumberGenerator = gen.get_chunk_rng(chunk_coord.x, chunk_coord.y, 202)
	var cell_size: float = size / float(TREE_GRID)
	var max_top_y: float = -9999.0

	var bucket_xforms := [[], [], []]
	var bucket_colors := [[], [], []]
	var bucket_custom := [[], [], []]
	var bucket_min_y := [9999.0, 9999.0, 9999.0]
	var bucket_max_y := [-9999.0, -9999.0, -9999.0]
	var approx_heights := [5.4, 6.2, 2.9]

	for cz in range(TREE_GRID):
		for cx in range(TREE_GRID):
			var lx: float = (float(cx) + rng.randf_range(0.18, 0.82)) * cell_size
			var lz: float = (float(cz) + rng.randf_range(0.18, 0.82)) * cell_size
			var wx: float = origin_x + lx
			var wz: float = origin_z + lz

			# Evita árvore em cima do ponto inicial do jogador.
			if Vector2(wx, wz).distance_squared_to(spawn_xz) < 25.0:
				continue

			var wy: float = gen.get_height(wx, wz)
			var n: Vector3 = gen.get_normal(wx, wz)
			var spec: Dictionary = gen.get_tree_spec(wx, wz, wy, n.y, rng)
			var kind: int = spec["kind"]
			if kind < 0:
				continue

			var rot_y: float = rng.randf_range(0.0, TAU)
			var s: Vector3 = spec["scale"]
			var basis := Basis(Vector3.UP, rot_y).scaled(s)

			var fol_lin: Color = (spec["foliage_srgb"] as Color).srgb_to_linear()
			var bark_lin: Color = (spec["bark_srgb"] as Color).srgb_to_linear()
			var custom := Color(bark_lin.r, bark_lin.g, bark_lin.b, float(spec["snow_cap"]))

			bucket_xforms[kind].append(Transform3D(basis, Vector3(lx, wy, lz)))
			bucket_colors[kind].append(fol_lin)
			bucket_custom[kind].append(custom)

			var top_y: float = wy + approx_heights[kind] * s.y
			bucket_min_y[kind] = minf(bucket_min_y[kind], wy - 0.3)
			bucket_max_y[kind] = maxf(bucket_max_y[kind], top_y)
			max_top_y = maxf(max_top_y, top_y)

			tree_colliders.append(Vector3(wx, wz, float(spec["trunk_radius"])))

	var node_names := ["OakMultiMesh", "PineMultiMesh", "CactusMultiMesh"]
	var mesh_refs: Array[ArrayMesh] = [meshes.oak_tree_mesh, meshes.pine_tree_mesh, meshes.cactus_mesh]

	for k in range(3):
		var xforms: Array = bucket_xforms[k]
		if xforms.is_empty():
			continue

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = mesh_refs[k]
		mm.instance_count = xforms.size()

		var cols: Array = bucket_colors[k]
		var custs: Array = bucket_custom[k]
		for i in range(xforms.size()):
			mm.set_instance_transform(i, xforms[i])
			mm.set_instance_color(i, cols[i])
			mm.set_instance_custom_data(i, custs[i])

		var node := MultiMeshInstance3D.new()
		node.name = node_names[k]
		node.multimesh = mm
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		node.custom_aabb = AABB(
			Vector3(-3.0, bucket_min_y[k], -3.0),
			Vector3(size + 6.0, maxf(bucket_max_y[k] - bucket_min_y[k], 1.0) + 1.0, size + 6.0)
		)
		add_child(node)

	return max_top_y


func _build_rocks(
	gen: WorldGenerator,
	rock_mesh: ArrayMesh,
	mat: Material,
	origin_x: float,
	origin_z: float,
	size: float,
	spawn_xz: Vector2
) -> void:
	var rng: RandomNumberGenerator = gen.get_chunk_rng(chunk_coord.x, chunk_coord.y, 303)
	var rock_attempts: int = rng.randi_range(0, 3)
	if rock_attempts == 0:
		return

	var xforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var min_y: float = 9999.0
	var max_y: float = -9999.0

	for _i in range(rock_attempts):
		var lx: float = rng.randf_range(1.5, size - 1.5)
		var lz: float = rng.randf_range(1.5, size - 1.5)
		var wx: float = origin_x + lx
		var wz: float = origin_z + lz

		if Vector2(wx, wz).distance_squared_to(spawn_xz) < 16.0:
			continue

		var wy: float = gen.get_height(wx, wz)
		if wy < WorldGenerator.WATER_LEVEL - 0.15:
			continue

		var rot_y: float = rng.randf_range(0.0, TAU)
		var sx: float = rng.randf_range(0.65, 1.55)
		var sy: float = rng.randf_range(0.45, 1.15)
		var sz: float = rng.randf_range(0.65, 1.50)

		var basis := Basis(Vector3.UP, rot_y).scaled(Vector3(sx, sy, sz))
		xforms.append(Transform3D(basis, Vector3(lx, wy + 0.08, lz)))

		var biome: int = gen.get_dominant_biome(wx, wz)
		var rock_srgb := Color(0.46, 0.48, 0.47)
		if biome == WorldGenerator.Biome.DESERT:
			rock_srgb = Color(0.68, 0.54, 0.36)
		elif biome == WorldGenerator.Biome.SAVANNA:
			rock_srgb = Color(0.56, 0.50, 0.42)
		elif biome == WorldGenerator.Biome.SNOWY:
			rock_srgb = Color(0.58, 0.62, 0.68)

		colors.append(rock_srgb.srgb_to_linear())
		min_y = minf(min_y, wy - 0.3)
		max_y = maxf(max_y, wy + sy + 0.8)

	if xforms.is_empty():
		return

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = rock_mesh
	mm.instance_count = xforms.size()

	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])

	var node := MultiMeshInstance3D.new()
	node.name = "RockMultiMesh"
	node.multimesh = mm
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	node.custom_aabb = AABB(
		Vector3(-2.0, min_y, -2.0),
		Vector3(size + 4.0, maxf(max_y - min_y, 1.0) + 0.5, size + 4.0)
	)
	add_child(node)
