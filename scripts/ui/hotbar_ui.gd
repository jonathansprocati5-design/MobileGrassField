class_name HotbarUI
extends VBoxContainer

## Barra inferior compacta com resumo de recursos e 5 slots touch de ação/construção.

signal slot_selected(idx: int)

const SLOT_LABELS: Array[String] = ["🪓\nColetar", "🔥\nFogueira", "⛺\nBarraca", "🌉\nPonte", "🍓\nFruta"]

var _res_label: Label
var _buttons: Array[Button] = []
var _active_idx: int = 0
var _normal_style: StyleBoxFlat
var _active_style: StyleBoxFlat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 4)
	alignment = BoxContainer.ALIGNMENT_END

	_normal_style = _make_style(Color(0.08, 0.11, 0.15, 0.68), Color(1.0, 1.0, 1.0, 0.18), 1)
	_active_style = _make_style(Color(0.20, 0.34, 0.22, 0.88), Color(0.72, 0.96, 0.56, 0.92), 2)

	var pill := PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_theme_stylebox_override("panel", _make_style(Color(0.06, 0.09, 0.12, 0.56), Color(1.0, 1.0, 1.0, 0.14), 1))
	add_child(pill)

	_res_label = Label.new()
	_res_label.text = "🪵0  🪨0  🍓0  🌸0  ✨0"
	_res_label.add_theme_font_size_override("font_size", 13)
	_res_label.add_theme_color_override("font_color", Color(0.96, 0.97, 0.98, 0.95))
	pill.add_child(_res_label)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)

	for i in range(SLOT_LABELS.size()):
		var btn := Button.new()
		btn.text = SLOT_LABELS[i]
		btn.custom_minimum_size = Vector2(64, 52)
		btn.add_theme_font_size_override("font_size", 11)
		btn.pressed.connect(func() -> void: _on_slot_pressed(i))
		row.add_child(btn)
		_buttons.append(btn)

	_update_styles()


func get_interactive_controls() -> Array[Control]:
	var out: Array[Control] = []
	for b in _buttons:
		out.append(b)
	return out


func update_inventory(inv: Dictionary) -> void:
	if _res_label == null:
		return
	_res_label.text = "🪵%d  🪨%d  🍓%d  🌸%d  ✨%d" % [
		int(inv.get("wood", 0)),
		int(inv.get("stone", 0)),
		int(inv.get("berry", 0)),
		int(inv.get("flower", 0)),
		int(inv.get("relic", 0)),
	]


func _on_slot_pressed(idx: int) -> void:
	_active_idx = idx
	_update_styles()
	if AudioManager != null:
		AudioManager.play_sfx("ui_click")
	slot_selected.emit(idx)


func _update_styles() -> void:
	for i in range(_buttons.size()):
		var st: StyleBoxFlat = _active_style if i == _active_idx else _normal_style
		_buttons[i].add_theme_stylebox_override("normal", st)
		_buttons[i].add_theme_stylebox_override("hover", st)
		_buttons[i].add_theme_stylebox_override("pressed", _active_style)


func _make_style(bg: Color, border: Color, bw: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	sb.set_border_width_all(bw)
	sb.border_color = border
	return sb
