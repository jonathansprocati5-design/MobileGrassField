extends Node

## Singleton autoload de estado global, persistência de configurações (user://settings.cfg)
## e gerenciamento de mundos salvos (user://worlds/).
## Nota: intencionalmente sem class_name para não colidir com o singleton GameState.

signal settings_changed
signal active_world_changed(world_data: Dictionary)

const SETTINGS_PATH := "user://settings.cfg"
const WORLDS_DIR := "user://worlds"
const WORLDS_INDEX := "user://worlds/index.json"

const DEFAULT_SETTINGS := {
	"quality_preset": 3, # 0=Personalizado, 1=Ultra Leve, 2=Baixo, 3=Médio, 4=Alto, 5=Automático (DRS)
	"dynamic_res_enabled": false,
	"texture_quality": 2, # 0=Baixa, 1=Média, 2=Alta
	"polygon_quality": 1, # 0=Baixa, 1=Média, 2=Alta
	"chunk_radius": 4,
	"render_scale": 1.0,
	"max_fps_index": 1, # 0=30, 1=60, 2=Ilimitado
	"msaa_index": 0,    # 0=Off, 1=2x, 2=4x
	"grass_density": 0.90,
	"grass_distance": 46.0,

	"grass_physics_mode": 2,     # 0=Estática, 1=Leve, 2=Completa
	"grass_physics_hz_index": 0, # 0=Fluida, 1=60Hz, 2=30Hz, 3=15Hz
	"wind_strength": 0.22,
	"wind_speed": 1.9,
	"interaction_strength": 0.80,

	"weather_enabled": true,
	"weather_override": 0, # 0=Automático, 1=Limpo, 2=Nublado, 3=Chuva/Neve

	"look_sensitivity": 0.24,
	"invert_y": false,
	"joystick_size": 82.0,
	"joystick_alpha": 0.85,
	"left_handed": false,
	"show_debug_stats": true,
	"show_minimap": true,
	"third_person_default": true,

	"master_volume": 0.85,
	"music_volume": 0.45,
	"sfx_volume": 0.80,

	"outfit_color_index": 0,
	"hat_style_index": 1,
}

var settings: Dictionary = {}
var active_world: Dictionary = {}


func _ready() -> void:
	_ensure_worlds_dir()
	settings = DEFAULT_SETTINGS.duplicate(true)
	load_settings()


func _ensure_worlds_dir() -> void:
	DirAccess.make_dir_recursive_absolute(WORLDS_DIR)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	var err: Error = cfg.load(SETTINGS_PATH)
	settings = DEFAULT_SETTINGS.duplicate(true)
	if err == OK:
		for key in DEFAULT_SETTINGS.keys():
			if cfg.has_section_key("settings", key):
				settings[key] = cfg.get_value("settings", key, DEFAULT_SETTINGS[key])
	settings_changed.emit()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for key in settings.keys():
		cfg.set_value("settings", key, settings[key])
	cfg.save(SETTINGS_PATH)
	settings_changed.emit()


func reset_default_settings() -> void:
	settings = DEFAULT_SETTINGS.duplicate(true)
	save_settings()


func apply_quality_preset(preset_idx: int) -> void:
	var clamped: int = clampi(preset_idx, 0, 5)
	settings["quality_preset"] = clamped
	match clamped:
		1: # Ultra Leve
			settings["dynamic_res_enabled"] = false
			settings["texture_quality"] = 0
			settings["polygon_quality"] = 0
			settings["chunk_radius"] = 2
			settings["render_scale"] = 0.65
			settings["max_fps_index"] = 0
			settings["msaa_index"] = 0
			settings["grass_density"] = 0.35
			settings["grass_distance"] = 26.0
			settings["grass_physics_mode"] = 1
			settings["grass_physics_hz_index"] = 3
		2: # Baixo
			settings["dynamic_res_enabled"] = false
			settings["texture_quality"] = 0
			settings["polygon_quality"] = 0
			settings["chunk_radius"] = 3
			settings["render_scale"] = 0.80
			settings["max_fps_index"] = 1
			settings["msaa_index"] = 0
			settings["grass_density"] = 0.55
			settings["grass_distance"] = 34.0
			settings["grass_physics_mode"] = 1
			settings["grass_physics_hz_index"] = 2
		3: # Médio
			settings["dynamic_res_enabled"] = false
			settings["texture_quality"] = 1
			settings["polygon_quality"] = 1
			settings["chunk_radius"] = 4
			settings["render_scale"] = 1.0
			settings["max_fps_index"] = 1
			settings["msaa_index"] = 0
			settings["grass_density"] = 0.85
			settings["grass_distance"] = 46.0
			settings["grass_physics_mode"] = 2
			settings["grass_physics_hz_index"] = 0
		4: # Alto
			settings["dynamic_res_enabled"] = false
			settings["texture_quality"] = 2
			settings["polygon_quality"] = 2
			settings["chunk_radius"] = 6
			settings["render_scale"] = 1.0
			settings["max_fps_index"] = 1
			settings["msaa_index"] = 1
			settings["grass_density"] = 1.0
			settings["grass_distance"] = 60.0
			settings["grass_physics_mode"] = 2
			settings["grass_physics_hz_index"] = 0
		5: # Automático (DRS)
			settings["dynamic_res_enabled"] = true
			settings["texture_quality"] = 1
			settings["polygon_quality"] = 1
			settings["chunk_radius"] = 4
			settings["render_scale"] = 0.92
			settings["max_fps_index"] = 1
			settings["msaa_index"] = 0
			settings["grass_density"] = 0.80
			settings["grass_distance"] = 44.0
			settings["grass_physics_mode"] = 2
			settings["grass_physics_hz_index"] = 0
		_:
			pass
	save_settings()


func _load_worlds_index() -> Array[Dictionary]:
	_ensure_worlds_dir()
	var list: Array[Dictionary] = []
	if not FileAccess.file_exists(WORLDS_INDEX):
		return list
	var f := FileAccess.open(WORLDS_INDEX, FileAccess.READ)
	if f == null:
		return list
	var raw_text: String = f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(raw_text)
	if parsed is Array:
		for item in parsed:
			if item is Dictionary:
				list.append(_sanitize_world_dict(item))
	return list


func _save_worlds_index(list: Array[Dictionary]) -> void:
	_ensure_worlds_dir()
	var f := FileAccess.open(WORLDS_INDEX, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(list, "\t"))
	f.close()


func _world_file_path(world_id: String) -> String:
	return "%s/%s.json" % [WORLDS_DIR, world_id]


func _sanitize_world_dict(raw: Dictionary) -> Dictionary:
	var inv_raw: Variant = raw.get("inventory", {})
	var inv := {
		"wood": 0,
		"plank": 0,
		"stone": 0,
		"stone_brick": 0,
		"coal": 0,
		"iron_ore": 0,
		"iron_ingot": 0,
		"gold_ore": 0,
		"gold_ingot": 0,
		"crystal": 0,
		"refined_crystal": 0,
		"berry": 0,
		"flower": 0,
		"fish_raw": 0,
		"fish_cooked": 0,
		"bait": 0,
		"torch": 0,
		"relic": 0,
	}
	if inv_raw is Dictionary:
		for k in inv.keys():
			inv[k] = int(inv_raw.get(k, 0))

	var tools_raw: Variant = raw.get("tools", {})
	var tools := {
		"pickaxe_tier": 1, # 1=Madeira/Básica, 2=Pedra, 3=Ferro, 4=Ouro/Cristal
		"shovel_tier": 1,  # 1=Básica, 2=Ferro
		"rod_tier": 1,     # 1=Vara Simples, 2=Vara Reforçada
	}
	if tools_raw is Dictionary:
		for tk in tools.keys():
			tools[tk] = clampi(int(tools_raw.get(tk, tools[tk])), 1, 4)

	var biomes: Array[int] = []
	var biomes_raw: Variant = raw.get("discovered_biomes", [])
	if biomes_raw is Array:
		for b in biomes_raw:
			var bid: int = int(b)
			if not biomes.has(bid):
				biomes.append(bid)

	var pois: Array[String] = []
	var pois_raw: Variant = raw.get("discovered_pois", [])
	if pois_raw is Array:
		for p in pois_raw:
			var pid: String = str(p)
			if not pois.has(pid):
				pois.append(pid)

	var builds: Array[Dictionary] = []
	var builds_raw: Variant = raw.get("placed_builds", [])
	if builds_raw is Array:
		for b_entry in builds_raw:
			if b_entry is Dictionary:
				var p_arr: Variant = b_entry.get("pos", [0.0, 0.0, 0.0])
				if p_arr is Array and p_arr.size() >= 3:
					builds.append({
						"kind": str(b_entry.get("kind", "campfire")),
						"pos": [float(p_arr[0]), float(p_arr[1]), float(p_arr[2])],
						"rot_y": float(b_entry.get("rot_y", 0.0)),
					})

	var excavations: Array[Dictionary] = []
	var exc_raw: Variant = raw.get("excavations", [])
	if exc_raw is Array:
		for e_entry in exc_raw:
			if e_entry is Dictionary:
				excavations.append({
					"x": float(e_entry.get("x", 0.0)),
					"z": float(e_entry.get("z", 0.0)),
					"radius": clampf(float(e_entry.get("radius", 2.2)), 1.0, 6.0),
					"depth": clampf(float(e_entry.get("depth", 1.0)), 0.2, 6.5),
				})

	var harvested := {}
	var harv_raw: Variant = raw.get("harvested_keys", {})
	if harv_raw is Dictionary:
		for hk in harv_raw.keys():
			if bool(harv_raw[hk]):
				harvested[str(hk)] = true

	var pos_arr: Variant = raw.get("player_pos", [0.0, 2.0, 0.0])
	var clean_pos := [0.0, 2.0, 0.0]
	if pos_arr is Array and pos_arr.size() >= 3:
		clean_pos = [float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2])]

	var resp_raw: Variant = raw.get("respawn_pos", [])
	var clean_resp: Array = []
	if resp_raw is Array and resp_raw.size() >= 3:
		clean_resp = [float(resp_raw[0]), float(resp_raw[1]), float(resp_raw[2])]

	var clean_seed: String = str(raw.get("seed_text", "2026")).strip_edges()
	if clean_seed.is_empty():
		clean_seed = "2026"

	return {
		"id": str(raw.get("id", "world_default")),
		"name": str(raw.get("name", "Meu Mundo")),
		"seed_text": clean_seed,
		"last_played": int(raw.get("last_played", int(Time.get_unix_time_from_system()))),
		"has_saved_pos": bool(raw.get("has_saved_pos", false)),
		"player_pos": clean_pos,
		"player_yaw": float(raw.get("player_yaw", 0.0)),
		"respawn_pos": clean_resp,
		"time_of_day": clampf(float(raw.get("time_of_day", 0.28)), 0.0, 1.0),
		"discovered_biomes": biomes,
		"discovered_pois": pois,
		"inventory": inv,
		"tools": tools,
		"placed_builds": builds,
		"excavations": excavations,
		"harvested_keys": harvested,
		"fish_caught": maxi(0, int(raw.get("fish_caught", 0))),
		"ores_mined": maxi(0, int(raw.get("ores_mined", 0))),
		"distance_walked": maxf(float(raw.get("distance_walked", 0.0)), 0.0),
	}


func list_worlds() -> Array[Dictionary]:
	var index: Array[Dictionary] = _load_worlds_index()
	index.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("last_played", 0)) > int(b.get("last_played", 0))
	)
	return index


func create_world(world_name: String, seed_text_in: String) -> Dictionary:
	_ensure_worlds_dir()
	var clean_name: String = world_name.strip_edges()
	if clean_name.is_empty():
		clean_name = "Novo Mundo"

	var clean_seed: String = seed_text_in.strip_edges()
	if clean_seed.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		clean_seed = str(rng.randi_range(100000, 999999999))

	var now_ts: int = int(Time.get_unix_time_from_system())
	var rng_id := RandomNumberGenerator.new()
	rng_id.randomize()
	var world_id: String = "w_%d_%d" % [now_ts, rng_id.randi_range(100, 999)]

	var data := _sanitize_world_dict({
		"id": world_id,
		"name": clean_name,
		"seed_text": clean_seed,
		"last_played": now_ts,
		"has_saved_pos": false,
		"time_of_day": 0.29,
	})

	active_world = data
	save_active_world()
	active_world_changed.emit(active_world)
	return active_world


func load_world(world_id: String) -> Dictionary:
	_ensure_worlds_dir()
	var path: String = _world_file_path(world_id)
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				active_world = _sanitize_world_dict(parsed)
				active_world["last_played"] = int(Time.get_unix_time_from_system())
				save_active_world()
				active_world_changed.emit(active_world)
				return active_world

	var index: Array[Dictionary] = list_worlds()
	for entry in index:
		if str(entry.get("id", "")) == world_id:
			active_world = _sanitize_world_dict(entry)
			save_active_world()
			active_world_changed.emit(active_world)
			return active_world

	return ensure_active_world()


func ensure_active_world() -> Dictionary:
	if not active_world.is_empty() and active_world.has("id"):
		return active_world
	var worlds: Array[Dictionary] = list_worlds()
	if not worlds.is_empty():
		return load_world(str(worlds[0]["id"]))
	return create_world("Mundo Inicial", "2026")


func save_active_world() -> void:
	if active_world.is_empty() or not active_world.has("id"):
		return
	_ensure_worlds_dir()
	active_world["last_played"] = int(Time.get_unix_time_from_system())
	var world_id: String = str(active_world["id"])

	var f := FileAccess.open(_world_file_path(world_id), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(active_world))
		f.close()

	var index: Array[Dictionary] = _load_worlds_index()
	var summary := {
		"id": world_id,
		"name": str(active_world.get("name", "Meu Mundo")),
		"seed_text": str(active_world.get("seed_text", "2026")),
		"last_played": int(active_world.get("last_played", 0)),
		"discovered_biomes": active_world.get("discovered_biomes", []),
		"discovered_pois": active_world.get("discovered_pois", []),
		"inventory": active_world.get("inventory", {}),
		"distance_walked": float(active_world.get("distance_walked", 0.0)),
	}

	var replaced: bool = false
	for i in range(index.size()):
		if str(index[i].get("id", "")) == world_id:
			index[i] = summary
			replaced = true
			break
	if not replaced:
		index.append(summary)
	_save_worlds_index(index)


func delete_world(world_id: String) -> void:
	_ensure_worlds_dir()
	var path: String = _world_file_path(world_id)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)

	var index: Array[Dictionary] = _load_worlds_index()
	var filtered: Array[Dictionary] = []
	for entry in index:
		if str(entry.get("id", "")) != world_id:
			filtered.append(entry)
	_save_worlds_index(filtered)

	if str(active_world.get("id", "")) == world_id:
		active_world = {}


func reset_active_world_seed(new_seed: String) -> void:
	if active_world.is_empty():
		create_world("Novo Mundo", new_seed)
		return
	active_world["seed_text"] = new_seed
	active_world["has_saved_pos"] = false
	active_world["respawn_pos"] = []
	active_world["placed_builds"] = []
	active_world["excavations"] = []
	active_world["harvested_keys"] = {}
	active_world["discovered_pois"] = []
	save_active_world()
	active_world_changed.emit(active_world)


func get_safe_insets(viewport_size: Vector2) -> Dictionary:
	var result := { "left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0 }
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var win_size: Vector2i = DisplayServer.window_get_size()
	if safe.size.x <= 0 or safe.size.y <= 0 or win_size.x <= 0 or win_size.y <= 0:
		return result
	if viewport_size.x <= 1.0 or viewport_size.y <= 1.0:
		return result

	var scale_x: float = viewport_size.x / float(win_size.x)
	var scale_y: float = viewport_size.y / float(win_size.y)

	result["left"] = clampf(float(safe.position.x) * scale_x, 0.0, 120.0)
	result["top"] = clampf(float(safe.position.y) * scale_y, 0.0, 80.0)
	result["right"] = clampf(float(maxi(0, win_size.x - safe.end.x)) * scale_x, 0.0, 120.0)
	result["bottom"] = clampf(float(maxi(0, win_size.y - safe.end.y)) * scale_y, 0.0, 80.0)
	return result
