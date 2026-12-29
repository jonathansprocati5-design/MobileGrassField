class_name InteractionSystem
extends Node3D

## Gerencia coleta de recursos, mineração de veios (carvão/ferro/ouro/cristal),
## escavação persistente do terreno, pesca 3D, diálogo com NPCs,
## interação com Bancada de Trabalho e Fornalha (do mundo ou construídas),
## construção modular (bancada, fornalha, tocha, fogueira, barraca, ponte) e descobertas.

signal inventory_changed(inv: Dictionary)
signal context_prompt_changed(label_text: String, available: bool)
signal toast_message(text: String)
signal npc_dialogue(npc_name: String, text: String)
signal discovery_unlocked(title: String, subtitle: String)
signal open_workbench_requested
signal open_furnace_requested
signal open_inventory_requested

const RECIPES := {
	"workbench": { "wood": 3, "stone": 1, "label": "Bancada" },
	"furnace": { "stone": 4, "wood": 1, "label": "Fornalha" },
	"torch": { "torch": 1, "label": "Tocha" },
	"campfire": { "wood": 2, "stone": 1, "label": "Fogueira" },
	"tent": { "wood": 3, "flower": 1, "label": "Barraca" },
	"bridge": { "wood": 3, "stone": 1, "label": "Ponte" },
}

@export var world_manager: WorldManager
@export var explorer: PlainExplorer
@export var wildlife_manager: WildlifeManager
@export var fishing_system: FishingSystem

# Slots: 0=Ação, 1=Escavar, 2=Pescar, 3=Construir, 4=Comer (slot 5=Bolsa abre direto)
var active_slot: int = 0
var active_build_kind: String = "workbench"

var _placed_nodes: Array[Node3D] = []
var _placed_stations: Array[Dictionary] = []
var _ghost_node: Node3D
var _ghost_mat: StandardMaterial3D
var _ghost_kind: String = ""
var _ghost_valid: bool = false
var _dig_marker: MeshInstance3D
var _dig_marker_mat: StandardMaterial3D
var _dig_target_local: Vector3 = Vector3.ZERO
var _dig_valid: bool = false
var _dig_cooldown: float = 0.0
var _check_timer: float = 0.0
var _last_biome_id: int = -1
var _burst_particles: CPUParticles3D
var _burst_mat: StandardMaterial3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()

	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.albedo_color = Color(0.32, 0.96, 0.45, 0.48)

	_build_dig_marker()

	_burst_particles = CPUParticles3D.new()
	_burst_particles.one_shot = true
	_burst_particles.explosiveness = 0.9
	_burst_particles.amount = 12
	_burst_particles.lifetime = 0.48
	_burst_particles.direction = Vector3.UP
	_burst_particles.spread = 68.0
	_burst_particles.initial_velocity_min = 2.0
	_burst_particles.initial_velocity_max = 4.4
	_burst_particles.gravity = Vector3(0.0, -9.8, 0.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.14, 0.14, 0.14)
	_burst_mat = StandardMaterial3D.new()
	_burst_mat.albedo_color = Color(0.85, 0.65, 0.35)
	bm.material = _burst_mat
	_burst_particles.mesh = bm
	add_child(_burst_particles)

	if world_manager != null:
		world_manager.origin_shifted.connect(_on_origin_shifted)
		world_manager.world_regenerated.connect(_on_world_regenerated)

	if fishing_system != null:
		fishing_system.fish_caught.connect(_on_fish_caught)
		fishing_system.fishing_notice.connect(func(msg: String) -> void: toast_message.emit(msg))

	restore_saved_builds()
	emit_inventory()


func _build_dig_marker() -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = 1.65
	cm.bottom_radius = 1.65
	cm.height = 0.08
	cm.radial_segments = 18
	_dig_marker_mat = StandardMaterial3D.new()
	_dig_marker_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dig_marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dig_marker_mat.albedo_color = Color(0.95, 0.72, 0.24, 0.40)
	_dig_marker = MeshInstance3D.new()
	_dig_marker.name = "DigTargetMarker"
	_dig_marker.mesh = cm
	_dig_marker.material_override = _dig_marker_mat
	_dig_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dig_marker.visible = false
	add_child(_dig_marker)


func _on_fish_caught(title_txt: String, detail_txt: String, _rewards: Dictionary) -> void:
	emit_inventory()
	discovery_unlocked.emit(title_txt, detail_txt)


func _on_origin_shifted(shift_delta: Vector3) -> void:
	for n in _placed_nodes:
		if is_instance_valid(n):
			n.position -= shift_delta


func _on_world_regenerated(_s: String, _si: int, _sp: Vector3) -> void:
	if fishing_system != null and fishing_system.is_active():
		fishing_system.cancel_fishing(true)
	_clear_placed_nodes()
	restore_saved_builds()
	_last_biome_id = -1
	emit_inventory()


func _clear_placed_nodes() -> void:
	for n in _placed_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_placed_nodes.clear()
	_placed_stations.clear()


func restore_saved_builds() -> void:
	if world_manager == null or GameState == null or GameState.active_world.is_empty():
		return
	var sm: StructureMeshes = world_manager.get_structure_meshes()
	if sm == null:
		return
	var builds: Array = GameState.active_world.get("placed_builds", [])
	for entry in builds:
		if not (entry is Dictionary):
			continue
		var kind: String = str(entry.get("kind", "campfire"))
		var p_arr: Array = entry.get("pos", [0.0, 0.0, 0.0])
		var wp := Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2]))
		var rot_y: float = float(entry.get("rot_y", 0.0))
		_spawn_placed_build(kind, wp, rot_y)


func _spawn_placed_build(kind: String, world_pos: Vector3, rot_y: float) -> void:
	var sm: StructureMeshes = world_manager.get_structure_meshes()
	var node: Node3D = sm.build_player_structure(kind)
	node.position = world_manager.world_to_local(world_pos)
	node.rotation.y = rot_y
	add_child(node)
	_placed_nodes.append(node)

	match kind:
		"workbench":
			world_manager.register_player_collider(Vector2(world_pos.x, world_pos.z), 0.85)
			_placed_stations.append({ "kind": "workbench", "world_pos": world_pos })
		"furnace":
			world_manager.register_player_collider(Vector2(world_pos.x, world_pos.z), 0.92)
			_placed_stations.append({ "kind": "furnace", "world_pos": world_pos })
		"torch":
			world_manager.register_player_collider(Vector2(world_pos.x, world_pos.z), 0.25)
		"campfire":
			world_manager.register_player_collider(Vector2(world_pos.x, world_pos.z), 0.65)
		"tent":
			world_manager.register_player_collider(Vector2(world_pos.x, world_pos.z), 1.25)
		"bridge":
			world_manager.register_player_bridge(world_pos, rot_y, 1.5, 2.7)


func set_active_slot(slot_idx: int) -> void:
	if slot_idx == 5:
		open_inventory_requested.emit()
		return
	var prev_slot: int = active_slot
	active_slot = clampi(slot_idx, 0, 4)
	if prev_slot == 2 and active_slot != 2 and fishing_system != null and fishing_system.is_active():
		fishing_system.cancel_fishing(true)
	_refresh_ghost()
	_refresh_avatar_tool()
	_update_context_prompt()


func set_active_build_kind(kind: String) -> void:
	if RECIPES.has(kind):
		active_build_kind = kind
		if active_slot == 3:
			_refresh_ghost()
			_update_context_prompt()


func _refresh_avatar_tool() -> void:
	if explorer == null:
		return
	match active_slot:
		1:
			explorer.set_tool_mode("shovel")
		2:
			explorer.set_tool_mode("fishing_rod")
		_:
			explorer.set_tool_mode("none")


func get_inventory() -> Dictionary:
	if GameState != null and not GameState.active_world.is_empty():
		return GameState.active_world.get("inventory", {})
	return { "wood": 0, "stone": 0, "coal": 0, "iron_ore": 0, "fish_raw": 0, "berry": 0, "flower": 0, "relic": 0 }


func emit_inventory() -> void:
	inventory_changed.emit(get_inventory())


func _has_recipe(kind: String) -> bool:
	var inv: Dictionary = get_inventory()
	if kind == "torch":
		if int(inv.get("torch", 0)) >= 1:
			return true
		return int(inv.get("wood", 0)) >= 1 and int(inv.get("coal", 0)) >= 1
	var rec: Dictionary = RECIPES.get(kind, {})
	for k in rec.keys():
		if k == "label":
			continue
		if int(inv.get(k, 0)) < int(rec[k]):
			return false
	return true


func _consume_recipe(kind: String) -> void:
	var inv: Dictionary = GameState.active_world["inventory"]
	if kind == "torch":
		if int(inv.get("torch", 0)) >= 1:
			inv["torch"] = int(inv["torch"]) - 1
		else:
			inv["wood"] = maxi(0, int(inv.get("wood", 0)) - 1)
			inv["coal"] = maxi(0, int(inv.get("coal", 0)) - 1)
		return
	var rec: Dictionary = RECIPES.get(kind, {})
	for k in rec.keys():
		if k == "label":
			continue
		inv[k] = maxi(0, int(inv.get(k, 0)) - int(rec[k]))


func _slot_to_build_kind() -> String:
	return active_build_kind if active_slot == 3 else ""


func _refresh_ghost() -> void:
	var want_kind: String = _slot_to_build_kind()
	if want_kind.is_empty():
		if _ghost_node != null:
			_ghost_node.queue_free()
			_ghost_node = null
		_ghost_kind = ""
		return

	if _ghost_kind != want_kind and world_manager != null:
		if _ghost_node != null:
			_ghost_node.queue_free()
		_ghost_node = world_manager.get_structure_meshes().build_player_structure(want_kind)
		_apply_ghost_mat(_ghost_node)
		add_child(_ghost_node)
		_ghost_kind = want_kind


func _apply_ghost_mat(node: Node) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = _ghost_mat
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif node is Light3D or node is CPUParticles3D:
		node.visible = false
	for ch in node.get_children():
		_apply_ghost_mat(ch)


func _find_nearest_station(max_dist: float = 3.5) -> Dictionary:
	if explorer == null or world_manager == null:
		return {}
	var wp: Vector3 = world_manager.local_to_world(explorer.global_position)
	var best: Dictionary = {}
	var best_d: float = max_dist

	for st in _placed_stations:
		var sp: Vector3 = st["world_pos"]
		var d: float = Vector2(sp.x - wp.x, sp.z - wp.z).length()
		if d < best_d:
			best_d = d
			best = { "kind": str(st["kind"]), "world_pos": sp, "dist": d }

	var w_st: Dictionary = world_manager.find_nearest_world_station(explorer.global_position, best_d)
	if not w_st.is_empty():
		best = w_st
	return best


func _process(delta: float) -> void:
	if explorer == null or world_manager == null:
		return

	if _dig_cooldown > 0.0:
		_dig_cooldown = maxf(0.0, _dig_cooldown - delta)

	# Atualiza distância caminhada no save
	if explorer.distance_walked_delta > 0.0 and GameState != null and not GameState.active_world.is_empty():
		GameState.active_world["distance_walked"] = float(GameState.active_world.get("distance_walked", 0.0)) + explorer.distance_walked_delta
		explorer.distance_walked_delta = 0.0

	# Prévia do marcador de escavação (slot 1)
	if active_slot == 1:
		var fwd_d: Vector3 = explorer.get_look_direction()
		fwd_d.y = 0.0
		if fwd_d.length_squared() > 0.001:
			fwd_d = fwd_d.normalized()
		var dig_p: Vector3 = explorer.global_position + fwd_d * 2.35
		var dig_h: float = world_manager.get_height_at(dig_p.x, dig_p.z)
		_dig_target_local = Vector3(dig_p.x, dig_h, dig_p.z)
		_dig_valid = not world_manager.has_water_at(dig_p.x, dig_p.z)
		_dig_marker.visible = true
		_dig_marker.position = Vector3(dig_p.x, dig_h + 0.08, dig_p.z)
		_dig_marker_mat.albedo_color = Color(0.95, 0.72, 0.24, 0.42) if _dig_valid else Color(0.95, 0.28, 0.24, 0.42)
	else:
		_dig_marker.visible = false

	# Prévia do fantasma de construção (slot 3)
	var bkind: String = _slot_to_build_kind()
	if not bkind.is_empty() and _ghost_node != null:
		var fwd: Vector3 = explorer.get_look_direction()
		var dist: float = 4.2 if bkind == "bridge" else (2.4 if bkind == "torch" else 3.1)
		var p_local: Vector3 = explorer.global_position + fwd * dist
		var gh: float = world_manager.get_height_at(p_local.x, p_local.z)
		var place_y: float = maxf(gh, world_manager.get_water_level() + 0.12) if bkind == "bridge" else gh
		_ghost_node.position = Vector3(p_local.x, place_y, p_local.z)
		_ghost_node.rotation.y = deg_to_rad(explorer.get_yaw_deg())
		var can_afford: bool = _has_recipe(bkind)
		var ok_spot: bool = (bkind == "bridge") or (not world_manager.has_water_at(p_local.x, p_local.z))
		_ghost_valid = can_afford and ok_spot
		_ghost_mat.albedo_color = Color(0.32, 0.96, 0.45, 0.48) if _ghost_valid else Color(0.96, 0.30, 0.28, 0.48)

	_check_timer += delta
	if _check_timer >= 0.16:
		_check_timer = 0.0
		_update_discoveries()
		_update_context_prompt()


func _update_discoveries() -> void:
	if GameState == null or GameState.active_world.is_empty():
		return
	var lp: Vector3 = explorer.global_position
	var biome_id: int = world_manager.get_biome_at(lp.x, lp.z)
	if biome_id != _last_biome_id:
		_last_biome_id = biome_id
		var bname: String = WorldGenerator.get_biome_name(biome_id)
		var d_biomes: Array = GameState.active_world["discovered_biomes"]
		var is_new: bool = not d_biomes.has(biome_id)
		if is_new:
			d_biomes.append(biome_id)
			if AudioManager != null:
				AudioManager.play_sfx("discover")
			discovery_unlocked.emit("Novo Bioma!", bname)
		else:
			discovery_unlocked.emit("Entrando em", bname)

	var wp: Vector3 = world_manager.local_to_world(lp)
	var poi: Dictionary = world_manager.find_nearest_poi_world(wp.x, wp.z, 1)
	if not poi.is_empty():
		var pp: Vector3 = poi["pos"]
		if Vector2(wp.x - pp.x, wp.z - pp.z).length() <= float(poi["flat_radius"]) + 4.0:
			var pid: String = str(poi["id"])
			var d_pois: Array = GameState.active_world["discovered_pois"]
			if not d_pois.has(pid):
				d_pois.append(pid)
				if AudioManager != null:
					AudioManager.play_sfx("discover")
				discovery_unlocked.emit("Estrutura Descoberta!", str(poi["title"]))

	var cv: Dictionary = world_manager.find_nearest_cave_world(wp.x, wp.z, 1)
	if not cv.is_empty():
		var cp: Vector3 = cv["pos"]
		if Vector2(wp.x - cp.x, wp.z - cp.z).length() <= 13.5:
			var cid: String = str(cv["id"])
			var d_pois: Array = GameState.active_world["discovered_pois"]
			if not d_pois.has(cid):
				d_pois.append(cid)
				if AudioManager != null:
					AudioManager.play_sfx("discover")
				discovery_unlocked.emit("Caverna Descoberta!", str(cv["title"]))


func _update_context_prompt() -> void:
	if active_slot == 1:
		context_prompt_changed.emit("⛏ Escavar" if _dig_valid else "Água aqui", _dig_valid)
		return

	if active_slot == 2:
		if fishing_system != null:
			var lbl: String = fishing_system.get_action_label()
			var ok: bool = fishing_system.is_active() or fishing_system.can_cast_from_here()
			context_prompt_changed.emit(lbl, ok)
		else:
			context_prompt_changed.emit("🎣 Pescar", false)
		return

	if active_slot == 3:
		var bkind: String = _slot_to_build_kind()
		var lbl: String = str(RECIPES[bkind]["label"])
		context_prompt_changed.emit("🔨 %s" % lbl if _ghost_valid else "Sem rec.", _ghost_valid)
		return

	if active_slot == 4:
		var inv: Dictionary = get_inventory()
		if int(inv.get("fish_cooked", 0)) > 0:
			context_prompt_changed.emit("🍖 Peixe", true)
		elif int(inv.get("berry", 0)) > 0:
			context_prompt_changed.emit("🍓 Fruta", true)
		elif int(inv.get("fish_raw", 0)) > 0:
			context_prompt_changed.emit("🐟 Peixe", true)
		else:
			context_prompt_changed.emit("Sem comida", false)
		return

	# Slot 0: Estação (Bancada / Fornalha) > NPC > Minério/Árvore/Recurso
	var st: Dictionary = _find_nearest_station(3.6)
	if not st.is_empty():
		if str(st["kind"]) == "workbench":
			context_prompt_changed.emit("🛠 Bancada", true)
		else:
			context_prompt_changed.emit("🔥 Fornalha", true)
		return

	if wildlife_manager != null:
		var npc: WorldCreature = wildlife_manager.find_nearest_npc(explorer.global_position, 4.2)
		if npc != null:
			context_prompt_changed.emit("💬 Falar", true)
			return

	var target: Dictionary = world_manager.find_nearest_harvestable(explorer.global_position, 3.8)
	if target.is_empty():
		explorer.set_tool_mode("none")
		context_prompt_changed.emit("✋ Ação", false)
		return

	match str(target["kind"]):
		"wood":
			explorer.set_tool_mode("none")
			context_prompt_changed.emit("🪓 Cortar", true)
		"stone":
			explorer.set_tool_mode("pickaxe")
			context_prompt_changed.emit("⛏ Pedra", true)
		"coal":
			explorer.set_tool_mode("pickaxe")
			context_prompt_changed.emit("⛏ Carvão", true)
		"iron_ore":
			explorer.set_tool_mode("pickaxe")
			context_prompt_changed.emit("⛏ Ferro", true)
		"gold_ore":
			explorer.set_tool_mode("pickaxe")
			context_prompt_changed.emit("⛏ Ouro", true)
		"crystal":
			explorer.set_tool_mode("pickaxe")
			context_prompt_changed.emit("💎 Cristal", true)
		"relic":
			explorer.set_tool_mode("none")
			context_prompt_changed.emit("✨ Relíquia", true)
		"flower":
			explorer.set_tool_mode("none")
			context_prompt_changed.emit("🌸 Colher", true)
		_:
			explorer.set_tool_mode("none")
			context_prompt_changed.emit("🍓 Colher", true)


func perform_primary_action() -> void:
	if explorer == null or world_manager == null:
		return

	match active_slot:
		1:
			_perform_excavation()
			return
		2:
			if fishing_system != null:
				fishing_system.try_primary_action()
			return
		3:
			_try_place_structure(_slot_to_build_kind())
			return
		4:
			_eat_food()
			return

	# Slot 0: Estações (Bancada / Fornalha)
	var st: Dictionary = _find_nearest_station(3.6)
	if not st.is_empty():
		if AudioManager != null:
			AudioManager.play_sfx("ui_click")
		if str(st["kind"]) == "workbench":
			open_workbench_requested.emit()
		else:
			open_furnace_requested.emit()
		return

	if wildlife_manager != null:
		var npc: WorldCreature = wildlife_manager.find_nearest_npc(explorer.global_position, 4.2)
		if npc != null:
			var dlg: Dictionary = wildlife_manager.get_npc_dialogue(npc)
			npc_dialogue.emit(str(dlg["name"]), str(dlg["text"]))
			if AudioManager != null:
				AudioManager.play_sfx("ui_click")
			return

	var target: Dictionary = world_manager.find_nearest_harvestable(explorer.global_position, 3.8)
	if target.is_empty():
		toast_message.emit("Aproxime-se de árvores, minérios, bancada, fornalha ou moradores.")
		return

	explorer.trigger_action_swing()
	var coord: Vector2i = target["coord"]
	var hid: String = str(target["id"])
	var kind: String = str(target["kind"])
	if world_manager.harvest_item(coord, hid):
		GameState.active_world["harvested_keys"][hid] = true
		var inv: Dictionary = GameState.active_world["inventory"]
		var tools: Dictionary = GameState.active_world.get("tools", {})
		var pick_t: int = clampi(int(tools.get("pickaxe_tier", 1)), 1, 4)

		var gain: int = 1
		var is_ore_kind: bool = false
		match kind:
			"wood":
				gain = 2
			"stone":
				gain = 2 + (1 if pick_t >= 2 else 0)
			"coal":
				gain = 2 + (pick_t - 1)
				is_ore_kind = true
			"iron_ore":
				gain = 1 + (1 if pick_t >= 2 else 0) + (1 if pick_t >= 3 else 0)
				is_ore_kind = true
			"gold_ore":
				gain = 1 + (1 if pick_t >= 3 else 0) + (1 if pick_t >= 4 else 0)
				is_ore_kind = true
			"crystal":
				gain = 1 + (1 if pick_t >= 4 else 0)
				is_ore_kind = true
			_:
				gain = 1

		inv[kind] = int(inv.get(kind, 0)) + gain
		if is_ore_kind:
			GameState.active_world["ores_mined"] = int(GameState.active_world.get("ores_mined", 0)) + gain
		emit_inventory()

		var local_p: Vector3 = world_manager.world_to_local(target["world_pos"])
		_spawn_burst(local_p, kind)

		match kind:
			"wood":
				if AudioManager != null: AudioManager.play_sfx("chop")
				toast_message.emit("+%d Madeira" % gain)
			"stone":
				if AudioManager != null: AudioManager.play_sfx("mine")
				toast_message.emit("+%d Pedra" % gain)
			"coal":
				if AudioManager != null: AudioManager.play_sfx("mine")
				toast_message.emit("+%d Carvão" % gain)
			"iron_ore":
				if AudioManager != null: AudioManager.play_sfx("mine")
				toast_message.emit("+%d Minério de Ferro" % gain)
			"gold_ore":
				if AudioManager != null: AudioManager.play_sfx("mine")
				toast_message.emit("+%d Minério de Ouro!" % gain)
			"crystal":
				if AudioManager != null: AudioManager.play_sfx("discover")
				toast_message.emit("+%d Cristal Brilhante!" % gain)
			"relic":
				if AudioManager != null: AudioManager.play_sfx("discover")
				discovery_unlocked.emit("Relíquia Antiga!", "+1 Relíquia encontrada")
			"flower":
				if AudioManager != null: AudioManager.play_sfx("pickup")
				toast_message.emit("+1 Flor")
			_:
				if AudioManager != null: AudioManager.play_sfx("pickup")
				toast_message.emit("+1 Fruta")


func _perform_excavation() -> void:
	if _dig_cooldown > 0.0:
		return
	if not _dig_valid:
		toast_message.emit("Não é possível escavar debaixo d'água.")
		return
	if GameState == null or GameState.active_world.is_empty():
		return

	_dig_cooldown = 0.36
	explorer.trigger_action_swing()

	var tools: Dictionary = GameState.active_world.get("tools", {})
	var shovel_t: int = clampi(int(tools.get("shovel_tier", 1)), 1, 2)
	var pick_t: int = clampi(int(tools.get("pickaxe_tier", 1)), 1, 4)

	var dig_rad: float = 2.25 + float(shovel_t - 1) * 0.45
	var dig_step: float = 0.85 + float(shovel_t - 1) * 0.35
	var res: Dictionary = world_manager.add_excavation(_dig_target_local, dig_rad, dig_step)
	var depth_now: float = float(res.get("new_depth", 0.85))
	var world_y: float = float(res.get("world_y", 0.0))

	var inv: Dictionary = GameState.active_world["inventory"]
	var stone_gain: int = 1 + (1 if shovel_t >= 2 else 0)
	inv["stone"] = int(inv.get("stone", 0)) + stone_gain

	var found_parts: PackedStringArray = PackedStringArray(["+%d Pedra" % stone_gain])
	var luck_bonus: float = float(shovel_t - 1) * 0.14 + float(pick_t - 1) * 0.06
	var roll: float = _rng.randf()

	if (depth_now >= 2.6 or world_y < -2.2) and roll < 0.14 + luck_bonus * 0.6:
		inv["crystal"] = int(inv.get("crystal", 0)) + 1
		GameState.active_world["ores_mined"] = int(GameState.active_world.get("ores_mined", 0)) + 1
		found_parts.append("+1 💎Cristal!")
	elif (depth_now >= 2.2 or world_y < -1.5) and roll < 0.32 + luck_bonus:
		inv["gold_ore"] = int(inv.get("gold_ore", 0)) + 1
		GameState.active_world["ores_mined"] = int(GameState.active_world.get("ores_mined", 0)) + 1
		found_parts.append("+1 ✨Ouro!")
	elif (depth_now >= 1.2 or world_y < -0.5) and roll < 0.56 + luck_bonus:
		inv["iron_ore"] = int(inv.get("iron_ore", 0)) + 1
		GameState.active_world["ores_mined"] = int(GameState.active_world.get("ores_mined", 0)) + 1
		found_parts.append("+1 ⛏Ferro")
	elif roll < 0.62 + luck_bonus:
		inv["coal"] = int(inv.get("coal", 0)) + 1
		GameState.active_world["ores_mined"] = int(GameState.active_world.get("ores_mined", 0)) + 1
		found_parts.append("+1 ⬛Carvão")

	_spawn_burst(_dig_target_local + Vector3(0.0, 0.25, 0.0), "stone")
	if AudioManager != null:
		AudioManager.play_sfx("dig")
	emit_inventory()
	GameState.save_active_world()
	toast_message.emit("Escavado (%.1fm): %s" % [depth_now, ", ".join(found_parts)])


func _eat_food() -> void:
	var inv: Dictionary = GameState.active_world["inventory"]
	if int(inv.get("fish_cooked", 0)) > 0:
		inv["fish_cooked"] = int(inv["fish_cooked"]) - 1
		explorer.restore_stamina(100.0)
		emit_inventory()
		if AudioManager != null: AudioManager.play_sfx("pickup")
		toast_message.emit("🍖 Peixe Assado! Energia 100%!")
	elif int(inv.get("berry", 0)) > 0:
		inv["berry"] = int(inv["berry"]) - 1
		explorer.restore_stamina(48.0)
		emit_inventory()
		if AudioManager != null: AudioManager.play_sfx("pickup")
		toast_message.emit("🍓 +48 Energia!")
	elif int(inv.get("fish_raw", 0)) > 0:
		inv["fish_raw"] = int(inv["fish_raw"]) - 1
		explorer.restore_stamina(32.0)
		emit_inventory()
		if AudioManager != null: AudioManager.play_sfx("pickup")
		toast_message.emit("🐟 +32 Energia (asse na Fornalha para +100!)")
	else:
		toast_message.emit("Pesque peixes ou colha frutas para recuperar energia.")


func _try_place_structure(kind: String) -> void:
	if not _has_recipe(kind):
		toast_message.emit("Recursos insuficientes para %s." % str(RECIPES[kind]["label"]))
		return
	if _ghost_node == null or not _ghost_valid:
		toast_message.emit("Local inválido para construir aqui.")
		return

	_consume_recipe(kind)
	var world_pos: Vector3 = world_manager.local_to_world(_ghost_node.position)
	var rot_y: float = _ghost_node.rotation.y
	_spawn_placed_build(kind, world_pos, rot_y)

	var builds: Array = GameState.active_world["placed_builds"]
	builds.append({ "kind": kind, "pos": [world_pos.x, world_pos.y, world_pos.z], "rot_y": rot_y })

	if kind == "tent":
		GameState.active_world["respawn_pos"] = [world_pos.x, world_pos.y + 0.5, world_pos.z]
		toast_message.emit("Barraca montada! Ponto de retorno atualizado.")
	elif kind == "workbench":
		toast_message.emit("🛠 Bancada construída! Selecione Ação perto dela para criar itens.")
	elif kind == "furnace":
		toast_message.emit("🔥 Fornalha construída! Selecione Ação perto dela para refinar minérios.")
	else:
		toast_message.emit("%s construída!" % str(RECIPES[kind]["label"]))

	emit_inventory()
	if AudioManager != null:
		AudioManager.play_sfx("build")
	GameState.save_active_world()


func _spawn_burst(local_p: Vector3, kind: String) -> void:
	_burst_particles.position = local_p
	match kind:
		"wood":
			_burst_mat.albedo_color = Color(0.56, 0.36, 0.18)
		"stone":
			_burst_mat.albedo_color = Color(0.60, 0.62, 0.66)
		"coal":
			_burst_mat.albedo_color = Color(0.20, 0.22, 0.25)
		"iron_ore":
			_burst_mat.albedo_color = Color(0.84, 0.58, 0.38)
		"gold_ore":
			_burst_mat.albedo_color = Color(1.0, 0.84, 0.22)
		"crystal":
			_burst_mat.albedo_color = Color(0.32, 0.94, 1.0)
		"relic":
			_burst_mat.albedo_color = Color(1.0, 0.86, 0.25)
		_:
			_burst_mat.albedo_color = Color(0.42, 0.86, 0.36)
	_burst_particles.restart()
	_burst_particles.emitting = true
