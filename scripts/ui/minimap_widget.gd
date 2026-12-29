class_name MinimapWidget
extends Control

## Minimapa leve 48x48 atualizado apenas quando o jogador anda > 4m,
## exibindo biomas, rios/lagos, estruturas próximas e direção da câmera.

const MAP_RES: int = 48
const WORLD_SPAN: float = 144.0

var _img: Image
var _tex: ImageTexture
var _last_sample_xz := Vector2(999999.0, 999999.0)
var _last_seed: String = ""
var _player_yaw_deg: float = 0.0
var _poi_dots: Array[Vector2] = []
var _cave_dots: Array[Vector2] = []


func _ready() -> void:
	custom_minimum_size = Vector2(98, 98)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_img = Image.create(MAP_RES, MAP_RES, false, Image.FORMAT_RGBA8)
	_tex = ImageTexture.create_from_image(_img)


func refresh_map(world_manager: WorldManager, player_world_pos: Vector3, yaw_deg: float) -> void:
	_player_yaw_deg = yaw_deg
	if world_manager == null or world_manager.get_generator() == null:
		return

	var p_xz := Vector2(player_world_pos.x, player_world_pos.z)
	if p_xz.distance_to(_last_sample_xz) < 4.5 and world_manager.current_seed_text == _last_seed:
		queue_redraw()
		return

	_last_sample_xz = p_xz
	_last_seed = world_manager.current_seed_text
	var gen: WorldGenerator = world_manager.get_generator()
	var step: float = WORLD_SPAN / float(MAP_RES)
	var half: float = WORLD_SPAN * 0.5

	for py in range(MAP_RES):
		var wz: float = p_xz.y - half + (float(py) + 0.5) * step
		for px in range(MAP_RES):
			var wx: float = p_xz.x - half + (float(px) + 0.5) * step
			var rav_f: float = gen.get_ravine_factor(wx, wz)
			var h: float = gen.get_raw_height(wx, wz)
			var col: Color
			if rav_f > 0.14:
				col = Color(0.24, 0.25, 0.29, 0.94)
			elif h < WorldGenerator.WATER_LEVEL:
				col = Color(0.14, 0.48, 0.72, 0.92)
			else:
				var b: int = int(gen.sample_climate(wx, wz)["dominant"])
				if h > 9.2:
					b = WorldGenerator.Biome.SNOWY
				col = WorldGenerator.BIOME_GROUND_COLORS[b]
				col.a = 0.92
			_img.set_pixel(px, py, col)

	_tex.update(_img)

	_poi_dots.clear()
	var pois: Array[Dictionary] = gen.get_pois_near_box(p_xz.x - half, p_xz.x + half, p_xz.y - half, p_xz.y + half)
	for poi in pois:
		var pp: Vector3 = poi["pos"]
		var u: float = (pp.x - (p_xz.x - half)) / WORLD_SPAN
		var v: float = (pp.z - (p_xz.y - half)) / WORLD_SPAN
		if u >= 0.05 and u <= 0.95 and v >= 0.05 and v <= 0.95:
			_poi_dots.append(Vector2(u, v))

	_cave_dots.clear()
	var caves: Array[Dictionary] = gen.get_caves_near_box(p_xz.x - half, p_xz.x + half, p_xz.y - half, p_xz.y + half)
	for cv in caves:
		var cp: Vector3 = cv["pos"]
		var u: float = (cp.x - (p_xz.x - half)) / WORLD_SPAN
		var v: float = (cp.z - (p_xz.y - half)) / WORLD_SPAN
		if u >= 0.05 and u <= 0.95 and v >= 0.05 and v <= 0.95:
			_cave_dots.append(Vector2(u, v))

	queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(0.06, 0.09, 0.12, 0.75)
	frame.set_corner_radius_all(12)
	frame.set_border_width_all(2)
	frame.border_color = Color(1.0, 1.0, 1.0, 0.28)
	draw_style_box(frame, rect)

	if _tex != null:
		draw_texture_rect(_tex, rect.grow(-4.0), false)

	for dot in _poi_dots:
		var dp := Vector2(4.0 + dot.x * (size.x - 8.0), 4.0 + dot.y * (size.y - 8.0))
		draw_circle(dp, 3.6, Color(1.0, 0.84, 0.22))

	for cdot in _cave_dots:
		var cp := Vector2(4.0 + cdot.x * (size.x - 8.0), 4.0 + cdot.y * (size.y - 8.0))
		draw_circle(cp, 3.6, Color(0.32, 0.92, 1.0))

	# Seta do jogador no centro
	var c: Vector2 = size * 0.5
	var heading: float = deg_to_rad(-_player_yaw_deg)
	var fwd := Vector2(sin(heading), -cos(heading))
	var right := Vector2(-fwd.y, fwd.x)
	var pts := PackedVector2Array([c + fwd * 7.0, c - fwd * 5.0 + right * 4.5, c - fwd * 5.0 - right * 4.5])
	draw_colored_polygon(pts, Color(1.0, 1.0, 1.0))
