class_name FishingSystem
extends Node3D

## Sistema de pesca 3D completo otimizado para toque no celular:
## - Arremesso parabólico com boia 3D flutuando nas ondas Gerstner reais
## - Linha 3D catenária ligando a ponta da vara à boia
## - Anéis de água interativos + splashes na mordida + mini-game simples de puxar
## - Peixes por bioma, consumo opcional de iscas e tesouros raros submersos

signal fishing_ui_updated(active: bool, state: String, hint_text: String, bar_pos: float, sweet_center: float, sweet_half: float)
signal fish_caught(title: String, detail: String, rewards: Dictionary)
signal fishing_notice(msg: String)

enum FishState { IDLE, CASTING, WAITING, BITING }

@export var world_manager: WorldManager
@export var explorer: PlainExplorer

var state: int = FishState.IDLE

var _bobber_root: Node3D
var _splash_fx: CPUParticles3D
var _line_mi: MeshInstance3D
var _line_mesh: ImmediateMesh

var _cast_start: Vector3 = Vector3.ZERO
var _cast_target: Vector3 = Vector3.ZERO
var _bobber_pos: Vector3 = Vector3.ZERO
var _cast_t: float = 0.0
var _wait_timer: float = 0.0
var _bite_timer: float = 0.0
var _bite_duration: float = 4.2
var _bar_pos: float = 0.5
var _bar_dir: float = 1.0
var _sweet_center: float = 0.5
var _sweet_half: float = 0.20
var _bob_phase: float = 0.0
var _used_bait_this_cast: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_build_visuals()
	if world_manager != null:
		world_manager.origin_shifted.connect(_on_origin_shifted)


func _build_visuals() -> void:
	_bobber_root = Node3D.new()
	_bobber_root.name = "FishingBobber"
	_bobber_root.visible = false
	add_child(_bobber_root)

	var red_mat := StandardMaterial3D.new()
	red_mat.albedo_color = Color(0.95, 0.20, 0.16)
	red_mat.roughness = 0.35
	red_mat.emission_enabled = true
	red_mat.emission = Color(0.45, 0.08, 0.06)
	red_mat.emission_energy_multiplier = 0.65

	var white_mat := StandardMaterial3D.new()
	white_mat.albedo_color = Color(0.97, 0.98, 1.0)
	white_mat.roughness = 0.42

	var top_sm := SphereMesh.new()
	top_sm.radius = 0.11
	top_sm.height = 0.16
	top_sm.radial_segments = 10
	top_sm.rings = 5
	var top_mi := MeshInstance3D.new()
	top_mi.mesh = top_sm
	top_mi.position = Vector3(0.0, 0.06, 0.0)
	top_mi.material_override = red_mat
	top_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bobber_root.add_child(top_mi)

	var bot_sm := SphereMesh.new()
	bot_sm.radius = 0.10
	bot_sm.height = 0.14
	bot_sm.radial_segments = 10
	bot_sm.rings = 5
	var bot_mi := MeshInstance3D.new()
	bot_mi.mesh = bot_sm
	bot_mi.position = Vector3(0.0, -0.04, 0.0)
	bot_mi.material_override = white_mat
	bot_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bobber_root.add_child(bot_mi)

	var pin_bm := BoxMesh.new()
	pin_bm.size = Vector3(0.03, 0.24, 0.03)
	var pin_mi := MeshInstance3D.new()
	pin_mi.mesh = pin_bm
	pin_mi.position = Vector3(0.0, 0.16, 0.0)
	pin_mi.material_override = white_mat
	pin_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bobber_root.add_child(pin_mi)

	_splash_fx = CPUParticles3D.new()
	_splash_fx.name = "FishSplash"
	_splash_fx.emitting = false
	_splash_fx.one_shot = true
	_splash_fx.explosiveness = 0.90
	_splash_fx.amount = 14
	_splash_fx.lifetime = 0.55
	_splash_fx.direction = Vector3(0.0, 1.0, 0.0)
	_splash_fx.spread = 52.0
	_splash_fx.initial_velocity_min = 1.6
	_splash_fx.initial_velocity_max = 3.4
	_splash_fx.gravity = Vector3(0.0, -9.8, 0.0)
	var drop_m := BoxMesh.new()
	drop_m.size = Vector3(0.09, 0.09, 0.09)
	var drop_mat := StandardMaterial3D.new()
	drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop_mat.albedo_color = Color(0.86, 0.96, 1.0)
	drop_m.material = drop_mat
	_splash_fx.mesh = drop_m
	_bobber_root.add_child(_splash_fx)

	_line_mesh = ImmediateMesh.new()
	_line_mi = MeshInstance3D.new()
	_line_mi.name = "FishingLine"
	_line_mi.mesh = _line_mesh
	var lmat := StandardMaterial3D.new()
	lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lmat.albedo_color = Color(0.94, 0.96, 1.0)
	_line_mi.material_override = lmat
	_line_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_line_mi.visible = false
	add_child(_line_mi)


func _on_origin_shifted(shift_delta: Vector3) -> void:
	_cast_start -= shift_delta
	_cast_target -= shift_delta
	_bobber_pos -= shift_delta
	if _bobber_root != null and _bobber_root.visible:
		_bobber_root.global_position = _bobber_pos


func is_active() -> bool:
	return state != FishState.IDLE


func get_action_label() -> String:
	match state:
		FishState.CASTING, FishState.WAITING:
			return "🎣 Recolher"
		FishState.BITING:
			return "🐟 PUXAR!"
		_:
			return "🎣 Lançar"


func can_cast_from_here() -> bool:
	return _find_water_target() != Vector3.INF


func try_primary_action() -> bool:
	if world_manager == null or explorer == null:
		return false

	match state:
		FishState.IDLE:
			var target: Vector3 = _find_water_target()
			if target == Vector3.INF:
				fishing_notice.emit("Olhe para um rio ou lago próximo para lançar a vara de pesca!")
				return false
			_start_cast(target)
			return true
		FishState.CASTING, FishState.WAITING:
			cancel_fishing(false)
			fishing_notice.emit("Linha recolhida.")
			return true
		FishState.BITING:
			_resolve_pull()
			return true
	return false


func cancel_fishing(silent: bool = true) -> void:
	state = FishState.IDLE
	_used_bait_this_cast = false
	if _bobber_root != null:
		_bobber_root.visible = false
	if _line_mi != null:
		_line_mi.visible = false
	if world_manager != null:
		world_manager.set_water_bobber_state(false, Vector3.ZERO, false)
	if explorer != null:
		explorer.set_fishing_pose(false)
	fishing_ui_updated.emit(false, "idle", "", 0.5, 0.5, 0.2)
	if not silent:
		if AudioManager != null:
			AudioManager.play_sfx("ui_click")


func _find_water_target() -> Vector3:
	if world_manager == null or explorer == null:
		return Vector3.INF
	var origin: Vector3 = explorer.global_position
	var fwd: Vector3 = explorer.get_look_direction()
	fwd.y = 0.0
	if fwd.length_squared() < 0.0001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()

	var angles: Array[float] = [0.0, 0.22, -0.22, 0.42, -0.42]
	for ang in angles:
		var dir: Vector3 = fwd.rotated(Vector3.UP, ang)
		for dist_i in range(4, 14):
			var d: float = float(dist_i) * 0.92
			var px: float = origin.x + dir.x * d
			var pz: float = origin.z + dir.z * d
			if world_manager.has_water_at(px, pz):
				var wy: float = world_manager.get_water_level()
				return Vector3(px, wy, pz)
	return Vector3.INF


func _get_rod_bonus() -> int:
	if GameState == null or GameState.active_world.is_empty():
		return 0
	var tools: Dictionary = GameState.active_world.get("tools", {})
	return clampi(int(tools.get("rod_tier", 1)) - 1, 0, 3)


func _start_cast(target: Vector3) -> void:
	state = FishState.CASTING
	_cast_start = explorer.get_rod_tip_global_position()
	_cast_target = target
	_bobber_pos = _cast_start
	_cast_t = 0.0

	var rod_bonus: int = _get_rod_bonus()
	var has_bait: bool = false
	if GameState != null and not GameState.active_world.is_empty():
		var inv: Dictionary = GameState.active_world.get("inventory", {})
		has_bait = int(inv.get("bait", 0)) > 0
	_used_bait_this_cast = has_bait

	var base_wait: float = _rng.randf_range(2.5, 5.2)
	base_wait *= (1.0 - float(rod_bonus) * 0.20)
	if has_bait:
		base_wait *= 0.65
	_wait_timer = maxf(base_wait, 1.2)

	explorer.trigger_action_swing()
	explorer.set_fishing_pose(true)
	_bobber_root.visible = true
	_bobber_root.global_position = _bobber_pos
	_line_mi.visible = true

	if AudioManager != null:
		AudioManager.play_sfx("cast")

	var bait_msg: String = " (com isca!)" if has_bait else ""
	fishing_ui_updated.emit(true, "waiting", "Aguardando peixe morder%s..." % bait_msg, 0.5, 0.5, 0.2)


func _process(delta: float) -> void:
	if state == FishState.IDLE or world_manager == null or explorer == null:
		return

	# Cancela se o jogador se afastar muito da boia
	if state != FishState.CASTING:
		var flat_dist: float = Vector2(explorer.global_position.x - _bobber_pos.x, explorer.global_position.z - _bobber_pos.z).length()
		if flat_dist > 16.5:
			cancel_fishing(true)
			fishing_notice.emit("Você se afastou muito — linha recolhida.")
			return

	var rod_tip: Vector3 = explorer.get_rod_tip_global_position()
	_bob_phase += delta

	match state:
		FishState.CASTING:
			_cast_t += delta / 0.42
			if _cast_t >= 1.0:
				_cast_t = 1.0
				state = FishState.WAITING
				var wave_y: float = world_manager.get_water_wave_y(_cast_target.x, _cast_target.z)
				_bobber_pos = Vector3(_cast_target.x, world_manager.get_water_level() + wave_y, _cast_target.z)
				_bobber_root.global_position = _bobber_pos
				_splash_fx.restart()
				if AudioManager != null:
					AudioManager.play_sfx("step_water")
				world_manager.set_water_bobber_state(true, _bobber_pos, false)
			else:
				var arc_y: float = sin(_cast_t * PI) * 2.2
				_bobber_pos = _cast_start.lerp(_cast_target, _cast_t) + Vector3(0.0, arc_y, 0.0)
				_bobber_root.global_position = _bobber_pos

		FishState.WAITING:
			var wave_y: float = world_manager.get_water_wave_y(_cast_target.x, _cast_target.z)
			_bobber_pos = Vector3(_cast_target.x, world_manager.get_water_level() + wave_y + sin(_bob_phase * 3.1) * 0.025, _cast_target.z)
			_bobber_root.global_position = _bobber_pos
			_bobber_root.rotation.z = sin(_bob_phase * 2.4) * 0.14
			world_manager.set_water_bobber_state(true, _bobber_pos, false)

			_wait_timer -= delta
			if _wait_timer <= 0.0:
				_enter_bite_state()

		FishState.BITING:
			var rod_bonus: int = _get_rod_bonus()
			var wave_y: float = world_manager.get_water_wave_y(_cast_target.x, _cast_target.z)
			var plunge: float = -0.18 + sin(_bob_phase * 18.0) * 0.08
			_bobber_pos = Vector3(_cast_target.x + sin(_bob_phase * 14.0) * 0.09, world_manager.get_water_level() + wave_y + plunge, _cast_target.z + cos(_bob_phase * 11.0) * 0.09)
			_bobber_root.global_position = _bobber_pos
			_bobber_root.rotation.z = sin(_bob_phase * 20.0) * 0.48
			world_manager.set_water_bobber_state(true, _bobber_pos, true)

			var bar_speed: float = maxf(0.88 - float(rod_bonus) * 0.14, 0.56)
			_bar_pos += _bar_dir * bar_speed * delta
			if _bar_pos >= 1.0:
				_bar_pos = 1.0
				_bar_dir = -1.0
			elif _bar_pos <= 0.0:
				_bar_pos = 0.0
				_bar_dir = 1.0

			_bite_timer -= delta
			fishing_ui_updated.emit(true, "biting", "🐟 PEIXE NA LINHA! Toque em PUXAR no verde!", _bar_pos, _sweet_center, _sweet_half)
			if _bite_timer <= 0.0:
				cancel_fishing(true)
				fishing_notice.emit("O peixe escapou! Tente lançar novamente.")
				return

	_update_line_mesh(rod_tip, _bobber_pos, state == FishState.BITING)


func _enter_bite_state() -> void:
	state = FishState.BITING
	var rod_bonus: int = _get_rod_bonus()
	_bite_duration = 4.4 + float(rod_bonus) * 0.75
	_bite_timer = _bite_duration
	_sweet_center = _rng.randf_range(0.34, 0.66)
	_sweet_half = 0.19 + float(rod_bonus) * 0.05
	_bar_pos = 0.08 if _rng.randf() < 0.5 else 0.92
	_bar_dir = 1.0 if _bar_pos < 0.5 else -1.0

	_splash_fx.restart()
	if AudioManager != null:
		AudioManager.play_sfx("fish_bite")
	fishing_ui_updated.emit(true, "biting", "🐟 PEIXE NA LINHA! Toque em PUXAR no verde!", _bar_pos, _sweet_center, _sweet_half)


func _resolve_pull() -> void:
	var dist_from_center: float = absf(_bar_pos - _sweet_center)
	var is_perfect: bool = dist_from_center <= _sweet_half * 0.55
	var is_good: bool = dist_from_center <= _sweet_half * 1.40

	explorer.trigger_action_swing()
	_splash_fx.restart()

	if not is_good:
		cancel_fishing(true)
		if AudioManager != null:
			AudioManager.play_sfx("step_water")
		fishing_notice.emit("Puxou fora do ponto! O peixe escapou.")
		return

	var rod_bonus: int = _get_rod_bonus()
	var biome: int = world_manager.get_biome_at(_bobber_pos.x, _bobber_pos.z)
	var fish_name: String = _pick_biome_fish_name(biome)
	var fish_qty: int = 2 if (is_perfect and rod_bonus >= 1) else 1
	var rewards: Dictionary = { "fish_raw": fish_qty }

	if _used_bait_this_cast and GameState != null and not GameState.active_world.is_empty():
		var inv: Dictionary = GameState.active_world.get("inventory", {})
		if int(inv.get("bait", 0)) > 0:
			inv["bait"] = maxi(0, int(inv["bait"]) - 1)

	var bonus_txt: String = ""
	var treasure_chance: float = 0.22 + (0.20 if _used_bait_this_cast else 0.0) + float(rod_bonus) * 0.16 + (0.18 if is_perfect else 0.0)
	if _rng.randf() < treasure_chance:
		var t_roll: float = _rng.randf()
		if t_roll < 0.35:
			rewards["iron_ore"] = 1
			bonus_txt = " + 1 Minério de Ferro!"
		elif t_roll < 0.68:
			rewards["gold_ore"] = 1
			bonus_txt = " + 1 Minério de Ouro!"
		elif t_roll < 0.90:
			rewards["crystal"] = 1
			bonus_txt = " + 1 Cristal Submerso!"
		else:
			rewards["relic"] = 1
			bonus_txt = " + 1 Relíquia Antiga!"

	if GameState != null and not GameState.active_world.is_empty():
		var inv: Dictionary = GameState.active_world.get("inventory", {})
		for k in rewards.keys():
			inv[k] = int(inv.get(k, 0)) + int(rewards[k])
		GameState.active_world["fish_caught"] = int(GameState.active_world.get("fish_caught", 0)) + fish_qty
		GameState.save_active_world()

	if AudioManager != null:
		AudioManager.play_sfx("pickup")

	var quality_tag: String = "Pesca Perfeita!" if is_perfect else "Peixe Capturado!"
	var detail_txt: String = "+%d %s%s" % [fish_qty, fish_name, bonus_txt]
	cancel_fishing(true)
	fish_caught.emit(quality_tag, detail_txt, rewards)


func _pick_biome_fish_name(biome: int) -> String:
	match biome:
		WorldGenerator.Biome.SNOWY, WorldGenerator.Biome.TAIGA:
			return "Salmão Glacial"
		WorldGenerator.Biome.SWAMP:
			return "Bagre do Pântano"
		WorldGenerator.Biome.DESERT:
			return "Peixe-Oásis"
		WorldGenerator.Biome.SAVANNA:
			return "Peixe-Sol Dourado"
		WorldGenerator.Biome.CHERRY_GROVE:
			return "Carpa de Cerejeira"
		WorldGenerator.Biome.FOREST:
			return "Truta do Bosque"
		_:
			return "Tilápia Cristalina"


func _update_line_mesh(p_start: Vector3, p_end: Vector3, taut: bool) -> void:
	_line_mesh.clear_surfaces()
	_line_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	var segs: int = 12
	var sag: float = 0.06 if taut else 0.52
	for i in range(segs + 1):
		var t: float = float(i) / float(segs)
		var pt: Vector3 = p_start.lerp(p_end, t)
		pt.y -= sin(t * PI) * sag
		_line_mesh.surface_add_vertex(pt)
	_line_mesh.surface_end()
