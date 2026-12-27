class_name WorldMeshes
extends RefCounted

## Constrói uma única vez as malhas low-poly compartilhadas por todos os chunks (GPU Instancing):
## grama (3 triângulos), carvalho/acácia, pinheiro, cacto e pedra.
## Todas preenchem ARRAY_COLOR com branco para que instance_color do MultiMesh defina a cor exata.

var grass_tuft_mesh: ArrayMesh
var oak_tree_mesh: ArrayMesh
var pine_tree_mesh: ArrayMesh
var cactus_mesh: ArrayMesh
var rock_mesh: ArrayMesh


func _init() -> void:
	grass_tuft_mesh = _build_grass_tuft_mesh(0.14)
	oak_tree_mesh = _build_oak_tree_mesh()
	pine_tree_mesh = _build_pine_tree_mesh()
	cactus_mesh = _build_cactus_mesh()
	rock_mesh = _build_rock_mesh()


func _build_grass_tuft_mesh(width: float) -> ArrayMesh:
	const BLADE_COUNT := 3
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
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

		for _n in range(3):
			normals.append(Vector3.UP)
			colors.append(Color(1.0, 1.0, 1.0, 1.0))

		indices.append(v_base + 0)
		indices.append(v_base + 2)
		indices.append(v_base + 1)

	return _commit_arrays(vertices, normals, uvs, colors, indices)


func _build_oak_tree_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Tronco de 5 lados (UV.x = 0.0 identifica tronco no shader stylized_tree.gdshader).
	_append_prism(st, Vector3(0.0, -0.25, 0.0), 0.34, 0.21, 3.05, 5, 0.0, 5.4)

	# 3 clusters facetados de copa (UV.x = 1.0 identifica folhagem).
	_append_icocluster(st, Vector3(0.0, 3.55, 0.0), Vector3(1.85, 1.38, 1.80), 6, 4, 1.0, 5.4)
	_append_icocluster(st, Vector3(0.95, 3.20, 0.55), Vector3(1.15, 0.95, 1.15), 6, 3, 1.0, 5.4)
	_append_icocluster(st, Vector3(-0.90, 3.15, -0.50), Vector3(1.20, 0.92, 1.10), 6, 3, 1.0, 5.4)

	st.generate_normals()
	return st.commit()


func _build_pine_tree_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Tronco estreito de 5 lados (UV.x = 0.0).
	_append_prism(st, Vector3(0.0, -0.25, 0.0), 0.28, 0.14, 2.25, 5, 0.0, 6.2)

	# 3 cones empilhados para pinheiro (UV.x = 1.0).
	_append_prism(st, Vector3(0.0, 1.55, 0.0), 1.95, 0.22, 2.25, 6, 1.0, 6.2)
	_append_prism(st, Vector3(0.0, 2.95, 0.0), 1.48, 0.14, 2.00, 6, 1.0, 6.2)
	_append_prism(st, Vector3(0.0, 4.20, 0.0), 0.98, 0.02, 1.85, 6, 1.0, 6.2)

	st.generate_normals()
	return st.commit()


func _build_cactus_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Coluna principal (UV.x = 1.0 para usar COLOR.rgb direto).
	_append_prism(st, Vector3(0.0, -0.15, 0.0), 0.28, 0.25, 2.85, 6, 1.0, 2.85)
	_append_cap(st, Vector3(0.0, 2.70, 0.0), 0.25, 6, 1.0, 2.85)

	# Braço esquerdo (base horizontal + coluna vertical).
	_append_prism_rotated(st, Vector3(-0.20, 1.45, 0.0), Vector3(0.0, 0.0, PI * 0.5), 0.17, 0.17, 0.52, 5, 1.0, 2.85)
	_append_prism(st, Vector3(-0.72, 1.38, 0.0), 0.17, 0.16, 0.95, 5, 1.0, 2.85)
	_append_cap(st, Vector3(-0.72, 2.33, 0.0), 0.16, 5, 1.0, 2.85)

	# Braço direito (um pouco mais alto).
	_append_prism_rotated(st, Vector3(0.20, 1.75, 0.0), Vector3(0.0, 0.0, -PI * 0.5), 0.16, 0.16, 0.48, 5, 1.0, 2.85)
	_append_prism(st, Vector3(0.68, 1.68, 0.0), 0.16, 0.15, 0.80, 5, 1.0, 2.85)
	_append_cap(st, Vector3(0.68, 2.48, 0.0), 0.15, 5, 1.0, 2.85)

	st.generate_normals()
	return st.commit()


func _build_rock_mesh() -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 0.85
	sphere.height = 1.35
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
		mdt.set_vertex_color(i, Color(1.0, 1.0, 1.0, 1.0))

	mesh.clear_surfaces()
	mdt.commit_to_surface(mesh)

	var flat_st := SurfaceTool.new()
	flat_st.create_from(mesh, 0)
	flat_st.generate_normals()
	return flat_st.commit()


func _append_prism(
	st: SurfaceTool,
	base_pos: Vector3,
	r_bottom: float,
	r_top: float,
	height: float,
	sides: int,
	uv_part: float,
	max_height: float
) -> void:
	_append_prism_rotated(st, base_pos, Vector3.ZERO, r_bottom, r_top, height, sides, uv_part, max_height)


func _append_prism_rotated(
	st: SurfaceTool,
	base_pos: Vector3,
	euler_rot: Vector3,
	r_bottom: float,
	r_top: float,
	height: float,
	sides: int,
	uv_part: float,
	max_height: float
) -> void:
	var xform := Transform3D(Basis.from_euler(euler_rot), base_pos)
	var white := Color(1.0, 1.0, 1.0, 1.0)

	for i in range(sides):
		var a0: float = (float(i) / float(sides)) * TAU
		var a1: float = (float(i + 1) / float(sides)) * TAU

		var p0: Vector3 = xform * Vector3(cos(a0) * r_bottom, 0.0, sin(a0) * r_bottom)
		var p1: Vector3 = xform * Vector3(cos(a1) * r_bottom, 0.0, sin(a1) * r_bottom)
		var p2: Vector3 = xform * Vector3(cos(a1) * r_top, height, sin(a1) * r_top)
		var p3: Vector3 = xform * Vector3(cos(a0) * r_top, height, sin(a0) * r_top)

		var u0: float = clampf(p0.y / max_height, 0.0, 1.0)
		var u1: float = clampf(p1.y / max_height, 0.0, 1.0)
		var u2: float = clampf(p2.y / max_height, 0.0, 1.0)
		var u3: float = clampf(p3.y / max_height, 0.0, 1.0)

		# Lateral (sentido anti-horário visto de fora para normais apontando para fora).
		_emit_tri(st, p0, p2, p1, Vector2(uv_part, u0), Vector2(uv_part, u2), Vector2(uv_part, u1), white)
		_emit_tri(st, p0, p3, p2, Vector2(uv_part, u0), Vector2(uv_part, u3), Vector2(uv_part, u2), white)

		# Base inferior para evitar buracos vistos de baixo nos cones do pinheiro.
		if r_bottom > 0.25:
			var center_b: Vector3 = xform * Vector3.ZERO
			var uc: float = clampf(center_b.y / max_height, 0.0, 1.0)
			_emit_tri(st, center_b, p0, p1, Vector2(uv_part, uc), Vector2(uv_part, u0), Vector2(uv_part, u1), white)


func _append_cap(
	st: SurfaceTool,
	center_pos: Vector3,
	radius: float,
	sides: int,
	uv_part: float,
	max_height: float
) -> void:
	var white := Color(1.0, 1.0, 1.0, 1.0)
	var tip: Vector3 = center_pos + Vector3(0.0, radius * 0.65, 0.0)
	var u_tip: float = clampf(tip.y / max_height, 0.0, 1.0)
	var u_base: float = clampf(center_pos.y / max_height, 0.0, 1.0)

	for i in range(sides):
		var a0: float = (float(i) / float(sides)) * TAU
		var a1: float = (float(i + 1) / float(sides)) * TAU
		var p0: Vector3 = center_pos + Vector3(cos(a0) * radius, 0.0, sin(a0) * radius)
		var p1: Vector3 = center_pos + Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)
		_emit_tri(st, p0, tip, p1, Vector2(uv_part, u_base), Vector2(uv_part, u_tip), Vector2(uv_part, u_base), white)


func _append_icocluster(
	st: SurfaceTool,
	center: Vector3,
	radii: Vector3,
	radial_segments: int,
	rings: int,
	uv_part: float,
	max_height: float
) -> void:
	var white := Color(1.0, 1.0, 1.0, 1.0)
	for r in range(rings):
		var v0: float = float(r) / float(rings)
		var v1: float = float(r + 1) / float(rings)
		var phi0: float = (v0 - 0.5) * PI
		var phi1: float = (v1 - 0.5) * PI

		for s in range(radial_segments):
			var t0: float = (float(s) / float(radial_segments)) * TAU
			var t1: float = (float(s + 1) / float(radial_segments)) * TAU

			var p0: Vector3 = _cluster_point(center, radii, phi0, t0)
			var p1: Vector3 = _cluster_point(center, radii, phi0, t1)
			var p2: Vector3 = _cluster_point(center, radii, phi1, t1)
			var p3: Vector3 = _cluster_point(center, radii, phi1, t0)

			var u0: float = clampf(p0.y / max_height, 0.0, 1.0)
			var u1: float = clampf(p1.y / max_height, 0.0, 1.0)
			var u2: float = clampf(p2.y / max_height, 0.0, 1.0)
			var u3: float = clampf(p3.y / max_height, 0.0, 1.0)

			_emit_tri(st, p0, p1, p2, Vector2(uv_part, u0), Vector2(uv_part, u1), Vector2(uv_part, u2), white)
			_emit_tri(st, p0, p2, p3, Vector2(uv_part, u0), Vector2(uv_part, u2), Vector2(uv_part, u3), white)


func _cluster_point(center: Vector3, radii: Vector3, phi: float, theta: float) -> Vector3:
	var cp: float = cos(phi)
	var sp: float = sin(phi)
	var dir := Vector3(cp * cos(theta), sp, cp * sin(theta))
	var jitter: float = 1.0 + 0.09 * sin(theta * 3.0 + phi * 2.0)
	return center + Vector3(dir.x * radii.x, dir.y * radii.y, dir.z * radii.z) * jitter


func _emit_tri(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	uv_a: Vector2,
	uv_b: Vector2,
	uv_c: Vector2,
	col: Color
) -> void:
	st.set_color(col)
	st.set_uv(uv_a)
	st.add_vertex(a)

	st.set_color(col)
	st.set_uv(uv_b)
	st.add_vertex(b)

	st.set_color(col)
	st.set_uv(uv_c)
	st.add_vertex(c)


func _commit_arrays(
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	colors: PackedColorArray,
	indices: PackedInt32Array
) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
