class_name InventoryModal
extends Control

## Modal de Bolsa / Mochila exibindo todos os materiais coletados, minérios,
## barras refinadas, peixes, ferramentas equipadas e estatísticas de expedição.

signal closed

const ITEM_ORDER: Array[Dictionary] = [
	{ "key": "wood", "label": "🪵 Madeira" },
	{ "key": "plank", "label": "🪵 Tábuas" },
	{ "key": "stone", "label": "🪨 Pedra" },
	{ "key": "stone_brick", "label": "🧱 Tijolos" },
	{ "key": "coal", "label": "⬛ Carvão" },
	{ "key": "iron_ore", "label": "⛏ Min. Ferro" },
	{ "key": "iron_ingot", "label": "⚙ Barra Ferro" },
	{ "key": "gold_ore", "label": "✨ Min. Ouro" },
	{ "key": "gold_ingot", "label": "🥇 Barra Ouro" },
	{ "key": "crystal", "label": "💎 Cristal" },
	{ "key": "refined_crystal", "label": "💠 Cristal Lap." },
	{ "key": "fish_raw", "label": "🐟 Peixe Cru" },
	{ "key": "fish_cooked", "label": "🍖 Peixe Assado" },
	{ "key": "bait", "label": "🪱 Iscas" },
	{ "key": "torch", "label": "🏮 Tochas" },
	{ "key": "berry", "label": "🍓 Frutas" },
	{ "key": "flower", "label": "🌸 Flores" },
	{ "key": "relic", "label": "✨ Relíquias" },
]

var _panel: PanelContainer
var _tools_label: Label
var _grid: GridContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.04, 0.06, 0.60)
	add_child(backdrop)

	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.07
	_panel.anchor_bottom = 0.93
	_panel.offset_left = -300
	_panel.offset_right = 300
	_panel.add_theme_stylebox_override("panel", _make_box(Color(0.09, 0.12, 0.16, 0.97), Color(0.45, 0.78, 0.96, 0.35), 16, 16))
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_panel.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)

	var title := Label.new()
	title.text = "🎒 Mochila do Explorador"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.86, 0.95, 1.0))
	header.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(44, 40)
	close_btn.pressed.connect(_close)
	header.add_child(close_btn)

	_tools_label = Label.new()
	_tools_label.add_theme_font_size_override("font_size", 13)
	_tools_label.add_theme_color_override("font_color", Color(0.98, 0.88, 0.56))
	_tools_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_tools_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(_grid)

	var tip := Label.new()
	tip.text = "Dica: construa ou encontre uma 🛠 Bancada e uma 🔥 Fornalha nas vilas para refinar minérios, assar peixes e evoluir suas ferramentas!"
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_font_size_override("font_size", 11)
	tip.add_theme_color_override("font_color", Color(0.72, 0.82, 0.88))
	vbox.add_child(tip)


func open_modal() -> void:
	var vp_w: float = get_viewport().get_visible_rect().size.x
	var half_w: float = minf(310.0, vp_w * 0.46)
	_panel.offset_left = -half_w
	_panel.offset_right = half_w
	_rebuild_grid()
	visible = true


func _close() -> void:
	visible = false
	if AudioManager != null:
		AudioManager.play_sfx("ui_click")
	closed.emit()


func _rebuild_grid() -> void:
	for ch in _grid.get_children():
		ch.queue_free()

	var w: Dictionary = GameState.active_world if GameState != null else {}
	var inv: Dictionary = w.get("inventory", {})
	var tools: Dictionary = w.get("tools", {})

	var pick_names := ["Básica", "Pedra", "Ferro", "Ouro & Cristal"]
	var p_idx: int = clampi(int(tools.get("pickaxe_tier", 1)) - 1, 0, pick_names.size() - 1)
	var sh_name: String = "Ferro" if int(tools.get("shovel_tier", 1)) >= 2 else "Básica"
	var rod_name: String = "Reforçada" if int(tools.get("rod_tier", 1)) >= 2 else "Simples"

	_tools_label.text = "⛏ Picareta: %s  •  🪓 Pá: %s  •  🎣 Vara: %s\n🐟 Peixes pescados: %d   •   ⛏ Minérios extraídos: %d" % [
		pick_names[p_idx],
		sh_name,
		rod_name,
		int(w.get("fish_caught", 0)),
		int(w.get("ores_mined", 0)),
	]

	for entry in ITEM_ORDER:
		var k: String = str(entry["key"])
		var qty: int = int(inv.get(k, 0))
		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bg: Color = Color(0.14, 0.19, 0.24, 0.94) if qty > 0 else Color(0.10, 0.12, 0.15, 0.65)
		cell.add_theme_stylebox_override("panel", _make_box(bg, Color(1.0, 1.0, 1.0, 0.14 if qty > 0 else 0.06), 10, 8))

		var row := HBoxContainer.new()
		cell.add_child(row)

		var name_l := Label.new()
		name_l.text = str(entry["label"])
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.add_theme_font_size_override("font_size", 13)
		name_l.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0) if qty > 0 else Color(0.55, 0.60, 0.66))
		row.add_child(name_l)

		var qty_l := Label.new()
		qty_l.text = "×%d" % qty
		qty_l.add_theme_font_size_override("font_size", 14)
		qty_l.add_theme_color_override("font_color", Color(0.68, 0.96, 0.62) if qty > 0 else Color(0.45, 0.50, 0.56))
		row.add_child(qty_l)

		_grid.add_child(cell)


func _make_box(bg: Color, border: Color, rad: int, pad: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(rad)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	sb.set_border_width_all(1)
	sb.border_color = border
	return sb
