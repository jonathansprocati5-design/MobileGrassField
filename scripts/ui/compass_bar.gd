class_name CompassBar
extends Control

## Bússola horizontal desenhada em _draw() exibindo cardeais, relógio do dia,
## direção do spawn e marcador do POI mais próximo.

var _yaw_rad: float = 0.0
var _time_label: String = "☀ 07:00"
var _markers: Array[Dictionary] = [] # { "angle": float, "color": Color, "tag": String }


func _ready() -> void:
	custom_minimum_size = Vector2(300, 38)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func update_compass(yaw_deg: float, time_str: String, markers: Array[Dictionary]) -> void:
	_yaw_rad = deg_to_rad(yaw_deg)
	_time_label = time_str
	_markers = markers
	queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w < 10.0:
		return

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.06, 0.09, 0.12, 0.56)
	bg.set_corner_radius_all(12)
	bg.border_color = Color(1.0, 1.0, 1.0, 0.16)
	bg.set_border_width_all(1)
	draw_style_box(bg, Rect2(Vector2.ZERO, size))

	var font: Font = ThemeDB.fallback_font
	var center_x: float = w * 0.5
	var fov_span: float = PI * 0.95 # ~170 graus visíveis

	# Nota: em Godot yaw=0 olha para -Z (Norte), yaw=-90° para +X (Leste).
	var cardinals := [
		{ "label": "N", "ang": 0.0, "col": Color(1.0, 0.56, 0.42) },
		{ "label": "L", "ang": PI * 0.5, "col": Color(0.92, 0.95, 0.98) },
		{ "label": "S", "ang": PI, "col": Color(0.92, 0.95, 0.98) },
		{ "label": "O", "ang": -PI * 0.5, "col": Color(0.92, 0.95, 0.98) },
	]
	var heading: float = -_yaw_rad

	for c in cardinals:
		var diff: float = wrapf(float(c["ang"]) - heading, -PI, PI)
		if absf(diff) > fov_span * 0.5:
			continue
		var px: float = center_x + (diff / (fov_span * 0.5)) * (w * 0.44)
		var alpha: float = 1.0 - smoothstep(fov_span * 0.34, fov_span * 0.5, absf(diff))
		var col: Color = c["col"]
		col.a = alpha
		draw_string(font, Vector2(px - 6, 17), str(c["label"]), HORIZONTAL_ALIGNMENT_CENTER, 12, 13, col)

	for m in _markers:
		var diff: float = wrapf(float(m["angle"]) - heading, -PI, PI)
		if absf(diff) > fov_span * 0.5:
			continue
		var px: float = center_x + (diff / (fov_span * 0.5)) * (w * 0.44)
		draw_circle(Vector2(px, 24.0), 4.0, m["color"])

	# Relógio pequeno no centro inferior
	draw_line(Vector2(center_x, 1.0), Vector2(center_x, 7.0), Color(1.0, 0.90, 0.55, 0.9), 2.0)
	draw_string(font, Vector2(center_x - 46, h - 4), _time_label, HORIZONTAL_ALIGNMENT_CENTER, 92, 11, Color(0.96, 0.98, 1.0, 0.92))
