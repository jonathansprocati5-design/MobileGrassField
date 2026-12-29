class_name CraftingModal
extends Control

## Modal da Bancada de Trabalho (crafting de materiais, iscas, tochas e upgrades de ferramentas).

signal closed
signal crafted(item_label: String)

const ITEM_NAMES := {
	"wood": "🪵 Madeira",
	"plank": "🪵 Tábuas",
	"stone": "🪨 Pedra",
	"stone_brick": "🧱 Tijolo",
	"coal": "⬛ Carvão",
	"iron_ore": "⛏ Min. Ferro",
	"iron_ingot": "⚙ Barra Ferro",
	"gold_ore": "✨ Min. Ouro",
	"gold_ingot": "🥇 Barra Ouro",
	"crystal": "💎 Cristal",
	"refined_crystal": "💠 Cristal Lap.",
	"berry": "🍓 Fruta",
	"flower": "🌸 Flor",
	"fish_raw": "🐟 Peixe Cru",
	"fish_cooked": "🍖 Peixe Assado",
	"bait": "🪱 Isca",
	"torch": "🏮 Tocha",
}

const RECIPES: Array[Dictionary] = [
	{
		"id": "plank",
		"title": "🪵 Tábuas Refinadas (×2)",
		"desc": "Base para ferramentas e equipamentos",
		"cost": { "wood": 1 },
		"out_item": "plank",
		"out_qty": 2,
	},
	{
		"id": "torch",
		"title": "🏮 Tochas de Caverna (×3)",
		"desc": "Ilumina cavernas, ravinas e noites escuras",
		"cost": { "wood": 1, "coal": 1 },
		"out_item": "torch",
		"out_qty": 3,
	},
	{
		"id": "bait",
		"title": "🪱 Iscas Especiais (×3)",
		"desc": "Acelera a pesca e aumenta chance de tesouros",
		"cost": { "berry": 1, "flower": 1 },
		"out_item": "bait",
		"out_qty": 3,
	},
	{
		"id": "pickaxe_2",
		"title": "⛏ Picareta de Pedra (Nv.2)",
		"desc": "Aumenta rendimento ao minerar rochas e carvão",
		"cost": { "plank": 2, "stone": 3 },
		"tool_key": "pickaxe_tier",
		"tool_tier": 2,
	},
	{
		"id": "pickaxe_3",
		"title": "⛏ Picareta de Ferro (Nv.3)",
		"desc": "Extrai mais ferro, ouro e cristais nas cavernas",
		"cost": { "plank": 2, "iron_ingot": 3 },
		"tool_key": "pickaxe_tier",
		"tool_tier": 3,
	},
	{
		"id": "pickaxe_4",
		"title": "⛏ Picareta de Ouro & Cristal (Nv.4)",
		"desc": "Ferramenta lendária com bônus máximo de mineração",
		"cost": { "plank": 2, "gold_ingot": 2, "refined_crystal": 1 },
		"tool_key": "pickaxe_tier",
		"tool_tier": 4,
	},
	{
		"id": "shovel_2",
		"title": "🪓 Pá de Ferro (Nv.2)",
		"desc": "Escava mais fundo e revela mais minérios enterrados",
		"cost": { "plank": 2, "iron_ingot": 2 },
		"tool_key": "shovel_tier",
		"tool_tier": 2,
	},
	{
		"id": "rod_2",
		"title": "🎣 Vara de Pesca Reforçada (Nv.2)",
		"desc": "Zona verde maior, pesca dupla e tesouros submersos",
		"cost": { "plank": 2, "iron_ingot": 2, "flower": 1 },
		"tool_key": "rod_tier",
		"tool_tier": 2,
	},
	{
		"id": "ration",
		"title": "🍱 Provisão de Viagem (×2 Peixe Assado)",
		"desc": "Combina peixe e frutas em refeições nutritivas",
		"cost": { "fish_cooked": 1, "berry": 2 },
		"out_item": "fish_cooked",
		"out_qty": 2,
	},
]

var _panel: PanelContainer
var _status_label: Label
var _list_box: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.04, 0.06, 0.62)
	add_child(backdrop)

	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.06
	_panel.anchor_bottom = 0.94
	_panel.offset_left = -300
	_panel.offset_right = 300
	_panel.add_theme_stylebox_override("panel", _make_box(Color(0.11, 0.13, 0.16, 0.97), Color(0.86, 0.68, 0.36, 0.45), 16, 16))
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_panel.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)

	var title := Label.new()
	title.text = "🛠 Bancada de Trabalho"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(1.0, 0.90, 0.64))
	header.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(44, 40)
	close_btn.pressed.connect(_close)
	header.add_child(close_btn)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", Color(0.80, 0.90, 0.84))
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_status_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_list_box)


func open_modal() -> void:
	var vp_w: float = get_viewport().get_visible_rect().size.x
	var half_w: float = minf(310.0, vp_w * 0.46)
	_panel.offset_left = -half_w
	_panel.offset_right = half_w
	_rebuild_list()
	visible = true


func _close() -> void:
	visible = false
	if AudioManager != null:
		AudioManager.play_sfx("ui_click")
	closed.emit()


func _rebuild_list() -> void:
	for ch in _list_box.get_children():
		ch.queue_free()

	var inv: Dictionary = GameState.active_world.get("inventory", {}) if (GameState != null and not GameState.active_world.is_empty()) else {}
	var tools: Dictionary = GameState.active_world.get("tools", {}) if (GameState != null and not GameState.active_world.is_empty()) else {}

	_status_label.text = "⛏ Picareta Nv.%d  •  🪓 Pá Nv.%d  •  🎣 Vara Nv.%d\n🪵Mad:%d  🪵Táb:%d  🪨Ped:%d  ⬛Carv:%d  ⚙Fer:%d  🥇Our:%d  💠Cris:%d" % [
		int(tools.get("pickaxe_tier", 1)),
		int(tools.get("shovel_tier", 1)),
		int(tools.get("rod_tier", 1)),
		int(inv.get("wood", 0)),
		int(inv.get("plank", 0)),
		int(inv.get("stone", 0)),
		int(inv.get("coal", 0)),
		int(inv.get("iron_ingot", 0)),
		int(inv.get("gold_ingot", 0)),
		int(inv.get("refined_crystal", 0)),
	]

	for rec in RECIPES:
		_list_box.add_child(_make_recipe_card(rec, inv, tools))


func _make_recipe_card(rec: Dictionary, inv: Dictionary, tools: Dictionary) -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_box(Color(0.15, 0.18, 0.22, 0.94), Color(1.0, 1.0, 1.0, 0.14), 12, 10))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 2)
	row.add_child(left)

	var title_lbl := Label.new()
	title_lbl.text = str(rec["title"])
	title_lbl.add_theme_font_size_override("font_size", 15)
	title_lbl.add_theme_color_override("font_color", Color(0.98, 0.96, 0.90))
	left.add_child(title_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = str(rec["desc"])
	desc_lbl.add_theme_font_size_override("font_size", 11)
	desc_lbl.add_theme_color_override("font_color", Color(0.74, 0.80, 0.86))
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(desc_lbl)

	var cost: Dictionary = rec["cost"]
	var can_afford: bool = true
	var cost_parts: PackedStringArray = PackedStringArray()
	for k in cost.keys():
		var need: int = int(cost[k])
		var have: int = int(inv.get(k, 0))
		if have < need:
			can_afford = false
		var nm: String = str(ITEM_NAMES.get(k, k))
		cost_parts.append("%s %d/%d" % [nm, have, need])

	var cost_lbl := Label.new()
	cost_lbl.text = "Custo: " + "  •  ".join(cost_parts)
	cost_lbl.add_theme_font_size_override("font_size", 11)
	cost_lbl.add_theme_color_override("font_color", Color(0.62, 0.94, 0.68) if can_afford else Color(0.95, 0.56, 0.50))
	cost_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(cost_lbl)

	var already_owned: bool = false
	if rec.has("tool_key"):
		var cur_t: int = int(tools.get(str(rec["tool_key"]), 1))
		already_owned = cur_t >= int(rec["tool_tier"])

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(96, 46)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.add_theme_font_size_override("font_size", 13)
	if already_owned:
		btn.text = "✓ Equipada"
		btn.disabled = true
	else:
		btn.text = "Criar"
		btn.disabled = not can_afford
		btn.pressed.connect(func() -> void: _craft_recipe(rec))
	row.add_child(btn)
	return card


func _craft_recipe(rec: Dictionary) -> void:
	if GameState == null or GameState.active_world.is_empty():
		return
	var inv: Dictionary = GameState.active_world["inventory"]
	var tools: Dictionary = GameState.active_world["tools"]
	var cost: Dictionary = rec["cost"]
	for k in cost.keys():
		if int(inv.get(k, 0)) < int(cost[k]):
			return

	for k in cost.keys():
		inv[k] = maxi(0, int(inv.get(k, 0)) - int(cost[k]))

	if rec.has("tool_key"):
		var tk: String = str(rec["tool_key"])
		tools[tk] = maxi(int(tools.get(tk, 1)), int(rec["tool_tier"]))
	else:
		var out_k: String = str(rec["out_item"])
		inv[out_k] = int(inv.get(out_k, 0)) + int(rec["out_qty"])

	GameState.save_active_world()
	if AudioManager != null:
		AudioManager.play_sfx("build")
	crafted.emit(str(rec["title"]))
	_rebuild_list()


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
