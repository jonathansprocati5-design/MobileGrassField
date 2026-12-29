class_name StructureMeshes
extends RefCounted

## Construtor procedural texturizado de estruturas de biomas (POIs), pontes sobre rios,
## relíquias colecionáveis e construções do jogador (fogueira, barraca, ponte).
## Usa 4 materiais alimentados pelo TextureLibrary: madeira, pedra, telhas e tecido.

var wood_mat: StandardMaterial3D
var stone_mat: StandardMaterial3D
var roof_mat: StandardMaterial3D
var cloth_mat: StandardMaterial3D
var bench_top_mat: StandardMaterial3D
var cave_rock_mat: StandardMaterial3D
var emissive_mat: StandardMaterial3D
var ember_mat: StandardMaterial3D


func _init() -> void:
	wood_mat = _make_tex_mat()
	stone_mat = _make_tex_mat()
	roof_mat = _make_tex_mat()
	cloth_mat = _make_tex_mat()
	bench_top_mat = _make_tex_mat()
	bench_top_mat.roughness = 0.80

	cave_rock_mat = _make_tex_mat()
	cave_rock_mat.roughness = 0.96
	cave_rock_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	emissive_mat = StandardMaterial3D.new()
	emissive_mat.albedo_color = Color(1.0, 0.80, 0.36)
	emissive_mat.emission_enabled = true
	emissive_mat.emission = Color(1.0, 0.72, 0.25)
	emissive_mat.emission_energy_multiplier = 0.0
	emissive_mat.roughness = 0.4

	ember_mat = StandardMaterial3D.new()
	ember_mat.albedo_color = Color(1.0, 0.56, 0.14)
	ember_mat.emission_enabled = true
	ember_mat.emission = Color(1.0, 0.46, 0.10)
	ember_mat.emission_energy_multiplier = 2.4
	ember_mat.roughness = 0.35

	apply_textures()


func _make_tex_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.90
	m.metallic = 0.0
	return m


func apply_textures() -> void:
	if TextureLibrary == null:
		return
	wood_mat.albedo_texture = TextureLibrary.get_tex("wood_planks")
	stone_mat.albedo_texture = TextureLibrary.get_tex("stone_bricks")
	roof_mat.albedo_texture = TextureLibrary.get_tex("roof_shingles")
	cloth_mat.albedo_texture = TextureLibrary.get_tex("cloth_weave")
	bench_top_mat.albedo_texture = TextureLibrary.get_tex("workbench_top")
	cave_rock_mat.albedo_texture = TextureLibrary.get_tex("terrain_rock")


func build_poi_node(poi: Dictionary) -> Dictionary:
	var kind: String = str(poi.get("kind", "village"))
	match kind:
		"village":
			return _build_village(poi)
		"forest_camp":
			return _build_forest_camp(poi)
		"savanna_camp":
			return _build_savanna_camp(poi)
		"desert_ruin":
			return _build_desert_ruin(poi)
		"taiga_lodge":
			return _build_taiga_lodge(poi)
		"snow_shrine":
			return _build_snow_shrine(poi)
		"swamp_dock":
			return _build_swamp_dock(poi)
		_:
			return _build_village(poi)


func _new_sts() -> Dictionary:
	var d := {
		"wood": SurfaceTool.new(),
		"stone": SurfaceTool.new(),
		"roof": SurfaceTool.new(),
		"cloth": SurfaceTool.new(),
	}
	for k in d.keys():
		(d[k] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
	return d


func _commit_sts(parent: Node3D, sts: Dictionary, prefix: String) -> void:
	var mats := { "wood": wood_mat, "stone": stone_mat, "roof": roof_mat, "cloth": cloth_mat }
	for k in ["wood", "stone", "roof", "cloth"]:
		var st: SurfaceTool = sts[k]
		st.generate_normals()
		var mesh: ArrayMesh = st.commit()
		if mesh.get_surface_count() == 0:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "%s_%s" % [prefix, k]
		mi.mesh = mesh
		mi.material_override = mats[k]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		parent.add_child(mi)


func _build_village(poi: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "POI_Village"
	root.rotation.y = float(poi.get("rot_y", 0.0))

	var cols := PackedVector3Array()
	var lights: Array[OmniLight3D] = []
	var emissive_nodes: Array[MeshInstance3D] = []
	var npc_spawns: Array[Vector3] = [Vector3(2.8, 0.0, 2.2), Vector3(-3.2, 0.0, 1.5)]
	var sts := _new_sts()

	# Poço central em pedra + teto em telhas
	_add_box(sts["stone"], Vector3(0.0, 0.45, 0.0), Vector3(1.8, 0.9, 1.8), Color(0.76, 0.76, 0.78))
	_add_box(sts["cloth"], Vector3(0.0, 0.94, 0.0), Vector3(1.3, 0.08, 1.3), Color(0.18, 0.50, 0.72))
	_add_box(sts["wood"], Vector3(-0.78, 1.55, 0.0), Vector3(0.16, 1.4, 0.16), Color(0.56, 0.36, 0.22))
	_add_box(sts["wood"], Vector3(0.78, 1.55, 0.0), Vector3(0.16, 1.4, 0.16), Color(0.56, 0.36, 0.22))
	_add_gable_roof(sts["roof"], Vector3(0.0, 2.25, 0.0), 2.1, 1.7, 0.85, 0.0, Color(0.84, 0.38, 0.28))
	cols.append(Vector3(0.0, 0.0, 1.25))

	# 2 Casas com paredes texturizadas, madeira nas portas e telhado de telhas
	var house_defs := [
		{ "pos": Vector3(-6.2, 0.0, -3.5), "yaw": 0.4, "roof": Color(0.86, 0.36, 0.26) },
		{ "pos": Vector3(6.4, 0.0, -4.0), "yaw": -0.5, "roof": Color(0.76, 0.44, 0.24) },
	]
	for hd in house_defs:
		var hp: Vector3 = hd["pos"]
		var hyaw: float = hd["yaw"]
		_add_house(sts, hp, hyaw, Color(0.92, 0.87, 0.78), hd["roof"], true)
		cols.append(Vector3(hp.x, hp.z, 2.85))
		var win := _make_window_glow(hp + Basis(Vector3.UP, hyaw) * Vector3(0.0, 1.35, 1.92), hyaw)
		root.add_child(win)
		emissive_nodes.append(win)

	# Moinho de vento em pedra e teto em telhas
	var wm_pos := Vector3(0.5, 0.0, 8.2)
	_add_box(sts["stone"], wm_pos + Vector3(0.0, 2.8, 0.0), Vector3(2.8, 5.6, 2.8), Color(0.90, 0.86, 0.78))
	_add_pyramid(sts["roof"], wm_pos + Vector3(0.0, 5.6, 0.0), 2.2, 1.8, Color(0.68, 0.34, 0.22))
	cols.append(Vector3(wm_pos.x, wm_pos.z, 2.0))

	# Cercas de madeira
	for i in range(-2, 3):
		_add_box(sts["wood"], Vector3(float(i) * 1.4, 0.45, -8.5), Vector3(0.16, 0.9, 0.16), Color(0.62, 0.42, 0.25))
	_add_box(sts["wood"], Vector3(0.0, 0.62, -8.5), Vector3(5.8, 0.12, 0.10), Color(0.66, 0.46, 0.28))

	_commit_sts(root, sts, "Village")

	# Bancada de Trabalho e Fornalha públicas na praça da vila!
	var wb_pos := Vector3(-2.6, 0.0, 2.8)
	var fn_pos := Vector3(-4.5, 0.0, 2.5)
	var wb_node := build_player_structure("workbench")
	wb_node.position = wb_pos
	wb_node.rotation.y = 0.25
	root.add_child(wb_node)
	cols.append(Vector3(wb_pos.x, wb_pos.z, 0.85))

	var fn_node := build_player_structure("furnace")
	fn_node.position = fn_pos
	fn_node.rotation.y = 0.30
	root.add_child(fn_node)
	cols.append(Vector3(fn_pos.x, fn_pos.z, 0.92))

	var blades := _make_windmill_blades()
	blades.position = wm_pos + Vector3(0.0, 4.6, 1.58)
	root.add_child(blades)

	var lantern := _make_warm_light(Vector3(0.0, 2.1, 0.0), 11.0, 1.4)
	root.add_child(lantern)
	lights.append(lantern)

	return {
		"root": root,
		"colliders": cols,
		"windmill_blades": blades,
		"lights": lights,
		"emissive_nodes": emissive_nodes,
		"npc_spawns": npc_spawns,
		"stations": [
			{ "kind": "workbench", "local_pos": wb_pos },
			{ "kind": "furnace", "local_pos": fn_pos },
		],
		"relic_local_pos": Vector3(-1.5, 1.35, 4.2) if bool(poi.get("has_relic", false)) else Vector3.INF,
	}


func _build_forest_camp(poi: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "POI_ForestCamp"
	root.rotation.y = float(poi.get("rot_y", 0.0))

	var cols := PackedVector3Array()
	var lights: Array[OmniLight3D] = []
	var sts := _new_sts()

	_add_house(sts, Vector3(-4.2, 0.0, -2.5), 0.35, Color(0.68, 0.48, 0.30), Color(0.42, 0.30, 0.20), false)
	cols.append(Vector3(-4.2, -2.5, 2.8))

	var tp := Vector3(4.8, 0.0, -2.0)
	for sx in [-0.9, 0.9]:
		for sz in [-0.9, 0.9]:
			_add_box(sts["wood"], tp + Vector3(sx, 2.1, sz), Vector3(0.24, 4.2, 0.24), Color(0.56, 0.38, 0.22))
	_add_box(sts["wood"], tp + Vector3(0.0, 4.2, 0.0), Vector3(2.4, 0.24, 2.4), Color(0.66, 0.46, 0.28))
	_add_pyramid(sts["roof"], tp + Vector3(0.0, 5.2, 0.0), 1.9, 1.4, Color(0.36, 0.56, 0.30))
	cols.append(Vector3(tp.x, tp.z, 1.65))

	_add_campfire_geometry(sts, Vector3(0.0, 0.0, 2.0))
	_add_box(sts["wood"], Vector3(-1.8, 0.22, 2.2), Vector3(0.42, 0.42, 1.7), Color(0.58, 0.38, 0.22))
	cols.append(Vector3(0.0, 2.0, 0.65))

	_commit_sts(root, sts, "ForestCamp")

	var wb_pos := Vector3(2.6, 0.0, 2.6)
	var fn_pos := Vector3(4.4, 0.0, 2.1)
	var wb_node := build_player_structure("workbench")
	wb_node.position = wb_pos
	wb_node.rotation.y = -0.4
	root.add_child(wb_node)
	cols.append(Vector3(wb_pos.x, wb_pos.z, 0.85))

	var fn_node := build_player_structure("furnace")
	fn_node.position = fn_pos
	fn_node.rotation.y = -0.5
	root.add_child(fn_node)
	cols.append(Vector3(fn_pos.x, fn_pos.z, 0.92))

	root.add_child(_make_fire_fx(Vector3(0.0, 0.22, 2.0)))
	var light := _make_warm_light(Vector3(0.0, 1.1, 2.0), 10.0, 1.8)
	root.add_child(light)
	lights.append(light)

	return {
		"root": root,
		"colliders": cols,
		"windmill_blades": null,
		"lights": lights,
		"emissive_nodes": [],
		"npc_spawns": [Vector3(1.8, 0.0, 1.2)],
		"stations": [
			{ "kind": "workbench", "local_pos": wb_pos },
			{ "kind": "furnace", "local_pos": fn_pos },
		],
		"relic_local_pos": Vector3(4.8, 5.3, -2.0) if bool(poi.get("has_relic", false)) else Vector3.INF,
	}


func _build_savanna_camp(poi: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "POI_SavannaCamp"
	root.rotation.y = float(poi.get("rot_y", 0.0))

	var cols := PackedVector3Array()
	var lights: Array[OmniLight3D] = []
	var sts := _new_sts()

	_add_pyramid(sts["cloth"], Vector3(-3.8, 0.0, -1.8), 2.3, 3.2, Color(0.92, 0.72, 0.42))
	_add_pyramid(sts["cloth"], Vector3(3.8, 0.0, -2.2), 2.1, 2.9, Color(0.84, 0.50, 0.32))
	cols.append(Vector3(-3.8, -1.8, 2.1))
	cols.append(Vector3(3.8, -2.2, 1.9))

	_add_box(sts["stone"], Vector3(0.0, 1.8, -4.5), Vector3(0.9, 3.6, 0.9), Color(0.76, 0.66, 0.54))
	_add_box(sts["stone"], Vector3(0.0, 3.1, -4.5), Vector3(1.8, 0.45, 0.65), Color(0.84, 0.68, 0.50))
	cols.append(Vector3(0.0, -4.5, 0.9))

	_add_campfire_geometry(sts, Vector3(0.0, 0.0, 1.8))
	_commit_sts(root, sts, "SavannaCamp")
	root.add_child(_make_fire_fx(Vector3(0.0, 0.22, 1.8)))
	var light := _make_warm_light(Vector3(0.0, 1.0, 1.8), 10.0, 1.8)
	root.add_child(light)
	lights.append(light)

	return {
		"root": root,
		"colliders": cols,
		"windmill_blades": null,
		"lights": lights,
		"emissive_nodes": [],
		"npc_spawns": [Vector3(1.6, 0.0, 2.2)],
		"relic_local_pos": Vector3(0.0, 1.4, -2.5) if bool(poi.get("has_relic", false)) else Vector3.INF,
	}


func _build_desert_ruin(poi: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "POI_DesertRuin"
	root.rotation.y = float(poi.get("rot_y", 0.0))

	var cols := PackedVector3Array()
	var sts := _new_sts()

	var sand_dark := Color(0.84, 0.68, 0.44)
	var sand_light := Color(0.95, 0.82, 0.58)
	_add_box(sts["stone"], Vector3(0.0, 0.65, -2.0), Vector3(9.6, 1.3, 9.6), sand_dark)
	_add_box(sts["stone"], Vector3(0.0, 1.9, -2.0), Vector3(6.8, 1.2, 6.8), sand_light)
	_add_box(sts["stone"], Vector3(0.0, 3.0, -2.0), Vector3(4.2, 1.0, 4.2), sand_dark)
	_add_pyramid(sts["stone"], Vector3(0.0, 3.5, -2.0), 2.1, 1.8, Color(0.98, 0.86, 0.50))
	cols.append(Vector3(0.0, -2.0, 4.2))

	for p in [Vector3(-5.8, 0.0, 4.8), Vector3(5.8, 0.0, 4.8), Vector3(-5.8, 0.0, -7.2), Vector3(5.8, 0.0, -7.2)]:
		var h: float = 3.2 if p.x > 0.0 else 2.2
		_add_box(sts["stone"], p + Vector3(0.0, h * 0.5, 0.0), Vector3(0.85, h, 0.85), sand_light)
		cols.append(Vector3(p.x, p.z, 0.72))

	_add_box(sts["stone"], Vector3(0.0, 0.5, 4.8), Vector3(1.2, 1.0, 1.2), sand_dark)
	_commit_sts(root, sts, "DesertRuin")

	return {
		"root": root,
		"colliders": cols,
		"windmill_blades": null,
		"lights": [],
		"emissive_nodes": [],
		"npc_spawns": [],
		"relic_local_pos": Vector3(0.0, 1.65, 4.8),
	}


func _build_taiga_lodge(poi: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "POI_TaigaLodge"
	root.rotation.y = float(poi.get("rot_y", 0.0))

	var cols := PackedVector3Array()
	var lights: Array[OmniLight3D] = []
	var emissive_nodes: Array[MeshInstance3D] = []
	var sts := _new_sts()

	_add_house(sts, Vector3(0.0, 0.0, -1.5), 0.0, Color(0.62, 0.44, 0.30), Color(0.92, 0.96, 1.0), false)
	_add_box(sts["stone"], Vector3(1.3, 3.6, -2.0), Vector3(0.68, 2.2, 0.68), Color(0.70, 0.72, 0.74))
	cols.append(Vector3(0.0, -1.5, 2.95))

	_add_campfire_geometry(sts, Vector3(0.0, 0.0, 3.6))
	_commit_sts(root, sts, "TaigaLodge")

	var win := _make_window_glow(Vector3(0.0, 1.35, 0.42), 0.0)
	root.add_child(win)
	emissive_nodes.append(win)

	root.add_child(_make_fire_fx(Vector3(0.0, 0.22, 3.6)))
	var light := _make_warm_light(Vector3(0.0, 1.2, 3.6), 11.0, 1.9)
	root.add_child(light)
	lights.append(light)

	return {
		"root": root,
		"colliders": cols,
		"windmill_blades": null,
		"lights": lights,
		"emissive_nodes": emissive_nodes,
		"npc_spawns": [Vector3(2.8, 0.0, 2.6)],
		"relic_local_pos": Vector3(-3.6, 1.2, 2.2) if bool(poi.get("has_relic", false)) else Vector3.INF,
	}


func _build_snow_shrine(poi: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "POI_SnowShrine"
	root.rotation.y = float(poi.get("rot_y", 0.0))

	var cols := PackedVector3Array()
	var sts := _new_sts()

	_add_box(sts["stone"], Vector3(0.0, 0.22, 0.0), Vector3(6.8, 0.44, 6.8), Color(0.80, 0.85, 0.92))
	_add_box(sts["stone"], Vector3(-2.1, 2.1, -1.0), Vector3(0.9, 3.8, 0.9), Color(0.68, 0.74, 0.82))
	_add_box(sts["stone"], Vector3(2.1, 2.1, -1.0), Vector3(0.9, 3.8, 0.9), Color(0.68, 0.74, 0.82))
	_add_box(sts["stone"], Vector3(0.0, 4.1, -1.0), Vector3(5.6, 0.75, 1.1), Color(0.94, 0.97, 1.0))
	_add_box(sts["stone"], Vector3(0.0, 0.72, 0.6), Vector3(1.1, 1.0, 1.1), Color(0.66, 0.72, 0.82))
	cols.append(Vector3(-2.1, -1.0, 0.8))
	cols.append(Vector3(2.1, -1.0, 0.8))

	_commit_sts(root, sts, "SnowShrine")
	var light := _make_warm_light(Vector3(0.0, 2.2, 0.6), 9.0, 1.3)
	light.light_color = Color(0.55, 0.86, 1.0)
	root.add_child(light)

	return {
		"root": root,
		"colliders": cols,
		"windmill_blades": null,
		"lights": [light],
		"emissive_nodes": [],
		"npc_spawns": [],
		"relic_local_pos": Vector3(0.0, 1.85, 0.6),
	}


func _build_swamp_dock(poi: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "POI_SwampDock"
	root.rotation.y = float(poi.get("rot_y", 0.0))

	var cols := PackedVector3Array()
	var lights: Array[OmniLight3D] = []
	var sts := _new_sts()

	for sx in [-2.6, 2.6]:
		for sz in [-2.6, 2.6]:
			_add_box(sts["wood"], Vector3(sx, 0.4, sz), Vector3(0.28, 1.8, 0.28), Color(0.46, 0.34, 0.24))
	_add_box(sts["wood"], Vector3(0.0, 0.8, 0.0), Vector3(6.2, 0.24, 6.2), Color(0.58, 0.44, 0.30))
	_add_house(sts, Vector3(0.0, 0.9, -0.4), 0.0, Color(0.54, 0.48, 0.34), Color(0.32, 0.46, 0.28), false)
	cols.append(Vector3(0.0, -0.4, 2.7))

	_commit_sts(root, sts, "SwampDock")
	var light := _make_warm_light(Vector3(0.0, 2.2, 2.2), 10.0, 1.5)
	light.light_color = Color(0.68, 1.0, 0.56)
	root.add_child(light)
	lights.append(light)

	return {
		"root": root,
		"colliders": cols,
		"windmill_blades": null,
		"lights": lights,
		"emissive_nodes": [],
		"npc_spawns": [],
		"relic_local_pos": Vector3(0.0, 2.1, 2.2) if bool(poi.get("has_relic", false)) else Vector3.INF,
	}


func build_river_bridge_node(spec: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "RiverBridge"
	root.rotation.y = float(spec["rot_y"])

	var length: float = float(spec["length"])
	var width: float = float(spec["width"])
	var sts := _new_sts()

	var wood_deck := Color(0.72, 0.52, 0.32)
	var wood_post := Color(0.52, 0.36, 0.22)
	_add_box(sts["wood"], Vector3(0.0, -0.10, 0.0), Vector3(width, 0.22, length), wood_deck)

	var steps: int = 5
	for i in range(steps + 1):
		var z: float = lerpf(-length * 0.48, length * 0.48, float(i) / float(steps))
		for sx in [-width * 0.48, width * 0.48]:
			_add_box(sts["wood"], Vector3(sx, 0.52, z), Vector3(0.18, 1.05, 0.18), wood_post)
			if i == 0 or i == steps:
				_add_box(sts["wood"], Vector3(sx, -1.2, z), Vector3(0.24, 2.4, 0.24), wood_post)

	_add_box(sts["wood"], Vector3(-width * 0.48, 0.92, 0.0), Vector3(0.12, 0.12, length), wood_deck)
	_add_box(sts["wood"], Vector3(width * 0.48, 0.92, 0.0), Vector3(0.12, 0.12, length), wood_deck)

	_commit_sts(root, sts, "Bridge")
	return {
		"root": root,
		"bridge_box": {
			"world_pos": spec["world_pos"],
			"rot_y": float(spec["rot_y"]),
			"half_w": width * 0.52,
			"half_l": length * 0.52,
			"deck_y": (spec["world_pos"] as Vector3).y,
		}
	}


func build_relic_node() -> Node3D:
	var root := Node3D.new()
	root.name = "RelicCrystal"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_pyramid(st, Vector3(0.0, 0.0, 0.0), 0.36, 0.58, Color(1.0, 0.84, 0.22))
	_add_pyramid_inv(st, Vector3(0.0, 0.0, 0.0), 0.36, 0.58, Color(0.95, 0.66, 0.14))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.82, 0.28)
	mat.emission_energy_multiplier = 1.25
	mat.roughness = 0.25
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return root


func build_cave_shell_node(cave: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "CaveShell"
	root.rotation.y = float(cave.get("yaw", 0.0))

	var cp: Vector3 = cave["pos"]
	var floor_rel: float = float(cave["floor_y"]) - cp.y
	var ch_r: float = float(cave.get("chamber_radius", 9.8))
	var dome_r: float = ch_r + 2.2
	var apex_y: float = maxf(floor_rel + 5.7, 1.35)

	var cols := PackedVector3Array()
	var lights: Array[OmniLight3D] = []

	var rock_st := SurfaceTool.new()
	rock_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wood_st := SurfaceTool.new()
	wood_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var segs: int = 16
	var rings: int = 5
	# Elevações do domo rochoso (de baixo para o topo)
	var ring_r := [dome_r * 1.06, dome_r * 0.98, dome_r * 0.84, dome_r * 0.54, 0.0]
	var ring_y := [floor_rel - 0.9, floor_rel + 2.1, floor_rel + 4.1, apex_y - 0.55, apex_y]
	var ring_cols := [
		Color(0.30, 0.32, 0.36),
		Color(0.36, 0.38, 0.42),
		Color(0.42, 0.44, 0.47),
		Color(0.48, 0.50, 0.52),
		Color(0.50, 0.52, 0.53),
	]

	var pts: Array = []
	for ri in range(rings):
		var row: Array[Vector3] = []
		for si in range(segs):
			var ang: float = float(si) * TAU / float(segs)
			var jitter: float = 1.0 + sin(ang * 3.0 + float(ri) * 1.7) * 0.06 + cos(ang * 5.0 - float(ri)) * 0.04
			var rr: float = float(ring_r[ri]) * (jitter if ri < rings - 1 else 1.0)
			var yy: float = float(ring_y[ri]) + (sin(ang * 4.0 + float(ri)) * 0.22 if ri > 0 and ri < rings - 1 else 0.0)
			row.append(Vector3(sin(ang) * rr, yy, cos(ang) * rr))
		pts.append(row)

	for ri in range(rings - 1):
		var c_bot: Color = (ring_cols[ri] as Color).srgb_to_linear()
		var c_top: Color = (ring_cols[ri + 1] as Color).srgb_to_linear()
		for si in range(segs):
			var sn: int = (si + 1) % segs
			var ang_mid: float = wrapf((float(si) + 0.5) * TAU / float(segs), -PI, PI)
			# Deixa boca de entrada larga aberta em +Z (ang_mid próximo de 0)
			if ri <= 1 and absf(ang_mid) < 0.42:
				continue
			var p00: Vector3 = pts[ri][si]
			var p10: Vector3 = pts[ri][sn]
			var p01: Vector3 = pts[ri + 1][si]
			var p11: Vector3 = pts[ri + 1][sn]
			if ri == rings - 2:
				_tri_uv(rock_st, p00, p10, p01, Vector2(0.0, 1.0), Vector2(1.4, 1.0), Vector2(0.7, 0.0), c_top)
			else:
				_quad_uv(rock_st, p00, p10, p11, p01, c_bot.lerp(c_top, 0.5), 1.6, 1.2)

	# Túnel/Arco rochoso de entrada cobrindo a rampa em +Z (z = 7.4 até 12.6)
	var arch_z := [7.4, 9.8, 12.4]
	var arch_base_y := [floor_rel + 0.4, floor_rel + 1.6, -0.3]
	var arch_top_y := [floor_rel + 4.4, floor_rel + 4.8, 2.35]
	var arch_half_w := [3.8, 3.6, 3.4]
	var arch_c := Color(0.38, 0.40, 0.43).srgb_to_linear()
	for ai in range(arch_z.size() - 1):
		var z0: float = float(arch_z[ai])
		var z1: float = float(arch_z[ai + 1])
		var w0: float = float(arch_half_w[ai])
		var w1: float = float(arch_half_w[ai + 1])
		var by0: float = float(arch_base_y[ai])
		var by1: float = float(arch_base_y[ai + 1])
		var ty0: float = float(arch_top_y[ai])
		var ty1: float = float(arch_top_y[ai + 1])
		# Parede esquerda, teto inclinado e parede direita do portal
		_quad_uv(rock_st, Vector3(-w0, by0 - 1.2, z0), Vector3(-w1, by1 - 1.2, z1), Vector3(-w1 * 0.85, ty1, z1), Vector3(-w0 * 0.85, ty0, z0), arch_c, 1.2, 1.2)
		_quad_uv(rock_st, Vector3(w1, by1 - 1.2, z1), Vector3(w0, by0 - 1.2, z0), Vector3(w0 * 0.85, ty0, z0), Vector3(w1 * 0.85, ty1, z1), arch_c, 1.2, 1.2)
		_quad_uv(rock_st, Vector3(-w0 * 0.85, ty0, z0), Vector3(-w1 * 0.85, ty1, z1), Vector3(w1 * 0.85, ty1, z1), Vector3(w0 * 0.85, ty0, z0), arch_c, 1.8, 1.2)

	# Estalactites penduradas no teto da caverna
	for st_i in range(10):
		var s_ang: float = float(st_i) * (TAU / 10.0) + 0.35
		var s_rad: float = 2.4 + float(st_i % 3) * 1.9
		var sx: float = sin(s_ang) * s_rad
		var sz: float = cos(s_ang) * s_rad
		if sz > 5.0 and absf(sx) < 3.0:
			continue
		var s_len: float = 0.85 + float(st_i % 4) * 0.22
		var base_h: float = apex_y - 0.45 - (s_rad / dome_r) * 1.15
		_add_pyramid_inv(rock_st, Vector3(sx, base_h, sz), 0.28, s_len, Color(0.46, 0.48, 0.52))

	# Pórtico de madeira da entrada da mina (vigas + pilares)
	var timber_col := Color(0.54, 0.36, 0.22)
	var beam_col := Color(0.62, 0.42, 0.25)
	for frame_i in range(2):
		var fz: float = 12.1 if frame_i == 0 else 9.0
		var fy_bot: float = -0.5 if frame_i == 0 else floor_rel + 1.1
		var fy_top: float = 2.15 if frame_i == 0 else floor_rel + 4.35
		var f_h: float = maxf(fy_top - fy_bot, 2.6)
		var f_mid: float = fy_bot + f_h * 0.5
		_add_box(wood_st, Vector3(-3.0, f_mid, fz), Vector3(0.38, f_h, 0.38), timber_col)
		_add_box(wood_st, Vector3(3.0, f_mid, fz), Vector3(0.38, f_h, 0.38), timber_col)
		_add_box(wood_st, Vector3(0.0, fy_top, fz), Vector3(6.6, 0.38, 0.42), beam_col)

	rock_st.generate_normals()
	var rock_mi := MeshInstance3D.new()
	rock_mi.name = "CaveVaultMesh"
	rock_mi.mesh = rock_st.commit()
	rock_mi.material_override = cave_rock_mat
	rock_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(rock_mi)

	wood_st.generate_normals()
	var wood_mi := MeshInstance3D.new()
	wood_mi.name = "CaveBeamsMesh"
	wood_mi.mesh = wood_st.commit()
	wood_mi.material_override = wood_mat
	wood_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(wood_mi)

	# Tochas iluminando a entrada e luz ciano dos cristais no fundo da caverna
	for side_x in [-2.72, 2.72]:
		var torch_stick := _make_torch_visual(Vector3(side_x, 1.35, 11.85), side_x < 0.0)
		root.add_child(torch_stick)
	var entrance_light := _make_warm_light(Vector3(0.0, 1.9, 11.2), 16.0, 2.4)
	root.add_child(entrance_light)
	lights.append(entrance_light)

	var mid_light := _make_warm_light(Vector3(0.0, floor_rel + 3.1, 2.8), 15.0, 2.0)
	root.add_child(mid_light)
	lights.append(mid_light)

	var crystal_light := _make_warm_light(Vector3(0.0, floor_rel + 2.6, -3.8), 16.0, 2.1)
	crystal_light.light_color = Color(0.36, 0.90, 1.0)
	root.add_child(crystal_light)
	lights.append(crystal_light)

	# Colisores ao redor das paredes da caverna deixando a entrada em +Z livre
	var col_segs: int = 14
	for ci in range(col_segs):
		var c_ang: float = float(ci) * TAU / float(col_segs)
		if absf(wrapf(c_ang, -PI, PI)) < 0.44:
			continue
		cols.append(Vector3(sin(c_ang) * (ch_r + 0.2), cos(c_ang) * (ch_r + 0.2), 1.65))
	cols.append(Vector3(-3.0, 12.1, 0.45))
	cols.append(Vector3(3.0, 12.1, 0.45))

	return {
		"root": root,
		"colliders": cols,
		"lights": lights,
	}


func _make_torch_visual(pos: Vector3, tilt_left: bool) -> Node3D:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.z = -0.35 if tilt_left else 0.35
	var bm_s := BoxMesh.new()
	bm_s.size = Vector3(0.10, 0.62, 0.10)
	var stick := MeshInstance3D.new()
	stick.mesh = bm_s
	stick.material_override = wood_mat
	holder.add_child(stick)

	var bm_f := BoxMesh.new()
	bm_f.size = Vector3(0.16, 0.20, 0.16)
	var flame := MeshInstance3D.new()
	flame.mesh = bm_f
	flame.position = Vector3(0.0, 0.38, 0.0)
	flame.material_override = ember_mat
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(flame)
	return holder


func build_player_structure(kind: String) -> Node3D:
	var root := Node3D.new()
	var sts := _new_sts()
	match kind:
		"workbench":
			root.name = "PlayerWorkbench"
			var leg_col := Color(0.50, 0.33, 0.19)
			var frame_col := Color(0.64, 0.44, 0.26)
			for sx in [-0.52, 0.52]:
				for sz in [-0.40, 0.40]:
					_add_box(sts["wood"], Vector3(sx, 0.42, sz), Vector3(0.14, 0.84, 0.14), leg_col)
			# Prateleira inferior + estrutura do tampo
			_add_box(sts["wood"], Vector3(0.0, 0.24, 0.0), Vector3(1.12, 0.08, 0.84), leg_col)
			_add_box(sts["wood"], Vector3(0.0, 0.86, 0.0), Vector3(1.30, 0.12, 1.00), frame_col)
			# Martelinho decorativo em cima da bancada
			_add_box_rot(sts["wood"], Vector3(0.36, 0.96, 0.18), 0.45, Vector3(0.07, 0.06, 0.32), Color(0.72, 0.54, 0.32))
			_add_box_rot(sts["stone"], Vector3(0.42, 0.97, 0.04), 0.45, Vector3(0.18, 0.10, 0.10), Color(0.55, 0.58, 0.62))
			_commit_sts(root, sts, "Workbench")

			# Tampo com textura workbench_top (grade de crafting + ferramentas)
			var top_st := SurfaceTool.new()
			top_st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var tc := Color(0.95, 0.90, 0.82).srgb_to_linear()
			_quad_uv(top_st, Vector3(-0.62, 0.925, 0.47), Vector3(0.62, 0.925, 0.47), Vector3(0.62, 0.925, -0.47), Vector3(-0.62, 0.925, -0.47), tc, 1.0, 1.0)
			top_st.generate_normals()
			var top_mi := MeshInstance3D.new()
			top_mi.name = "WorkbenchTop"
			top_mi.mesh = top_st.commit()
			top_mi.material_override = bench_top_mat
			top_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			root.add_child(top_mi)
		"furnace":
			root.name = "PlayerFurnace"
			var st_dark := Color(0.48, 0.50, 0.54)
			var st_mid := Color(0.62, 0.64, 0.68)
			# Base, laterais, fundo, topo e chaminé da fornalha em tijolos de pedra
			_add_box(sts["stone"], Vector3(0.0, 0.16, 0.0), Vector3(1.36, 0.32, 1.24), st_dark)
			_add_box(sts["stone"], Vector3(-0.46, 0.72, 0.0), Vector3(0.36, 0.86, 1.14), st_mid)
			_add_box(sts["stone"], Vector3(0.46, 0.72, 0.0), Vector3(0.36, 0.86, 1.14), st_mid)
			_add_box(sts["stone"], Vector3(0.0, 0.72, -0.34), Vector3(0.68, 0.86, 0.46), st_dark)
			_add_box(sts["stone"], Vector3(0.0, 1.26, 0.0), Vector3(1.32, 0.28, 1.20), st_mid)
			_add_box(sts["stone"], Vector3(0.0, 1.78, -0.10), Vector3(0.64, 0.86, 0.64), st_dark)
			_add_box(sts["stone"], Vector3(0.0, 2.24, -0.10), Vector3(0.76, 0.14, 0.76), st_mid)
			_commit_sts(root, sts, "Furnace")

			# Brasas incandescentes dentro da boca da fornalha
			var ember_box := BoxMesh.new()
			ember_box.size = Vector3(0.56, 0.22, 0.50)
			var ember_mi := MeshInstance3D.new()
			ember_mi.name = "FurnaceEmbers"
			ember_mi.mesh = ember_box
			ember_mi.position = Vector3(0.0, 0.42, 0.18)
			ember_mi.material_override = ember_mat
			ember_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(ember_mi)

			root.add_child(_make_fire_fx(Vector3(0.0, 0.46, 0.26)))
			root.add_child(_make_warm_light(Vector3(0.0, 0.85, 0.75), 11.0, 2.0))
		"torch":
			root.name = "PlayerTorch"
			_add_box(sts["wood"], Vector3(0.0, 0.65, 0.0), Vector3(0.11, 1.30, 0.11), Color(0.52, 0.34, 0.20))
			_add_box(sts["stone"], Vector3(0.0, 1.24, 0.0), Vector3(0.16, 0.10, 0.16), Color(0.32, 0.34, 0.38))
			_commit_sts(root, sts, "Torch")
			var fl_mesh := BoxMesh.new()
			fl_mesh.size = Vector3(0.18, 0.22, 0.18)
			var fl_mi := MeshInstance3D.new()
			fl_mi.mesh = fl_mesh
			fl_mi.position = Vector3(0.0, 1.40, 0.0)
			fl_mi.material_override = ember_mat
			fl_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(fl_mi)
			root.add_child(_make_warm_light(Vector3(0.0, 1.55, 0.0), 13.5, 2.3))
		"campfire":
			root.name = "PlayerCampfire"
			_add_campfire_geometry(sts, Vector3.ZERO)
			_commit_sts(root, sts, "Campfire")
			root.add_child(_make_fire_fx(Vector3(0.0, 0.22, 0.0)))
			root.add_child(_make_warm_light(Vector3(0.0, 1.0, 0.0), 12.0, 2.2))
		"tent":
			root.name = "PlayerTent"
			_add_gable_roof(sts["cloth"], Vector3(0.0, 0.0, 0.0), 2.5, 3.2, 1.75, 0.0, Color(0.94, 0.48, 0.30))
			_add_box(sts["wood"], Vector3(0.0, 0.06, 0.0), Vector3(2.3, 0.12, 3.0), Color(0.56, 0.40, 0.26))
			_commit_sts(root, sts, "Tent")
		"bridge":
			root.name = "PlayerBridge"
			_add_box(sts["wood"], Vector3(0.0, 0.05, 0.0), Vector3(2.8, 0.22, 5.2), Color(0.72, 0.52, 0.32))
			_add_box(sts["wood"], Vector3(-1.32, 0.45, 0.0), Vector3(0.12, 0.12, 5.2), Color(0.58, 0.40, 0.24))
			_add_box(sts["wood"], Vector3(1.32, 0.45, 0.0), Vector3(0.12, 0.12, 5.2), Color(0.58, 0.40, 0.24))
			_commit_sts(root, sts, "PBridge")
	return root


func _add_house(sts: Dictionary, pos: Vector3, yaw: float, wall_col: Color, roof_col: Color, stone_wall: bool) -> void:
	var wall_st: SurfaceTool = sts["stone"] if stone_wall else sts["wood"]
	_add_box_rot(wall_st, pos + Vector3(0.0, 1.35, 0.0), yaw, Vector3(3.8, 2.7, 3.8), wall_col)
	_add_box_rot(sts["wood"], pos + Basis(Vector3.UP, yaw) * Vector3(0.0, 0.85, 1.92), yaw, Vector3(0.85, 1.65, 0.12), Color(0.52, 0.34, 0.20))
	_add_gable_roof(sts["roof"], pos + Vector3(0.0, 2.7, 0.0), 4.6, 4.6, 1.65, yaw, roof_col)


func _add_campfire_geometry(sts: Dictionary, pos: Vector3) -> void:
	for i in range(6):
		var a: float = float(i) * (TAU / 6.0)
		_add_box(sts["stone"], pos + Vector3(cos(a) * 0.48, 0.12, sin(a) * 0.48), Vector3(0.26, 0.24, 0.26), Color(0.68, 0.68, 0.70))
	_add_box_rot(sts["wood"], pos + Vector3(0.0, 0.16, 0.0), 0.4, Vector3(0.16, 0.14, 0.72), Color(0.56, 0.36, 0.20))
	_add_box_rot(sts["wood"], pos + Vector3(0.0, 0.18, 0.0), -0.8, Vector3(0.16, 0.14, 0.72), Color(0.50, 0.32, 0.18))


func _make_windmill_blades() -> Node3D:
	var pivot := Node3D.new()
	var sts := _new_sts()
	_add_box(sts["wood"], Vector3(0.0, 0.0, 0.0), Vector3(0.38, 0.38, 0.38), Color(0.54, 0.36, 0.20))
	for i in range(4):
		var ang: float = float(i) * PI * 0.5
		var xf := Transform3D(Basis(Vector3.BACK, ang), Vector3.ZERO)
		_add_box_xf(sts["wood"], xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 2.0, 0.0)), Vector3(0.18, 3.8, 0.12), Color(0.62, 0.42, 0.24))
		_add_box_xf(sts["cloth"], xf * Transform3D(Basis.IDENTITY, Vector3(0.48, 2.2, 0.02)), Vector3(0.82, 2.6, 0.06), Color(0.96, 0.92, 0.82))
	_commit_sts(pivot, sts, "Blades")
	return pivot


func _make_window_glow(pos: Vector3, yaw: float) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = Vector3(0.68, 0.58, 0.08)
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = emissive_mat
	mi.position = pos
	mi.rotation.y = yaw
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _make_warm_light(pos: Vector3, range_m: float, energy: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = Color(1.0, 0.68, 0.32)
	l.light_energy = energy
	l.omni_range = range_m
	l.shadow_enabled = false
	return l


func _make_fire_fx(pos: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = pos
	p.amount = 12
	p.lifetime = 0.9
	p.direction = Vector3.UP
	p.spread = 18.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0.0, 0.4, 0.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.18, 0.18, 0.18)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.58, 0.18)
	bm.material = mat
	p.mesh = bm
	return p


func _add_box(st: SurfaceTool, center: Vector3, dims: Vector3, col_srgb: Color) -> void:
	_add_box_xf(st, Transform3D(Basis.IDENTITY, center), dims, col_srgb)


func _add_box_rot(st: SurfaceTool, center: Vector3, yaw: float, dims: Vector3, col_srgb: Color) -> void:
	_add_box_xf(st, Transform3D(Basis(Vector3.UP, yaw), center), dims, col_srgb)


func _add_box_xf(st: SurfaceTool, xf: Transform3D, dims: Vector3, col_srgb: Color) -> void:
	var h: Vector3 = dims * 0.5
	var c := col_srgb.srgb_to_linear()
	var v0 := xf * Vector3(-h.x, -h.y, -h.z)
	var v1 := xf * Vector3(h.x, -h.y, -h.z)
	var v2 := xf * Vector3(h.x, h.y, -h.z)
	var v3 := xf * Vector3(-h.x, h.y, -h.z)
	var v4 := xf * Vector3(-h.x, -h.y, h.z)
	var v5 := xf * Vector3(h.x, -h.y, h.z)
	var v6 := xf * Vector3(h.x, h.y, h.z)
	var v7 := xf * Vector3(-h.x, h.y, h.z)

	var ux: float = maxf(dims.x * 0.45, 0.35)
	var uy: float = maxf(dims.y * 0.45, 0.35)
	var uz: float = maxf(dims.z * 0.45, 0.35)
	_quad_uv(st, v4, v5, v6, v7, c, ux, uy)
	_quad_uv(st, v1, v0, v3, v2, c, ux, uy)
	_quad_uv(st, v5, v1, v2, v6, c, uz, uy)
	_quad_uv(st, v0, v4, v7, v3, c, uz, uy)
	_quad_uv(st, v7, v6, v2, v3, c, ux, uz)


func _add_gable_roof(st: SurfaceTool, base_center: Vector3, w: float, d: float, h: float, yaw: float, col_srgb: Color) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), base_center)
	var c := col_srgb.srgb_to_linear()
	var hw: float = w * 0.5
	var hd: float = d * 0.5
	var fl := xf * Vector3(-hw, 0.0, hd)
	var fr := xf * Vector3(hw, 0.0, hd)
	var bl := xf * Vector3(-hw, 0.0, -hd)
	var br := xf * Vector3(hw, 0.0, -hd)
	var rf := xf * Vector3(0.0, h, hd)
	var rb := xf * Vector3(0.0, h, -hd)

	_quad_uv(st, fl, rf, rb, bl, c, d * 0.45, h * 0.7)
	_quad_uv(st, fr, br, rb, rf, c, d * 0.45, h * 0.7)
	_tri_uv(st, fl, fr, rf, Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(0.5, 0.0), c)
	_tri_uv(st, br, bl, rb, Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(0.5, 0.0), c)


func _add_pyramid(st: SurfaceTool, base_center: Vector3, half_w: float, h: float, col_srgb: Color) -> void:
	var c := col_srgb.srgb_to_linear()
	var fl := base_center + Vector3(-half_w, 0.0, half_w)
	var fr := base_center + Vector3(half_w, 0.0, half_w)
	var bl := base_center + Vector3(-half_w, 0.0, -half_w)
	var br := base_center + Vector3(half_w, 0.0, -half_w)
	var apex := base_center + Vector3(0.0, h, 0.0)
	_tri_uv(st, fl, fr, apex, Vector2(0.0, 1.0), Vector2(1.4, 1.0), Vector2(0.7, 0.0), c)
	_tri_uv(st, fr, br, apex, Vector2(0.0, 1.0), Vector2(1.4, 1.0), Vector2(0.7, 0.0), c)
	_tri_uv(st, br, bl, apex, Vector2(0.0, 1.0), Vector2(1.4, 1.0), Vector2(0.7, 0.0), c)
	_tri_uv(st, bl, fl, apex, Vector2(0.0, 1.0), Vector2(1.4, 1.0), Vector2(0.7, 0.0), c)


func _add_pyramid_inv(st: SurfaceTool, base_center: Vector3, half_w: float, h: float, col_srgb: Color) -> void:
	var c := col_srgb.srgb_to_linear()
	var fl := base_center + Vector3(-half_w, 0.0, half_w)
	var fr := base_center + Vector3(half_w, 0.0, half_w)
	var bl := base_center + Vector3(-half_w, 0.0, -half_w)
	var br := base_center + Vector3(half_w, 0.0, -half_w)
	var apex := base_center + Vector3(0.0, -h, 0.0)
	_tri_uv(st, fr, fl, apex, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(0.5, 1.0), c)
	_tri_uv(st, br, fr, apex, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(0.5, 1.0), c)
	_tri_uv(st, bl, br, apex, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(0.5, 1.0), c)
	_tri_uv(st, fl, bl, apex, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(0.5, 1.0), c)


func _quad_uv(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, u_s: float, v_s: float) -> void:
	_tri_uv(st, a, b, c, Vector2(0.0, v_s), Vector2(u_s, v_s), Vector2(u_s, 0.0), col)
	_tri_uv(st, a, c, d, Vector2(0.0, v_s), Vector2(u_s, 0.0), Vector2(0.0, 0.0), col)


func _tri_uv(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, col: Color) -> void:
	st.set_color(col)
	st.set_uv(ua)
	st.add_vertex(a)
	st.set_color(col)
	st.set_uv(ub)
	st.add_vertex(b)
	st.set_color(col)
	st.set_uv(uc)
	st.add_vertex(c)
