class_name WorldCreature
extends Node3D

## Entidade procedural low-poly com IA simples: animais terrestres (ovelha, coelho, veado, camelo, raposa),
## peixes na água, pássaros em bando e NPCs aldeões nos POIs.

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
var _orbit_angle: float = 0.0
var _orbit_radius: float = 16.0
var _flight_y: float = 18.0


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


func _make_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.90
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
	match species:
		"sheep":
			var wool := _make_mat(Color(0.94, 0.92, 0.88))
			var dark := _make_mat(Color(0.24, 0.22, 0.20))
			_box(self, Vector3(0.68, 0.56, 0.92), Vector3(0.0, 0.62, 0.0), wool)
			_box(self, Vector3(0.38, 0.36, 0.42), Vector3(0.0, 0.72, -0.58), dark)
			for p in [Vector3(-0.22, 0.22, -0.28), Vector3(0.22, 0.22, -0.28), Vector3(-0.22, 0.22, 0.28), Vector3(0.22, 0.22, 0.28)]:
				_limbs.append(_box(self, Vector3(0.14, 0.42, 0.14), p, dark))
		"rabbit":
			var fur := _make_mat(Color(0.76, 0.70, 0.62))
			_box(self, Vector3(0.28, 0.26, 0.38), Vector3(0.0, 0.20, 0.0), fur)
			var h := _box(self, Vector3(0.22, 0.20, 0.24), Vector3(0.0, 0.34, -0.22), fur)
			_box(h, Vector3(0.06, 0.22, 0.06), Vector3(-0.06, 0.18, 0.0), fur)
			_box(h, Vector3(0.06, 0.22, 0.06), Vector3(0.06, 0.18, 0.0), fur)
		"deer":
			var fur := _make_mat(Color(0.64, 0.42, 0.24))
			var horn := _make_mat(Color(0.36, 0.24, 0.14))
			_box(self, Vector3(0.54, 0.52, 1.18), Vector3(0.0, 0.94, 0.0), fur)
			var h := _box(self, Vector3(0.30, 0.30, 0.42), Vector3(0.0, 1.38, -0.58), fur)
			_box(h, Vector3(0.06, 0.36, 0.06), Vector3(-0.14, 0.28, 0.04), horn)
			_box(h, Vector3(0.06, 0.36, 0.06), Vector3(0.14, 0.28, 0.04), horn)
			for p in [Vector3(-0.18, 0.42, -0.38), Vector3(0.18, 0.42, -0.38), Vector3(-0.18, 0.42, 0.38), Vector3(0.18, 0.42, 0.38)]:
				_limbs.append(_box(self, Vector3(0.12, 0.84, 0.12), p, fur))
		"camel":
			var sand := _make_mat(Color(0.80, 0.64, 0.38))
			_box(self, Vector3(0.72, 0.68, 1.50), Vector3(0.0, 1.24, 0.0), sand)
			_box(self, Vector3(0.46, 0.42, 0.60), Vector3(0.0, 1.72, 0.05), sand)
			_box(self, Vector3(0.32, 0.58, 0.32), Vector3(0.0, 1.58, -0.82), sand)
			_box(self, Vector3(0.34, 0.28, 0.48), Vector3(0.0, 1.88, -0.96), sand)
			for p in [Vector3(-0.24, 0.54, -0.52), Vector3(0.24, 0.54, -0.52), Vector3(-0.24, 0.54, 0.52), Vector3(0.24, 0.54, 0.52)]:
				_limbs.append(_box(self, Vector3(0.16, 1.08, 0.16), p, sand))
		"fox":
			var red := _make_mat(Color(0.84, 0.38, 0.14))
			var white := _make_mat(Color(0.95, 0.92, 0.88))
			_box(self, Vector3(0.34, 0.30, 0.72), Vector3(0.0, 0.40, 0.0), red)
			_box(self, Vector3(0.28, 0.26, 0.32), Vector3(0.0, 0.52, -0.44), red)
			_box(self, Vector3(0.20, 0.18, 0.48), Vector3(0.0, 0.44, 0.56), white)
			for p in [Vector3(-0.12, 0.16, -0.22), Vector3(0.12, 0.16, -0.22), Vector3(-0.12, 0.16, 0.22), Vector3(0.12, 0.16, 0.22)]:
				_limbs.append(_box(self, Vector3(0.10, 0.32, 0.10), p, red))
		"fish":
			var fm := _make_mat(Color(0.96, 0.54, 0.20))
			_box(self, Vector3(0.12, 0.18, 0.42), Vector3.ZERO, fm)
			_box(self, Vector3(0.06, 0.22, 0.18), Vector3(0.0, 0.0, 0.26), fm)
		"bird":
			var bm := _make_mat(Color(0.18, 0.22, 0.28))
			_box(self, Vector3(0.22, 0.16, 0.46), Vector3.ZERO, bm)
			_wings.append(_box(self, Vector3(0.68, 0.05, 0.24), Vector3(-0.38, 0.04, 0.0), bm))
			_wings.append(_box(self, Vector3(0.68, 0.05, 0.24), Vector3(0.38, 0.04, 0.0), bm))
		"villager":
			var robe := _make_mat([Color(0.56, 0.30, 0.22), Color(0.24, 0.44, 0.62), Color(0.34, 0.52, 0.28)][randi() % 3])
			var skin := _make_mat(Color(0.90, 0.72, 0.56))
			var eye := _make_mat(Color(0.12, 0.12, 0.14))
			_box(self, Vector3(0.54, 1.15, 0.34), Vector3(0.0, 0.62, 0.0), robe)
			var h := _box(self, Vector3(0.40, 0.42, 0.40), Vector3(0.0, 1.42, 0.0), skin)
			_box(h, Vector3(0.07, 0.07, 0.04), Vector3(-0.09, 0.04, -0.20), eye)
			_box(h, Vector3(0.07, 0.07, 0.04), Vector3(0.09, 0.04, -0.20), eye)


func update_ai(delta: float, player_local_pos: Vector3) -> void:
	_phase += delta
	if species == "bird":
		_orbit_angle += delta * 0.42
		var home_local: Vector3 = _world_manager.world_to_local(home_world_pos) if _world_manager != null else home_world_pos
		var next_p := Vector3(
			home_local.x + cos(_orbit_angle) * _orbit_radius,
			_flight_y + sin(_phase * 1.4) * 1.2,
			home_local.z + sin(_orbit_angle) * _orbit_radius
		)
		var dir: Vector3 = (next_p - position).normalized()
		if dir.length_squared() > 0.01:
			rotation.y = atan2(-dir.x, -dir.z)
		position = next_p
		if _wings.size() >= 2:
			var flap: float = sin(_phase * 9.0) * 0.55
			_wings[0].rotation.z = flap
			_wings[1].rotation.z = -flap
		return

	if species == "fish":
		_orbit_angle += delta * 0.72
		var home_l: Vector3 = _world_manager.world_to_local(home_world_pos) if _world_manager != null else home_world_pos
		var target := Vector3(home_l.x + cos(_orbit_angle) * 3.8, -0.42, home_l.z + sin(_orbit_angle) * 3.8)
		var d: Vector3 = target - position
		if d.length_squared() > 0.001:
			rotation.y = atan2(-d.x, -d.z)
		position = target
		return

	var dist_p: float = position.distance_to(player_local_pos)
	if species == "villager":
		if dist_p < 5.5:
			var look_dir: Vector3 = (player_local_pos - position)
			rotation.y = atan2(-look_dir.x, -look_dir.z)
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

	if _moving and _world_manager != null:
		var spd: float = (4.6 if _fleeing else 1.55) if species != "rabbit" else (5.2 if _fleeing else 1.9)
		var next_pos: Vector3 = position + _move_dir * spd * delta
		var ground_y: float = _world_manager.get_height_at(next_pos.x, next_pos.z)
		if ground_y >= _world_manager.get_water_level() + 0.20:
			position.x = next_pos.x
			position.z = next_pos.z
			position.y = lerpf(position.y, ground_y, 1.0 - exp(-10.0 * delta))
			rotation.y = atan2(-_move_dir.x, -_move_dir.z)
		else:
			_move_dir = -_move_dir

		var leg_swing: float = sin(_phase * (11.0 if _fleeing else 6.0)) * 0.48
		for i in range(_limbs.size()):
			_limbs[i].rotation.x = leg_swing if (i % 2 == 0) else -leg_swing
		if species == "rabbit":
			position.y += absf(sin(_phase * 8.0)) * 0.22
	else:
		for l in _limbs:
			l.rotation.x = lerpf(l.rotation.x, 0.0, 1.0 - exp(-8.0 * delta))
