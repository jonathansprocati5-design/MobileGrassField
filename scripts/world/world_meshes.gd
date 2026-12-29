class_name WorldMeshes
extends RefCounted

## Constrói malhas procedurais compartilhadas (GPU Instancing) com 3 níveis reais de polígonos:
## 0 = Baixa, 1 = Média, 2 = Alta.
## Árvores agora usam troncos/galhos com casca (UV2.x = 0.0) e cartões de FOLHAS REAIS
## (UV2.x = 0.35 larga, 0.68 pinheiro, 1.0 palmeira) — zero esferas ou cones sólidos!

var polygon_quality: int = 1

var grass_tuft_mesh: ArrayMesh
var oak_tree_mesh: ArrayMesh
var pine_tree_mesh: ArrayMesh
var cactus_mesh: ArrayMesh
var acacia_tree_mesh: ArrayMesh
var palm_tree_mesh: ArrayMesh
var birch_tree_mesh: ArrayMesh
var tree_lod_mesh: ArrayMesh
var rock_mesh: ArrayMesh
var flower_mesh: ArrayMesh
var bush_mesh: ArrayMesh
var mushroom_mesh: ArrayMesh
var lilypad_mesh: ArrayMesh
var falling_leaf_mesh: ArrayMesh
var ore_vein_mesh: ArrayMesh
var crystal_mesh: ArrayMesh


func _init(init_quality: int = 1) -> void:
	falling_leaf_mesh = _build_falling_leaf_mesh()
	rebuild_for_polygon_quality(init_quality)


func rebuild_for_polygon_quality(tier: int) -> void:
	polygon_quality = clampi(tier, 0, 2)
	grass_tuft_mesh = _build_grass_tuft_mesh(0.14, polygon_quality)
	oak_tree_mesh = _build_oak_tree_mesh(polygon_quality)
	pine_tree_mesh = _build_pine_tree_mesh(polygon_quality)
	cactus_mesh = _build_cactus_mesh(polygon_quality)
	acacia_tree_mesh = _build_acacia_tree_mesh(polygon_quality)
	palm_tree_mesh = _build_palm_tree_mesh(polygon_quality)
	birch_tree_mesh = _build_birch_tree_mesh(polygon_quality)
	tree_lod_mesh = _build_tree_lod_mesh()
	rock_mesh = _build_rock_mesh(polygon_quality)
	ore_vein_mesh = _build_ore_vein_mesh(polygon_quality)
	crystal_mesh = _build_crystal_mesh()
	flower_mesh = _build_flower_mesh(polygon_quality)
	bush_mesh = _build_bush_mesh(polygon_quality)
	mushroom_mesh = _build_mushroom_mesh(polygon_quality)
	lilypad_mesh = _build_lilypad_mesh(polygon_quality)


func _build_grass_tuft_mesh(width: float, tier: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	var blade_count: int = 1 if tier == 0 else (3 if tier == 1 else 5)
	var segments: int = 2 if tier >= 2 else 1
	var half_w: float = width * 0.52

	for b in range(blade_count):
		var angle: float = deg_to_rad(float(b) * (360.0 / float(blade_count)) + 18.0)
		var rot := Basis(Vector3.UP, angle)
		var offset: Vector3 = rot * Vector3(0.0, 0.0, width * (0.0 if blade_count == 1 else 0.34))

		if segments == 1:
			var v_base: int = vertices.size()
			vertices.append(offset + rot * Vector3(-half_w, 0.0, 0.0))
			vertices.append(offset + rot * Vector3(half_w, 0.0, 0.0))
			vertices.append(offset + rot * Vector3(0.0, 1.0, 0.16))
			uvs.append(Vector2(0.0, 0.0))
			uvs.append(Vector2(1.0, 0.0))
			uvs.append(Vector2(0.5, 1.0))
			for _n in range(3):
				normals.append(Vector3.UP)
				colors.append(Color(1.0, 1.0, 1.0, 1.0))
			indices.append(v_base + 0)
			indices.append(v_base + 2)
			indices.append(v_base + 1)
		else:
			# Lâmina curvada em 2 segmentos (5 vértices, 3 triângulos).
			var v_base: int = vertices.size()
			var mid_w: float = half_w * 0.62
			vertices.append(offset + rot * Vector3(-half_w, 0.0, 0.0))
			vertices.append(offset + rot * Vector3(half_w, 0.0, 0.0))
			vertices.append(offset + rot * Vector3(-mid_w, 0.54, 0.08))
			vertices.append(offset + rot * Vector3(mid_w, 0.54, 0.08))
			vertices.append(offset + rot * Vector3(0.0, 1.05, 0.24))
			uvs.append(Vector2(0.0, 0.0))
			uvs.append(Vector2(1.0, 0.0))
			uvs.append(Vector2(0.15, 0.54))
			uvs.append(Vector2(0.85, 0.54))
			uvs.append(Vector2(0.5, 1.0))
			for _n in range(5):
				normals.append(Vector3.UP)
				colors.append(Color(1.0, 1.0, 1.0, 1.0))
			indices.append(v_base + 0)
			indices.append(v_base + 2)
			indices.append(v_base + 1)
			indices.append(v_base + 1)
			indices.append(v_base + 2)
			indices.append(v_base + 3)
			indices.append(v_base + 2)
			indices.append(v_base + 4)
			indices.append(v_base + 3)

	return _commit_arrays(vertices, normals, uvs, colors, indices)


func _build_oak_tree_mesh(tier: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides: int = 4 if tier == 0 else (6 if tier == 1 else 8)
	var max_h: float = 5.8

	# Tronco com base alargada e galhos orgânicos.
	_append_prism_uv2(st, Vector3(0.0, -0.25, 0.0), Vector3.ZERO, 0.44, 0.29, 1.15, sides, 0.0, max_h, 2.0)
	_append_prism_uv2(st, Vector3(0.0, 0.85, 0.0), Vector3(0.03, 0.0, -0.02), 0.29, 0.19, 2.15, sides, 0.0, max_h, 2.4)

	var branch_defs := [
		{ "base": Vector3(0.0, 2.35, 0.0), "rot": Vector3(0.46, 0.3, -0.62), "r0": 0.14, "r1": 0.07, "len": 1.75, "tip": Vector3(0.95, 3.55, 0.65) },
		{ "base": Vector3(0.0, 2.50, 0.0), "rot": Vector3(-0.42, 0.2, 0.58), "r0": 0.13, "r1": 0.06, "len": 1.65, "tip": Vector3(-0.92, 3.65, -0.58) },
		{ "base": Vector3(0.0, 2.70, 0.0), "rot": Vector3(-0.55, 0.0, -0.35), "r0": 0.12, "r1": 0.05, "len": 1.50, "tip": Vector3(0.45, 3.80, -0.82) },
		{ "base": Vector3(0.0, 2.65, 0.0), "rot": Vector3(0.50, 0.0, 0.42), "r0": 0.12, "r1": 0.05, "len": 1.55, "tip": Vector3(-0.55, 3.72, 0.84) },
	]
	var active_branches: int = 2 if tier == 0 else 4
	for i in range(active_branches):
		var bd: Dictionary = branch_defs[i]
		_append_prism_uv2(st, bd["base"], bd["rot"], float(bd["r0"]), float(bd["r1"]), float(bd["len"]), maxi(4, sides - 2), 0.0, max_h, 1.5)

	# Cachos cruzados de cartões de folhas reais (ZERO esferas!).
	var crown_center := Vector3(0.0, 3.75, 0.0)
	var cluster_centers: Array[Vector3] = [
		Vector3(0.0, 4.15, 0.0),
		Vector3(1.10, 3.55, 0.72),
		Vector3(-1.05, 3.60, -0.65),
		Vector3(0.52, 3.78, -0.98),
		Vector3(-0.62, 3.70, 0.96),
	]
	if tier >= 1:
		cluster_centers.append(Vector3(1.25, 3.85, -0.45))
		cluster_centers.append(Vector3(-1.22, 3.90, 0.42))
		cluster_centers.append(Vector3(0.10, 4.85, 0.15))
	if tier >= 2:
		cluster_centers.append(Vector3(0.85, 4.45, 0.60))
		cluster_centers.append(Vector3(-0.82, 4.40, -0.58))
		cluster_centers.append(Vector3(0.0, 3.35, 1.25))
		cluster_centers.append(Vector3(0.0, 3.40, -1.25))

	var cards_per_cluster: int = 2 if tier == 0 else 3
	for ci in range(cluster_centers.size()):
		var cc: Vector3 = cluster_centers[ci]
		var card_sz: float = 2.05 if ci == 0 else (1.72 if tier >= 1 else 2.15)
		_append_leaf_cluster(st, cc, crown_center, card_sz, cards_per_cluster, 0.35, max_h, float(ci) * 1.13)

	return st.commit()


func _build_pine_tree_mesh(tier: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides: int = 4 if tier == 0 else (6 if tier == 1 else 8)
	var max_h: float = 6.6

	_append_prism_uv2(st, Vector3(0.0, -0.25, 0.0), Vector3.ZERO, 0.32, 0.06, 6.15, sides, 0.0, max_h, 3.5)

	var tiers_count: int = 3 if tier == 0 else (5 if tier == 1 else 6)
	var cards_per_ring: int = 4 if tier == 0 else (6 if tier == 1 else 7)
	var crown_center := Vector3(0.0, 3.6, 0.0)

	for t_idx in range(tiers_count):
		var prog: float = float(t_idx) / float(maxi(tiers_count - 1, 1))
		var y_base: float = lerpf(1.75, 5.15, prog)
		var bough_len: float = lerpf(2.35, 1.05, prog)
		var bough_w: float = lerpf(1.85, 0.92, prog)
		var droop: float = lerpf(0.68, 0.36, prog)

		for c in range(cards_per_ring):
			var ang: float = float(c) * (TAU / float(cards_per_ring)) + float(t_idx) * 0.52
			var rad_dir := Vector3(cos(ang), 0.0, sin(ang))
			var side := Vector3(-rad_dir.z, 0.0, rad_dir.x)
			var p_inner: Vector3 = Vector3(0.0, y_base + 0.25, 0.0) + rad_dir * 0.08
			var p_outer: Vector3 = Vector3(0.0, y_base - droop, 0.0) + rad_dir * bough_len
			var nrm: Vector3 = ((p_inner + p_outer) * 0.5 - crown_center + Vector3(0.0, 1.4, 0.0)).normalized()
			_append_card_quad(st, p_inner, p_outer, side * (bough_w * 0.5), nrm, 0.68, max_h)

	# Ponteira vertical cruzada de agulhas no topo.
	for k in range(2):
		var a: float = float(k) * PI * 0.5 + 0.3
		var side := Vector3(cos(a) * 0.58, 0.0, sin(a) * 0.58)
		_append_card_quad(st, Vector3(0.0, 5.05, 0.0), Vector3(0.0, 6.45, 0.0), side, Vector3(0.0, 1.0, 0.0), 0.68, max_h)

	return st.commit()


func _build_acacia_tree_mesh(tier: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides: int = 4 if tier == 0 else (6 if tier == 1 else 8)
	var max_h: float = 5.1

	# Tronco inclinado + 3 galhos abertos em formato de guarda-chuva.
	_append_prism_uv2(st, Vector3(0.0, -0.25, 0.0), Vector3(0.08, 0.0, -0.14), 0.34, 0.20, 2.75, sides, 0.0, max_h, 2.5)
	var fork_top := Vector3(0.36, 2.42, 0.20)
	var arms := [
		{ "rot": Vector3(0.35, 0.0, -0.78), "len": 2.15, "tip": Vector3(1.85, 3.92, 0.72) },
		{ "rot": Vector3(-0.30, 0.0, 0.85), "len": 2.05, "tip": Vector3(-1.35, 3.85, -0.45) },
		{ "rot": Vector3(-0.78, 0.0, -0.20), "len": 1.85, "tip": Vector3(0.65, 3.80, -1.25) },
	]
	var arm_count: int = 2 if tier == 0 else 3
	for i in range(arm_count):
		var a: Dictionary = arms[i]
		_append_prism_uv2(st, fork_top, a["rot"], 0.14, 0.07, float(a["len"]), maxi(4, sides - 2), 0.0, max_h, 1.8)

	var crown_center := Vector3(0.15, 3.95, 0.0)
	var canopy_pts: Array[Vector3] = [
		Vector3(0.0, 4.18, 0.0),
		Vector3(1.75, 4.02, 0.65),
		Vector3(-1.32, 3.96, -0.45),
		Vector3(0.65, 3.90, -1.22),
		Vector3(-0.55, 3.95, 1.15),
	]
	if tier >= 1:
		canopy_pts.append(Vector3(1.10, 4.24, -0.85))
		canopy_pts.append(Vector3(-1.60, 4.08, 0.65))
		canopy_pts.append(Vector3(0.35, 4.30, 0.88))
	if tier >= 2:
		canopy_pts.append(Vector3(2.15, 3.92, -0.25))
		canopy_pts.append(Vector3(-0.20, 4.15, -1.55))

	# Cartões quase horizontais dando a silhueta achatada de acácia!
	for ci in range(canopy_pts.size()):
		var cc: Vector3 = canopy_pts[ci]
		var sz: float = 2.45 if tier == 0 else 2.15
		_append_flat_leaf_pad(st, cc, crown_center, sz, 2 if tier == 0 else 3, 0.35, max_h, float(ci) * 0.92)

	return st.commit()


func _build_birch_tree_mesh(tier: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides: int = 4 if tier == 0 else (6 if tier == 1 else 8)
	var max_h: float = 6.2

	_append_prism_uv2(st, Vector3(0.0, -0.25, 0.0), Vector3.ZERO, 0.25, 0.13, 4.45, sides, 0.0, max_h, 3.2)
	if tier >= 1:
		_append_prism_uv2(st, Vector3(0.0, 2.95, 0.0), Vector3(0.45, 0.0, -0.45), 0.09, 0.04, 1.45, 4, 0.0, max_h, 1.5)
		_append_prism_uv2(st, Vector3(0.0, 3.25, 0.0), Vector3(-0.42, 0.0, 0.50), 0.09, 0.04, 1.38, 4, 0.0, max_h, 1.5)

	var crown_center := Vector3(0.0, 4.45, 0.0)
	var pts: Array[Vector3] = [
		Vector3(0.0, 4.85, 0.0),
		Vector3(0.88, 4.15, 0.62),
		Vector3(-0.85, 4.25, -0.58),
		Vector3(0.45, 3.85, -0.82),
		Vector3(-0.52, 4.75, 0.72),
	]
	if tier >= 1:
		pts.append(Vector3(0.92, 4.75, -0.48))
		pts.append(Vector3(-0.88, 3.80, 0.65))
		pts.append(Vector3(0.0, 5.55, 0.0))
	if tier >= 2:
		pts.append(Vector3(0.65, 5.25, 0.58))
		pts.append(Vector3(-0.62, 5.20, -0.52))

	var cards: int = 2 if tier == 0 else 3
	for ci in range(pts.size()):
		_append_leaf_cluster(st, pts[ci], crown_center, 1.85 if tier >= 1 else 2.15, cards, 0.35, max_h, float(ci) * 1.27)

	return st.commit()


func _build_palm_tree_mesh(tier: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides: int = 4 if tier == 0 else (6 if tier == 1 else 7)
	var max_h: float = 5.9

	var segs: int = 3 if tier == 0 else (4 if tier == 1 else 6)
	var cur := Vector3(0.0, -0.20, 0.0)
	var cur_r: float = 0.28
	for s_i in range(segs):
		var t: float = float(s_i) / float(segs)
		var tilt_x: float = 0.05 + t * 0.08
		var tilt_z: float = 0.08 + t * 0.14
		var seg_len: float = 5.35 / float(segs)
		var next_r: float = lerpf(0.28, 0.13, float(s_i + 1) / float(segs))
		_append_prism_uv2(st, cur, Vector3(tilt_x, 0.0, tilt_z), cur_r, next_r, seg_len + 0.06, sides, 0.0, max_h, 0.85)
		cur += Basis.from_euler(Vector3(tilt_x, 0.0, tilt_z)) * Vector3(0.0, seg_len, 0.0)
		cur_r = next_r

	var top: Vector3 = cur
	var frond_count: int = 6 if tier == 0 else (8 if tier == 1 else 10)
	for i in range(frond_count):
		var ang: float = float(i) * (TAU / float(frond_count)) + 0.2
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var lift: float = 0.72 if (i % 2 == 0) else 0.35
		var reach: float = 2.65 if (i % 2 == 0) else 2.25
		var mid: Vector3 = top + dir * (reach * 0.52) + Vector3(0.0, lift, 0.0)
		var tip: Vector3 = top + dir * reach + Vector3(0.0, -0.78 if i % 2 == 0 else -1.05, 0.0)
		var n1 := Vector3(dir.x * 0.3, 1.0, dir.z * 0.3).normalized()
		var n2 := Vector3(dir.x * 0.5, 0.86, dir.z * 0.5).normalized()

		# Folha arqueada em 2 segmentos com textura palm_frond_card (UV2.x = 1.0).
		_append_uv_quad(st, top - side * 0.52, top + side * 0.52, mid + side * 0.62, mid - side * 0.62, Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.48), Vector2(0.0, 0.48), n1, 1.0, max_h)
		_append_uv_quad(st, mid - side * 0.62, mid + side * 0.62, tip + side * 0.36, tip - side * 0.36, Vector2(0.0, 0.48), Vector2(1.0, 0.48), Vector2(1.0, 0.0), Vector2(0.0, 0.0), n2, 1.0, max_h)

	return st.commit()


func _build_cactus_mesh(tier: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides: int = 5 if tier == 0 else (7 if tier == 1 else 9)
	var max_h: float = 3.0

	# Cacto usa UV2.x = 0.0 (textura estriada bark_tex multiplicada pelo verde da instância!).
	_append_prism_uv2(st, Vector3(0.0, -0.15, 0.0), Vector3.ZERO, 0.28, 0.24, 2.85, sides, 0.0, max_h, 2.2)
	_append_prism_uv2(st, Vector3(-0.20, 1.45, 0.0), Vector3(0.0, 0.0, PI * 0.5), 0.17, 0.16, 0.52, maxi(4, sides - 1), 0.0, max_h, 0.8)
	_append_prism_uv2(st, Vector3(-0.72, 1.38, 0.0), Vector3.ZERO, 0.17, 0.15, 0.96, maxi(4, sides - 1), 0.0, max_h, 1.1)
	_append_prism_uv2(st, Vector3(0.20, 1.75, 0.0), Vector3(0.0, 0.0, -PI * 0.5), 0.16, 0.15, 0.48, maxi(4, sides - 1), 0.0, max_h, 0.8)
	_append_prism_uv2(st, Vector3(0.68, 1.68, 0.0), Vector3.ZERO, 0.16, 0.14, 0.82, maxi(4, sides - 1), 0.0, max_h, 1.0)
	return st.commit()


func _build_tree_lod_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var max_h: float = 5.6
	_append_prism_uv2(st, Vector3(0.0, -0.2, 0.0), Vector3.ZERO, 0.30, 0.18, 2.8, 4, 0.0, max_h, 2.0)
	_append_leaf_cluster(st, Vector3(0.0, 3.85, 0.0), Vector3(0.0, 3.5, 0.0), 3.65, 3, 0.35, max_h, 0.4)
	return st.commit()


func _build_rock_mesh(tier: int) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 0.85
	sphere.height = 1.35
	sphere.radial_segments = 5 if tier == 0 else (7 if tier == 1 else 11)
	sphere.rings = 3 if tier == 0 else (4 if tier == 1 else 6)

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
		mdt.set_vertex_uv(i, Vector2(v.x * 0.5 + 0.5, v.z * 0.5 + 0.5))
		mdt.set_vertex_color(i, Color(1.0, 1.0, 1.0, 1.0))

	mesh.clear_surfaces()
	mdt.commit_to_surface(mesh)

	var flat_st := SurfaceTool.new()
	flat_st.create_from(mesh, 0)
	flat_st.generate_normals()
	return flat_st.commit()


func _build_ore_vein_mesh(tier: int) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 0.78
	sphere.height = 1.25
	sphere.radial_segments = 5 if tier == 0 else (7 if tier == 1 else 10)
	sphere.rings = 3 if tier == 0 else (4 if tier == 1 else 6)

	var st := SurfaceTool.new()
	st.create_from(sphere, 0)
	var mesh: ArrayMesh = st.commit()

	var mdt := MeshDataTool.new()
	mdt.create_from_surface(mesh, 0)
	for i in range(mdt.get_vertex_count()):
		var v: Vector3 = mdt.get_vertex(i)
		var j: float = sin(v.x * 5.2 + 0.9) * cos(v.z * 4.8 - 0.5) * 0.22 + cos(v.y * 6.0) * 0.10
		v *= (1.0 + j)
		if v.y < 0.0:
			v.y *= 0.45
		mdt.set_vertex(i, v)
		mdt.set_vertex_uv(i, Vector2(v.x * 0.9 + 0.5, v.y * 0.9 + v.z * 0.5))
		mdt.set_vertex_color(i, Color(1.0, 1.0, 1.0, 1.0))

	mesh.clear_surfaces()
	mdt.commit_to_surface(mesh)

	var flat_st := SurfaceTool.new()
	flat_st.create_from(mesh, 0)
	flat_st.generate_normals()
	return flat_st.commit()


func _build_crystal_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 3 pontas prismáticas anguladas formando um aglomerado de cristal luminoso.
	_append_prism_uv2(st, Vector3(0.0, -0.05, 0.0), Vector3(0.10, 0.0, -0.08), 0.22, 0.02, 1.15, 5, 0.0, 1.2, 1.0)
	_append_prism_uv2(st, Vector3(0.24, -0.05, 0.14), Vector3(-0.28, 0.5, -0.34), 0.16, 0.02, 0.85, 5, 0.0, 1.2, 1.0)
	_append_prism_uv2(st, Vector3(-0.22, -0.05, -0.16), Vector3(0.32, -0.4, 0.30), 0.15, 0.02, 0.78, 5, 0.0, 1.2, 1.0)
	return st.commit()


func _build_flower_mesh(tier: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var petals: int = 4 if tier == 0 else (5 if tier == 1 else 6)
	_append_prism_uv2(st, Vector3(0.0, 0.0, 0.0), Vector3.ZERO, 0.025, 0.018, 0.42, 4, 0.0, 0.55, 1.0)
	var head := Vector3(0.0, 0.42, 0.0)
	var white := Color(1.0, 1.0, 1.0, 1.0)
	for i in range(petals):
		var ang: float = float(i) * (TAU / float(petals))
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var p1: Vector3 = head + dir * 0.18 + side * 0.075 + Vector3(0.0, 0.05, 0.0)
		var p2: Vector3 = head + dir * 0.18 - side * 0.075 + Vector3(0.0, 0.05, 0.0)
		_emit_vert_full(st, head, Vector3.UP, Vector2(0.5, 0.5), Vector2(0.35, 0.8), white)
		_emit_vert_full(st, p1, Vector3.UP, Vector2(0.0, 1.0), Vector2(0.35, 1.0), white)
		_emit_vert_full(st, p2, Vector3.UP, Vector2(1.0, 1.0), Vector2(0.35, 1.0), white)
	return st.commit()


func _build_bush_mesh(tier: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Arbusto feito de cartões folhosos reais (UV2.x = 1.0 -> leaf_tex no stylized_flora.gdshader).
	var cards: int = 3 if tier == 0 else (4 if tier == 1 else 6)
	var sz: float = 1.05
	for i in range(cards):
		var ang: float = float(i) * (PI / float(cards)) + 0.18
		var side := Vector3(cos(ang) * sz * 0.55, 0.0, sin(ang) * sz * 0.55)
		var tilt := Vector3(-sin(ang) * 0.25, 0.0, cos(ang) * 0.25)
		var p_bot: Vector3 = Vector3(0.0, -0.04, 0.0) - tilt * 0.5
		var p_top: Vector3 = Vector3(0.0, sz * 0.85, 0.0) + tilt * 0.5
		_append_card_quad(st, p_bot, p_top, side, Vector3(0.0, 0.85, 0.0).normalized(), 1.0, 1.0)
	return st.commit()


func _build_mushroom_mesh(tier: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides: int = 5 if tier == 0 else (6 if tier == 1 else 8)
	_append_prism_uv2(st, Vector3(0.0, 0.0, 0.0), Vector3.ZERO, 0.06, 0.045, 0.22, sides, 0.0, 0.42, 1.0)
	_append_prism_uv2(st, Vector3(0.0, 0.20, 0.0), Vector3.ZERO, 0.22, 0.03, 0.18, sides, 0.35, 0.42, 1.0)
	return st.commit()


func _build_lilypad_mesh(tier: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var white := Color(1.0, 1.0, 1.0, 1.0)
	var center := Vector3(0.0, 0.04, 0.0)
	var seg: int = 5 if tier == 0 else (7 if tier == 1 else 10)
	for i in range(seg):
		var a0: float = (float(i) / float(seg + 1)) * TAU
		var a1: float = (float(i + 1) / float(seg + 1)) * TAU
		var p0 := Vector3(cos(a0) * 0.48, 0.04, sin(a0) * 0.48)
		var p1 := Vector3(cos(a1) * 0.48, 0.04, sin(a1) * 0.48)
		_emit_vert_full(st, center, Vector3.UP, Vector2(0.5, 0.5), Vector2(0.35, 0.5), white)
		_emit_vert_full(st, p1, Vector3.UP, Vector2(0.8, 0.8), Vector2(0.35, 0.8), white)
		_emit_vert_full(st, p0, Vector3.UP, Vector2(0.2, 0.8), Vector2(0.35, 0.8), white)
	return st.commit()


func _build_falling_leaf_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var white := Color(1.0, 1.0, 1.0, 1.0)
	var hw: float = 0.15
	var hh: float = 0.18
	_emit_vert_full(st, Vector3(-hw, 0.0, -hh), Vector3.UP, Vector2(0.0, 0.0), Vector2(0.0, 1.0), white)
	_emit_vert_full(st, Vector3(hw, 0.0, -hh), Vector3.UP, Vector2(1.0, 0.0), Vector2(0.0, 1.0), white)
	_emit_vert_full(st, Vector3(hw, 0.0, hh), Vector3.UP, Vector2(1.0, 1.0), Vector2(0.0, 0.0), white)
	_emit_vert_full(st, Vector3(-hw, 0.0, -hh), Vector3.UP, Vector2(0.0, 0.0), Vector2(0.0, 1.0), white)
	_emit_vert_full(st, Vector3(hw, 0.0, hh), Vector3.UP, Vector2(1.0, 1.0), Vector2(0.0, 0.0), white)
	_emit_vert_full(st, Vector3(-hw, 0.0, hh), Vector3.UP, Vector2(0.0, 1.0), Vector2(0.0, 0.0), white)
	return st.commit()


func _append_leaf_cluster(
	st: SurfaceTool,
	center: Vector3,
	crown_center: Vector3,
	card_size: float,
	cards: int,
	uv2_part: float,
	max_height: float,
	angle_seed: float
) -> void:
	var half: float = card_size * 0.5
	var nrm: Vector3 = (center - crown_center)
	if nrm.length_squared() < 0.001:
		nrm = Vector3.UP
	nrm = (nrm + Vector3(0.0, 0.85, 0.0)).normalized()

	for i in range(cards):
		var yaw: float = angle_seed + float(i) * (PI / float(cards))
		var tilt: float = 0.28 * sin(angle_seed * 1.7 + float(i) * 2.1)
		var rot := Basis.from_euler(Vector3(tilt, yaw, tilt * 0.6))
		var right: Vector3 = rot * Vector3(half, 0.0, 0.0)
		var up: Vector3 = rot * Vector3(0.0, half, 0.0)
		_append_card_quad(st, center - up, center + up, right, nrm, uv2_part, max_height)


func _append_flat_leaf_pad(
	st: SurfaceTool,
	center: Vector3,
	crown_center: Vector3,
	card_size: float,
	cards: int,
	uv2_part: float,
	max_height: float,
	angle_seed: float
) -> void:
	var half: float = card_size * 0.5
	var nrm: Vector3 = (center - crown_center + Vector3(0.0, 1.8, 0.0)).normalized()
	for i in range(cards):
		var yaw: float = angle_seed + float(i) * 1.05
		var pitch: float = 1.15 if i == 0 else (0.55 if i == 1 else 0.85)
		var rot := Basis.from_euler(Vector3(pitch, yaw, 0.14 * float(i - 1)))
		var right: Vector3 = rot * Vector3(half, 0.0, 0.0)
		var up: Vector3 = rot * Vector3(0.0, half * 0.88, 0.0)
		var off := Vector3(0.0, float(i) * 0.16, 0.0)
		_append_card_quad(st, center + off - up, center + off + up, right, nrm, uv2_part, max_height)


func _append_card_quad(
	st: SurfaceTool,
	p_bottom: Vector3,
	p_top: Vector3,
	half_right: Vector3,
	normal_dir: Vector3,
	uv2_part: float,
	max_height: float
) -> void:
	_append_uv_quad(
		st,
		p_bottom - half_right,
		p_bottom + half_right,
		p_top + half_right,
		p_top - half_right,
		Vector2(0.0, 1.0),
		Vector2(1.0, 1.0),
		Vector2(1.0, 0.0),
		Vector2(0.0, 0.0),
		normal_dir,
		uv2_part,
		max_height
	)


func _append_uv_quad(
	st: SurfaceTool,
	bl: Vector3,
	br: Vector3,
	tr: Vector3,
	tl: Vector3,
	uv_bl: Vector2,
	uv_br: Vector2,
	uv_tr: Vector2,
	uv_tl: Vector2,
	nrm: Vector3,
	uv2_part: float,
	max_height: float
) -> void:
	var white := Color(1.0, 1.0, 1.0, 1.0)
	var h_bl: float = clampf(bl.y / max_height, 0.0, 1.0)
	var h_br: float = clampf(br.y / max_height, 0.0, 1.0)
	var h_tr: float = clampf(tr.y / max_height, 0.0, 1.0)
	var h_tl: float = clampf(tl.y / max_height, 0.0, 1.0)

	_emit_vert_full(st, bl, nrm, uv_bl, Vector2(uv2_part, h_bl), white)
	_emit_vert_full(st, br, nrm, uv_br, Vector2(uv2_part, h_br), white)
	_emit_vert_full(st, tr, nrm, uv_tr, Vector2(uv2_part, h_tr), white)

	_emit_vert_full(st, bl, nrm, uv_bl, Vector2(uv2_part, h_bl), white)
	_emit_vert_full(st, tr, nrm, uv_tr, Vector2(uv2_part, h_tr), white)
	_emit_vert_full(st, tl, nrm, uv_tl, Vector2(uv2_part, h_tl), white)


func _append_prism_uv2(
	st: SurfaceTool,
	base_pos: Vector3,
	euler_rot: Vector3,
	r_bottom: float,
	r_top: float,
	height: float,
	sides: int,
	uv2_part: float,
	max_height: float,
	uv_v_repeat: float
) -> void:
	var xform := Transform3D(Basis.from_euler(euler_rot), base_pos)
	var white := Color(1.0, 1.0, 1.0, 1.0)

	for i in range(sides):
		var u0: float = float(i) / float(sides)
		var u1: float = float(i + 1) / float(sides)
		var a0: float = u0 * TAU
		var a1: float = u1 * TAU

		var p0: Vector3 = xform * Vector3(cos(a0) * r_bottom, 0.0, sin(a0) * r_bottom)
		var p1: Vector3 = xform * Vector3(cos(a1) * r_bottom, 0.0, sin(a1) * r_bottom)
		var p2: Vector3 = xform * Vector3(cos(a1) * r_top, height, sin(a1) * r_top)
		var p3: Vector3 = xform * Vector3(cos(a0) * r_top, height, sin(a0) * r_top)

		var n0: Vector3 = (xform.basis * Vector3(cos(a0), 0.12, sin(a0))).normalized()
		var n1: Vector3 = (xform.basis * Vector3(cos(a1), 0.12, sin(a1))).normalized()

		var h0: float = clampf(p0.y / max_height, 0.0, 1.0)
		var h1: float = clampf(p1.y / max_height, 0.0, 1.0)
		var h2: float = clampf(p2.y / max_height, 0.0, 1.0)
		var h3: float = clampf(p3.y / max_height, 0.0, 1.0)

		_emit_vert_full(st, p0, n0, Vector2(u0, 0.0), Vector2(uv2_part, h0), white)
		_emit_vert_full(st, p2, n1, Vector2(u1, uv_v_repeat), Vector2(uv2_part, h2), white)
		_emit_vert_full(st, p1, n1, Vector2(u1, 0.0), Vector2(uv2_part, h1), white)

		_emit_vert_full(st, p0, n0, Vector2(u0, 0.0), Vector2(uv2_part, h0), white)
		_emit_vert_full(st, p3, n0, Vector2(u0, uv_v_repeat), Vector2(uv2_part, h3), white)
		_emit_vert_full(st, p2, n1, Vector2(u1, uv_v_repeat), Vector2(uv2_part, h2), white)


func _emit_vert_full(
	st: SurfaceTool,
	pos: Vector3,
	nrm: Vector3,
	uv1: Vector2,
	uv2: Vector2,
	col: Color
) -> void:
	st.set_color(col)
	st.set_normal(nrm)
	st.set_uv(uv1)
	st.set_uv2(uv2)
	st.add_vertex(pos)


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
