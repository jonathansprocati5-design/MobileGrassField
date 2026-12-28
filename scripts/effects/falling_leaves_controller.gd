class_name FallingLeavesController
extends Node3D

## Simula folhas reais caindo suavemente das copas das árvores próximas (1 único MultiMesh draw call!).
## Herda a cor da folhagem da árvore (rosa na Cerejeira, verde no Carvalho, oliva na Savana, etc.),
## acompanha o vento e adapta a quantidade de folhas ao nível de polígonos.

@export var world_manager: WorldManager
@export var explorer_node: Node3D

var _mm_node: MultiMeshInstance3D
var _mm: MultiMesh
var _mat: StandardMaterial3D
var _leaf_count: int = 70
var _leaves: Array[Dictionary] = []
var _canopy_refresh_timer: float = 0.0
var _cached_canopies: Array[Dictionary] = []


func _ready() -> void:
	_mat = StandardMaterial3D.new()
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.vertex_color_use_as_albedo = true
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_mat.alpha_scissor_threshold = 0.40
	_mat.roughness = 0.90
	_mat.metallic = 0.0

	_mm_node = MultiMeshInstance3D.new()
	_mm_node.name = "FallingLeavesMultiMesh"
	_mm_node.material_override = _mat
	_mm_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mm_node.custom_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 40, 80))
	add_child(_mm_node)

	if TextureLibrary != null:
		TextureLibrary.textures_updated.connect(_on_textures_updated)
		_on_textures_updated(TextureLibrary.get_quality())

	if world_manager != null:
		world_manager.origin_shifted.connect(_on_origin_shifted)
		world_manager.polygon_quality_changed.connect(_on_poly_changed)
		world_manager.world_regenerated.connect(func(_s: String, _si: int, _sp: Vector3) -> void:
			_cached_canopies.clear()
			_canopy_refresh_timer = 0.0
		)
		_setup_pool(world_manager.get_polygon_quality())


func _on_textures_updated(_tier: int) -> void:
	if TextureLibrary != null and _mat != null:
		_mat.albedo_texture = TextureLibrary.get_tex("falling_leaf")


func _on_poly_changed(tier: int) -> void:
	_setup_pool(tier)


func _on_origin_shifted(shift_delta: Vector3) -> void:
	for lf in _leaves:
		lf["pos"] = (lf["pos"] as Vector3) - shift_delta


func _setup_pool(poly_tier: int) -> void:
	if world_manager == null or world_manager.get_meshes() == null:
		return
	_leaf_count = 32 if poly_tier == 0 else (72 if poly_tier == 1 else 120)

	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = world_manager.get_meshes().falling_leaf_mesh
	_mm.instance_count = _leaf_count
	_mm_node.multimesh = _mm

	_leaves.clear()
	for i in range(_leaf_count):
		_leaves.append({
			"active": false,
			"pos": Vector3.ZERO,
			"rot": Vector3.ZERO,
			"rot_vel": Vector3.ZERO,
			"fall_speed": 1.0,
			"phase": randf_range(0.0, TAU),
			"life": randf_range(0.0, 2.5),
			"land_timer": 0.0,
			"leaf_scale": randf_range(0.75, 1.30),
			"color_lin": Color.WHITE,
			"ground_y": 0.0,
		})
		_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))
		_mm.set_instance_color(i, Color.WHITE)


func _respawn_leaf(lf: Dictionary) -> void:
	if _cached_canopies.is_empty() or world_manager == null:
		lf["active"] = false
		lf["life"] = randf_range(0.4, 1.2)
		return

	var cp: Dictionary = _cached_canopies[randi() % _cached_canopies.size()]
	var c_local: Vector3 = world_manager.world_to_local(cp["world_pos"])
	var r: float = float(cp["radius"])
	var ang: float = randf_range(0.0, TAU)
	var dist: float = sqrt(randf()) * r
	var start_p := Vector3(c_local.x + cos(ang) * dist, c_local.y + randf_range(-0.6, 1.2), c_local.z + sin(ang) * dist)

	lf["active"] = true
	lf["pos"] = start_p
	lf["rot"] = Vector3(randf_range(0.0, TAU), randf_range(0.0, TAU), randf_range(0.0, TAU))
	lf["rot_vel"] = Vector3(randf_range(-2.6, 2.6), randf_range(-2.2, 2.2), randf_range(-2.4, 2.4))
	lf["fall_speed"] = randf_range(0.62, 1.18)
	lf["phase"] = randf_range(0.0, TAU)
	lf["life"] = randf_range(5.0, 9.0)
	lf["land_timer"] = 0.0
	lf["leaf_scale"] = randf_range(0.72, 1.32)
	var base_c: Color = cp["color_srgb"]
	var shift: float = randf_range(-0.05, 0.06)
	var col_srgb := Color(
		clampf(base_c.r + shift + 0.04, 0.0, 1.0),
		clampf(base_c.g + shift, 0.0, 1.0),
		clampf(base_c.b + shift * 0.6, 0.0, 1.0),
		1.0
	)
	lf["color_lin"] = col_srgb.srgb_to_linear()
	lf["ground_y"] = maxf(world_manager.get_height_at(start_p.x, start_p.z), world_manager.get_water_level()) + 0.05


func _process(delta: float) -> void:
	if _mm == null or world_manager == null or explorer_node == null:
		return

	var p_pos: Vector3 = explorer_node.global_position
	_mm_node.custom_aabb = AABB(p_pos - Vector3(40, 12, 40), Vector3(80, 40, 80))

	_canopy_refresh_timer -= delta
	if _canopy_refresh_timer <= 0.0:
		_canopy_refresh_timer = 1.0
		_cached_canopies = world_manager.get_nearby_tree_canopies(p_pos, 32.0)

	var wind_str: float = world_manager.get_effective_wind_strength()
	var wind_spd: float = world_manager.get_wind_speed()
	var wind_vec := Vector2(1.0, 0.45).normalized() * (0.45 + wind_str * 3.8)

	for i in range(_leaves.size()):
		var lf: Dictionary = _leaves[i]
		if not bool(lf["active"]):
			lf["life"] = float(lf["life"]) - delta
			if float(lf["life"]) <= 0.0:
				_respawn_leaf(lf)
			if not bool(lf["active"]):
				_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))
			continue

		lf["phase"] = float(lf["phase"]) + delta * (1.8 + wind_spd * 0.45)
		var pos_v: Vector3 = lf["pos"]
		var gy: float = float(lf["ground_y"])

		if pos_v.y > gy:
			var sway_x: float = sin(float(lf["phase"])) * (0.85 + wind_str * 2.2)
			var sway_z: float = cos(float(lf["phase"]) * 0.78) * (0.65 + wind_str * 1.6)
			pos_v.x += (wind_vec.x + sway_x) * delta
			pos_v.z += (wind_vec.y + sway_z) * delta
			pos_v.y -= float(lf["fall_speed"]) * delta
			var rv: Vector3 = lf["rot_vel"]
			lf["rot"] = (lf["rot"] as Vector3) + rv * delta
			if pos_v.y <= gy:
				pos_v.y = gy
				lf["land_timer"] = randf_range(0.6, 1.8)
				var flat_r: Vector3 = lf["rot"]
				lf["rot"] = Vector3(0.0, flat_r.y, 0.0)
			lf["pos"] = pos_v
		else:
			lf["land_timer"] = float(lf["land_timer"]) - delta
			if float(lf["land_timer"]) <= 0.0:
				_respawn_leaf(lf)
				if not bool(lf["active"]):
					continue

		lf["life"] = float(lf["life"]) - delta
		if float(lf["life"]) <= 0.0:
			_respawn_leaf(lf)
			if not bool(lf["active"]):
				continue

		var sc: float = float(lf["leaf_scale"])
		var basis := Basis.from_euler(lf["rot"]).scaled(Vector3(sc, sc, sc))
		_mm.set_instance_transform(i, Transform3D(basis, lf["pos"]))
		_mm.set_instance_color(i, lf["color_lin"])
