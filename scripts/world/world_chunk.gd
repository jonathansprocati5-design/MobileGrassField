class_name WorldChunk
extends Node3D

## Representa um chunk quadrado de terreno infinito (24x24 m).
## Separa cálculo matemático puro em CPU (thread-safe para WorkerThreadPool) da montagem SceneTree.
## Suporta densidade de polígonos variável (ground_cells / water_cells), UVs/UV2s para blend de
## 4 texturas de terreno, copas de árvores para folhas caindo, flora texturizada, POIs e coleta.

const TREE_GRID: int = 5
const TREE_KIND_COUNT: int = 6

var chunk_coord: Vector2i = Vector2i.ZERO
var world_origin_xz: Vector2 = Vector2.ZERO
var bounding_center: Vector3 = Vector3.ZERO
var bounding_radius: float = 20.0
var local_min_max_y: Vector2 = Vector2.ZERO

# Colisores em coordenadas absolutas de mundo: Vector3(world_x, world_z, radius).
var static_colliders: PackedVector3Array = PackedVector3Array()
var bridge_boxes: Array[Dictionary] = []
var harvestables: Array[Dictionary] = []
var tree_canopies: Array[Dictionary] = []
var npc_spawns_world: Array[Dictionary] = []
var station_anchors: Array[Dictionary] = []
var poi_data: Dictionary = {}
var cave_data: Dictionary = {}

var _grass_node: MultiMeshInstance3D
var _grass_max_count: int = 0
var _tree_detail_nodes: Array[MultiMeshInstance3D] = []
var _tree_lod_node: MultiMeshInstance3D
var _rock_node: MultiMeshInstance3D
var _ore_node: MultiMeshInstance3D
var _crystal_node: MultiMeshInstance3D
var _flora_nodes: Array[MultiMeshInstance3D] = []
var _mm_groups: Dictionary = {}
var _harvest_map: Dictionary = {}
var _windmill_blades: Node3D
var _relic_node: Node3D
var _relic_id: String = ""
var _relic_base_y: float = 0.0
var _poi_lights: Array[OmniLight3D] = []
var _poi_light_base_energies: Array[float] = []
var _cave_lights: Array[OmniLight3D] = []
var _cave_light_base_energies: Array[float] = []
var _poi_emissive_nodes: Array[MeshInstance3D] = []
var _anim_time: float = 0.0
var _showing_lod: bool = false


static func compute_chunk_data(
	coord: Vector2i,
	gen: WorldGenerator,
	spawn_xz: Vector2,
	grass_tufts_max: int,
	harvested_snapshot: Dictionary,
	ground_cells: int = 14,
	water_cells: int = 10,
	excavations_snapshot: Array = []
) -> Dictionary:
	var chunk_sz: float = WorldGenerator.CHUNK_SIZE
	var origin_x: float = float(coord.x) * chunk_sz
	var origin_z: float = float(coord.y) * chunk_sz
	var step: float = chunk_sz / float(ground_cells)
	var verts_side: int = ground_cells + 1
	var h_side: int = ground_cells + 3

	var nearby_pois: Array[Dictionary] = gen.get_pois_near_box(origin_x, origin_x + chunk_sz, origin_z, origin_z + chunk_sz)
	var nearby_caves: Array[Dictionary] = gen.get_caves_near_box(origin_x, origin_x + chunk_sz, origin_z, origin_z + chunk_sz)

	var local_excavations: Array = []
	for ex in excavations_snapshot:
		var ex_x: float = float(ex["x"])
		var ex_z: float = float(ex["z"])
		var ex_r: float = float(ex["radius"]) + step * 2.0
		if ex_x + ex_r >= origin_x - step and ex_x - ex_r <= origin_x + chunk_sz + step and ex_z + ex_r >= origin_z - step and ex_z - ex_r <= origin_z + chunk_sz + step:
			local_excavations.append(ex)

	var h_grid := PackedFloat32Array()
	h_grid.resize(h_side * h_side)
	var h_idx: int = 0
	for gz in range(h_side):
		var wz: float = origin_z + float(gz - 1) * step
		for gx in range(h_side):
			var wx: float = origin_x + float(gx - 1) * step
			h_grid[h_idx] = gen.get_height_with_features(wx, wz, nearby_pois, nearby_caves, local_excavations)
			h_idx += 1

	var w_grid := PackedFloat32Array()
	w_grid.resize(verts_side * verts_side * WorldGenerator.BIOME_COUNT)
	var dom_grid := PackedInt32Array()
	dom_grid.resize(verts_side * verts_side)
	var ny_grid := PackedFloat32Array()
	ny_grid.resize(verts_side * verts_side)

	var ground_verts := PackedVector3Array()
	var ground_norms := PackedVector3Array()
	var ground_cols := PackedColorArray()
	var ground_uvs := PackedVector2Array()
	var ground_uv2s := PackedVector2Array()
	var ground_indices := PackedInt32Array()
	ground_verts.resize(verts_side * verts_side)
	ground_norms.resize(verts_side * verts_side)
	ground_cols.resize(verts_side * verts_side)
	ground_uvs.resize(verts_side * verts_side)
	ground_uv2s.resize(verts_side * verts_side)

	var min_y: float = 9999.0
	var max_y: float = -9999.0
	var v_idx: int = 0
	var inv_2step: float = 1.0 / (2.0 * step)

	for gz in range(verts_side):
		var lz: float = float(gz) * step
		var wz: float = origin_z + lz
		for gx in range(verts_side):
			var lx: float = float(gx) * step
			var wx: float = origin_x + lx

			var hc: float = h_grid[(gz + 1) * h_side + (gx + 1)]
			var hl: float = h_grid[(gz + 1) * h_side + gx]
			var hr: float = h_grid[(gz + 1) * h_side + (gx + 2)]
			var hd: float = h_grid[gz * h_side + (gx + 1)]
			var hu: float = h_grid[(gz + 2) * h_side + (gx + 1)]
			var n := Vector3((hl - hr) * inv_2step, 1.0, (hd - hu) * inv_2step).normalized()

			var climate: Dictionary = gen.sample_climate(wx, wz)
			var weights: PackedFloat32Array = climate["weights"]
			var dom: int = int(climate["dominant"])
			if hc > 9.5:
				dom = WorldGenerator.Biome.SNOWY

			var dry_carve: bool = gen.is_water_suppressed(wx, wz, nearby_caves, local_excavations)

			var w_base: int = v_idx * WorldGenerator.BIOME_COUNT
			for b in range(WorldGenerator.BIOME_COUNT):
				w_grid[w_base + b] = weights[b]
			dom_grid[v_idx] = dom
			ny_grid[v_idx] = n.y

			min_y = minf(min_y, hc)
			max_y = maxf(max_y, hc)

			ground_verts[v_idx] = Vector3(lx, hc, lz)
			ground_norms[v_idx] = n
			ground_cols[v_idx] = gen.get_ground_color_from_weights(weights, hc, n.y, dry_carve).srgb_to_linear()
			ground_uvs[v_idx] = Vector2(wx, wz) * 0.28

			if dry_carve:
				ground_uv2s[v_idx] = Vector2(-1.0, 0.0)
			else:
				var sand_w: float = clampf(weights[WorldGenerator.Biome.DESERT], 0.0, 1.0)
				if hc < WorldGenerator.WATER_LEVEL + 0.58:
					sand_w = maxf(sand_w, clampf((WorldGenerator.WATER_LEVEL + 0.58 - hc) / 0.65, 0.0, 1.0))
				var snow_w: float = clampf(weights[WorldGenerator.Biome.SNOWY], 0.0, 1.0)
				if hc > 8.6:
					snow_w = maxf(snow_w, clampf((hc - 8.6) / 2.2, 0.0, 1.0))
				ground_uv2s[v_idx] = Vector2(sand_w, snow_w)
			v_idx += 1

	ground_indices.resize(ground_cells * ground_cells * 6)
	var t_idx: int = 0
	for gz in range(ground_cells):
		for gx in range(ground_cells):
			var i0: int = gz * verts_side + gx
			var i1: int = i0 + 1
			var i2: int = i0 + verts_side
			var i3: int = i2 + 1
			ground_indices[t_idx + 0] = i0
			ground_indices[t_idx + 1] = i1
			ground_indices[t_idx + 2] = i2
			ground_indices[t_idx + 3] = i1
			ground_indices[t_idx + 4] = i3
			ground_indices[t_idx + 5] = i2
			t_idx += 6

	# Água condicional (suprimida em ravinas secas, cavernas e escavações)
	var water_verts := PackedVector3Array()
	var water_norms := PackedVector3Array()
	var water_uvs := PackedVector2Array()
	var water_indices := PackedInt32Array()

	if min_y < WorldGenerator.WATER_LEVEL + 0.35:
		var w_step: float = chunk_sz / float(water_cells)
		var w_side: int = water_cells + 1
		var w_heights := PackedFloat32Array()
		w_heights.resize(w_side * w_side)
		for gz in range(w_side):
			var lz: float = float(gz) * w_step
			for gx in range(w_side):
				var lx: float = float(gx) * w_step
				w_heights[gz * w_side + gx] = _sample_h_grid(h_grid, h_side, lx, lz, step, ground_cells)

		var cutoff: float = WorldGenerator.WATER_LEVEL + 0.35
		for gz in range(water_cells):
			var lz0: float = float(gz) * w_step
			var lz1: float = lz0 + w_step
			var wz_mid: float = origin_z + (lz0 + lz1) * 0.5
			for gx in range(water_cells):
				var h00: float = w_heights[gz * w_side + gx]
				var h10: float = w_heights[gz * w_side + gx + 1]
				var h01: float = w_heights[(gz + 1) * w_side + gx]
				var h11: float = w_heights[(gz + 1) * w_side + gx + 1]
				if h00 >= cutoff and h10 >= cutoff and h01 >= cutoff and h11 >= cutoff:
					continue
				var lx0: float = float(gx) * w_step
				var lx1: float = lx0 + w_step
				var wx_mid: float = origin_x + (lx0 + lx1) * 0.5
				if gen.is_water_suppressed(wx_mid, wz_mid, nearby_caves, local_excavations):
					continue
				var vb: int = water_verts.size()
				water_verts.append(Vector3(lx0, WorldGenerator.WATER_LEVEL, lz0))
				water_verts.append(Vector3(lx1, WorldGenerator.WATER_LEVEL, lz0))
				water_verts.append(Vector3(lx0, WorldGenerator.WATER_LEVEL, lz1))
				water_verts.append(Vector3(lx1, WorldGenerator.WATER_LEVEL, lz1))
				water_uvs.append(Vector2(clampf((WorldGenerator.WATER_LEVEL - h00) / 2.2, 0.0, 1.0), 0.0))
				water_uvs.append(Vector2(clampf((WorldGenerator.WATER_LEVEL - h10) / 2.2, 0.0, 1.0), 0.0))
				water_uvs.append(Vector2(clampf((WorldGenerator.WATER_LEVEL - h01) / 2.2, 0.0, 1.0), 0.0))
				water_uvs.append(Vector2(clampf((WorldGenerator.WATER_LEVEL - h11) / 2.2, 0.0, 1.0), 0.0))
				for _n in range(4):
					water_norms.append(Vector3.UP)
				water_indices.append(vb + 0)
				water_indices.append(vb + 1)
				water_indices.append(vb + 2)
				water_indices.append(vb + 1)
				water_indices.append(vb + 3)
				water_indices.append(vb + 2)

	var own_poi: Dictionary = {}
	for poi in nearby_pois:
		var pp: Vector3 = poi["pos"]
		if pp.x >= origin_x and pp.x < origin_x + chunk_sz and pp.z >= origin_z and pp.z < origin_z + chunk_sz:
			own_poi = poi
			break

	var own_cave: Dictionary = {}
	for cv in nearby_caves:
		var cp: Vector3 = cv["pos"]
		if cp.x >= origin_x and cp.x < origin_x + chunk_sz and cp.z >= origin_z and cp.z < origin_z + chunk_sz:
			own_cave = cv
			break

	var bridge_spec: Dictionary = gen.get_river_bridge_spec(coord.x, coord.y, nearby_pois)
	if not bridge_spec.is_empty():
		var bwp: Vector3 = bridge_spec["world_pos"]
		if gen.is_water_suppressed(bwp.x, bwp.z, nearby_caves, local_excavations):
			bridge_spec = {}

	# Árvores + registro das copas para folhas caindo
	var colliders := PackedVector3Array()
	var harvest_records: Array[Dictionary] = []
	var canopies: Array[Dictionary] = []
	var tree_xforms: Array = []
	var tree_colors: Array = []
	var tree_customs: Array = []
	var tree_min_y: Array = []
	var tree_max_y: Array = []
	for _k in range(TREE_KIND_COUNT):
		tree_xforms.append([])
		tree_colors.append([])
		tree_customs.append([])
		tree_min_y.append(9999.0)
		tree_max_y.append(-9999.0)

	var lod_xforms: Array[Transform3D] = []
	var lod_colors: Array[Color] = []
	var lod_customs: Array[Color] = []
	var shade_spots: Array[Vector3] = []

	var approx_heights := [5.8, 6.6, 3.0, 5.1, 5.9, 6.2]
	var canopy_offsets := [3.9, 3.7, 0.0, 3.9, 5.1, 4.5]
	var tree_rng: RandomNumberGenerator = gen.get_chunk_rng(coord.x, coord.y, 202)
	var cell_size: float = chunk_sz / float(TREE_GRID)
	var max_top_y: float = max_y

	for cz in range(TREE_GRID):
		for cx in range(TREE_GRID):
			var lx: float = (float(cx) + tree_rng.randf_range(0.18, 0.82)) * cell_size
			var lz: float = (float(cz) + tree_rng.randf_range(0.18, 0.82)) * cell_size
			var wx: float = origin_x + lx
			var wz: float = origin_z + lz

			if Vector2(wx, wz).distance_squared_to(spawn_xz) < 25.0:
				continue
			if _inside_any_poi(wx, wz, nearby_pois, 0.96):
				continue
			if gen.is_water_suppressed(wx, wz, nearby_caves, local_excavations):
				continue

			var wy: float = _sample_h_grid(h_grid, h_side, lx, lz, step, ground_cells)
			var ny: float = _sample_scalar_grid(ny_grid, verts_side, lx, lz, step, ground_cells)
			var biome: int = _sample_dom_grid(dom_grid, verts_side, lx, lz, step)
			var spec: Dictionary = gen.get_tree_spec(biome, wy, ny, tree_rng)
			var kind: int = int(spec["kind"])
			if kind < 0:
				continue

			var hid: String = "t_%d_%d_%d_%d" % [coord.x, coord.y, cx, cz]
			var already_gone: bool = bool(harvested_snapshot.get(hid, false))

			var rot_y: float = tree_rng.randf_range(0.0, TAU)
			var s: Vector3 = spec["scale"]
			var xform := Transform3D(Basis(Vector3.UP, rot_y).scaled(s), Vector3(lx, wy, lz))
			var fol_srgb: Color = spec["foliage_srgb"]
			var fol_lin: Color = fol_srgb.srgb_to_linear()
			var bark_lin: Color = (spec["bark_srgb"] as Color).srgb_to_linear()
			var custom := Color(bark_lin.r, bark_lin.g, bark_lin.b, float(spec["snow_cap"]))

			var mm_idx: int = (tree_xforms[kind] as Array).size()
			if already_gone:
				xform = Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(lx, wy, lz))

			tree_xforms[kind].append(xform)
			tree_colors[kind].append(fol_lin)
			tree_customs[kind].append(custom)

			if not already_gone:
				lod_xforms.append(Transform3D(Basis(Vector3.UP, rot_y).scaled(s), Vector3(lx, wy, lz)))
				lod_colors.append(fol_lin)
				lod_customs.append(custom)
				shade_spots.append(Vector3(lx, lz, 2.5 * s.x))
				if kind != 2:
					canopies.append({
						"id": hid,
						"world_pos": Vector3(wx, wy + float(canopy_offsets[kind]) * s.y, wz),
						"radius": 2.15 * s.x,
						"color_srgb": fol_srgb,
					})

			var top_y: float = wy + float(approx_heights[kind]) * s.y
			tree_min_y[kind] = minf(float(tree_min_y[kind]), wy - 0.3)
			tree_max_y[kind] = maxf(float(tree_max_y[kind]), top_y)
			max_top_y = maxf(max_top_y, top_y)

			var col_idx: int = colliders.size()
			colliders.append(Vector3(wx, wz, 0.0 if already_gone else float(spec["trunk_radius"])))
			harvest_records.append({
				"id": hid,
				"kind": "wood",
				"world_pos": Vector3(wx, wy + 1.0, wz),
				"mm_group": "tree_%d" % kind,
				"mm_idx": mm_idx,
				"collider_idx": col_idx,
			})

	# Pedras
	var rock_rng: RandomNumberGenerator = gen.get_chunk_rng(coord.x, coord.y, 303)
	var rock_xforms: Array[Transform3D] = []
	var rock_colors: Array[Color] = []
	var rock_attempts: int = rock_rng.randi_range(0, 3)
	for ri in range(rock_attempts):
		var lx: float = rock_rng.randf_range(1.5, chunk_sz - 1.5)
		var lz: float = rock_rng.randf_range(1.5, chunk_sz - 1.5)
		var wx: float = origin_x + lx
		var wz: float = origin_z + lz
		if Vector2(wx, wz).distance_squared_to(spawn_xz) < 16.0 or _inside_any_poi(wx, wz, nearby_pois, 0.92):
			continue
		if gen.is_water_suppressed(wx, wz, nearby_caves, local_excavations):
			continue
		var wy: float = _sample_h_grid(h_grid, h_side, lx, lz, step, ground_cells)
		if wy < WorldGenerator.WATER_LEVEL - 0.15:
			continue
		var hid: String = "r_%d_%d_%d" % [coord.x, coord.y, ri]
		var already_gone: bool = bool(harvested_snapshot.get(hid, false))
		var rot_y: float = rock_rng.randf_range(0.0, TAU)
		var sx: float = rock_rng.randf_range(0.65, 1.50)
		var sy: float = rock_rng.randf_range(0.45, 1.15)
		var sz: float = rock_rng.randf_range(0.65, 1.45)
		var xform := Transform3D(Basis(Vector3.UP, rot_y).scaled(Vector3(sx, sy, sz)), Vector3(lx, wy + 0.08, lz))
		if already_gone:
			xform = Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(lx, wy, lz))

		var biome: int = _sample_dom_grid(dom_grid, verts_side, lx, lz, step)
		var rock_srgb := Color(0.68, 0.70, 0.69)
		if biome == WorldGenerator.Biome.DESERT:
			rock_srgb = Color(0.84, 0.68, 0.46)
		elif biome == WorldGenerator.Biome.SAVANNA:
			rock_srgb = Color(0.74, 0.66, 0.56)
		elif biome == WorldGenerator.Biome.SNOWY:
			rock_srgb = Color(0.78, 0.82, 0.88)

		var r_idx: int = rock_xforms.size()
		rock_xforms.append(xform)
		rock_colors.append(rock_srgb.srgb_to_linear())
		var col_idx: int = colliders.size()
		colliders.append(Vector3(wx, wz, 0.0 if already_gone else 0.72 * maxf(sx, sz)))
		harvest_records.append({
			"id": hid,
			"kind": "stone",
			"world_pos": Vector3(wx, wy + 0.5, wz),
			"mm_group": "rock",
			"mm_idx": r_idx,
			"collider_idx": col_idx,
		})

	# Veios de Minério (Carvão, Ferro, Ouro) e Cristais em Cavernas, Ravinas e Encostas
	var ore_xforms: Array[Transform3D] = []
	var ore_colors: Array[Color] = []
	var crys_xforms: Array[Transform3D] = []
	var crys_colors: Array[Color] = []
	var ore_color_map := {
		"coal": Color(0.24, 0.26, 0.30),
		"iron_ore": Color(0.86, 0.60, 0.42),
		"gold_ore": Color(1.0, 0.84, 0.22),
	}

	if not own_cave.is_empty():
		var cave_rng: RandomNumberGenerator = gen.get_chunk_rng(coord.x, coord.y, 616)
		var cpos: Vector3 = own_cave["pos"]
		var cyaw: float = float(own_cave["yaw"])
		var cfloor: float = float(own_cave["floor_y"])
		var cbasis := Basis(Vector3.UP, cyaw)
		var cave_kinds: Array[String] = ["coal", "coal", "coal", "iron_ore", "iron_ore", "iron_ore", "gold_ore", "gold_ore"]
		for oi in range(cave_kinds.size()):
			# Distribui pelos lados e fundo da câmara, evitando a entrada em +Z (PI * 0.5)
			var ang: float = lerpf(-PI * 0.88, PI * 0.88, float(oi) / float(cave_kinds.size() - 1)) + PI
			ang += cave_rng.randf_range(-0.14, 0.14)
			var rad: float = cave_rng.randf_range(4.8, 7.6)
			var loc_v := Vector3(sin(ang) * rad, 0.0, cos(ang) * rad)
			if loc_v.z > 2.2 and absf(loc_v.x) < 3.4:
				loc_v.z = -absf(loc_v.z)
			var w_off: Vector3 = cbasis * loc_v
			var wx: float = cpos.x + w_off.x
			var wz: float = cpos.z + w_off.z
			var wy: float = cfloor + 0.08
			var lx: float = wx - origin_x
			var lz: float = wz - origin_z
			var hid: String = "oc_%d_%d_%d" % [coord.x, coord.y, oi]
			var already_gone: bool = bool(harvested_snapshot.get(hid, false))
			var sc: float = cave_rng.randf_range(0.88, 1.32)
			var xf := Transform3D(Basis(Vector3.UP, cave_rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * cave_rng.randf_range(0.85, 1.25), sc)), Vector3(lx, wy, lz))
			if already_gone:
				xf = Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(lx, wy, lz))
			var o_idx: int = ore_xforms.size()
			var okind: String = cave_kinds[oi]
			ore_xforms.append(xf)
			ore_colors.append((ore_color_map[okind] as Color).srgb_to_linear())
			var col_idx: int = colliders.size()
			colliders.append(Vector3(wx, wz, 0.0 if already_gone else 0.58 * sc))
			harvest_records.append({
				"id": hid,
				"kind": okind,
				"world_pos": Vector3(wx, wy + 0.55, wz),
				"mm_group": "ore",
				"mm_idx": o_idx,
				"collider_idx": col_idx,
			})

		for ci in range(3):
			var c_ang: float = lerpf(-0.95, 0.95, float(ci) / 2.0) + PI
			var c_rad: float = cave_rng.randf_range(3.6, 6.4)
			var loc_c := Vector3(sin(c_ang) * c_rad, 0.0, cos(c_ang) * c_rad)
			var w_off: Vector3 = cbasis * loc_c
			var wx: float = cpos.x + w_off.x
			var wz: float = cpos.z + w_off.z
			var wy: float = cfloor + 0.05
			var lx: float = wx - origin_x
			var lz: float = wz - origin_z
			var hid: String = "cc_%d_%d_%d" % [coord.x, coord.y, ci]
			var already_gone: bool = bool(harvested_snapshot.get(hid, false))
			var sc: float = cave_rng.randf_range(0.85, 1.28)
			var xf := Transform3D(Basis(Vector3.UP, cave_rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * 1.12, sc)), Vector3(lx, wy, lz))
			if already_gone:
				xf = Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(lx, wy, lz))
			var c_idx: int = crys_xforms.size()
			var c_col := Color(0.28, 0.94, 1.0) if ci != 1 else Color(0.70, 0.46, 1.0)
			crys_xforms.append(xf)
			crys_colors.append(c_col.srgb_to_linear())
			var col_idx: int = colliders.size()
			colliders.append(Vector3(wx, wz, 0.0 if already_gone else 0.42 * sc))
			harvest_records.append({
				"id": hid,
				"kind": "crystal",
				"world_pos": Vector3(wx, wy + 0.65, wz),
				"mm_group": "crystal",
				"mm_idx": c_idx,
				"collider_idx": col_idx,
			})

	var ravine_rng: RandomNumberGenerator = gen.get_chunk_rng(coord.x, coord.y, 626)
	var rav_ore_count: int = 0
	var cliff_ore_count: int = 0
	for ri in range(22):
		if rav_ore_count >= 6 and cliff_ore_count >= 2:
			break
		var lx: float = ravine_rng.randf_range(1.2, chunk_sz - 1.2)
		var lz: float = ravine_rng.randf_range(1.2, chunk_sz - 1.2)
		var wx: float = origin_x + lx
		var wz: float = origin_z + lz
		if Vector2(wx, wz).distance_squared_to(spawn_xz) < 16.0 or _inside_any_poi(wx, wz, nearby_pois, 0.95):
			continue
		var rav_f: float = gen.get_ravine_factor(wx, wz)
		var wy: float = _sample_h_grid(h_grid, h_side, lx, lz, step, ground_cells)
		var ny: float = _sample_scalar_grid(ny_grid, verts_side, lx, lz, step, ground_cells)

		var is_ravine_spot: bool = (rav_f > 0.24 and rav_ore_count < 6)
		var is_cliff_spot: bool = (not is_ravine_spot and cliff_ore_count < 2 and ny < 0.76 and wy > WorldGenerator.WATER_LEVEL + 1.0 and ravine_rng.randf() < 0.35)
		if not is_ravine_spot and not is_cliff_spot:
			continue

		var hid: String = "or_%d_%d_%d" % [coord.x, coord.y, ri]
		var already_gone: bool = bool(harvested_snapshot.get(hid, false))
		var sc: float = ravine_rng.randf_range(0.75, 1.22)
		var xf := Transform3D(Basis(Vector3.UP, ravine_rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * ravine_rng.randf_range(0.85, 1.2), sc)), Vector3(lx, wy + 0.05, lz))
		if already_gone:
			xf = Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(lx, wy, lz))

		var roll_o: float = ravine_rng.randf()
		if is_ravine_spot and wy < -1.8 and roll_o < 0.16:
			var c_idx: int = crys_xforms.size()
			crys_xforms.append(xf)
			crys_colors.append(Color(0.30, 0.92, 1.0).srgb_to_linear())
			var col_idx: int = colliders.size()
			colliders.append(Vector3(wx, wz, 0.0 if already_gone else 0.42 * sc))
			harvest_records.append({
				"id": hid,
				"kind": "crystal",
				"world_pos": Vector3(wx, wy + 0.6, wz),
				"mm_group": "crystal",
				"mm_idx": c_idx,
				"collider_idx": col_idx,
			})
			rav_ore_count += 1
		else:
			var okind: String = "coal"
			if is_ravine_spot:
				if wy < -1.6 and roll_o < 0.34:
					okind = "gold_ore"
				elif roll_o < 0.72:
					okind = "iron_ore"
				rav_ore_count += 1
			else:
				okind = "iron_ore" if roll_o < 0.42 else "coal"
				cliff_ore_count += 1
			var o_idx: int = ore_xforms.size()
			ore_xforms.append(xf)
			ore_colors.append((ore_color_map[okind] as Color).srgb_to_linear())
			var col_idx: int = colliders.size()
			colliders.append(Vector3(wx, wz, 0.0 if already_gone else 0.55 * sc))
			harvest_records.append({
				"id": hid,
				"kind": okind,
				"world_pos": Vector3(wx, wy + 0.52, wz),
				"mm_group": "ore",
				"mm_idx": o_idx,
				"collider_idx": col_idx,
			})

	# Flora secundária
	var flora_rng: RandomNumberGenerator = gen.get_chunk_rng(coord.x, coord.y, 404)
	var flower_xforms: Array[Transform3D] = []
	var flower_cols: Array[Color] = []
	var flower_cust: Array[Color] = []
	var bush_xforms: Array[Transform3D] = []
	var bush_cols: Array[Color] = []
	var bush_cust: Array[Color] = []
	var mush_xforms: Array[Transform3D] = []
	var mush_cols: Array[Color] = []
	var mush_cust: Array[Color] = []
	var lily_xforms: Array[Transform3D] = []
	var lily_cols: Array[Color] = []
	var lily_cust: Array[Color] = []

	var flower_palette := [
		Color(1.0, 0.88, 0.24),
		Color(0.98, 0.42, 0.44),
		Color(0.96, 0.96, 0.98),
		Color(0.68, 0.52, 0.98),
		Color(1.0, 0.66, 0.80),
	]
	var stem_lin := Color(0.22, 0.52, 0.16).srgb_to_linear()

	for fi in range(28):
		var lx: float = flora_rng.randf_range(0.6, chunk_sz - 0.6)
		var lz: float = flora_rng.randf_range(0.6, chunk_sz - 0.6)
		var wx: float = origin_x + lx
		var wz: float = origin_z + lz
		if _inside_any_poi(wx, wz, nearby_pois, 0.88):
			continue
		if gen.is_water_suppressed(wx, wz, nearby_caves, local_excavations):
			continue
		var wy: float = _sample_h_grid(h_grid, h_side, lx, lz, step, ground_cells)
		var biome: int = _sample_dom_grid(dom_grid, verts_side, lx, lz, step)

		if wy < WorldGenerator.WATER_LEVEL - 0.12 and wy > WorldGenerator.WATER_LEVEL - 1.25:
			if (biome == WorldGenerator.Biome.SWAMP or biome == WorldGenerator.Biome.PLAINS or biome == WorldGenerator.Biome.FOREST) and flora_rng.randf() < 0.35:
				var ls: float = flora_rng.randf_range(0.75, 1.35)
				lily_xforms.append(Transform3D(Basis(Vector3.UP, flora_rng.randf_range(0.0, TAU)).scaled(Vector3(ls, 1.0, ls)), Vector3(lx, WorldGenerator.WATER_LEVEL, lz)))
				lily_cols.append(Color(0.18, 0.46, 0.18).lerp(Color(0.30, 0.56, 0.22), flora_rng.randf()).srgb_to_linear())
				lily_cust.append(Color(0.18, 0.46, 0.18, 0.0))
			continue

		if wy < WorldGenerator.WATER_LEVEL + 0.30 or biome == WorldGenerator.Biome.DESERT or biome == WorldGenerator.Biome.SNOWY:
			continue

		var ny: float = _sample_scalar_grid(ny_grid, verts_side, lx, lz, step, ground_cells)
		if ny < 0.80:
			continue

		var roll: float = flora_rng.randf()
		var hid: String = "f_%d_%d_%d" % [coord.x, coord.y, fi]
		var already_gone: bool = bool(harvested_snapshot.get(hid, false))

		if roll < 0.55 and (biome == WorldGenerator.Biome.PLAINS or biome == WorldGenerator.Biome.CHERRY_GROVE or biome == WorldGenerator.Biome.FOREST):
			var fs: float = flora_rng.randf_range(0.8, 1.3)
			var xf := Transform3D(Basis(Vector3.UP, flora_rng.randf_range(0.0, TAU)).scaled(Vector3(fs, fs, fs)), Vector3(lx, wy, lz))
			if already_gone:
				xf = Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(lx, wy, lz))
			var f_idx: int = flower_xforms.size()
			flower_xforms.append(xf)
			var fc: Color = flower_palette[flora_rng.randi() % flower_palette.size()]
			flower_cols.append(fc.srgb_to_linear())
			flower_cust.append(Color(stem_lin.r, stem_lin.g, stem_lin.b, 0.0))
			harvest_records.append({
				"id": hid,
				"kind": "flower",
				"world_pos": Vector3(wx, wy + 0.25, wz),
				"mm_group": "flower",
				"mm_idx": f_idx,
				"collider_idx": -1,
			})
		elif roll < 0.78 and biome != WorldGenerator.Biome.SAVANNA:
			var bs: float = flora_rng.randf_range(0.75, 1.32)
			var xf := Transform3D(Basis(Vector3.UP, flora_rng.randf_range(0.0, TAU)).scaled(Vector3(bs, bs, bs)), Vector3(lx, wy, lz))
			if already_gone:
				xf = Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(lx, wy, lz))
			var b_idx: int = bush_xforms.size()
			bush_xforms.append(xf)
			var bc := Color(0.24, 0.54, 0.18) if biome != WorldGenerator.Biome.TAIGA else Color(0.20, 0.40, 0.24)
			bush_cols.append(bc.srgb_to_linear())
			bush_cust.append(Color(bc.r, bc.g, bc.b, 0.0))
			harvest_records.append({
				"id": hid,
				"kind": "berry",
				"world_pos": Vector3(wx, wy + 0.35, wz),
				"mm_group": "bush",
				"mm_idx": b_idx,
				"collider_idx": -1,
			})
		elif (biome == WorldGenerator.Biome.FOREST or biome == WorldGenerator.Biome.SWAMP or biome == WorldGenerator.Biome.TAIGA):
			var ms: float = flora_rng.randf_range(0.75, 1.35)
			var xf := Transform3D(Basis(Vector3.UP, flora_rng.randf_range(0.0, TAU)).scaled(Vector3(ms, ms, ms)), Vector3(lx, wy, lz))
			if already_gone:
				xf = Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(lx, wy, lz))
			var m_idx: int = mush_xforms.size()
			mush_xforms.append(xf)
			var cap_c := Color(0.84, 0.22, 0.18) if flora_rng.randf() < 0.5 else Color(0.62, 0.44, 0.26)
			mush_cols.append(cap_c.srgb_to_linear())
			var stalk_c := Color(0.88, 0.84, 0.72).srgb_to_linear()
			mush_cust.append(Color(stalk_c.r, stalk_c.g, stalk_c.b, 0.0))
			harvest_records.append({
				"id": hid,
				"kind": "berry",
				"world_pos": Vector3(wx, wy + 0.2, wz),
				"mm_group": "mushroom",
				"mm_idx": m_idx,
				"collider_idx": -1,
			})

	# Grama instanciada
	var grass_rng: RandomNumberGenerator = gen.get_chunk_rng(coord.x, coord.y, 101)
	var grass_xforms: Array[Transform3D] = []
	var grass_cols: Array[Color] = []
	var g_min_y: float = 9999.0
	var g_max_y: float = -9999.0

	for _i in range(grass_tufts_max):
		var lx: float = grass_rng.randf_range(0.0, chunk_sz)
		var lz: float = grass_rng.randf_range(0.0, chunk_sz)
		var wx: float = origin_x + lx
		var wz: float = origin_z + lz

		if _inside_any_poi(wx, wz, nearby_pois, 0.82):
			continue
		if gen.is_water_suppressed(wx, wz, nearby_caves, local_excavations):
			continue

		var wy: float = _sample_h_grid(h_grid, h_side, lx, lz, step, ground_cells)
		if wy < WorldGenerator.WATER_LEVEL + 0.22:
			continue

		var ny: float = _sample_scalar_grid(ny_grid, verts_side, lx, lz, step, ground_cells)
		if ny < 0.78:
			continue

		var weights: PackedFloat32Array = _sample_weights_grid(w_grid, verts_side, lx, lz, step)
		var info: Dictionary = gen.get_grass_info_from_weights(weights, wy, ny)
		var density: float = float(info["density"])
		if density <= 0.01 or grass_rng.randf() > density:
			continue

		var rot_y: float = grass_rng.randf_range(0.0, TAU)
		var scale_y: float = grass_rng.randf_range(0.32, 0.72)
		var scale_xz: float = grass_rng.randf_range(0.88, 1.32)
		grass_xforms.append(Transform3D(Basis(Vector3.UP, rot_y).scaled(Vector3(scale_xz, scale_y, scale_xz)), Vector3(lx, wy, lz)))

		var base_c: Color = info["color_srgb"]
		var tint_shift: float = grass_rng.randf_range(-0.04, 0.04)
		var varied := Color(
			clampf(base_c.r + tint_shift * 0.8, 0.0, 1.0),
			clampf(base_c.g + tint_shift, 0.0, 1.0),
			clampf(base_c.b + tint_shift * 0.4, 0.0, 1.0),
			1.0
		)

		var shade_mult: float = 1.0
		for sp in shade_spots:
			var dx: float = lx - sp.x
			var dz: float = lz - sp.y
			var r: float = sp.z
			var d_sq: float = dx * dx + dz * dz
			if d_sq < r * r:
				var falloff: float = 1.0 - sqrt(d_sq) / r
				shade_mult = minf(shade_mult, lerpf(1.0, 0.56, falloff))
		varied = Color(varied.r * shade_mult, varied.g * shade_mult, varied.b * shade_mult, 1.0)
		grass_cols.append(varied.srgb_to_linear())

		g_min_y = minf(g_min_y, wy)
		g_max_y = maxf(g_max_y, wy + scale_y)

	return {
		"coord": coord,
		"origin_x": origin_x,
		"origin_z": origin_z,
		"min_y": minf(min_y, WorldGenerator.WATER_LEVEL) if not water_verts.is_empty() else min_y,
		"max_y": maxf(max_top_y, WorldGenerator.WATER_LEVEL) if not water_verts.is_empty() else max_top_y,
		"ground_verts": ground_verts,
		"ground_norms": ground_norms,
		"ground_cols": ground_cols,
		"ground_uvs": ground_uvs,
		"ground_uv2s": ground_uv2s,
		"ground_indices": ground_indices,
		"water_verts": water_verts,
		"water_norms": water_norms,
		"water_uvs": water_uvs,
		"water_indices": water_indices,
		"grass_xforms": grass_xforms,
		"grass_cols": grass_cols,
		"grass_min_y": g_min_y,
		"grass_max_y": g_max_y,
		"tree_xforms": tree_xforms,
		"tree_colors": tree_colors,
		"tree_customs": tree_customs,
		"tree_min_y": tree_min_y,
		"tree_max_y": tree_max_y,
		"tree_canopies": canopies,
		"lod_xforms": lod_xforms,
		"lod_colors": lod_colors,
		"lod_customs": lod_customs,
		"rock_xforms": rock_xforms,
		"rock_colors": rock_colors,
		"ore_xforms": ore_xforms,
		"ore_colors": ore_colors,
		"crys_xforms": crys_xforms,
		"crys_colors": crys_colors,
		"flower_xforms": flower_xforms,
		"flower_cols": flower_cols,
		"flower_cust": flower_cust,
		"bush_xforms": bush_xforms,
		"bush_cols": bush_cols,
		"bush_cust": bush_cust,
		"mush_xforms": mush_xforms,
		"mush_cols": mush_cols,
		"mush_cust": mush_cust,
		"lily_xforms": lily_xforms,
		"lily_cols": lily_cols,
		"lily_cust": lily_cust,
		"colliders": colliders,
		"harvestables": harvest_records,
		"poi": own_poi,
		"cave": own_cave,
		"bridge_spec": bridge_spec,
	}


static func _sample_h_grid(h_grid: PackedFloat32Array, h_side: int, lx: float, lz: float, step: float, ground_cells: int) -> float:
	var fx: float = clampf(lx / step, 0.0, float(ground_cells) - 0.0001)
	var fz: float = clampf(lz / step, 0.0, float(ground_cells) - 0.0001)
	var ix: int = int(fx)
	var iz: int = int(fz)
	var tx: float = fx - float(ix)
	var tz: float = fz - float(iz)
	var r0: int = (iz + 1) * h_side + (ix + 1)
	var r1: int = (iz + 2) * h_side + (ix + 1)
	return lerpf(lerpf(h_grid[r0], h_grid[r0 + 1], tx), lerpf(h_grid[r1], h_grid[r1 + 1], tx), tz)


static func _sample_scalar_grid(grid: PackedFloat32Array, side: int, lx: float, lz: float, step: float, ground_cells: int) -> float:
	var fx: float = clampf(lx / step, 0.0, float(ground_cells) - 0.0001)
	var fz: float = clampf(lz / step, 0.0, float(ground_cells) - 0.0001)
	var ix: int = int(fx)
	var iz: int = int(fz)
	var tx: float = fx - float(ix)
	var tz: float = fz - float(iz)
	var r0: int = iz * side + ix
	var r1: int = (iz + 1) * side + ix
	return lerpf(lerpf(grid[r0], grid[r0 + 1], tx), lerpf(grid[r1], grid[r1 + 1], tx), tz)


static func _sample_dom_grid(grid: PackedInt32Array, side: int, lx: float, lz: float, step: float) -> int:
	var ix: int = clampi(int(round(lx / step)), 0, side - 1)
	var iz: int = clampi(int(round(lz / step)), 0, side - 1)
	return grid[iz * side + ix]


static func _sample_weights_grid(w_grid: PackedFloat32Array, side: int, lx: float, lz: float, step: float) -> PackedFloat32Array:
	var ix: int = clampi(int(round(lx / step)), 0, side - 1)
	var iz: int = clampi(int(round(lz / step)), 0, side - 1)
	var base: int = (iz * side + ix) * WorldGenerator.BIOME_COUNT
	var out := PackedFloat32Array()
	out.resize(WorldGenerator.BIOME_COUNT)
	for b in range(WorldGenerator.BIOME_COUNT):
		out[b] = w_grid[base + b]
	return out


static func _inside_any_poi(wx: float, wz: float, pois: Array[Dictionary], mult: float) -> bool:
	for poi in pois:
		var pp: Vector3 = poi["pos"]
		var r: float = float(poi["flat_radius"]) * mult
		var dx: float = wx - pp.x
		var dz: float = wz - pp.z
		if dx * dx + dz * dz < r * r:
			return true
	return false


func apply_chunk_data(
	data: Dictionary,
	meshes: WorldMeshes,
	struct_meshes: StructureMeshes,
	mats: Dictionary,
	world_origin_offset: Vector3,
	harvested_snapshot: Dictionary
) -> void:
	chunk_coord = data["coord"]
	var ox: float = float(data["origin_x"])
	var oz: float = float(data["origin_z"])
	world_origin_xz = Vector2(ox, oz)
	var chunk_sz: float = WorldGenerator.CHUNK_SIZE
	position = Vector3(ox - world_origin_offset.x, 0.0, oz - world_origin_offset.z)
	name = "Chunk_%d_%d" % [chunk_coord.x, chunk_coord.y]

	static_colliders = data["colliders"]
	harvestables = data["harvestables"]
	tree_canopies = data["tree_canopies"]
	for rec in harvestables:
		_harvest_map[str(rec["id"])] = rec

	# Ground mesh com UV (texturas) e UV2 (pesos areia/neve)
	var g_arrays := []
	g_arrays.resize(Mesh.ARRAY_MAX)
	g_arrays[Mesh.ARRAY_VERTEX] = data["ground_verts"]
	g_arrays[Mesh.ARRAY_NORMAL] = data["ground_norms"]
	g_arrays[Mesh.ARRAY_COLOR] = data["ground_cols"]
	g_arrays[Mesh.ARRAY_TEX_UV] = data["ground_uvs"]
	g_arrays[Mesh.ARRAY_TEX_UV2] = data["ground_uv2s"]
	g_arrays[Mesh.ARRAY_INDEX] = data["ground_indices"]
	var g_mesh := ArrayMesh.new()
	g_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, g_arrays)
	var g_node := MeshInstance3D.new()
	g_node.name = "GroundMesh"
	g_node.mesh = g_mesh
	g_node.material_override = mats["plain"]
	g_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(g_node)

	# Water mesh
	var w_verts: PackedVector3Array = data["water_verts"]
	if not w_verts.is_empty():
		var w_arrays := []
		w_arrays.resize(Mesh.ARRAY_MAX)
		w_arrays[Mesh.ARRAY_VERTEX] = w_verts
		w_arrays[Mesh.ARRAY_NORMAL] = data["water_norms"]
		w_arrays[Mesh.ARRAY_TEX_UV] = data["water_uvs"]
		w_arrays[Mesh.ARRAY_INDEX] = data["water_indices"]
		var w_mesh := ArrayMesh.new()
		w_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, w_arrays)
		var w_node := MeshInstance3D.new()
		w_node.name = "WaterMesh"
		w_node.mesh = w_mesh
		w_node.material_override = mats["water"]
		w_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(w_node)

	# Grass MultiMesh
	var grass_xforms: Array = data["grass_xforms"]
	if not grass_xforms.is_empty():
		var gmm := _create_multimesh(meshes.grass_tuft_mesh, grass_xforms, data["grass_cols"], [])
		var gmi := MultiMeshInstance3D.new()
		gmi.name = "GrassMultiMesh"
		gmi.multimesh = gmm
		gmi.material_override = mats["grass"]
		gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var gmin: float = float(data["grass_min_y"])
		var gmax: float = float(data["grass_max_y"])
		gmi.custom_aabb = AABB(Vector3(-0.5, gmin - 0.2, -0.5), Vector3(chunk_sz + 1.0, maxf(gmax - gmin, 0.5) + 0.8, chunk_sz + 1.0))
		add_child(gmi)
		_grass_node = gmi
		_grass_max_count = grass_xforms.size()

	# Trees MultiMeshes (6 espécies folhosas reais)
	var tree_meshes: Array[ArrayMesh] = [
		meshes.oak_tree_mesh,
		meshes.pine_tree_mesh,
		meshes.cactus_mesh,
		meshes.acacia_tree_mesh,
		meshes.palm_tree_mesh,
		meshes.birch_tree_mesh,
	]
	var tree_xforms_all: Array = data["tree_xforms"]
	var tree_cols_all: Array = data["tree_colors"]
	var tree_cust_all: Array = data["tree_customs"]
	var tree_mins: Array = data["tree_min_y"]
	var tree_maxs: Array = data["tree_max_y"]

	for k in range(TREE_KIND_COUNT):
		var xf_arr: Array = tree_xforms_all[k]
		if xf_arr.is_empty():
			continue
		var mm := _create_multimesh(tree_meshes[k], xf_arr, tree_cols_all[k], tree_cust_all[k])
		var node := MultiMeshInstance3D.new()
		node.name = "TreeMM_%d" % k
		node.multimesh = mm
		node.material_override = mats["tree"]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var ty0: float = float(tree_mins[k])
		var ty1: float = float(tree_maxs[k])
		node.custom_aabb = AABB(Vector3(-3.0, ty0, -3.0), Vector3(chunk_sz + 6.0, maxf(ty1 - ty0, 1.0) + 1.0, chunk_sz + 6.0))
		add_child(node)
		_tree_detail_nodes.append(node)
		_mm_groups["tree_%d" % k] = mm

	# Distant Tree LOD MultiMesh (silhueta com folhas reais)
	var lod_xf: Array = data["lod_xforms"]
	if not lod_xf.is_empty():
		var lmm := _create_multimesh(meshes.tree_lod_mesh, lod_xf, data["lod_colors"], data["lod_customs"])
		var lnode := MultiMeshInstance3D.new()
		lnode.name = "TreeLodMM"
		lnode.multimesh = lmm
		lnode.material_override = mats["tree"]
		lnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lnode.visible = false
		lnode.custom_aabb = AABB(Vector3(-3.0, float(data["min_y"]), -3.0), Vector3(chunk_sz + 6.0, maxf(float(data["max_y"]) - float(data["min_y"]), 4.0) + 2.0, chunk_sz + 6.0))
		add_child(lnode)
		_tree_lod_node = lnode

	# Rocks MultiMesh
	var r_xf: Array = data["rock_xforms"]
	if not r_xf.is_empty():
		var rmm := _create_multimesh(meshes.rock_mesh, r_xf, data["rock_colors"], [])
		var rnode := MultiMeshInstance3D.new()
		rnode.name = "RockMultiMesh"
		rnode.multimesh = rmm
		rnode.material_override = mats["rock"]
		rnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		rnode.custom_aabb = AABB(Vector3(-2.0, float(data["min_y"]) - 0.5, -2.0), Vector3(chunk_sz + 4.0, maxf(float(data["max_y"]) - float(data["min_y"]), 2.0) + 2.0, chunk_sz + 4.0))
		add_child(rnode)
		_rock_node = rnode
		_mm_groups["rock"] = rmm

	# Ore Veins MultiMesh (Carvão, Ferro, Ouro)
	var o_xf: Array = data["ore_xforms"]
	if not o_xf.is_empty():
		var omm := _create_multimesh(meshes.ore_vein_mesh, o_xf, data["ore_colors"], [])
		var onode := MultiMeshInstance3D.new()
		onode.name = "OreMultiMesh"
		onode.multimesh = omm
		onode.material_override = mats.get("ore", mats["rock"])
		onode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		onode.custom_aabb = AABB(Vector3(-12.0, float(data["min_y"]) - 4.0, -12.0), Vector3(chunk_sz + 24.0, maxf(float(data["max_y"]) - float(data["min_y"]), 4.0) + 10.0, chunk_sz + 24.0))
		add_child(onode)
		_ore_node = onode
		_mm_groups["ore"] = omm

	# Glowing Crystals MultiMesh
	var c_xf: Array = data["crys_xforms"]
	if not c_xf.is_empty():
		var cmm := _create_multimesh(meshes.crystal_mesh, c_xf, data["crys_colors"], [])
		var cnode := MultiMeshInstance3D.new()
		cnode.name = "CrystalMultiMesh"
		cnode.multimesh = cmm
		cnode.material_override = mats.get("crystal", mats["rock"])
		cnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cnode.custom_aabb = AABB(Vector3(-12.0, float(data["min_y"]) - 4.0, -12.0), Vector3(chunk_sz + 24.0, maxf(float(data["max_y"]) - float(data["min_y"]), 4.0) + 10.0, chunk_sz + 24.0))
		add_child(cnode)
		_crystal_node = cnode
		_mm_groups["crystal"] = cmm

	# Secondary flora usando shader dedicado mats["flora"]
	var flora_mat: Material = mats.get("flora", mats["tree"])
	_add_flora_node("FlowerMM", "flower", meshes.flower_mesh, data["flower_xforms"], data["flower_cols"], data["flower_cust"], flora_mat, data, chunk_sz)
	_add_flora_node("BushMM", "bush", meshes.bush_mesh, data["bush_xforms"], data["bush_cols"], data["bush_cust"], flora_mat, data, chunk_sz)
	_add_flora_node("MushMM", "mushroom", meshes.mushroom_mesh, data["mush_xforms"], data["mush_cols"], data["mush_cust"], flora_mat, data, chunk_sz)
	_add_flora_node("LilyMM", "lily", meshes.lilypad_mesh, data["lily_xforms"], data["lily_cols"], data["lily_cust"], flora_mat, data, chunk_sz)

	# POI / Estrutura
	var p: Dictionary = data["poi"]
	if not p.is_empty():
		poi_data = p
		var built: Dictionary = struct_meshes.build_poi_node(p)
		var poi_root: Node3D = built["root"]
		var pp: Vector3 = p["pos"]
		poi_root.position = Vector3(pp.x - ox, pp.y, pp.z - oz)
		add_child(poi_root)

		var yaw_basis := Basis(Vector3.UP, float(p.get("rot_y", 0.0)))
		var p_cols: PackedVector3Array = built["colliders"]
		for c in p_cols:
			var world_offset: Vector3 = yaw_basis * Vector3(c.x, 0.0, c.y)
			static_colliders.append(Vector3(pp.x + world_offset.x, pp.z + world_offset.z, c.z))

		_windmill_blades = built["windmill_blades"]
		for l in built["lights"]:
			if l is OmniLight3D:
				_poi_lights.append(l)
				_poi_light_base_energies.append(l.light_energy)
		for em in built["emissive_nodes"]:
			if em is MeshInstance3D:
				_poi_emissive_nodes.append(em)

		var npc_locals: Array = built["npc_spawns"]
		for n_loc in npc_locals:
			var wp: Vector3 = pp + yaw_basis * (n_loc as Vector3)
			npc_spawns_world.append({
				"world_pos": wp,
				"poi_id": str(p["id"]),
				"poi_title": str(p["title"]),
			})

		var poi_stations: Array = built.get("stations", [])
		for st_entry in poi_stations:
			var st_loc: Vector3 = st_entry["local_pos"]
			var st_world: Vector3 = pp + yaw_basis * st_loc
			station_anchors.append({
				"kind": str(st_entry["kind"]),
				"world_pos": st_world,
			})

		var relic_loc: Vector3 = built["relic_local_pos"]
		if relic_loc != Vector3.INF:
			var rid: String = "relic_%s" % str(p["id"])
			if not bool(harvested_snapshot.get(rid, false)):
				_relic_id = rid
				_relic_node = struct_meshes.build_relic_node()
				var rw: Vector3 = pp + yaw_basis * relic_loc
				_relic_node.position = Vector3(rw.x - ox, rw.y, rw.z - oz)
				_relic_base_y = rw.y
				add_child(_relic_node)
				harvestables.append({
					"id": rid,
					"kind": "relic",
					"world_pos": rw,
					"mm_group": "_relic",
					"mm_idx": 0,
					"collider_idx": -1,
				})
				_harvest_map[rid] = harvestables[harvestables.size() - 1]

	# Caverna procedural (teto abobadado rochoso, estalactites, pórtico de mina e tochas)
	var cv: Dictionary = data["cave"]
	if not cv.is_empty():
		cave_data = cv
		var built_c: Dictionary = struct_meshes.build_cave_shell_node(cv)
		var cave_root: Node3D = built_c["root"]
		var cp: Vector3 = cv["pos"]
		cave_root.position = Vector3(cp.x - ox, cp.y, cp.z - oz)
		add_child(cave_root)

		var c_yaw_basis := Basis(Vector3.UP, float(cv.get("yaw", 0.0)))
		var c_cols: PackedVector3Array = built_c["colliders"]
		for cc in c_cols:
			var c_off: Vector3 = c_yaw_basis * Vector3(cc.x, 0.0, cc.y)
			static_colliders.append(Vector3(cp.x + c_off.x, cp.z + c_off.z, cc.z))

		for cl in built_c["lights"]:
			if cl is OmniLight3D:
				_cave_lights.append(cl)
				_cave_light_base_energies.append(cl.light_energy)

	# Ponte sobre rio
	var bspec: Dictionary = data["bridge_spec"]
	if not bspec.is_empty():
		var built_b: Dictionary = struct_meshes.build_river_bridge_node(bspec)
		var b_root: Node3D = built_b["root"]
		var bw: Vector3 = bspec["world_pos"]
		b_root.position = Vector3(bw.x - ox, bw.y, bw.z - oz)
		add_child(b_root)
		bridge_boxes.append(built_b["bridge_box"])

	var min_y: float = float(data["min_y"])
	var max_y: float = float(data["max_y"])
	if not p.is_empty():
		max_y = maxf(max_y, (p["pos"] as Vector3).y + 8.5)
	if not cv.is_empty():
		min_y = minf(min_y, float(cv["floor_y"]) - 1.0)
		max_y = maxf(max_y, (cv["pos"] as Vector3).y + 5.5)
	local_min_max_y = Vector2(min_y, max_y)
	var half: float = chunk_sz * 0.5
	var half_h: float = maxf((max_y - min_y) * 0.5 + 1.0, 2.5)
	bounding_radius = sqrt(half * half + half * half + half_h * half_h) + (12.0 if not cv.is_empty() else 0.0)
	refresh_origin(world_origin_offset)


func refresh_origin(world_origin_offset: Vector3) -> void:
	position = Vector3(world_origin_xz.x - world_origin_offset.x, 0.0, world_origin_xz.y - world_origin_offset.z)
	var half: float = WorldGenerator.CHUNK_SIZE * 0.5
	var cy: float = (local_min_max_y.x + local_min_max_y.y) * 0.5
	bounding_center = Vector3(position.x + half, cy, position.z + half)


func update_lod(dist_to_cam: float, density_scale: float, max_grass_dist: float, shadows_enabled: bool) -> void:
	if _grass_node != null and _grass_max_count > 0:
		if dist_to_cam > max_grass_dist + 16.0:
			_grass_node.visible = false
		else:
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

	var want_shadows: bool = shadows_enabled and dist_to_cam <= 46.0
	var shadow_mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if want_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var want_lod: bool = dist_to_cam > 72.0 and _tree_lod_node != null
	if want_lod != _showing_lod:
		_showing_lod = want_lod
		for tn in _tree_detail_nodes:
			tn.visible = not want_lod
		if _tree_lod_node != null:
			_tree_lod_node.visible = want_lod

	if not want_lod:
		for tn in _tree_detail_nodes:
			if tn.cast_shadow != shadow_mode:
				tn.cast_shadow = shadow_mode
	if _rock_node != null and _rock_node.cast_shadow != shadow_mode:
		_rock_node.cast_shadow = shadow_mode

	var show_flora: bool = dist_to_cam <= 48.0
	for fn in _flora_nodes:
		if fn.visible != show_flora:
			fn.visible = show_flora


func update_animations(delta: float, night_factor: float) -> void:
	_anim_time += delta
	if _windmill_blades != null:
		_windmill_blades.rotation.z -= delta * 1.15
	if _relic_node != null and is_instance_valid(_relic_node):
		_relic_node.rotation.y += delta * 1.8
		_relic_node.position.y = _relic_base_y + sin(_anim_time * 2.6) * 0.16
	if not _poi_lights.is_empty():
		var light_mult: float = lerpf(0.18, 1.35, night_factor)
		for i in range(_poi_lights.size()):
			var l: OmniLight3D = _poi_lights[i]
			l.light_energy = _poi_light_base_energies[i] * light_mult
	if not _cave_lights.is_empty():
		var flicker: float = 0.92 + sin(_anim_time * 7.3) * 0.08 + sin(_anim_time * 13.1) * 0.04
		for i in range(_cave_lights.size()):
			var cl: OmniLight3D = _cave_lights[i]
			cl.light_energy = _cave_light_base_energies[i] * flicker
	if not _poi_emissive_nodes.is_empty():
		var mat: StandardMaterial3D = _poi_emissive_nodes[0].material_override as StandardMaterial3D
		if mat != null:
			mat.emission_energy_multiplier = lerpf(0.0, 2.2, night_factor)


func harvest_instance(item_id: String) -> bool:
	if not _harvest_map.has(item_id):
		return false
	var rec: Dictionary = _harvest_map[item_id]
	var group: String = str(rec["mm_group"])
	if group == "_relic":
		if _relic_node != null and is_instance_valid(_relic_node):
			_relic_node.queue_free()
			_relic_node = null
		_harvest_map.erase(item_id)
		return true

	if _mm_groups.has(group):
		var mm: MultiMesh = _mm_groups[group]
		var idx: int = int(rec["mm_idx"])
		if idx >= 0 and idx < mm.instance_count:
			var xf: Transform3D = mm.get_instance_transform(idx)
			xf.basis = Basis.IDENTITY.scaled(Vector3.ZERO)
			mm.set_instance_transform(idx, xf)

	var col_idx: int = int(rec["collider_idx"])
	if col_idx >= 0 and col_idx < static_colliders.size():
		var c: Vector3 = static_colliders[col_idx]
		static_colliders[col_idx] = Vector3(c.x, c.y, 0.0)

	# Remove copa da lista de folhas caindo caso a árvore tenha sido cortada.
	for i in range(tree_canopies.size() - 1, -1, -1):
		if str(tree_canopies[i]["id"]) == item_id:
			tree_canopies.remove_at(i)
			break

	_harvest_map.erase(item_id)
	return true


func _add_flora_node(
	node_name: String,
	group_key: String,
	mesh: ArrayMesh,
	xforms: Array,
	cols: Array,
	cust: Array,
	mat: Material,
	data: Dictionary,
	chunk_sz: float
) -> void:
	if xforms.is_empty():
		return
	var mm := _create_multimesh(mesh, xforms, cols, cust)
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = mm
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-1.0, float(data["min_y"]) - 0.5, -1.0), Vector3(chunk_sz + 2.0, maxf(float(data["max_y"]) - float(data["min_y"]), 2.0) + 1.0, chunk_sz + 2.0))
	add_child(node)
	_flora_nodes.append(node)
	_mm_groups[group_key] = mm


func _create_multimesh(mesh: ArrayMesh, xforms: Array, cols: Array, cust: Array) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var use_cust: bool = not cust.is_empty()
	mm.use_custom_data = use_cust
	mm.mesh = mesh
	mm.instance_count = xforms.size()

	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, cols[i])
		if use_cust:
			mm.set_instance_custom_data(i, cust[i])
	return mm
