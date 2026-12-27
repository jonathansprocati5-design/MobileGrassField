class_name WildlifeManager
extends Node3D

## Gerencia animais por bioma, bandos de pássaros, peixes, NPCs de vilas/acampamentos
## e partículas de borboletas (dia) / vagalumes (noite) com teto estrito para mobile.

const MAX_LAND_ANIMALS: int = 12
const MAX_FISH: int = 4
const MAX_BIRDS: int = 5

@export var world_manager: WorldManager
@export var explorer_node: Node3D
@export var day_night: DayNightController

var _land_animals: Array[WorldCreature] = []
var _fish_list: Array[WorldCreature] = []
var _birds: Array[WorldCreature] = []
var _npcs: Dictionary = {} # key -> WorldCreature

var _spawn_timer: float = 1.0
var _ambient_bugs: CPUParticles3D
var _bug_mat: StandardMaterial3D


func _ready() -> void:
	_build_ambient_bugs()
	if world_manager != null:
		world_manager.origin_shifted.connect(_on_origin_shifted)
		world_manager.world_regenerated.connect(_on_world_regenerated)
		world_manager.chunk_loaded.connect(_on_chunk_loaded)


func _build_ambient_bugs() -> void:
	_ambient_bugs = CPUParticles3D.new()
	_ambient_bugs.name = "AmbientBugs"
	_ambient_bugs.amount = 18
	_ambient_bugs.lifetime = 3.2
	_ambient_bugs.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_ambient_bugs.emission_box_extents = Vector3(11.0, 2.4, 11.0)
	_ambient_bugs.direction = Vector3(1.0, 0.2, 0.6)
	_ambient_bugs.spread = 180.0
	_ambient_bugs.initial_velocity_min = 0.5
	_ambient_bugs.initial_velocity_max = 1.4
	_ambient_bugs.gravity = Vector3.ZERO
	var bm := BoxMesh.new()
	bm.size = Vector3(0.09, 0.09, 0.09)
	_bug_mat = StandardMaterial3D.new()
	_bug_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bug_mat.albedo_color = Color(1.0, 0.92, 0.45)
	bm.material = _bug_mat
	_ambient_bugs.mesh = bm
	add_child(_ambient_bugs)


func _on_origin_shifted(shift_delta: Vector3) -> void:
	for c in _land_animals:
		if is_instance_valid(c):
			c.position -= shift_delta
	for c in _fish_list:
		if is_instance_valid(c):
			c.position -= shift_delta
	for c in _birds:
		if is_instance_valid(c):
			c.position -= shift_delta
	for k in _npcs.keys():
		var npc: WorldCreature = _npcs[k]
		if is_instance_valid(npc):
			npc.position -= shift_delta


func _on_world_regenerated(_s: String, _si: int, _sp: Vector3) -> void:
	for c in _land_animals:
		c.queue_free()
	for c in _fish_list:
		c.queue_free()
	for c in _birds:
		c.queue_free()
	for k in _npcs.keys():
		(_npcs[k] as WorldCreature).queue_free()
	_land_animals.clear()
	_fish_list.clear()
	_birds.clear()
	_npcs.clear()

	if world_manager != null:
		for ch in world_manager.get_loaded_chunks_values():
			if ch is WorldChunk:
				_spawn_npcs_for_chunk(ch)


func _on_chunk_loaded(chunk: WorldChunk) -> void:
	_spawn_npcs_for_chunk(chunk)


func _spawn_npcs_for_chunk(chunk: WorldChunk) -> void:
	if world_manager == null:
		return
	for i in range(chunk.npc_spawns_world.size()):
		var entry: Dictionary = chunk.npc_spawns_world[i]
		var key: String = "%s_%d" % [str(entry["poi_id"]), i]
		if _npcs.has(key):
			continue
		var wp: Vector3 = entry["world_pos"]
		var npc := WorldCreature.new()
		add_child(npc)
		npc.setup("villager", world_manager, world_manager.world_to_local(wp), entry)
		_npcs[key] = npc


func find_nearest_npc(local_pos: Vector3, max_dist: float = 4.2) -> WorldCreature:
	var best: WorldCreature = null
	var best_d_sq: float = max_dist * max_dist
	for k in _npcs.keys():
		var npc: WorldCreature = _npcs[k]
		if not is_instance_valid(npc):
			continue
		var d_sq: float = npc.position.distance_squared_to(local_pos)
		if d_sq < best_d_sq:
			best_d_sq = d_sq
			best = npc
	return best


func get_npc_dialogue(npc: WorldCreature) -> Dictionary:
	if world_manager == null or npc == null:
		return { "name": "Aldeão", "text": "Olá, viajante!" }
	var wp: Vector3 = world_manager.local_to_world(npc.position)
	var other_poi: Dictionary = world_manager.find_nearest_poi_world(wp.x, wp.z, 4, npc.poi_id)
	if other_poi.is_empty():
		return {
			"name": "Morador",
			"text": "Bem-vindo a %s! Explore os arredores para achar recursos e relíquias." % npc.poi_title
		}
	var op: Vector3 = other_poi["pos"]
	var dx: float = op.x - wp.x
	var dz: float = op.z - wp.z
	var dist_m: int = int(round(sqrt(dx * dx + dz * dz)))
	var dir_txt: String = _cardinal_pt(dx, dz)
	return {
		"name": "Morador",
		"text": "Ouvi dizer que %s fica a cerca de %dm para %s. Leve uma fogueira se anoitecer!" % [str(other_poi["title"]), dist_m, dir_txt]
	}


func _cardinal_pt(dx: float, dz: float) -> String:
	if absf(dx) > absf(dz):
		return "Leste" if dx > 0.0 else "Oeste"
	return "Sul" if dz > 0.0 else "Norte"


func _process(delta: float) -> void:
	if world_manager == null or explorer_node == null:
		return

	var p_pos: Vector3 = explorer_node.global_position
	_ambient_bugs.position = p_pos + Vector3(0.0, 2.0, 0.0)
	if day_night != null:
		var is_night: bool = day_night.get_night_factor() > 0.45
		_bug_mat.albedo_color = Color(0.72, 1.0, 0.34) if is_night else Color(1.0, 0.90, 0.46)

	_update_group(_land_animals, delta, p_pos, 64.0)
	_update_group(_fish_list, delta, p_pos, 56.0)
	_update_group(_birds, delta, p_pos, 86.0)

	var dead_npcs: Array[String] = []
	for k in _npcs.keys():
		var npc: WorldCreature = _npcs[k]
		if not is_instance_valid(npc) or npc.position.distance_to(p_pos) > 130.0:
			if is_instance_valid(npc):
				npc.queue_free()
			dead_npcs.append(k)
		else:
			npc.update_ai(delta, p_pos)
	for dk in dead_npcs:
		_npcs.erase(dk)

	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		_spawn_timer = 1.6
		_try_spawn_wildlife(p_pos)


func _update_group(arr: Array[WorldCreature], delta: float, p_pos: Vector3, despawn_dist: float) -> void:
	var keep: Array[WorldCreature] = []
	for c in arr:
		if not is_instance_valid(c):
			continue
		if c.position.distance_to(p_pos) > despawn_dist:
			c.queue_free()
			continue
		c.update_ai(delta, p_pos)
		keep.append(c)
	arr.clear()
	arr.append_array(keep)


func _try_spawn_wildlife(p_pos: Vector3) -> void:
	if _land_animals.size() < MAX_LAND_ANIMALS:
		var ang: float = randf_range(0.0, TAU)
		var dist: float = randf_range(16.0, 44.0)
		var lx: float = p_pos.x + cos(ang) * dist
		var lz: float = p_pos.z + sin(ang) * dist
		var h: float = world_manager.get_height_at(lx, lz)
		if h >= world_manager.get_water_level() + 0.35:
			var b: int = world_manager.get_biome_at(lx, lz)
			var sp: String = _pick_species_for_biome(b)
			var creature := WorldCreature.new()
			add_child(creature)
			creature.setup(sp, world_manager, Vector3(lx, h, lz))
			_land_animals.append(creature)

	if _fish_list.size() < MAX_FISH:
		var ang_f: float = randf_range(0.0, TAU)
		var dist_f: float = randf_range(10.0, 34.0)
		var fx: float = p_pos.x + cos(ang_f) * dist_f
		var fz: float = p_pos.z + sin(ang_f) * dist_f
		if world_manager.get_height_at(fx, fz) < world_manager.get_water_level() - 0.65:
			var fish := WorldCreature.new()
			add_child(fish)
			fish.setup("fish", world_manager, Vector3(fx, -0.45, fz))
			_fish_list.append(fish)

	if _birds.size() < MAX_BIRDS:
		var bird := WorldCreature.new()
		add_child(bird)
		bird.setup("bird", world_manager, p_pos + Vector3(randf_range(-16, 16), randf_range(16.0, 26.0), randf_range(-16, 16)))
		_birds.append(bird)


func _pick_species_for_biome(biome: int) -> String:
	match biome:
		WorldGenerator.Biome.DESERT:
			return "camel"
		WorldGenerator.Biome.TAIGA, WorldGenerator.Biome.SNOWY:
			return "fox" if randf() < 0.6 else "rabbit"
		WorldGenerator.Biome.FOREST, WorldGenerator.Biome.CHERRY_GROVE:
			return "deer" if randf() < 0.55 else "rabbit"
		WorldGenerator.Biome.SAVANNA:
			return "deer"
		_:
			return "sheep" if randf() < 0.6 else "rabbit"
