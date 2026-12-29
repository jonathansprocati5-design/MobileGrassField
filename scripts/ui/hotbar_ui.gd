class_name HotbarUI
extends VBoxContainer

## Barra inferior mobile compacta com resumo de recursos, 6 slots touch principais
## e sub-barra retrátil de construção (Bancada, Fornalha, Tocha, Fogueira, Barraca, Ponte).

signal slot_selected(idx: int)
signal build_kind_selected(kind: String)

const SLOT_LABELS: Array[String] = [
	"✋\nAção",
	"⛏\nEscavar",
	"🎣\nPescar",
	"🔨\nConstruir",
	"🍖\nComer",
	"🎒\nBolsa",
]

const BUILD_OPTIONS: Array[Dictionary] = [
	{ "kind": "workbench", "label": "🛠 Bancada" },
	{ "kind": "furnace", "label": "🔥 Fornalha" },
	{ "kind": "torch", "label": "🏮 Tocha" },
	{ "kind": "campfire", "label": "🔥 Fogueira" },
	{ "kind": "tent", "label": "⛺ Barraca" },
	{ "kind": "bridge", "label": "🌉 Ponte" },
]

var _res_label: Label
var _build_bar: HBoxContainer
var _buttons: Array[Button] = []
var _build_buttons: Array[Button] = []
var _active_idx: int = 0
var _active_build_idx: int = 0
var _normal_style: StyleBoxFlat
var _active_style: StyleBoxFlat
var _sub_normal_style: StyleBoxFlat
var _sub_active_style: StyleBoxFlat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 4)
	alignment = BoxContainer.ALIGNMENT_END

	_normal_style = _make_style(Color(0.08, 0.11, 0.15, 0.70), Color(1.0, 1.0, 1.0, 0.18), 1)
	_active_style = _make_style(Color(0.20, 0.34, 0.22, 0.90), Color(0.72, 0.96, 0.56, 0.92), 2)
	_sub_normal_style = _make_style(Color(0.08, 0.10, 0.14, 0.76), Color(1.0, 1.0, 1.0, 0.16), 1)
	_sub_active_style = _make_style(Color(0.32, 0.24, 0.14, 0.92), Color(1.0, 0.80, 0.42, 0.95), 2)

	# Sub-barra de construção (exibida apenas quando o slot Construir está ativo)
	_build_bar = HBoxContainer.new()
	_build_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_build_bar.add_theme_constant_override("separation", 4)
	_build_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_bar.visible = false
	add_child(_build_bar)

	for bi in range(BUILD_OPTIONS.size()):
		var bopt: Dictionary = BUILD_OPTIONS[bi]
		var bbtn := Button.new()
		bbtn.text = str(bopt["label"])
		bbtn.custom_minimum_size = Vector2(76, 32)
		bbtn.add_theme_font_size_override("font_size", 11)
		bbtn.pressed.connect(func() -> void: _on_build_pressed(bi))
		_build_bar.add_child(bbtn)
		_build_buttons.append(bbtn)

	var pill := PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_theme_stylebox_override("panel", _make_style(Color(0.06, 0.09, 0.12, 0.60), Color(1.0, 1.0, 1.0, 0.14), 1))
	add_child(pill)

	_res_label = Label.new()
	_res_label.text = "🪵0  🪨0  ⬛0  ⛏0  🐟0  💎0"
	_res_label.add_theme_font_size_override("font_size", 12)
	_res_label.add_theme_color_override("font_color", Color(0.96, 0.97, 0.98, 0.95))
	pill.add_child(_res_label)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)

	for i in range(SLOT_LABELS.size()):
		var btn := Button.new()
		btn.text = SLOT_LABELS[i]
		btn.custom_minimum_size = Vector2(58, 50)
		btn.add_theme_font_size_override("font_size", 10)
		btn.pressed.connect(func() -> void: _on_slot_pressed(i))
		row.add_child(btn)
		_buttons.append(btn)

	_update_styles()


func get_interactive_controls() -> Array[Control]:
	var out: Array[Control] = []
	for b in _buttons:
		out.append(b)
	for bb in _build_buttons:
		out.append(bb)
	return out


func update_inventory(inv: Dictionary) -> void:
	if _res_label == null:
		return
	var ores_total: int = int(inv.get("iron_ore", 0)) + int(inv.get("gold_ore", 0)) + int(inv.get("iron_ingot", 0)) + int(inv.get("gold_ingot", 0))
	var fish_total: int = int(inv.get("fish_raw", 0)) + int(inv.get("fish_cooked", 0))
	_res_label.text = "🪵%d  🪨%d  ⬛%d  ⚙%d  🐟%d  💎%d" % [
		int(inv.get("wood", 0)),
		int(inv.get("stone", 0)),
		int(inv.get("coal", 0)),
		ores_total,
		fish_total,
		int(inv.get("crystal", 0)) + int(inv.get("refined_crystal", 0)),
	]


func _on_slot_pressed(idx: int) -> void:
	if AudioManager != null:
		AudioManager.play_sfx("ui_click")
	if idx == 5:
		# Slot 5 (Bolsa) abre a mochila diretamente sem perder o slot equipado
		slot_selected.emit(5)
		return
	_active_idx = idx
	_build_bar.visible = (_active_idx == 3)
	_update_styles()
	slot_selected.emit(idx)


func _on_build_pressed(b_idx: int) -> void:
	_active_build_idx = b_idx
	_update_styles()
	if AudioManager != null:
		AudioManager.play_sfx("ui_click")
	build_kind_selected.emit(str(BUILD_OPTIONS[b_idx]["kind"]))


func _update_styles() -> void:
	for i in range(_buttons.size()):
		var st: StyleBoxFlat = _active_style if i == _active_idx else _normal_style
		_buttons[i].add_theme_stylebox_override("normal", st)
		_buttons[i].add_theme_stylebox_override("hover", st)
		_buttons[i].add_theme_stylebox_override("pressed", _active_style)
	for bi in range(_build_buttons.size()):
		var bst: StyleBoxFlat = _sub_active_style if bi == _active_build_idx else _sub_normal_style
		_build_buttons[bi].add_theme_stylebox_override("normal", bst)
		_build_buttons[bi].add_theme_stylebox_override("hover", bst)
		_build_buttons[bi].add_theme_stylebox_override("pressed", _sub_active_style)


func _make_style(bg: Color, border: Color, bw: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(9)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	sb.set_border_width_all(bw)
	sb.border_color = border
	return sb
