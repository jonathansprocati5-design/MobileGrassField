class_name InteractionSystem
extends Node3D

## Gerencia coleta de recursos (árvores, pedras, flores, frutas, relíquias),
## diálogo com NPCs, construção modular (fogueira, barraca, ponte) com fantasma de prévia,
## consumo de frutas e registro de biomas/POIs descobertos.

signal inventory_changed(inv: Dictionary)
signal context_prompt_changed(label_text: String, available: bool)
signal toast_message(text: String)
signal npc_dialogue(npc_name: String, text: String)
signal discovery_unlocked(title: String, subtitle: String)

const RECIPES := {
	"campfire": { "wood": 2, "stone": 1, "label": "Fogueira" },
	"tent": { "wood": 3, "flower": 1, "label": "Barraca" },
	"bridge": { "wood": 3, "stone": 1, "label": "Ponte" },
}

@export var world_manager: WorldManager
@export var explorer: PlainExplorer
@export var wildlife_manager: WildlifeManager

var active_slot: int = 0 # 0=Coletar, 1=Fogueira, 2=Barraca, 3=Ponte, 4=Fruta
var _placed_nodes: Array[Node3D] = []
var _ghost_node: Node3D
var _ghost_mat: StandardMaterial3D
var _ghost_kind: String = ""
var _ghost_valid: bool = false
var _check_timer: float = 0.0
var _last_biome_id: int = -1
var _burst_particles: CPUParticles3D
var _burst_mat: StandardMaterial3D


func _ready() -> void:
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.albedo_color = Color(0.32, 0.96, 0.45, 0.48)

	_burst_particles = CPUParticles3D.new()
	_burst_particles.one_shot = true
	_burst_particles.explosiveness = 0.9
	_burst_particles.amount = 10
	_burst_particles.lifetime = 0.45
	_burst_particles.direction = Vector3.UP
	_burst_particles.spread = 65.0
	_burst_particles.initial_velocity_min = 2.0
	_burst_particles.initial_velocity_max = 4.2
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

	restore_saved_builds()
	emit_inventory()


func _on_origin_shifted(shift_delta: Vector3) -> void:
	for n in _placed_nodes:
		if is_instance_valid(n):
			n.position -= shift_delta


func _on_world_regenerated(_s: String, _si: int, _sp: Vector3) -> void:
	_clear_placed_nodes()
	restore_saved_builds()
	_last_biome_id = -1
	emit_inventory()


func _clear_placed_nodes() -> void:
	for n in _placed_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_placed_nodes.clear()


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

	if kind == "campfire":
		world_manager.register_player_collider(Vector2(world_pos.x, world_pos.z), 0.65)
	elif kind == "tent":
		world_manager.register_player_collider(Vector2(world_pos.x, world_pos.z), 1.25)
	elif kind == "bridge":
		world_manager.register_player_bridge(world_pos, rot_y, 1.5, 2.7)


func set_active_slot(slot_idx: int) -> void:
	active_slot = clampi(slot_idx, 0, 4)
	_refresh_ghost()


func get_inventory() -> Dictionary:
	if GameState != null and not GameState.active_world.is_empty():
		return GameState.active_world.get("inventory", {})
	return { "wood": 0, "stone": 0, "berry": 0, "flower": 0, "relic": 0 }


func emit_inventory() -> void:
	inventory_changed.emit(get_inventory())


func _has_recipe(kind: String) -> bool:
	var inv: Dictionary = get_inventory()
	var rec: Dictionary = RECIPES.get(kind, {})
	for k in rec.keys():
		if k == "label":
			continue
		if int(inv.get(k, 0)) < int(rec[k]):
			return false
	return true


func _consume_recipe(kind: String) -> void:
	var inv: Dictionary = GameState.active_world["inventory"]
	var rec: Dictionary = RECIPES.get(kind, {})
	for k in rec.keys():
		if k == "label":
			continue
		inv[k] = maxi(0, int(inv.get(k, 0)) - int(rec[k]))


func _slot_to_build_kind() -> String:
	match active_slot:
		1:
			return "campfire"
		2:
			return "tent"
		3:
			return "bridge"
		_:
			return ""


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


func _process(delta: float) -> void:
	if explorer == null or world_manager == null:
		return

	# Atualiza distância caminhada no save
	if explorer.distance_walked_delta > 0.0 and GameState != null and not GameState.active_world.is_empty():
		GameState.active_world["distance_walked"] = float(GameState.active_world.get("distance_walked", 0.0)) + explorer.distance_walked_delta
		explorer.distance_walked_delta = 0.0

	var bkind: String = _slot_to_build_kind()
	if not bkind.is_empty() and _ghost_node != null:
		var fwd: Vector3 = explorer.get_look_direction()
		var dist: float = 4.2 if bkind == "bridge" else 3.2
		var p_local: Vector3 = explorer.global_position + fwd * dist
		var gh: float = world_manager.get_height_at(p_local.x, p_local.z)
		var place_y: float = maxf(gh, world_manager.get_water_level() + 0.12) if bkind == "bridge" else gh
		_ghost_node.position = Vector3(p_local.x, place_y, p_local.z)
		_ghost_node.rotation.y = deg_to_rad(explorer.get_yaw_deg())
		var can_afford: bool = _has_recipe(bkind)
		var ok_spot: bool = (bkind == "bridge") or (gh >= world_manager.get_water_level() + 0.15)
		_ghost_valid = can_afford and ok_spot
		_ghost_mat.albedo_color = Color(0.32, 0.96, 0.45, 0.48) if _ghost_valid else Color(0.96, 0.30, 0.28, 0.48)

	_check_timer += delta
	if _check_timer >= 0.22:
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


func _update_context_prompt() -> void:
	if active_slot == 4:
		var b_count: int = int(get_inventory().get("berry", 0))
		context_prompt_changed.emit("🍓 Comer" if b_count > 0 else "Sem fruta", b_count > 0)
		return

	var bkind: String = _slot_to_build_kind()
	if not bkind.is_empty():
		var lbl: String = str(RECIPES[bkind]["label"])
		context_prompt_changed.emit("🔨 %s" % lbl if _ghost_valid else "Sem rec.", _ghost_valid)
		return

	if wildlife_manager != null:
		var npc: WorldCreature = wildlife_manager.find_nearest_npc(explorer.global_position, 4.2)
		if npc != null:
			context_prompt_changed.emit("💬 Falar", true)
			return

	var target: Dictionary = world_manager.find_nearest_harvestable(explorer.global_position, 3.8)
	if target.is_empty():
		context_prompt_changed.emit("✋ Ação", false)
		return

	match str(target["kind"]):
		"wood":
			context_prompt_changed.emit("🪓 Cortar", true)
		"stone":
			context_prompt_changed.emit("⛏ Minerar", true)
		"relic":
			context_prompt_changed.emit("✨ Relíquia", true)
		"flower":
			context_prompt_changed.emit("🌸 Colher", true)
		_:
			context_prompt_changed.emit("🍓 Colher", true)


func perform_primary_action() -> void:
	if explorer == null or world_manager == null:
		return

	if active_slot == 4:
		_eat_berry()
		return

	var bkind: String = _slot_to_build_kind()
	if not bkind.is_empty():
		_try_place_structure(bkind)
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
		toast_message.emit("Aproxime-se de uma árvore, pedra, flor ou morador.")
		return

	explorer.trigger_action_swing()
	var coord: Vector2i = target["coord"]
	var hid: String = str(target["id"])
	var kind: String = str(target["kind"])
	if world_manager.harvest_item(coord, hid):
		GameState.active_world["harvested_keys"][hid] = true
		var inv: Dictionary = GameState.active_world["inventory"]
		var gain: int = 2 if (kind == "wood" or kind == "stone") else 1
		inv[kind] = int(inv.get(kind, 0)) + gain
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
			"relic":
				if AudioManager != null: AudioManager.play_sfx("discover")
				discovery_unlocked.emit("Relíquia Antiga!", "+1 Relíquia encontrada")
			"flower":
				if AudioManager != null: AudioManager.play_sfx("pickup")
				toast_message.emit("+1 Flor")
			_:
				if AudioManager != null: AudioManager.play_sfx("pickup")
				toast_message.emit("+1 Fruta")


func _eat_berry() -> void:
	var inv: Dictionary = GameState.active_world["inventory"]
	if int(inv.get("berry", 0)) <= 0:
		toast_message.emit("Colha arbustos ou cogumelos para obter frutas.")
		return
	inv["berry"] = int(inv["berry"]) - 1
	explorer.restore_stamina(48.0)
	emit_inventory()
	if AudioManager != null:
		AudioManager.play_sfx("pickup")
	toast_message.emit("+48 Energia!")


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
			_burst_mat.albedo_color = Color(0.62, 0.64, 0.66)
		"relic":
			_burst_mat.albedo_color = Color(1.0, 0.86, 0.25)
		_:
			_burst_mat.albedo_color = Color(0.42, 0.86, 0.36)
	_burst_particles.restart()
	_burst_particles.emitting = true
