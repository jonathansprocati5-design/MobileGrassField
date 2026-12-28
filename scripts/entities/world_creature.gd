class_name WorldCreature
extends Node3D

## Entidade procedural texturizada com IA e animações aprimoradas:
## animais terrestres (ovelha, coelho, veado, camelo, raposa), peixes, pássaros e aldeões.

var species: String = "sheep"
var poi_id: String = ""
var poi_title: String = ""
var home_world_pos: Vector3 = Vector3.ZERO

var _world_manager: WorldManager
var _state_timer: float = 2.0
var _move_dir := Vector3.FORWARD
var _moving: bool = false
var _fleeing: bool = false
var _phase: float = 0.0
var _limbs: Array[Node3D] = []
var _wings: Array[Node3D] = []
var _head_pivot: Node3D
var _tail_pivot: Node3D
var _body_pivot: Node3D
var _wave_arm: Node3D
var _orbit_angle: float = 0.0
var _orbit_radius: float = 16.0
var _flight_y: float = 18.0
var _cloth_mats: Array[StandardMaterial3D] = []
var _bark_mats: Array[StandardMaterial3D] = []


func setup(sp: String, wm: WorldManager, start_local: Vector3, meta: Dictionary = {}) -> void:
	species = sp
	_world_manager = wm
	position = start_local
	home_world_pos = wm.local_to_world(start_local) if wm != null else start_local
	poi_id = str(meta.get("poi_id", ""))
	poi_title = str(meta.get("poi_title", ""))
	_phase = randf_range(0.0, TAU)
	_orbit_angle = randf_range(0.0, TAU)
	_orbit_radius = randf_range(12.0, 26.0)
	_flight_y = start_local.y
	_build_model()
	if TextureLibrary != null:
		TextureLibrary.textures_updated.connect(_on_textures_updated)
		_apply_textures()


func _on_textures_updated(_tier: int) -> void:
	_apply_textures()


func _apply_textures() -> void:
	if TextureLibrary == null:
		return
	var cloth: Texture2D = TextureLibrary.get_tex("cloth_weave")
	var bark: Texture2D = TextureLibrary.get_tex("bark")
	for m in _cloth_mats:
		m.albedo_texture = cloth
	for m in _bark_mats:
		m.albedo_texture = bark


func _make_mat(c: Color, use_bark: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.88
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(2.4, 2.4, 2.4)
	if use_bark:
		_bark_mats.append(m)
	else:
		_cloth_mats.append(m)
	return m


func _box(parent: Node3D, dims: Vector3, pos: Vector3, mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	parent.add_child(pivot)
	var bm := BoxMesh.new()
	bm.size = dims
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mi)
	return pivot


func _build_model() -> void:
	_body_pivot = Node3D.new()
	add_child(_body_pivot)
	match species:
		"sheep":
			var wool := _make_mat(Color(0.95, 0.93, 0.89))
			var dark := _make_mat(Color(0.28, 0.25, 0.22))
			_box(_body_pivot, Vector3(0.70, 0.58, 0.94), Vector3(0.0, 0.62, 0.0), wool)
			_head_pivot = _box(_body_pivot, Vector3(0.38, 0.36, 0.42), Vector3(0.0, 0.72, -0.56), dark)
			_tail_pivot = _box(_body_pivot, Vector3(0.20, 0.22, 0.20), Vector3(0.0, 0.66, 0.52), wool)
			for p in [Vector3(-0.22, 0.22, -0.28), Vector3(0.22, 0.22, -0.28), Vector3(-0.22, 0.22, 0.28), Vector3(0.22, 0.22, 0.28)]:
				_limbs.append(_box(_body_pivot, Vector3(0.14, 0.42, 0.14), p, dark))
		"rabbit":
			var fur := _make_mat(Color(0.80, 0.74, 0.66))
			_box(_body_pivot, Vector3(0.28, 0.26, 0.38), Vector3(0.0, 0.20, 0.0), fur)
			_head_pivot = _box(_body_pivot, Vector3(0.22, 0.20, 0.24), Vector3(0.0, 0.34, -0.22), fur)
			_box(_head_pivot, Vector3(0.06, 0.22, 0.06), Vector3(-0.06, 0.18, 0.0), fur)
			_box(_head_pivot, Vector3(0.06, 0.22, 0.06), Vector3(0.06, 0.18, 0.0), fur)
			_tail_pivot = _box(_body_pivot, Vector3(0.12, 0.12, 0.12), Vector3(0.0, 0.22, 0.22), _make_mat(Color(0.95, 0.94, 0.92)))
		"deer":
			var fur := _make_mat(Color(0.72, 0.48, 0.28))
			var horn := _make_mat(Color(0.56, 0.38, 0.22), true)
			_box(_body_pivot, Vector3(0.54, 0.52, 1.18), Vector3(0.0, 0.94, 0.0), fur)
			_head_pivot = _box(_body_pivot, Vector3(0.30, 0.30, 0.42), Vector3(0.0, 1.38, -0.58), fur)
			_box(_head_pivot, Vector3(0.06, 0.36, 0.06), Vector3(-0.14, 0.28, 0.04), horn)
			_box(_head_pivot, Vector3(0.06, 0.36, 0.06), Vector3(0.14, 0.28, 0.04), horn)
			_tail_pivot = _box(_body_pivot, Vector3(0.14, 0.18, 0.16), Vector3(0.0, 1.02, 0.62), _make_mat(Color(0.94, 0.90, 0.84)))
			for p in [Vector3(-0.18, 0.42, -0.38), Vector3(0.18, 0.42, -0.38), Vector3(-0.18, 0.42, 0.38), Vector3(0.18, 0.42, 0.38)]:
				_limbs.append(_box(_body_pivot, Vector3(0.12, 0.84, 0.12), p, fur))
		"camel":
			var sand := _make_mat(Color(0.86, 0.70, 0.44))
			_box(_body_pivot, Vector3(0.72, 0.68, 1.50), Vector3(0.0, 1.24, 0.0), sand)
			_box(_body_pivot, Vector3(0.46, 0.42, 0.60), Vector3(0.0, 1.72, 0.05), sand)
			_box(_body_pivot, Vector3(0.32, 0.58, 0.32), Vector3(0.0, 1.58, -0.82), sand)
			_head_pivot = _box(_body_pivot, Vector3(0.34, 0.28, 0.48), Vector3(0.0, 1.88, -0.96), sand)
			for p in [Vector3(-0.24, 0.54, -0.52), Vector3(0.24, 0.54, -0.52), Vector3(-0.24, 0.54, 0.52), Vector3(0.24, 0.54, 0.52)]:
				_limbs.append(_box(_body_pivot, Vector3(0.16, 1.08, 0.16), p, sand))
		"fox":
			var red := _make_mat(Color(0.90, 0.44, 0.18))
			var white := _make_mat(Color(0.96, 0.94, 0.90))
			_box(_body_pivot, Vector3(0.34, 0.30, 0.72), Vector3(0.0, 0.40, 0.0), red)
			_head_pivot = _box(_body_pivot, Vector3(0.28, 0.26, 0.32), Vector3(0.0, 0.52, -0.44), red)
			_tail_pivot = _box(_body_pivot, Vector3(0.20, 0.18, 0.48), Vector3(0.0, 0.44, 0.52), white)
			for p in [Vector3(-0.12, 0.16, -0.22), Vector3(0.12, 0.16, -0.22), Vector3(-0.12, 0.16, 0.22), Vector3(0.12, 0.16, 0.22)]:
				_limbs.append(_box(_body_pivot, Vector3(0.10, 0.32, 0.10), p, red))
		"fish":
			var fm := _make_mat(Color(0.98, 0.58, 0.24))
			_box(_body_pivot, Vector3(0.12, 0.18, 0.42), Vector3.ZERO, fm)
			_tail_pivot = _box(_body_pivot, Vector3(0.06, 0.22, 0.20), Vector3(0.0, 0.0, 0.26), fm)
		"bird":
			var bm := _make_mat(Color(0.24, 0.28, 0.36))
			_box(_body_pivot, Vector3(0.22, 0.16, 0.46), Vector3.ZERO, bm)
			_wings.append(_box(_body_pivot, Vector3(0.72, 0.05, 0.26), Vector3(-0.38, 0.04, 0.0), bm))
			_wings.append(_box(_body_pivot, Vector3(0.72, 0.05, 0.26), Vector3(0.38, 0.04, 0.0), bm))
		"villager":
			var robe := _make_mat([Color(0.66, 0.36, 0.28), Color(0.28, 0.50, 0.72), Color(0.38, 0.60, 0.32)][randi() % 3])
			var skin := _make_mat(Color(0.92, 0.74, 0.58))
			var eye := _make_mat(Color(0.12, 0.12, 0.14))
			_box(_body_pivot, Vector3(0.54, 1.15, 0.34), Vector3(0.0, 0.62, 0.0), robe)
			_wave_arm = _box(_body_pivot, Vector3(0.16, 0.50, 0.16), Vector3(0.35, 0.94, 0.0), robe)
			_head_pivot = _box(_body_pivot, Vector3(0.40, 0.42, 0.40), Vector3(0.0, 1.42, 0.0), skin)
			_box(_head_pivot, Vector3(0.07, 0.07, 0.04), Vector3(-0.09, 0.04, -0.20), eye)
			_box(_head_pivot, Vector3(0.07, 0.07, 0.04), Vector3(0.09, 0.04, -0.20), eye)


func update_ai(delta: float, player_local_pos: Vector3) -> void:
	_phase += delta
	var turn_blend: float = 1.0 - exp(-7.0 * delta)

	if species == "bird":
		_orbit_angle += delta * 0.42
		var home_local: Vector3 = _world_manager.world_to_local(home_world_pos) if _world_manager != null else home_world_pos
		var next_p := Vector3(
			home_local.x + cos(_orbit_angle) * _orbit_radius,
			_flight_y + sin(_phase * 1.4) * 1.3,
			home_local.z + sin(_orbit_angle) * _orbit_radius
		)
		var dir: Vector3 = (next_p - position).normalized()
		if dir.length_squared() > 0.01:
			rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), turn_blend)
		_body_pivot.rotation.z = lerpf(_body_pivot.rotation.z, 0.24, turn_blend)
		position = next_p
		if _wings.size() >= 2:
			var flap: float = sin(_phase * 9.5) * 0.62
			_wings[0].rotation.z = flap
			_wings[1].rotation.z = -flap
		return

	if species == "fish":
		_orbit_angle += delta * 0.72
		var home_l: Vector3 = _world_manager.world_to_local(home_world_pos) if _world_manager != null else home_world_pos
		var target := Vector3(home_l.x + cos(_orbit_angle) * 3.8, -0.42, home_l.z + sin(_orbit_angle) * 3.8)
		var d: Vector3 = target - position
		if d.length_squared() > 0.001:
			rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), turn_blend)
		position = target
		if _tail_pivot != null:
			_tail_pivot.rotation.y = sin(_phase * 10.0) * 0.55
		return

	var dist_p: float = position.distance_to(player_local_pos)
	if species == "villager":
		_body_pivot.position.y = sin(_phase * 2.1) * 0.025
		if dist_p < 5.5:
			var look_dir: Vector3 = (player_local_pos - position)
			rotation.y = lerp_angle(rotation.y, atan2(-look_dir.x, -look_dir.z), turn_blend)
			if _wave_arm != null:
				_wave_arm.rotation.x = lerpf(_wave_arm.rotation.x, -2.3 + sin(_phase * 7.5) * 0.35, turn_blend)
			if _head_pivot != null:
				_head_pivot.rotation.x = sin(_phase * 2.4) * 0.08
		else:
			if _wave_arm != null:
				_wave_arm.rotation.x = lerpf(_wave_arm.rotation.x, 0.0, turn_blend)
		return

	_state_timer -= delta
	if dist_p < 6.5:
		_fleeing = true
		_moving = true
		_move_dir = (position - player_local_pos)
		_move_dir.y = 0.0
		if _move_dir.length_squared() > 0.001:
			_move_dir = _move_dir.normalized()
		_state_timer = 1.6
	elif _state_timer <= 0.0:
		_fleeing = false
		_moving = randf() < 0.55
		_state_timer = randf_range(2.2, 5.2)
		var ang: float = randf_range(0.0, TAU)
		_move_dir = Vector3(cos(ang), 0.0, sin(ang))

	if _tail_pivot != null:
		_tail_pivot.rotation.y = sin(_phase * (11.0 if _fleeing else 4.2)) * 0.42

	if _moving and _world_manager != null:
		var spd: float = (4.6 if _fleeing else 1.55) if species != "rabbit" else (5.2 if _fleeing else 1.9)
		var next_pos: Vector3 = position + _move_dir * spd * delta
		var ground_y: float = _world_manager.get_height_at(next_pos.x, next_pos.z)
		if ground_y >= _world_manager.get_water_level() + 0.20:
			position.x = next_pos.x
			position.z = next_pos.z
			position.y = lerpf(position.y, ground_y, 1.0 - exp(-10.0 * delta))
			rotation.y = lerp_angle(rotation.y, atan2(-_move_dir.x, -_move_dir.z), turn_blend)
		else:
			_move_dir = -_move_dir

		var leg_swing: float = sin(_phase * (11.5 if _fleeing else 6.2)) * 0.52
		for i in range(_limbs.size()):
			_limbs[i].rotation.x = leg_swing if (i % 2 == 0) else -leg_swing
		if _head_pivot != null:
			_head_pivot.rotation.x = lerpf(_head_pivot.rotation.x, sin(_phase * 6.0) * 0.12, turn_blend)
		if species == "rabbit":
			var hop: float = absf(sin(_phase * 8.5))
			_body_pivot.position.y = hop * 0.26
			_body_pivot.rotation.x = cos(_phase * 8.5) * 0.22
	else:
		for l in _limbs:
			l.rotation.x = lerpf(l.rotation.x, 0.0, turn_blend)
		_body_pivot.position.y = lerpf(_body_pivot.position.y, sin(_phase * 1.8) * 0.02, turn_blend)
		_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, 0.0, turn_blend)
		if _head_pivot != null:
			# Movimento suave de pastar / olhar em volta
			_head_pivot.rotation.x = lerpf(_head_pivot.rotation.x, -0.32 * maxf(0.0, sin(_phase * 0.7)), turn_blend)
			_head_pivot.rotation.y = sin(_phase * 0.9) * 0.22
