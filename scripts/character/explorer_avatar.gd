class_name ExplorerAvatar
extends Node3D

## Avatar 3D texturizado e articulado do explorador (orientado para -Z = frente).
## Suporta 3 níveis de polígonos (Cápsulas/Cilindros vs Low-Poly), texturas do TextureLibrary,
## cachecol/capa articulada que tremula no vento, squash-and-stretch e animações fluidas.

const OUTFIT_PALETTES: Array[Dictionary] = [
	{ "name": "Explorador Verde", "shirt": Color(0.28, 0.64, 0.38), "pants": Color(0.36, 0.31, 0.25), "pack": Color(0.66, 0.44, 0.24), "hat": Color(0.56, 0.38, 0.20), "scarf": Color(0.92, 0.34, 0.24) },
	{ "name": "Aventureiro Azul", "shirt": Color(0.26, 0.52, 0.80), "pants": Color(0.28, 0.31, 0.38), "pack": Color(0.70, 0.48, 0.24), "hat": Color(0.34, 0.46, 0.66), "scarf": Color(0.96, 0.78, 0.26) },
	{ "name": "Nômade Vermelho", "shirt": Color(0.84, 0.34, 0.28), "pants": Color(0.36, 0.28, 0.24), "pack": Color(0.84, 0.70, 0.48), "hat": Color(0.60, 0.26, 0.20), "scarf": Color(0.96, 0.90, 0.76) },
	{ "name": "Andarilho Ocre", "shirt": Color(0.90, 0.68, 0.28), "pants": Color(0.38, 0.32, 0.24), "pack": Color(0.40, 0.56, 0.34), "hat": Color(0.78, 0.62, 0.34), "scarf": Color(0.24, 0.54, 0.68) },
	{ "name": "Guardião Roxo", "shirt": Color(0.56, 0.38, 0.76), "pants": Color(0.26, 0.26, 0.34), "pack": Color(0.76, 0.66, 0.50), "hat": Color(0.44, 0.28, 0.58), "scarf": Color(0.92, 0.76, 0.38) },
	{ "name": "Ártico Branco", "shirt": Color(0.92, 0.95, 0.98), "pants": Color(0.32, 0.42, 0.54), "pack": Color(0.76, 0.36, 0.28), "hat": Color(0.28, 0.48, 0.66), "scarf": Color(0.88, 0.30, 0.26) },
]

const HAT_NAMES: Array[String] = ["Sem Chapéu", "Chapéu Explorador", "Gorro Aventura", "Capuz"]

var _poly_quality: int = 1
var _body_root: Node3D
var _head_pivot: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _scarf_1: Node3D
var _scarf_2: Node3D
var _tool_node: Node3D
var _tool_axe: Node3D
var _tool_pickaxe: Node3D
var _tool_shovel: Node3D
var _tool_rod: Node3D
var _rod_tip: Node3D
var _tool_mode: String = "none"
var _is_fishing_pose: bool = false

var _shirt_mat: StandardMaterial3D
var _pants_mat: StandardMaterial3D
var _pack_mat: StandardMaterial3D
var _hat_mat: StandardMaterial3D
var _scarf_mat: StandardMaterial3D
var _wood_mat: StandardMaterial3D
var _metal_mat: StandardMaterial3D
var _skin_mat: StandardMaterial3D
var _eye_mat: StandardMaterial3D
var _boot_mat: StandardMaterial3D

var _hat_explorer: Node3D
var _hat_beanie: Node3D
var _hat_hood: Node3D

var _particles: CPUParticles3D
var _part_mat: StandardMaterial3D
var _walk_phase: float = 0.0
var _idle_time: float = 0.0
var _squash: float = 0.0
var _was_grounded: bool = true
var _prev_speed_norm: float = 0.0


func _ready() -> void:
	if GameState != null:
		_poly_quality = clampi(int(GameState.settings.get("polygon_quality", 1)), 0, 2)
		GameState.settings_changed.connect(_on_settings_changed)
	if TextureLibrary != null:
		TextureLibrary.textures_updated.connect(_on_textures_updated)

	_init_materials()
	_apply_textures()
	_build_body()
	_build_foot_particles()
	_on_settings_changed()


func _init_materials() -> void:
	_shirt_mat = _make_mat(Color(0.28, 0.64, 0.38), true)
	_pants_mat = _make_mat(Color(0.36, 0.31, 0.25), true)
	_pack_mat = _make_mat(Color(0.66, 0.44, 0.24), true)
	_hat_mat = _make_mat(Color(0.56, 0.38, 0.20), true)
	_scarf_mat = _make_mat(Color(0.92, 0.34, 0.24), true)
	_wood_mat = _make_mat(Color(0.68, 0.46, 0.26), true)
	_metal_mat = _make_mat(Color(0.76, 0.80, 0.86), true)
	_metal_mat.roughness = 0.45
	_metal_mat.metallic = 0.35
	_skin_mat = _make_mat(Color(0.94, 0.76, 0.60), false)
	_eye_mat = _make_mat(Color(0.10, 0.12, 0.16), false)
	_boot_mat = _make_mat(Color(0.26, 0.18, 0.13), true)


func _make_mat(c: Color, triplanar: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.86
	m.metallic = 0.0
	if triplanar:
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(2.2, 2.2, 2.2)
	return m


func _on_textures_updated(_tier: int) -> void:
	_apply_textures()


func _apply_textures() -> void:
	if TextureLibrary == null:
		return
	var cloth: Texture2D = TextureLibrary.get_tex("cloth_weave")
	var bark: Texture2D = TextureLibrary.get_tex("bark")
	var rock: Texture2D = TextureLibrary.get_tex("terrain_rock")
	_shirt_mat.albedo_texture = cloth
	_pants_mat.albedo_texture = cloth
	_pack_mat.albedo_texture = cloth
	_hat_mat.albedo_texture = cloth
	_scarf_mat.albedo_texture = cloth
	_boot_mat.albedo_texture = bark
	_wood_mat.albedo_texture = bark
	_metal_mat.albedo_texture = rock


func _on_settings_changed() -> void:
	if GameState != null:
		apply_style(int(GameState.settings.get("outfit_color_index", 0)), int(GameState.settings.get("hat_style_index", 1)))


func set_polygon_quality(tier: int) -> void:
	var clamped: int = clampi(tier, 0, 2)
	if clamped == _poly_quality:
		return
	_poly_quality = clamped
	if _body_root != null:
		_body_root.queue_free()
		_body_root = null
	_build_body()
	_on_settings_changed()


func _box_part(parent: Node3D, dims: Vector3, pos: Vector3, mat: Material, node_name: String = "Part") -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = dims
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


func _capsule_part(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, node_name: String = "Part") -> MeshInstance3D:
	if _poly_quality == 0:
		return _box_part(parent, Vector3(radius * 2.0, height, radius * 2.0), pos, mat, node_name)
	var cm := CapsuleMesh.new()
	cm.radius = radius
	cm.height = height
	cm.radial_segments = 8 if _poly_quality == 1 else 14
	cm.rings = 3 if _poly_quality == 1 else 5
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


func _cyl_part(parent: Node3D, r_top: float, r_bot: float, height: float, pos: Vector3, mat: Material, node_name: String = "Part") -> MeshInstance3D:
	if _poly_quality == 0:
		var m: float = maxf(r_top, r_bot) * 2.0
		return _box_part(parent, Vector3(m, height, m), pos, mat, node_name)
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = height
	cm.radial_segments = 10 if _poly_quality == 1 else 16
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


func _build_body() -> void:
	_body_root = Node3D.new()
	_body_root.name = "BodyRoot"
	add_child(_body_root)

	# Torso estilizado com cinto e mochila arredondada
	_capsule_part(_body_root, 0.24, 0.68, Vector3(0.0, 0.96, 0.0), _shirt_mat, "Torso")
	_box_part(_body_root, Vector3(0.50, 0.08, 0.34), Vector3(0.0, 0.72, 0.0), _boot_mat, "Belt")
	_box_part(_body_root, Vector3(0.38, 0.44, 0.22), Vector3(0.0, 0.98, 0.23), _pack_mat, "Backpack")
	_box_part(_body_root, Vector3(0.28, 0.14, 0.08), Vector3(0.0, 0.86, 0.34), _hat_mat, "PackPocket")

	# Cachecol / capa articulada em 2 segmentos
	_box_part(_body_root, Vector3(0.36, 0.10, 0.32), Vector3(0.0, 1.26, 0.0), _scarf_mat, "Collar")
	_scarf_1 = Node3D.new()
	_scarf_1.position = Vector3(0.0, 1.24, 0.16)
	_body_root.add_child(_scarf_1)
	_box_part(_scarf_1, Vector3(0.24, 0.32, 0.05), Vector3(0.0, -0.15, 0.14), _scarf_mat, "ScarfA")
	_scarf_2 = Node3D.new()
	_scarf_2.position = Vector3(0.0, -0.30, 0.14)
	_scarf_1.add_child(_scarf_2)
	_box_part(_scarf_2, Vector3(0.22, 0.26, 0.04), Vector3(0.0, -0.13, 0.02), _scarf_mat, "ScarfB")

	# Cabeça arredondada (em Média/Alta) + olhos expressivos voltados para -Z
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0.0, 1.32, 0.0)
	_body_root.add_child(_head_pivot)
	if _poly_quality == 0:
		_box_part(_head_pivot, Vector3(0.40, 0.40, 0.40), Vector3(0.0, 0.20, 0.0), _skin_mat, "Head")
	else:
		var sm := SphereMesh.new()
		sm.radius = 0.22
		sm.height = 0.44
		sm.radial_segments = 12 if _poly_quality == 1 else 20
		sm.rings = 6 if _poly_quality == 1 else 10
		var hm := MeshInstance3D.new()
		hm.mesh = sm
		hm.material_override = _skin_mat
		hm.position = Vector3(0.0, 0.22, 0.0)
		hm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_head_pivot.add_child(hm)
	_box_part(_head_pivot, Vector3(0.06, 0.08, 0.04), Vector3(-0.085, 0.24, -0.20), _eye_mat, "EyeL")
	_box_part(_head_pivot, Vector3(0.06, 0.08, 0.04), Vector3(0.085, 0.24, -0.20), _eye_mat, "EyeR")

	# Estilos de chapéu
	_hat_explorer = Node3D.new()
	_head_pivot.add_child(_hat_explorer)
	_cyl_part(_hat_explorer, 0.38, 0.40, 0.05, Vector3(0.0, 0.38, 0.0), _hat_mat, "Brim")
	_cyl_part(_hat_explorer, 0.20, 0.24, 0.18, Vector3(0.0, 0.48, 0.0), _hat_mat, "Crown")
	_cyl_part(_hat_explorer, 0.235, 0.235, 0.05, Vector3(0.0, 0.42, 0.0), _scarf_mat, "HatBand")

	_hat_beanie = Node3D.new()
	_head_pivot.add_child(_hat_beanie)
	_cyl_part(_hat_beanie, 0.20, 0.24, 0.18, Vector3(0.0, 0.40, 0.02), _hat_mat, "Beanie")
	_box_part(_hat_beanie, Vector3(0.11, 0.11, 0.11), Vector3(0.0, 0.52, 0.04), _pack_mat, "Pom")

	_hat_hood = Node3D.new()
	_head_pivot.add_child(_hat_hood)
	_box_part(_hat_hood, Vector3(0.48, 0.44, 0.40), Vector3(0.0, 0.25, 0.06), _hat_mat, "Hood")

	# Braços e mãos articulados
	_arm_l = Node3D.new()
	_arm_l.position = Vector3(-0.32, 1.18, 0.0)
	_body_root.add_child(_arm_l)
	_capsule_part(_arm_l, 0.09, 0.52, Vector3(0.0, -0.22, 0.0), _shirt_mat, "ArmL")

	_arm_r = Node3D.new()
	_arm_r.position = Vector3(0.32, 1.18, 0.0)
	_body_root.add_child(_arm_r)
	_capsule_part(_arm_r, 0.09, 0.52, Vector3(0.0, -0.22, 0.0), _shirt_mat, "ArmR")

	_tool_node = Node3D.new()
	_tool_node.position = Vector3(0.0, -0.44, -0.10)
	_arm_r.add_child(_tool_node)

	# Machado (coleta de árvores / ação)
	_tool_axe = Node3D.new()
	_tool_node.add_child(_tool_axe)
	_box_part(_tool_axe, Vector3(0.06, 0.52, 0.06), Vector3(0.0, 0.06, -0.18), _wood_mat, "AxeHandle")
	_box_part(_tool_axe, Vector3(0.10, 0.18, 0.24), Vector3(0.0, 0.26, -0.28), _metal_mat, "AxeBlade")

	# Picareta (mineração e escavação de rocha)
	_tool_pickaxe = Node3D.new()
	_tool_node.add_child(_tool_pickaxe)
	_box_part(_tool_pickaxe, Vector3(0.06, 0.62, 0.06), Vector3(0.0, 0.06, -0.20), _wood_mat, "PickHandle")
	_box_part(_tool_pickaxe, Vector3(0.46, 0.09, 0.10), Vector3(0.0, 0.34, -0.24), _metal_mat, "PickHead")
	_box_part(_tool_pickaxe, Vector3(0.12, 0.10, 0.08), Vector3(-0.24, 0.29, -0.24), _metal_mat, "PickTipL")
	_box_part(_tool_pickaxe, Vector3(0.12, 0.10, 0.08), Vector3(0.24, 0.29, -0.24), _metal_mat, "PickTipR")

	# Pá (escavação de solo)
	_tool_shovel = Node3D.new()
	_tool_node.add_child(_tool_shovel)
	_box_part(_tool_shovel, Vector3(0.06, 0.62, 0.06), Vector3(0.0, 0.06, -0.20), _wood_mat, "ShovelHandle")
	_box_part(_tool_shovel, Vector3(0.20, 0.24, 0.05), Vector3(0.0, 0.38, -0.24), _metal_mat, "ShovelBlade")

	# Vara de Pesca (com molinete e ponta para linha 3D)
	_tool_rod = Node3D.new()
	_tool_node.add_child(_tool_rod)
	var rod_shaft := _box_part(_tool_rod, Vector3(0.045, 0.045, 1.65), Vector3(0.0, 0.32, -0.82), _wood_mat, "RodShaft")
	rod_shaft.rotation.x = 0.34
	_box_part(_tool_rod, Vector3(0.11, 0.11, 0.14), Vector3(0.0, 0.04, -0.22), _metal_mat, "RodReel")
	_rod_tip = Node3D.new()
	_rod_tip.name = "RodTip"
	_rod_tip.position = Vector3(0.0, 0.60, -1.58)
	_tool_rod.add_child(_rod_tip)

	_apply_tool_visibility()

	# Pernas e botas
	_leg_l = Node3D.new()
	_leg_l.position = Vector3(-0.13, 0.65, 0.0)
	_body_root.add_child(_leg_l)
	_capsule_part(_leg_l, 0.10, 0.56, Vector3(0.0, -0.26, 0.0), _pants_mat, "LegL")
	_box_part(_leg_l, Vector3(0.20, 0.14, 0.26), Vector3(0.0, -0.56, -0.04), _boot_mat, "BootL")

	_leg_r = Node3D.new()
	_leg_r.position = Vector3(0.13, 0.65, 0.0)
	_body_root.add_child(_leg_r)
	_capsule_part(_leg_r, 0.10, 0.56, Vector3(0.0, -0.26, 0.0), _pants_mat, "LegR")
	_box_part(_leg_r, Vector3(0.20, 0.14, 0.26), Vector3(0.0, -0.56, -0.04), _boot_mat, "BootR")


func _build_foot_particles() -> void:
	_particles = CPUParticles3D.new()
	_particles.name = "FootParticles"
	_particles.position = Vector3(0.0, 0.10, 0.0)
	_particles.emitting = false
	_particles.amount = 10
	_particles.lifetime = 0.48
	_particles.direction = Vector3(0.0, 1.0, 0.4)
	_particles.spread = 45.0
	_particles.initial_velocity_min = 0.9
	_particles.initial_velocity_max = 2.0
	_particles.gravity = Vector3(0.0, -6.0, 0.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.11, 0.11, 0.11)
	_part_mat = StandardMaterial3D.new()
	_part_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_part_mat.albedo_color = Color(0.85, 0.92, 0.98)
	bm.material = _part_mat
	_particles.mesh = bm
	add_child(_particles)


func apply_style(outfit_idx: int, hat_idx: int) -> void:
	var p: Dictionary = OUTFIT_PALETTES[clampi(outfit_idx, 0, OUTFIT_PALETTES.size() - 1)]
	_shirt_mat.albedo_color = p["shirt"]
	_pants_mat.albedo_color = p["pants"]
	_pack_mat.albedo_color = p["pack"]
	_hat_mat.albedo_color = p["hat"]
	_scarf_mat.albedo_color = p["scarf"]

	if _hat_explorer != null:
		var h: int = clampi(hat_idx, 0, 3)
		_hat_explorer.visible = (h == 1)
		_hat_beanie.visible = (h == 2)
		_hat_hood.visible = (h == 3)


func update_animation(
	delta: float,
	speed_norm: float,
	is_sprinting: bool,
	is_grounded: bool,
	is_swimming: bool,
	swing_t: float,
	surface_type: String
) -> void:
	if _body_root == null:
		return
	_idle_time += delta

	# Detecta impulso de pulo e aterrissagem para squash-and-stretch suave
	if _was_grounded and not is_grounded and not is_swimming:
		_squash = 0.16 # estica ao pular
	elif not _was_grounded and is_grounded and not is_swimming:
		_squash = -0.20 # amassa suavemente ao pousar
	_was_grounded = is_grounded
	_squash = lerpf(_squash, 0.0, 1.0 - exp(-10.0 * delta))
	_body_root.scale = Vector3(1.0 - _squash * 0.45, 1.0 + _squash, 1.0 - _squash * 0.45)

	var freq: float = 12.0 if is_sprinting else 8.2
	if speed_norm > 0.08:
		_walk_phase += delta * freq * clampf(speed_norm, 0.4, 1.45)
	else:
		_walk_phase = move_toward(_walk_phase, 0.0, delta * 3.0)

	var blend: float = 1.0 - exp(-11.0 * delta)
	var swing_amp: float = (0.78 if is_sprinting else 0.50) * clampf(speed_norm, 0.0, 1.2)
	var breath: float = sin(_idle_time * 2.4) * 0.025

	if is_swimming:
		_body_root.rotation.x = lerpf(_body_root.rotation.x, -0.52, blend)
		_body_root.position.y = lerpf(_body_root.position.y, -0.18 + sin(_walk_phase * 0.8) * 0.06, blend)
		_leg_l.rotation.x = sin(_walk_phase * 1.45) * 0.52
		_leg_r.rotation.x = -_leg_l.rotation.x
		_arm_l.rotation.x = -0.95 + sin(_walk_phase) * 0.72
		_arm_r.rotation.x = -0.95 - sin(_walk_phase) * 0.72
		_head_pivot.rotation.x = lerpf(_head_pivot.rotation.x, 0.40, blend)
	elif not is_grounded:
		_body_root.rotation.x = lerpf(_body_root.rotation.x, 0.12, blend)
		_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.38, blend)
		_leg_r.rotation.x = lerpf(_leg_r.rotation.x, -0.28, blend)
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -0.52, blend)
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -0.52, blend)
		_head_pivot.rotation.x = lerpf(_head_pivot.rotation.x, -0.06, blend)
	else:
		var accel_lean: float = clampf((speed_norm - _prev_speed_norm) * 0.65, -0.1, 0.14)
		_body_root.rotation.x = lerpf(_body_root.rotation.x, (0.14 if is_sprinting else 0.04 * speed_norm) + accel_lean, blend)
		_body_root.position.y = lerpf(_body_root.position.y, absf(sin(_walk_phase)) * 0.075 * speed_norm + breath, blend)
		_leg_l.rotation.x = sin(_walk_phase) * swing_amp
		_leg_r.rotation.x = -_leg_l.rotation.x
		_arm_l.rotation.x = -sin(_walk_phase) * swing_amp * 0.90 + sin(_idle_time * 2.2) * 0.04
		_arm_r.rotation.x = sin(_walk_phase) * swing_amp * 0.90 - sin(_idle_time * 2.2) * 0.04
		_head_pivot.rotation.x = lerpf(_head_pivot.rotation.x, sin(_walk_phase * 2.0) * 0.03 * speed_norm + breath * 0.8, blend)
		_head_pivot.rotation.z = lerpf(_head_pivot.rotation.z, sin(_walk_phase) * 0.025 * speed_norm, blend)

	# Cachecol/capa esvoaçante com movimento + vento
	if _scarf_1 != null and _scarf_2 != null:
		var flutter: float = sin(_idle_time * (6.2 if is_sprinting else 3.4)) * (0.28 if is_sprinting else 0.12)
		var lift: float = 0.22 + speed_norm * (0.55 if is_sprinting else 0.36)
		_scarf_1.rotation.x = lerpf(_scarf_1.rotation.x, lift + flutter, blend)
		_scarf_2.rotation.x = lerpf(_scarf_2.rotation.x, lift * 0.55 - flutter * 1.4, blend)

	var show_persistent_tool: bool = (_tool_mode == "fishing_rod" or _tool_mode == "pickaxe" or _tool_mode == "shovel")
	if swing_t > 0.0:
		_tool_node.visible = true
		if _tool_mode == "none":
			_set_active_subtool("axe")
		# Golpe em 2 tempos: prepara para trás e desce rápido
		var arc: float = -1.65 + sin(swing_t * PI) * 2.15 if swing_t > 0.22 else -0.4 - swing_t * 5.0
		_arm_r.rotation.x = arc
	elif _is_fishing_pose and _tool_mode == "fishing_rod":
		_tool_node.visible = true
		_set_active_subtool("fishing_rod")
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, 0.42 + sin(_idle_time * 2.2) * 0.04, blend)
	elif show_persistent_tool:
		_tool_node.visible = true
		_set_active_subtool(_tool_mode)
	else:
		_tool_node.visible = false

	_prev_speed_norm = lerpf(_prev_speed_norm, speed_norm, blend)

	var emit_fx: bool = speed_norm > 0.25 and (surface_type == "water" or (is_grounded and (surface_type == "sand" or surface_type == "snow")))
	_particles.emitting = emit_fx
	if emit_fx:
		match surface_type:
			"water":
				_part_mat.albedo_color = Color(0.84, 0.95, 1.0)
			"sand":
				_part_mat.albedo_color = Color(0.88, 0.78, 0.56)
			"snow":
				_part_mat.albedo_color = Color(0.95, 0.98, 1.0)


func set_tool_mode(mode: String) -> void:
	_tool_mode = mode
	_apply_tool_visibility()


func set_fishing_pose(active: bool) -> void:
	_is_fishing_pose = active


func get_rod_tip_global_position() -> Vector3:
	if _rod_tip != null and is_instance_valid(_rod_tip):
		return _rod_tip.global_position
	return global_position + Vector3(0.32, 1.65, -0.8)


func _set_active_subtool(mode: String) -> void:
	if _tool_axe != null:
		_tool_axe.visible = (mode == "axe")
	if _tool_pickaxe != null:
		_tool_pickaxe.visible = (mode == "pickaxe")
	if _tool_shovel != null:
		_tool_shovel.visible = (mode == "shovel")
	if _tool_rod != null:
		_tool_rod.visible = (mode == "fishing_rod")


func _apply_tool_visibility() -> void:
	if _tool_node == null:
		return
	var show_now: bool = (_tool_mode == "fishing_rod" or _tool_mode == "pickaxe" or _tool_mode == "shovel")
	_tool_node.visible = show_now
	_set_active_subtool(_tool_mode if show_now else "axe")
