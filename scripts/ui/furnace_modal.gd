class_name FurnaceModal
extends Control

## Modal da Fornalha para fundição de minérios, lapidação de cristais,
## produção de carvão vegetal, tijolos e preparo de peixe assado.

signal closed
signal smelted(item_label: String)

const RECIPES: Array[Dictionary] = [
	{
		"id": "charcoal",
		"title": "⬛ Carvão Vegetal (×2)",
		"desc": "Carboniza madeira para servir de combustível",
		"in_item": "wood",
		"in_qty": 2,
		"in_label": "🪵 Madeira",
		"fuel_mode": "none",
		"out_item": "coal",
		"out_qty": 2,
	},
	{
		"id": "fish_cooked",
		"title": "🍖 Peixe Assado (×1)",
		"desc": "Restaura 100% da energia ao comer",
		"in_item": "fish_raw",
		"in_qty": 1,
		"in_label": "🐟 Peixe Cru",
		"fuel_mode": "any",
		"out_item": "fish_cooked",
		"out_qty": 1,
	},
	{
		"id": "stone_brick",
		"title": "🧱 Tijolos de Pedra (×2)",
		"desc": "Refina pedra bruta em blocos resistentes",
		"in_item": "stone",
		"in_qty": 2,
		"in_label": "🪨 Pedra",
		"fuel_mode": "any",
		"out_item": "stone_brick",
		"out_qty": 2,
	},
	{
		"id": "iron_ingot",
		"title": "⚙ Barra de Ferro (×1)",
		"desc": "Usada na Bancada para Picareta, Pá e Vara de Ferro",
		"in_item": "iron_ore",
		"in_qty": 2,
		"in_label": "⛏ Min. Ferro",
		"fuel_mode": "any",
		"out_item": "iron_ingot",
		"out_qty": 1,
	},
	{
		"id": "gold_ingot",
		"title": "🥇 Barra de Ouro (×1)",
		"desc": "Metal precioso para ferramentas avançadas",
		"in_item": "gold_ore",
		"in_qty": 2,
		"in_label": "✨ Min. Ouro",
		"fuel_mode": "any",
		"out_item": "gold_ingot",
		"out_qty": 1,
	},
	{
		"id": "refined_crystal",
		"title": "💠 Cristal Lapidado (×1)",
		"desc": "Refina cristais de caverna em gemas puras",
		"in_item": "crystal",
		"in_qty": 2,
		"in_label": "💎 Cristal",
		"fuel_mode": "coal_only",
		"out_item": "refined_crystal",
		"out_qty": 1,
	},
]

const SMELT_DURATION: float = 1.25

var _panel: PanelContainer
var _fuel_label: Label
var _progress_box: VBoxContainer
var _progress_label: Label
var _progress_bar: ProgressBar
var _list_box: VBoxContainer

var _smelting: bool = false
var _smelt_timer: float = 0.0
var _active_recipe: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.03, 0.02, 0.02, 0.64)
	add_child(backdrop)

	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.06
	_panel.anchor_bottom = 0.94
	_panel.offset_left = -300
	_panel.offset_right = 300
	_panel.add_theme_stylebox_override("panel", _make_box(Color(0.14, 0.11, 0.10, 0.97), Color(0.98, 0.52, 0.22, 0.55), 16, 16))
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_panel.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)

	var title := Label.new()
	title.text = "🔥 Fornalha de Refinamento"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(1.0, 0.78, 0.44))
	header.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(44, 40)
	close_btn.pressed.connect(_close)
	header.add_child(close_btn)

	_fuel_label = Label.new()
	_fuel_label.add_theme_font_size_override("font_size", 12)
	_fuel_label.add_theme_color_override("font_color", Color(0.96, 0.84, 0.72))
	_fuel_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_fuel_label)

	_progress_box = VBoxContainer.new()
	_progress_box.visible = false
	_progress_box.add_theme_constant_override("separation", 4)
	vbox.add_child(_progress_box)

	_progress_label = Label.new()
	_progress_label.add_theme_font_size_override("font_size", 13)
	_progress_label.add_theme_color_override("font_color", Color(1.0, 0.76, 0.34))
	_progress_box.add_child(_progress_label)

	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	_progress_bar.custom_minimum_size = Vector2(0, 16)
	_progress_bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.98, 0.48, 0.14, 0.96)
	fill.set_corner_radius_all(6)
	_progress_bar.add_theme_stylebox_override("fill", fill)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.22, 0.16, 0.14, 0.90)
	bg.set_corner_radius_all(6)
	_progress_bar.add_theme_stylebox_override("background", bg)
	_progress_box.add_child(_progress_bar)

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
	if _smelting:
		_finish_active_smelt()
	visible = false
	if AudioManager != null:
		AudioManager.play_sfx("ui_click")
	closed.emit()


func _process(delta: float) -> void:
	if not _smelting:
		return
	_smelt_timer += delta
	_progress_bar.value = clampf((_smelt_timer / SMELT_DURATION) * 100.0, 0.0, 100.0)
	if _smelt_timer >= SMELT_DURATION:
		_finish_active_smelt()


func _rebuild_list() -> void:
	for ch in _list_box.get_children():
		ch.queue_free()

	var inv: Dictionary = GameState.active_world.get("inventory", {}) if (GameState != null and not GameState.active_world.is_empty()) else {}
	var coal_c: int = int(inv.get("coal", 0))
	var wood_c: int = int(inv.get("wood", 0))
	_fuel_label.text = "Combustível disponível: ⬛ Carvão (%d) ou 🪵 Madeira (%d)   •   ⚙ Barras Ferro:%d  🥇Ouro:%d  💠Cristais:%d  🍖Assados:%d" % [
		coal_c,
		wood_c,
		int(inv.get("iron_ingot", 0)),
		int(inv.get("gold_ingot", 0)),
		int(inv.get("refined_crystal", 0)),
		int(inv.get("fish_cooked", 0)),
	]

	for rec in RECIPES:
		_list_box.add_child(_make_recipe_card(rec, inv))


func _can_afford_recipe(rec: Dictionary, inv: Dictionary) -> bool:
	var in_k: String = str(rec["in_item"])
	var in_q: int = int(rec["in_qty"])
	var have_in: int = int(inv.get(in_k, 0))
	if have_in < in_q:
		return false

	var fmode: String = str(rec["fuel_mode"])
	if fmode == "none":
		return true
	if fmode == "coal_only":
		return int(inv.get("coal", 0)) >= 1
	# "any": prefere carvão, ou 1 madeira se não for o mesmo item que falta
	if int(inv.get("coal", 0)) >= 1:
		return true
	var wood_avail: int = int(inv.get("wood", 0)) - (in_q if in_k == "wood" else 0)
	return wood_avail >= 1


func _make_recipe_card(rec: Dictionary, inv: Dictionary) -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_box(Color(0.20, 0.15, 0.14, 0.94), Color(1.0, 0.68, 0.36, 0.20), 12, 10))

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
	title_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.84))
	left.add_child(title_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = str(rec["desc"])
	desc_lbl.add_theme_font_size_override("font_size", 11)
	desc_lbl.add_theme_color_override("font_color", Color(0.84, 0.74, 0.68))
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(desc_lbl)

	var in_k: String = str(rec["in_item"])
	var in_q: int = int(rec["in_qty"])
	var have_in: int = int(inv.get(in_k, 0))
	var fmode: String = str(rec["fuel_mode"])
	var fuel_txt: String = "Sem combustível extra"
	if fmode == "coal_only":
		fuel_txt = "+ 1 ⬛ Carvão"
	elif fmode == "any":
		fuel_txt = "+ 1 Combustível (⬛/🪵)"

	var ok: bool = _can_afford_recipe(rec, inv)
	var cost_lbl := Label.new()
	cost_lbl.text = "%s %d/%d  •  %s" % [str(rec["in_label"]), have_in, in_q, fuel_txt]
	cost_lbl.add_theme_font_size_override("font_size", 11)
	cost_lbl.add_theme_color_override("font_color", Color(0.98, 0.82, 0.44) if ok else Color(0.94, 0.50, 0.46))
	left.add_child(cost_lbl)

	var btn := Button.new()
	btn.text = "🔥 Fundir"
	btn.custom_minimum_size = Vector2(96, 46)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.add_theme_font_size_override("font_size", 13)
	btn.disabled = (not ok) or _smelting
	btn.pressed.connect(func() -> void: _start_smelt(rec))
	row.add_child(btn)
	return card


func _start_smelt(rec: Dictionary) -> void:
	if _smelting or GameState == null or GameState.active_world.is_empty():
		return
	var inv: Dictionary = GameState.active_world["inventory"]
	if not _can_afford_recipe(rec, inv):
		return

	var in_k: String = str(rec["in_item"])
	var in_q: int = int(rec["in_qty"])
	inv[in_k] = maxi(0, int(inv.get(in_k, 0)) - in_q)

	var fmode: String = str(rec["fuel_mode"])
	if fmode == "coal_only":
		inv["coal"] = maxi(0, int(inv.get("coal", 0)) - 1)
	elif fmode == "any":
		if int(inv.get("coal", 0)) >= 1:
			inv["coal"] = int(inv["coal"]) - 1
		else:
			inv["wood"] = maxi(0, int(inv.get("wood", 0)) - 1)

	_active_recipe = rec
	_smelting = true
	_smelt_timer = 0.0
	_progress_label.text = "🔥 Refinando: %s..." % str(rec["title"])
	_progress_bar.value = 0.0
	_progress_box.visible = true
	if AudioManager != null:
		AudioManager.play_sfx("ui_click")
	_rebuild_list()


func _finish_active_smelt() -> void:
	_smelting = false
	_progress_box.visible = false
	if _active_recipe.is_empty() or GameState == null or GameState.active_world.is_empty():
		return
	var inv: Dictionary = GameState.active_world["inventory"]
	var out_k: String = str(_active_recipe["out_item"])
	var out_q: int = int(_active_recipe["out_qty"])
	inv[out_k] = int(inv.get(out_k, 0)) + out_q
	GameState.save_active_world()

	var title_txt: String = str(_active_recipe["title"])
	_active_recipe = {}
	if AudioManager != null:
		AudioManager.play_sfx("smelt")
	smelted.emit(title_txt)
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
