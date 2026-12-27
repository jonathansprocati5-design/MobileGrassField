class_name WorldGenerator
extends RefCounted

## Gerador procedural determinístico por seed (estilo Minecraft) usando Multi-Noise (FastNoiseLite).
## Controla relevo infinito, rios/lagos, transição suave de 6 biomas, vegetação e árvores.

const CHUNK_SIZE: float = 24.0
const WATER_LEVEL: float = 0.0

enum Biome {
	PLAINS,
	FOREST,
	SAVANNA,
	DESERT,
	TAIGA,
	SNOWY
}

const BIOME_NAMES: Array[String] = [
	"Planície",
	"Floresta",
	"Savana",
	"Deserto",
	"Taiga",
	"Montanhas Nevadas"
]

# Centros climáticos (temperatura, umidade) no espaço [-1, 1] x [-1, 1].
const BIOME_CLIMATE_CENTERS: Array[Vector2] = [
	Vector2(0.05, 0.05),   # PLAINS
	Vector2(-0.05, 0.58),  # FOREST
	Vector2(0.55, -0.08),  # SAVANNA
	Vector2(0.72, -0.62),  # DESERT
	Vector2(-0.52, 0.35),  # TAIGA
	Vector2(-0.78, -0.25), # SNOWY
]

const BIOME_GROUND_COLORS: Array[Color] = [
	Color(0.24, 0.50, 0.18), # PLAINS
	Color(0.15, 0.38, 0.14), # FOREST
	Color(0.49, 0.50, 0.20), # SAVANNA
	Color(0.78, 0.69, 0.44), # DESERT
	Color(0.21, 0.35, 0.24), # TAIGA
	Color(0.86, 0.90, 0.95), # SNOWY
]

const BIOME_GRASS_COLORS: Array[Color] = [
	Color(0.46, 0.78, 0.23), # PLAINS
	Color(0.28, 0.62, 0.20), # FOREST
	Color(0.70, 0.66, 0.24), # SAVANNA
	Color(0.68, 0.64, 0.32), # DESERT
	Color(0.32, 0.52, 0.34), # TAIGA
	Color(0.70, 0.80, 0.82), # SNOWY
]

const BIOME_GRASS_DENSITY: Array[float] = [
	0.92, # PLAINS
	0.82, # FOREST
	0.68, # SAVANNA
	0.06, # DESERT
	0.56, # TAIGA
	0.16, # SNOWY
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
	var temp: float = clampf(_temp_noise.get_noise_2d(x, z) * 1.45, -1.0, 1.0)
	var humid: float = clampf(_humid_noise.get_noise_2d(x, z) * 1.45, -1.0, 1.0)
	var climate_pt := Vector2(temp, humid)

	var weights := PackedFloat32Array()
	weights.resize(6)
	var total_w: float = 0.0
	var dominant: int = Biome.PLAINS
	var best_w: float = -1.0
	const INV_TWO_SIGMA_SQ: float = 1.0 / (2.0 * 0.32 * 0.32)

	for i in range(6):
		var d_sq: float = climate_pt.distance_squared_to(BIOME_CLIMATE_CENTERS[i])
		var w: float = exp(-d_sq * INV_TWO_SIGMA_SQ) + 0.0001
		weights[i] = w
		total_w += w
		if w > best_w:
			best_w = w
			dominant = i

	var inv_total: float = 1.0 / maxf(total_w, 0.0001)
	for i in range(6):
		weights[i] *= inv_total

	return {
		"weights": weights,
		"dominant": dominant,
		"temp": temp,
		"humid": humid
	}


func get_height(x: float, z: float) -> float:
	var cont: float = _continental_noise.get_noise_2d(x, z)
	var detail: float = _detail_noise.get_noise_2d(x, z)
	var climate: Dictionary = sample_climate(x, z)
	var weights: PackedFloat32Array = climate["weights"]

	# Relevo base amplificado por bioma (montanhas nevadas mais altas, planícies mais suaves).
	var plains_h: float = 1.2 + cont * 2.2 + detail * 0.7
	var forest_h: float = 1.8 + cont * 2.8 + detail * 1.1
	var savanna_h: float = 1.4 + cont * 2.0 + detail * 0.65
	var desert_h: float = 1.5 + cont * 1.8 + absf(detail) * 1.9
	var taiga_h: float = 2.4 + cont * 3.8 + detail * 1.35
	var snowy_h: float = 5.4 + maxf(cont + 0.35, 0.0) * 11.0 + absf(detail) * 2.8

	var h: float = (
		plains_h * weights[Biome.PLAINS]
		+ forest_h * weights[Biome.FOREST]
		+ savanna_h * weights[Biome.SAVANNA]
		+ desert_h * weights[Biome.DESERT]
		+ taiga_h * weights[Biome.TAIGA]
		+ snowy_h * weights[Biome.SNOWY]
	)

	# Bacias de lagos infinitos quando o ruído continental cai abaixo de -0.22.
	if cont < -0.22:
		var lake_t: float = clampf((-0.22 - cont) / 0.28, 0.0, 1.0)
		lake_t = lake_t * lake_t * (3.0 - 2.0 * lake_t)
		var basin_y: float = lerpf(0.05, -2.15, lake_t)
		h = lerpf(h, basin_y, lake_t)

	# Rios sinuosos infinitos, protegendo montanhas muito altas (> 8.5m).
	var r_abs: float = absf(_river_noise.get_noise_2d(x, z))
	if r_abs < 0.075 and h < 8.5:
		var rt: float = clampf((0.075 - r_abs) / 0.075, 0.0, 1.0)
		rt = rt * rt * (3.0 - 2.0 * rt)
		var mountain_guard: float = 1.0 - clampf((h - 4.2) / 4.3, 0.0, 1.0)
		var river_bed: float = lerpf(-0.15, -1.65, rt)
		h = lerpf(h, river_bed, rt * mountain_guard)

	return h


func get_normal(x: float, z: float) -> Vector3:
	const EPS: float = 0.55
	var h_l: float = get_height(x - EPS, z)
	var h_r: float = get_height(x + EPS, z)
	var h_d: float = get_height(x, z - EPS)
	var h_u: float = get_height(x, z + EPS)
	return Vector3(h_l - h_r, 2.0 * EPS, h_d - h_u).normalized()


func get_dominant_biome(x: float, z: float) -> int:
	var h: float = get_height(x, z)
	if h > 9.5:
		return Biome.SNOWY
	var climate: Dictionary = sample_climate(x, z)
	return climate["dominant"]


func get_ground_color_srgb(x: float, z: float, height: float, normal_y: float) -> Color:
	var climate: Dictionary = sample_climate(x, z)
	var weights: PackedFloat32Array = climate["weights"]

	var col := Color(0.0, 0.0, 0.0, 1.0)
	for i in range(6):
		col += BIOME_GROUND_COLORS[i] * weights[i]

	# Neve alpina em grandes altitudes.
	if height > 8.8:
		var snow_t: float = clampf((height - 8.8) / 2.2, 0.0, 1.0)
		col = col.lerp(SNOW_COLOR, snow_t)

	# Rocha exposta em encostas íngremes.
	if normal_y < 0.78:
		var rock_t: float = clampf((0.78 - normal_y) / 0.24, 0.0, 1.0)
		col = col.lerp(ROCK_COLOR, rock_t)

	# Margem de areia ao redor de lagos e rios e leito úmido submerso.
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


func get_grass_info(x: float, z: float, height: float, normal_y: float) -> Dictionary:
	if height < WATER_LEVEL + 0.22 or normal_y < 0.78:
		return { "density": 0.0, "color_srgb": BIOME_GRASS_COLORS[Biome.PLAINS] }

	var climate: Dictionary = sample_climate(x, z)
	var weights: PackedFloat32Array = climate["weights"]

	var density: float = 0.0
	var grass_col := Color(0.0, 0.0, 0.0, 1.0)
	for i in range(6):
		var w: float = weights[i]
		density += BIOME_GRASS_DENSITY[i] * w
		grass_col += BIOME_GRASS_COLORS[i] * w

	# Menos grama em areia de margem e em picos nevados.
	if height < WATER_LEVEL + 0.60:
		density *= clampf((height - (WATER_LEVEL + 0.22)) / 0.38, 0.0, 1.0)
	if height > 8.2:
		density *= clampf((9.6 - height) / 1.4, 0.0, 1.0)

	grass_col.a = 1.0
	return { "density": clampf(density, 0.0, 1.0), "color_srgb": grass_col }


func get_tree_spec(
	x: float,
	z: float,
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

	if height < WATER_LEVEL + 0.42 or normal_y < 0.80:
		return none

	var biome: int = get_dominant_biome(x, z)
	var roll: float = rng.randf()

	match biome:
		Biome.PLAINS:
			if roll > 0.09:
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
			if roll > 0.34:
				return none
			var s: float = rng.randf_range(0.95, 1.48)
			return {
				"kind": 0,
				"scale": Vector3(s * rng.randf_range(0.90, 1.20), s * rng.randf_range(0.95, 1.18), s * rng.randf_range(0.90, 1.20)),
				"foliage_srgb": Color(0.16, 0.44, 0.14).lerp(Color(0.30, 0.58, 0.19), rng.randf()),
				"bark_srgb": Color(0.31, 0.21, 0.13),
				"snow_cap": 0.0,
				"trunk_radius": 0.38 * s
			}
		Biome.SAVANNA:
			if roll > 0.12:
				return none
			var s: float = rng.randf_range(0.90, 1.32)
			# Copa larga e achatada remetendo a acácias de savana.
			return {
				"kind": 0,
				"scale": Vector3(s * rng.randf_range(1.28, 1.58), s * rng.randf_range(0.76, 0.94), s * rng.randf_range(1.28, 1.58)),
				"foliage_srgb": Color(0.42, 0.50, 0.18).lerp(Color(0.58, 0.54, 0.20), rng.randf()),
				"bark_srgb": Color(0.38, 0.29, 0.21),
				"snow_cap": 0.0,
				"trunk_radius": 0.38 * s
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

	return none


func find_safe_spawn(origin_x: float = 0.0, origin_z: float = 0.0) -> Vector3:
	# Busca em espiral até 140m um ponto seco e suave para iniciar a exploração.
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
