class_name StructureMeshes
extends RefCounted

## Construtor procedural texturizado de estruturas de biomas (POIs), pontes sobre rios,
## relíquias colecionáveis e construções do jogador (fogueira, barraca, ponte).
## Usa 4 materiais alimentados pelo TextureLibrary: madeira, pedra, telhas e tecido.

var wood_mat: StandardMaterial3D
var stone_mat: StandardMaterial3D
var roof_mat: StandardMaterial3D
var cloth_mat: StandardMaterial3D
var emissive_mat: StandardMaterial3D


func _init() -> void:
	wood_mat = _make_tex_mat()
	stone_mat = _make_tex_mat()
	roof_mat = _make_tex_mat()
	cloth_mat = _make_tex_mat()

	emissive_mat = StandardMaterial3D.new()
	emissive_mat.albedo_color = Color(1.0, 0.80, 0.36)
	emissive_mat.emission_enabled = true
	emissive_mat.emission = Color(1.0, 0.72, 0.25)
	emissive_mat.emission_energy_multiplier = 0.0
	emissive_mat.roughness = 0.4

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


func build_player_structure(kind: String) -> Node3D:
	var root := Node3D.new()
	var sts := _new_sts()
	match kind:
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
