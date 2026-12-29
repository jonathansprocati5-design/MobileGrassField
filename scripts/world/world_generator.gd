class_name WorldGenerator
extends RefCounted

## Gerador procedural determinístico por seed (estilo Minecraft) com Multi-Noise (FastNoiseLite).
## Controla relevo infinito, 8 biomas, rios/lagos, pontes, POIs/estruturas niveladas, flora e árvores.
## Todas as funções de consulta são puras/thread-safe para uso com WorkerThreadPool.

const CHUNK_SIZE: float = 24.0
const WATER_LEVEL: float = 0.0
const POI_CELL_SIZE: float = 96.0 # 4x4 chunks por macro-região

enum Biome {
	PLAINS,
	FOREST,
	SAVANNA,
	DESERT,
	TAIGA,
	SNOWY,
	CHERRY_GROVE,
	SWAMP
}

const BIOME_COUNT: int = 8

const BIOME_NAMES: Array[String] = [
	"Planície",
	"Floresta",
	"Savana",
	"Deserto",
	"Taiga",
	"Montanhas Nevadas",
	"Bosque de Cerejeiras",
	"Pântano"
]

# Centros climáticos (temperatura, umidade) no espaço [-1, 1] x [-1, 1].
const BIOME_CLIMATE_CENTERS: Array[Vector2] = [
	Vector2(0.05, 0.02),   # PLAINS
	Vector2(-0.04, 0.56),  # FOREST
	Vector2(0.56, -0.06),  # SAVANNA
	Vector2(0.76, -0.64),  # DESERT
	Vector2(-0.52, 0.36),  # TAIGA
	Vector2(-0.80, -0.26), # SNOWY
	Vector2(0.18, 0.66),   # CHERRY_GROVE
	Vector2(0.32, 0.78),   # SWAMP
]

const BIOME_GROUND_COLORS: Array[Color] = [
	Color(0.24, 0.50, 0.18), # PLAINS
	Color(0.15, 0.38, 0.14), # FOREST
	Color(0.49, 0.50, 0.20), # SAVANNA
	Color(0.78, 0.69, 0.44), # DESERT
	Color(0.21, 0.35, 0.24), # TAIGA
	Color(0.86, 0.90, 0.95), # SNOWY
	Color(0.33, 0.54, 0.24), # CHERRY_GROVE
	Color(0.20, 0.31, 0.18), # SWAMP
]

const BIOME_GRASS_COLORS: Array[Color] = [
	Color(0.46, 0.78, 0.23), # PLAINS
	Color(0.28, 0.62, 0.20), # FOREST
	Color(0.70, 0.66, 0.24), # SAVANNA
	Color(0.68, 0.64, 0.32), # DESERT
	Color(0.32, 0.52, 0.34), # TAIGA
	Color(0.70, 0.80, 0.82), # SNOWY
	Color(0.42, 0.74, 0.30), # CHERRY_GROVE
	Color(0.32, 0.44, 0.22), # SWAMP
]

const BIOME_GRASS_DENSITY: Array[float] = [
	0.92, # PLAINS
	0.82, # FOREST
	0.68, # SAVANNA
	0.06, # DESERT
	0.56, # TAIGA
	0.16, # SNOWY
	0.86, # CHERRY_GROVE
	0.62, # SWAMP
]

const SAND_COLOR := Color(0.76, 0.68, 0.46)
const WET_BED_COLOR := Color(0.20, 0.29, 0.25)
const ROCK_COLOR := Color(0.42, 0.44, 0.45)
const SNOW_COLOR := Color(0.91, 0.94, 0.98)

var seed_text: String = "2026"
var world_seed: int = 2026

var _continental_noise: FastNoiseLite
var _detail_noise: FastNoiseLite
var _temp_noise: FastNoiseLite
var _humid_noise: FastNoiseLite
var _river_noise: FastNoiseLite
var _ravine_noise: FastNoiseLite
var _ravine_mask_noise: FastNoiseLite


static func parse_seed_string(raw_text: String) -> int:
	var trimmed: String = raw_text.strip_edges()
	if trimmed.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		return rng.randi_range(100000, 999999999)

	if trimmed.is_valid_int():
		return trimmed.to_int()

	# Hash determinístico estilo Java/Minecraft String.hashCode() dobrado para int 32-bit com sinal.
	var h: int = 0
	for i in range(trimmed.length()):
		var ch: int = trimmed.unicode_at(i)
		h = ((h * 31) + ch) & 0xFFFFFFFF

	if h >= 0x80000000:
		h -= 0x100000000
	return h


static func get_biome_name(biome_id: int) -> String:
	return BIOME_NAMES[clampi(biome_id, 0, BIOME_NAMES.size() - 1)]


func configure(seed_text_val: String) -> void:
	var trimmed: String = seed_text_val.strip_edges()
	if trimmed.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		var rand_seed: int = rng.randi_range(100000, 999999999)
		seed_text = str(rand_seed)
		world_seed = rand_seed
	else:
		seed_text = trimmed
		world_seed = parse_seed_string(trimmed)

	_continental_noise = _make_noise(world_seed, 0.0065, 3, 0.48)
	_detail_noise = _make_noise(world_seed + 1013, 0.024, 3, 0.45)
	_temp_noise = _make_noise(world_seed + 3001, 0.0052, 2, 0.50)
	_humid_noise = _make_noise(world_seed + 7001, 0.0058, 2, 0.50)
	_river_noise = _make_noise(world_seed + 12007, 0.0068, 2, 0.50)
	_ravine_noise = _make_noise(world_seed + 19001, 0.0056, 2, 0.46)
	_ravine_mask_noise = _make_noise(world_seed + 23003, 0.0032, 2, 0.50)


func _make_noise(s: int, freq: float, octaves: int, gain: float) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.seed = s
	noise.frequency = freq
	noise.fractal_octaves = octaves
	noise.fractal_gain = gain
	return noise


func get_chunk_rng(cx: int, cz: int, salt: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	var mixed: int = (world_seed * 73856093) ^ (cx * 19349663) ^ (cz * 83492791) ^ (salt * 2654435761)
	rng.seed = mixed & 0x7FFFFFFF
	return rng


func sample_climate(x: float, z: float) -> Dictionary:
	var temp: float = clampf(_temp_noise.get_noise_2d(x, z) * 1.48, -1.0, 1.0)
	var humid: float = clampf(_humid_noise.get_noise_2d(x, z) * 1.48, -1.0, 1.0)
	var climate_pt := Vector2(temp, humid)

	var weights := PackedFloat32Array()
	weights.resize(BIOME_COUNT)
	var total_w: float = 0.0
	var dominant: int = Biome.PLAINS
	var best_w: float = -1.0
	const INV_TWO_SIGMA_SQ: float = 1.0 / (2.0 * 0.30 * 0.30)

	for i in range(BIOME_COUNT):
		var d_sq: float = climate_pt.distance_squared_to(BIOME_CLIMATE_CENTERS[i])
		var w: float = exp(-d_sq * INV_TWO_SIGMA_SQ) + 0.0001
		weights[i] = w
		total_w += w
		if w > best_w:
			best_w = w
			dominant = i

	var inv_total: float = 1.0 / maxf(total_w, 0.0001)
	for i in range(BIOME_COUNT):
		weights[i] *= inv_total

	return {
		"weights": weights,
		"dominant": dominant,
		"temp": temp,
		"humid": humid
	}


func get_river_value(x: float, z: float) -> float:
	return _river_noise.get_noise_2d(x, z)


func get_ravine_factor(x: float, z: float) -> float:
	if _ravine_noise == null or _ravine_mask_noise == null:
		return 0.0
	var cont: float = _continental_noise.get_noise_2d(x, z)
	if cont < -0.14:
		return 0.0
	var r_river: float = absf(_river_noise.get_noise_2d(x, z))
	if r_river < 0.095:
		return 0.0
	var mask_n: float = _ravine_mask_noise.get_noise_2d(x, z)
	var mask_w: float = smoothstep(0.06, 0.30, mask_n)
	if mask_w <= 0.01:
		return 0.0
	var rav_abs: float = absf(_ravine_noise.get_noise_2d(x, z))
	const RAV_HALF_W: float = 0.058
	if rav_abs >= RAV_HALF_W:
		return 0.0
	var t: float = clampf((RAV_HALF_W - rav_abs) / RAV_HALF_W, 0.0, 1.0)
	# Perfil íngreme de cânion com fundo caminhável
	var steep: float = pow(t, 0.62)
	var shore_guard: float = smoothstep(-0.14, 0.02, cont) * smoothstep(0.095, 0.14, r_river)
	return clampf(steep * mask_w * shore_guard, 0.0, 1.0)


func get_raw_height(x: float, z: float) -> float:
	var cont: float = _continental_noise.get_noise_2d(x, z)
	var detail: float = _detail_noise.get_noise_2d(x, z)
	var climate: Dictionary = sample_climate(x, z)
	var weights: PackedFloat32Array = climate["weights"]

	var plains_h: float = 1.2 + cont * 2.2 + detail * 0.7
	var forest_h: float = 1.8 + cont * 2.8 + detail * 1.1
	var savanna_h: float = 1.4 + cont * 2.0 + detail * 0.65
	var desert_h: float = 1.5 + cont * 1.8 + absf(detail) * 1.9
	var taiga_h: float = 2.4 + cont * 3.8 + detail * 1.35
	var snowy_h: float = 5.4 + maxf(cont + 0.35, 0.0) * 11.0 + absf(detail) * 2.8
	var cherry_h: float = 1.9 + cont * 2.5 + detail * 0.95
	var swamp_h: float = 0.25 + cont * 1.05 + detail * 0.42

	var h: float = (
		plains_h * weights[Biome.PLAINS]
		+ forest_h * weights[Biome.FOREST]
		+ savanna_h * weights[Biome.SAVANNA]
		+ desert_h * weights[Biome.DESERT]
		+ taiga_h * weights[Biome.TAIGA]
		+ snowy_h * weights[Biome.SNOWY]
		+ cherry_h * weights[Biome.CHERRY_GROVE]
		+ swamp_h * weights[Biome.SWAMP]
	)

	if cont < -0.22:
		var lake_t: float = clampf((-0.22 - cont) / 0.28, 0.0, 1.0)
		lake_t = lake_t * lake_t * (3.0 - 2.0 * lake_t)
		var basin_y: float = lerpf(0.05, -2.15, lake_t)
		h = lerpf(h, basin_y, lake_t)

	var r_abs: float = absf(_river_noise.get_noise_2d(x, z))
	if r_abs < 0.075 and h < 8.5:
		var rt: float = clampf((0.075 - r_abs) / 0.075, 0.0, 1.0)
		rt = rt * rt * (3.0 - 2.0 * rt)
		var mountain_guard: float = 1.0 - clampf((h - 4.2) / 4.3, 0.0, 1.0)
		var river_bed: float = lerpf(-0.15, -1.65, rt)
		h = lerpf(h, river_bed, rt * mountain_guard)

	# Esculpe ravinas rochosas secas profundas ricas em minérios.
	var rav_f: float = get_ravine_factor(x, z)
	if rav_f > 0.005:
		h -= rav_f * 7.6

	return h


func get_poi_in_macro_cell(rx: int, rz: int) -> Dictionary:
	var rng: RandomNumberGenerator = get_chunk_rng(rx, rz, 777)
	var is_guaranteed_near_origin: bool = (rx == 0 and rz == 0)

	if not is_guaranteed_near_origin and rng.randf() > 0.70:
		return {}

	var px: float
	var pz: float
	if is_guaranteed_near_origin:
		var ang: float = rng.randf_range(0.0, TAU)
		var dist: float = rng.randf_range(44.0, 62.0)
		px = cos(ang) * dist
		pz = sin(ang) * dist
		var found: bool = false
		for step_i in range(10):
			var try_ang: float = ang + float(step_i) * (TAU / 10.0)
			var tx: float = cos(try_ang) * dist
			var tz: float = sin(try_ang) * dist
			if get_raw_height(tx, tz) >= WATER_LEVEL + 0.55:
				px = tx
				pz = tz
				found = true
				break
		if not found:
			px = cos(ang) * 52.0
			pz = sin(ang) * 52.0
	else:
		px = (float(rx) + rng.randf_range(0.22, 0.78)) * POI_CELL_SIZE
		pz = (float(rz) + rng.randf_range(0.22, 0.78)) * POI_CELL_SIZE

	var raw_h: float = get_raw_height(px, pz)
	if not is_guaranteed_near_origin and raw_h < WATER_LEVEL + 0.55:
		return {}

	var base_y: float = maxf(raw_h, WATER_LEVEL + 0.85)
	var biome: int = sample_climate(px, pz)["dominant"]
	if base_y > 9.5:
		biome = Biome.SNOWY

	var kind: String = "village"
	var title: String = "Vila da Planície"
	var flat_radius: float = 14.5
	var has_relic: bool = false

	match biome:
		Biome.PLAINS:
			kind = "village"
			title = "Vila da Planície"
			flat_radius = 15.0
			has_relic = rng.randf() < 0.35
		Biome.FOREST:
			kind = "forest_camp"
			title = "Acampamento da Floresta"
			flat_radius = 10.5
			has_relic = rng.randf() < 0.45
		Biome.CHERRY_GROVE:
			kind = "forest_camp"
			title = "Santuário das Cerejeiras"
			flat_radius = 10.5
			has_relic = true
		Biome.SAVANNA:
			kind = "savanna_camp"
			title = "Posto da Savana"
			flat_radius = 11.0
			has_relic = rng.randf() < 0.50
		Biome.DESERT:
			kind = "desert_ruin"
			title = "Ruínas do Deserto"
			flat_radius = 12.0
			has_relic = true
		Biome.TAIGA:
			kind = "taiga_lodge"
			title = "Chalé da Taiga"
			flat_radius = 10.5
			has_relic = rng.randf() < 0.45
		Biome.SNOWY:
			kind = "snow_shrine"
			title = "Santuário Nevado"
			flat_radius = 10.0
			has_relic = true
		Biome.SWAMP:
			kind = "swamp_dock"
			title = "Cabana do Pântano"
			flat_radius = 9.5
			has_relic = rng.randf() < 0.55

	return {
		"id": "%d_%d" % [rx, rz],
		"kind": kind,
		"title": title,
		"pos": Vector3(px, base_y, pz),
		"flat_radius": flat_radius,
		"rot_y": rng.randf_range(0.0, TAU),
		"biome": biome,
		"has_relic": has_relic,
	}


func get_cave_in_macro_cell(rx: int, rz: int) -> Dictionary:
	var rng: RandomNumberGenerator = get_chunk_rng(rx, rz, 919)
	var guaranteed: bool = (rx == 0 and rz == 0)
	if not guaranteed and rng.randf() > 0.66:
		return {}

	var poi: Dictionary = get_poi_in_macro_cell(rx, rz)
	var cx: float
	var cz: float
	if guaranteed:
		var base_ang: float = rng.randf_range(0.0, TAU)
		if not poi.is_empty():
			var pp: Vector3 = poi["pos"]
			base_ang = atan2(pp.z, pp.x) + PI + rng.randf_range(-0.45, 0.45)
		var dist: float = rng.randf_range(48.0, 68.0)
		cx = cos(base_ang) * dist
		cz = sin(base_ang) * dist
		for step_i in range(8):
			var ta: float = base_ang + float(step_i) * 0.45
			var tx: float = cos(ta) * dist
			var tz: float = sin(ta) * dist
			if get_raw_height(tx, tz) >= WATER_LEVEL + 0.65:
				cx = tx
				cz = tz
				break
	else:
		cx = (float(rx) + rng.randf_range(0.20, 0.80)) * POI_CELL_SIZE
		cz = (float(rz) + rng.randf_range(0.20, 0.80)) * POI_CELL_SIZE

	if not poi.is_empty():
		var pp: Vector3 = poi["pos"]
		if Vector2(cx - pp.x, cz - pp.z).length() < float(poi["flat_radius"]) + 24.0:
			if guaranteed:
				cx = -pp.x
				cz = -pp.z
			else:
				return {}

	var raw_h: float = get_raw_height(cx, cz)
	if not guaranteed and raw_h < WATER_LEVEL + 0.70:
		return {}

	var base_y: float = maxf(raw_h, WATER_LEVEL + 1.15)
	var depth: float = rng.randf_range(4.0, 5.2)
	var floor_y: float = base_y - depth
	var yaw: float = rng.randf_range(0.0, TAU)
	var biome: int = int(sample_climate(cx, cz)["dominant"])
	var titles: Array[String] = ["Caverna Profunda", "Gruta de Cristal", "Mina Antiga"]
	var title: String = titles[rng.randi() % titles.size()]

	return {
		"id": "cave_%d_%d" % [rx, rz],
		"title": title,
		"pos": Vector3(cx, base_y, cz),
		"floor_y": floor_y,
		"depth": depth,
		"chamber_radius": 9.8,
		"yaw": yaw,
		"biome": biome,
	}


func get_pois_near_box(min_x: float, max_x: float, min_z: float, max_z: float) -> Array[Dictionary]:
	var margin: float = 28.0
	var rx0: int = int(floor((min_x - margin) / POI_CELL_SIZE))
	var rx1: int = int(floor((max_x + margin) / POI_CELL_SIZE))
	var rz0: int = int(floor((min_z - margin) / POI_CELL_SIZE))
	var rz1: int = int(floor((max_z + margin) / POI_CELL_SIZE))

	var out: Array[Dictionary] = []
	for rz in range(rz0, rz1 + 1):
		for rx in range(rx0, rx1 + 1):
			var poi: Dictionary = get_poi_in_macro_cell(rx, rz)
			if not poi.is_empty():
				out.append(poi)
	return out


func get_caves_near_box(min_x: float, max_x: float, min_z: float, max_z: float) -> Array[Dictionary]:
	var margin: float = 28.0
	var rx0: int = int(floor((min_x - margin) / POI_CELL_SIZE))
	var rx1: int = int(floor((max_x + margin) / POI_CELL_SIZE))
	var rz0: int = int(floor((min_z - margin) / POI_CELL_SIZE))
	var rz1: int = int(floor((max_z + margin) / POI_CELL_SIZE))

	var out: Array[Dictionary] = []
	for rz in range(rz0, rz1 + 1):
		for rx in range(rx0, rx1 + 1):
			var cv: Dictionary = get_cave_in_macro_cell(rx, rz)
			if not cv.is_empty():
				out.append(cv)
	return out


func find_nearest_poi(x: float, z: float, max_cells: int = 3, exclude_id: String = "") -> Dictionary:
	var crx: int = int(floor(x / POI_CELL_SIZE))
	var crz: int = int(floor(z / POI_CELL_SIZE))
	var best: Dictionary = {}
	var best_d_sq: float = 1e18

	for rz in range(crz - max_cells, crz + max_cells + 1):
		for rx in range(crx - max_cells, crx + max_cells + 1):
			var poi: Dictionary = get_poi_in_macro_cell(rx, rz)
			if poi.is_empty():
				continue
			if not exclude_id.is_empty() and str(poi["id"]) == exclude_id:
				continue
			var p: Vector3 = poi["pos"]
			var d_sq: float = (p.x - x) * (p.x - x) + (p.z - z) * (p.z - z)
			if d_sq < best_d_sq:
				best_d_sq = d_sq
				best = poi
	return best


func find_nearest_cave(x: float, z: float, max_cells: int = 3) -> Dictionary:
	var crx: int = int(floor(x / POI_CELL_SIZE))
	var crz: int = int(floor(z / POI_CELL_SIZE))
	var best: Dictionary = {}
	var best_d_sq: float = 1e18
	for rz in range(crz - max_cells, crz + max_cells + 1):
		for rx in range(crx - max_cells, crx + max_cells + 1):
			var cv: Dictionary = get_cave_in_macro_cell(rx, rz)
			if cv.is_empty():
				continue
			var p: Vector3 = cv["pos"]
			var d_sq: float = (p.x - x) * (p.x - x) + (p.z - z) * (p.z - z)
			if d_sq < best_d_sq:
				best_d_sq = d_sq
				best = cv
	return best


func eval_cave_footprint(x: float, z: float, cave: Dictionary) -> Dictionary:
	var cp: Vector3 = cave["pos"]
	var dx: float = x - cp.x
	var dz: float = z - cp.z
	if dx * dx + dz * dz > 24.0 * 24.0:
		return { "weight": 0.0, "target_y": 0.0, "ceiling_y": 9999.0, "inside": false }

	var yaw: float = float(cave["yaw"])
	var c_y: float = cos(-yaw)
	var s_y: float = sin(-yaw)
	var lx: float = dx * c_y - dz * s_y
	var lz: float = dx * s_y + dz * c_y

	var ch_r: float = float(cave["chamber_radius"])
	var floor_y: float = float(cave["floor_y"])
	var base_y: float = cp.y

	var d_ch: float = sqrt(lx * lx + lz * lz)
	var w_ch: float = 0.0
	if d_ch <= ch_r:
		w_ch = 1.0
	elif d_ch < ch_r + 4.8:
		var t: float = 1.0 - (d_ch - ch_r) / 4.8
		w_ch = t * t * (3.0 - 2.0 * t)

	# Rampa de entrada suave em +Z (lz de 4.0 até 18.0) para descer a pé na caverna.
	var w_ramp: float = 0.0
	var ramp_y: float = floor_y
	if lz >= 2.0 and lz <= 18.5 and absf(lx) < 5.6:
		var side_t: float = 1.0 - smoothstep(2.6, 5.4, absf(lx))
		var len_prog: float = clampf((lz - 4.5) / 13.0, 0.0, 1.0)
		var end_fade: float = 1.0 - smoothstep(14.5, 18.5, lz)
		w_ramp = side_t * end_fade
		ramp_y = lerpf(floor_y, base_y, len_prog)

	var best_w: float = maxf(w_ch, w_ramp)
	var target_y: float = floor_y if w_ch >= w_ramp else ramp_y
	var covered: bool = (d_ch <= ch_r + 0.6) or (lz >= 2.0 and lz <= 12.2 and absf(lx) <= 3.6)
	var ceil_y: float = (floor_y + 4.4) if covered else 9999.0
	return { "weight": best_w, "target_y": target_y, "ceiling_y": ceil_y, "inside": best_w > 0.25 }


func get_cave_ceiling_at(x: float, z: float, nearby_caves: Array[Dictionary]) -> float:
	var lowest: float = 9999.0
	for cv in nearby_caves:
		var info: Dictionary = eval_cave_footprint(x, z, cv)
		var cy: float = float(info["ceiling_y"])
		if cy < lowest:
			lowest = cy
	return lowest


func is_water_suppressed(x: float, z: float, nearby_caves: Array[Dictionary], excavations: Array = []) -> bool:
	if get_ravine_factor(x, z) > 0.12:
		return true
	for cv in nearby_caves:
		if bool(eval_cave_footprint(x, z, cv)["inside"]):
			return true
	for ex in excavations:
		var edx: float = x - float(ex["x"])
		var edz: float = z - float(ex["z"])
		var er: float = float(ex["radius"])
		if edx * edx + edz * edz < er * er:
			return true
	return false


func get_height_with_features(
	x: float,
	z: float,
	nearby_pois: Array[Dictionary],
	nearby_caves: Array[Dictionary],
	excavations: Array = []
) -> float:
	var h: float = get_raw_height(x, z)
	for poi in nearby_pois:
		var p: Vector3 = poi["pos"]
		var dx: float = x - p.x
		var dz: float = z - p.z
		var flat_r: float = float(poi["flat_radius"])
		var outer_r: float = flat_r + 7.5
		var d_sq: float = dx * dx + dz * dz
		if d_sq >= outer_r * outer_r:
			continue
		var d: float = sqrt(d_sq)
		if d <= flat_r:
			h = p.y
		else:
			var t: float = 1.0 - clampf((d - flat_r) / 7.5, 0.0, 1.0)
			t = t * t * (3.0 - 2.0 * t)
			h = lerpf(h, p.y, t)

	for cv in nearby_caves:
		var info: Dictionary = eval_cave_footprint(x, z, cv)
		var w: float = float(info["weight"])
		if w > 0.001:
			h = lerpf(h, float(info["target_y"]), w)

	if not excavations.is_empty():
		var total_dig: float = 0.0
		for ex in excavations:
			var edx: float = x - float(ex["x"])
			var edz: float = z - float(ex["z"])
			var er: float = float(ex["radius"])
			var d_sq: float = edx * edx + edz * edz
			if d_sq >= er * er:
				continue
			var dt: float = 1.0 - sqrt(d_sq) / er
			var smooth_t: float = dt * dt * (3.0 - 2.0 * dt)
			total_dig += float(ex["depth"]) * smooth_t
		if total_dig > 0.001:
			h -= minf(total_dig, 6.5)

	return h


func get_height_with_pois(x: float, z: float, nearby_pois: Array[Dictionary]) -> float:
	return get_height_with_features(x, z, nearby_pois, [], [])


func get_height(x: float, z: float, excavations: Array = []) -> float:
	var pois: Array[Dictionary] = get_pois_near_box(x, x, z, z)
	var caves: Array[Dictionary] = get_caves_near_box(x, x, z, z)
	return get_height_with_features(x, z, pois, caves, excavations)


func get_normal(x: float, z: float, excavations: Array = []) -> Vector3:
	const EPS: float = 0.55
	var pois: Array[Dictionary] = get_pois_near_box(x - EPS, x + EPS, z - EPS, z + EPS)
	var caves: Array[Dictionary] = get_caves_near_box(x - EPS, x + EPS, z - EPS, z + EPS)
	var h_l: float = get_height_with_features(x - EPS, z, pois, caves, excavations)
	var h_r: float = get_height_with_features(x + EPS, z, pois, caves, excavations)
	var h_d: float = get_height_with_features(x, z - EPS, pois, caves, excavations)
	var h_u: float = get_height_with_features(x, z + EPS, pois, caves, excavations)
	return Vector3(h_l - h_r, 2.0 * EPS, h_d - h_u).normalized()


func get_river_bridge_spec(cx: int, cz: int, nearby_pois: Array[Dictionary]) -> Dictionary:
	var rng: RandomNumberGenerator = get_chunk_rng(cx, cz, 505)
	if rng.randf() > 0.42:
		return {}

	var wx: float = (float(cx) + 0.5) * CHUNK_SIZE
	var wz: float = (float(cz) + 0.5) * CHUNK_SIZE
	var r_val: float = _river_noise.get_noise_2d(wx, wz)
	if absf(r_val) > 0.032:
		return {}

	for poi in nearby_pois:
		var pp: Vector3 = poi["pos"]
		if Vector2(wx, wz).distance_to(Vector2(pp.x, pp.z)) < float(poi["flat_radius"]) + 10.0:
			return {}

	var mid_h: float = get_height_with_pois(wx, wz, nearby_pois)
	if mid_h >= WATER_LEVEL - 0.15:
		return {}

	var gx: float = _river_noise.get_noise_2d(wx + 2.0, wz) - _river_noise.get_noise_2d(wx - 2.0, wz)
	var gz: float = _river_noise.get_noise_2d(wx, wz + 2.0) - _river_noise.get_noise_2d(wx, wz - 2.0)
	var cross_dir := Vector2(gx, gz)
	if cross_dir.length_squared() < 0.000001:
		return {}
	cross_dir = cross_dir.normalized()

	var p_a: Vector2 = Vector2(wx, wz) + cross_dir * 8.5
	var p_b: Vector2 = Vector2(wx, wz) - cross_dir * 8.5
	var ha: float = get_height_with_pois(p_a.x, p_a.y, nearby_pois)
	var hb: float = get_height_with_pois(p_b.x, p_b.y, nearby_pois)
	if ha < WATER_LEVEL + 0.12 or hb < WATER_LEVEL + 0.12:
		return {}

	var deck_y: float = maxf(maxf(ha, hb), WATER_LEVEL + 0.55)
	var yaw: float = atan2(cross_dir.x, cross_dir.y)
	return {
		"world_pos": Vector3(wx, deck_y, wz),
		"rot_y": yaw,
		"length": 15.0,
		"width": 3.2,
	}


func get_dominant_biome(x: float, z: float) -> int:
	var h: float = get_height(x, z)
	if h > 9.5:
		return Biome.SNOWY
	return int(sample_climate(x, z)["dominant"])


func get_surface_type(x: float, z: float, height: float, normal_y: float, dry_carve: bool = false) -> String:
	if dry_carve:
		return "stone"
	if height < WATER_LEVEL - 0.15:
		return "water"
	if height > 8.9:
		return "snow"
	if normal_y < 0.78:
		return "stone"
	if height < WATER_LEVEL + 0.55:
		return "sand"
	var biome: int = int(sample_climate(x, z)["dominant"])
	if biome == Biome.DESERT:
		return "sand"
	if biome == Biome.SNOWY:
		return "snow"
	return "grass"


func get_ground_color_from_weights(weights: PackedFloat32Array, height: float, normal_y: float, dry_carve: bool = false) -> Color:
	var col := Color(0.0, 0.0, 0.0, 1.0)
	for i in range(BIOME_COUNT):
		col += BIOME_GROUND_COLORS[i] * weights[i]

	if dry_carve:
		var cave_rock := Color(0.32, 0.34, 0.37)
		var deep_rock := Color(0.22, 0.24, 0.28)
		var depth_t: float = clampf((1.5 - height) / 7.0, 0.0, 1.0)
		col = cave_rock.lerp(deep_rock, depth_t)
		col.a = 1.0
		return col

	if height > 8.8:
		var snow_t: float = clampf((height - 8.8) / 2.2, 0.0, 1.0)
		col = col.lerp(SNOW_COLOR, snow_t)

	if normal_y < 0.78:
		var rock_t: float = clampf((0.78 - normal_y) / 0.24, 0.0, 1.0)
		col = col.lerp(ROCK_COLOR, rock_t)

	if height < WATER_LEVEL + 0.55:
		var sand_t: float = clampf((WATER_LEVEL + 0.55 - height) / 0.65, 0.0, 1.0)
		sand_t = sand_t * sand_t * (3.0 - 2.0 * sand_t)
		var shore_col: Color = SAND_COLOR
		if height < WATER_LEVEL - 0.10:
			var wet_t: float = clampf((WATER_LEVEL - 0.10 - height) / 1.15, 0.0, 1.0)
			shore_col = SAND_COLOR.lerp(WET_BED_COLOR, wet_t)
		col = col.lerp(shore_col, sand_t)

	col.a = 1.0
	return col


func get_grass_info_from_weights(weights: PackedFloat32Array, height: float, normal_y: float) -> Dictionary:
	if height < WATER_LEVEL + 0.22 or normal_y < 0.78:
		return { "density": 0.0, "color_srgb": BIOME_GRASS_COLORS[Biome.PLAINS] }

	var density: float = 0.0
	var grass_col := Color(0.0, 0.0, 0.0, 1.0)
	for i in range(BIOME_COUNT):
		var w: float = weights[i]
		density += BIOME_GRASS_DENSITY[i] * w
		grass_col += BIOME_GRASS_COLORS[i] * w

	if height < WATER_LEVEL + 0.60:
		density *= clampf((height - (WATER_LEVEL + 0.22)) / 0.38, 0.0, 1.0)
	if height > 8.2:
		density *= clampf((9.6 - height) / 1.4, 0.0, 1.0)

	grass_col.a = 1.0
	return { "density": clampf(density, 0.0, 1.0), "color_srgb": grass_col }


func get_tree_spec(
	biome: int,
	height: float,
	normal_y: float,
	rng: RandomNumberGenerator
) -> Dictionary:
	var none := {
		"kind": -1,
		"scale": Vector3.ONE,
		"foliage_srgb": Color.WHITE,
		"bark_srgb": Color.WHITE,
		"snow_cap": 0.0,
		"trunk_radius": 0.0
	}

	if height < WATER_LEVEL + 0.26 or normal_y < 0.80:
		return none

	var near_shore: bool = (height < WATER_LEVEL + 0.72)
	var roll: float = rng.randf()

	# Palmeiras costeiras em praias/oásis de biomas quentes ou temperados.
	if near_shore and (biome == Biome.DESERT or biome == Biome.SAVANNA or biome == Biome.PLAINS) and roll < 0.26:
		var ps: float = rng.randf_range(0.88, 1.28)
		return {
			"kind": 4,
			"scale": Vector3(ps, ps * rng.randf_range(0.95, 1.18), ps),
			"foliage_srgb": Color(0.24, 0.58, 0.22).lerp(Color(0.38, 0.68, 0.24), rng.randf()),
			"bark_srgb": Color(0.46, 0.34, 0.22),
			"snow_cap": 0.0,
			"trunk_radius": 0.28 * ps
		}

	if height < WATER_LEVEL + 0.42:
		return none

	match biome:
		Biome.PLAINS:
			if roll > 0.095:
				return none
			var s: float = rng.randf_range(0.85, 1.25)
			return {
				"kind": 0,
				"scale": Vector3(s * rng.randf_range(0.95, 1.15), s, s * rng.randf_range(0.95, 1.15)),
				"foliage_srgb": Color(0.24, 0.56, 0.18).lerp(Color(0.36, 0.66, 0.20), rng.randf()),
				"bark_srgb": Color(0.36, 0.24, 0.15),
				"snow_cap": 0.0,
				"trunk_radius": 0.36 * s
			}
		Biome.FOREST:
			if roll > 0.36:
				return none
			var is_birch: bool = rng.randf() < 0.28
			var s: float = rng.randf_range(0.95, 1.48)
			return {
				"kind": 5 if is_birch else 0,
				"scale": Vector3(s * rng.randf_range(0.90, 1.18), s * rng.randf_range(0.95, 1.18), s * rng.randf_range(0.90, 1.18)),
				"foliage_srgb": Color(0.36, 0.68, 0.22).lerp(Color(0.56, 0.72, 0.24), rng.randf()) if is_birch else Color(0.16, 0.44, 0.14).lerp(Color(0.30, 0.58, 0.19), rng.randf()),
				"bark_srgb": Color(0.84, 0.82, 0.76) if is_birch else Color(0.31, 0.21, 0.13),
				"snow_cap": 0.0,
				"trunk_radius": (0.28 if is_birch else 0.38) * s
			}
		Biome.CHERRY_GROVE:
			if roll > 0.30:
				return none
			var s: float = rng.randf_range(0.90, 1.38)
			return {
				"kind": 5,
				"scale": Vector3(s * rng.randf_range(1.02, 1.25), s * rng.randf_range(0.92, 1.12), s * rng.randf_range(1.02, 1.25)),
				"foliage_srgb": Color(0.96, 0.62, 0.74).lerp(Color(1.0, 0.78, 0.85), rng.randf()),
				"bark_srgb": Color(0.34, 0.22, 0.20),
				"snow_cap": 0.0,
				"trunk_radius": 0.30 * s
			}
		Biome.SAVANNA:
			if roll > 0.13:
				return none
			var s: float = rng.randf_range(0.92, 1.34)
			return {
				"kind": 3, # Acacia dedicada
				"scale": Vector3(s, s * rng.randf_range(0.90, 1.14), s),
				"foliage_srgb": Color(0.42, 0.52, 0.18).lerp(Color(0.60, 0.56, 0.20), rng.randf()),
				"bark_srgb": Color(0.38, 0.29, 0.21),
				"snow_cap": 0.0,
				"trunk_radius": 0.34 * s
			}
		Biome.DESERT:
			if roll > 0.085:
				return none
			var s: float = rng.randf_range(0.75, 1.35)
			return {
				"kind": 2,
				"scale": Vector3(s * rng.randf_range(0.88, 1.12), s, s * rng.randf_range(0.88, 1.12)),
				"foliage_srgb": Color(0.24, 0.50, 0.22).lerp(Color(0.34, 0.58, 0.25), rng.randf()),
				"bark_srgb": Color(0.24, 0.50, 0.22),
				"snow_cap": 0.0,
				"trunk_radius": 0.30 * s
			}
		Biome.TAIGA:
			if roll > 0.32:
				return none
			var s: float = rng.randf_range(0.90, 1.52)
			return {
				"kind": 1,
				"scale": Vector3(s * rng.randf_range(0.88, 1.08), s * rng.randf_range(0.95, 1.25), s * rng.randf_range(0.88, 1.08)),
				"foliage_srgb": Color(0.14, 0.34, 0.20).lerp(Color(0.22, 0.42, 0.25), rng.randf()),
				"bark_srgb": Color(0.30, 0.20, 0.14),
				"snow_cap": 0.18 if height > 5.0 else 0.0,
				"trunk_radius": 0.34 * s
			}
		Biome.SNOWY:
			if height > 10.5 or roll > 0.16:
				return none
			var s: float = rng.randf_range(0.85, 1.40)
			return {
				"kind": 1,
				"scale": Vector3(s * rng.randf_range(0.88, 1.06), s * rng.randf_range(0.95, 1.18), s * rng.randf_range(0.88, 1.06)),
				"foliage_srgb": Color(0.16, 0.32, 0.26).lerp(Color(0.24, 0.40, 0.34), rng.randf()),
				"bark_srgb": Color(0.29, 0.21, 0.16),
				"snow_cap": 0.88,
				"trunk_radius": 0.34 * s
			}
		Biome.SWAMP:
			if roll > 0.22:
				return none
			var s: float = rng.randf_range(0.92, 1.38)
			return {
				"kind": 0,
				"scale": Vector3(s * rng.randf_range(1.05, 1.30), s * rng.randf_range(0.86, 1.04), s * rng.randf_range(1.05, 1.30)),
				"foliage_srgb": Color(0.20, 0.34, 0.16).lerp(Color(0.30, 0.42, 0.18), rng.randf()),
				"bark_srgb": Color(0.26, 0.20, 0.15),
				"snow_cap": 0.0,
				"trunk_radius": 0.38 * s
			}

	return none


func find_safe_spawn(origin_x: float = 0.0, origin_z: float = 0.0) -> Vector3:
	var start_h: float = get_height(origin_x, origin_z)
	if start_h >= WATER_LEVEL + 0.65 and get_normal(origin_x, origin_z).y >= 0.85:
		return Vector3(origin_x, start_h, origin_z)

	var angle: float = 0.0
	var radius: float = 4.0
	while radius <= 140.0:
		var px: float = origin_x + cos(angle) * radius
		var pz: float = origin_z + sin(angle) * radius
		var h: float = get_height(px, pz)
		if h >= WATER_LEVEL + 0.65 and get_normal(px, pz).y >= 0.85:
			return Vector3(px, h, pz)
		angle += 0.55
		radius += 1.4

	return Vector3(origin_x, maxf(start_h, WATER_LEVEL + 0.5), origin_z)
