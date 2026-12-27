class_name MainMenu
extends Node3D

## Tela principal com mundo 3D vivo ao fundo orbitado pela câmera.
## Permite Continuar, criar Novo Mundo (nome + seed + visual), gerenciar Mundos Salvos e abrir Configurações.

@export var preview_world: WorldManager
@export var preview_camera: Camera3D

var _orbit_angle: float = 0.0
var _ui_root: Control
var _home_box: VBoxContainer
var _btn_continue: Button
var _new_world_modal: PanelContainer
var _saved_worlds_modal: PanelContainer
var _worlds_list_box: VBoxContainer
var _settings_menu: SettingsMenu

var _input_name: LineEdit
var _input_seed: LineEdit
var _opt_outfit: OptionButton
var _opt_hat: OptionButton


func _ready() -> void:
	get_tree().paused = false
	var last_worlds: Array[Dictionary] = GameState.list_worlds() if GameState != null else []
	if preview_world != null and not last_worlds.is_empty():
		preview_world.initial_seed = str(last_worlds[0].get("seed_text", "2026"))

	_build_ui(last_worlds)


func _process(delta: float) -> void:
	if preview_camera == null:
		return
	_orbit_angle += delta * 0.10
	var radius: float = 28.0
	var cx: float = cos(_orbit_angle) * radius
	var cz: float = sin(_orbit_angle) * radius
	var base_y: float = preview_world.get_height_at(cx, cz) if preview_world != null else 4.0
	preview_camera.position = Vector3(cx, maxf(base_y + 7.5, 11.5), cz)
	preview_camera.look_at(Vector3(0.0, 2.5, 0.0), Vector3.UP)


func _build_ui(last_worlds: Array[Dictionary]) -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)

	_ui_root = Control.new()
	_ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(_ui_root)

	# Escurecimento suave para leitura nítida sobre o cenário 3D.
	var grad := ColorRect.new()
	grad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grad.color = Color(0.03, 0.07, 0.12, 0.28)
	grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(grad)

	_home_box = VBoxContainer.new()
	_home_box.anchor_left = 0.5
	_home_box.anchor_right = 0.5
	_home_box.anchor_top = 0.5
	_home_box.anchor_bottom = 0.5
	_home_box.offset_left = -190
	_home_box.offset_right = 190
	_home_box.offset_top = -175
	_home_box.offset_bottom = 175
	_home_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_home_box.add_theme_constant_override("separation", 12)
	_ui_root.add_child(_home_box)

	var title := Label.new()
	title.text = "MobileGrassField"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", Color(1.0, 0.97, 0.88))
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.65))
	title.add_theme_constant_override("shadow_offset_y", 2)
	_home_box.add_child(title)

	var sub := Label.new()
	sub.text = "v1.0.0  •  Exploração Infinita • 8 Biomas • Estruturas"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 14)
	sub.add_theme_color_override("font_color", Color(0.84, 0.94, 1.0, 0.92))
	_home_box.add_child(sub)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 10)
	_home_box.add_child(spacer)

	_btn_continue = _make_menu_btn("▶ Continuar", Color(0.20, 0.52, 0.28, 0.92))
	_btn_continue.visible = not last_worlds.is_empty()
	_btn_continue.pressed.connect(func() -> void:
		var worlds: Array[Dictionary] = GameState.list_worlds()
		if not worlds.is_empty():
			GameState.load_world(str(worlds[0]["id"]))
			_enter_game()
	)
	_home_box.add_child(_btn_continue)

	var btn_new := _make_menu_btn("🌍 Novo Mundo", Color(0.14, 0.34, 0.52, 0.90))
	btn_new.pressed.connect(func() -> void:
		_home_box.visible = false
		_new_world_modal.visible = true
		if AudioManager != null: AudioManager.play_sfx("ui_click")
	)
	_home_box.add_child(btn_new)

	var btn_worlds := _make_menu_btn("💾 Mundos Salvos", Color(0.12, 0.17, 0.24, 0.88))
	btn_worlds.pressed.connect(_open_saved_worlds)
	_home_box.add_child(btn_worlds)

	var btn_cfg := _make_menu_btn("⚙ Configurações", Color(0.12, 0.17, 0.24, 0.88))
	btn_cfg.pressed.connect(func() -> void:
		_home_box.visible = false
		_settings_menu.set_open(true)
		if AudioManager != null: AudioManager.play_sfx("ui_click")
	)
	_home_box.add_child(btn_cfg)

	_build_new_world_modal()
	_build_saved_worlds_modal()

	_settings_menu = SettingsMenu.new()
	_settings_menu.standalone_menu_mode = true
	_settings_menu.closed_standalone.connect(func() -> void: _home_box.visible = true)
	_ui_root.add_child(_settings_menu)


func _build_new_world_modal() -> void:
	_new_world_modal = _make_modal_panel(Vector2(440, 340))
	_new_world_modal.visible = false
	_ui_root.add_child(_new_world_modal)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_new_world_modal.add_child(v)

	var h := Label.new()
	h.text = "Criar Novo Mundo"
	h.add_theme_font_size_override("font_size", 22)
	h.add_theme_color_override("font_color", Color(1.0, 0.94, 0.78))
	v.add_child(h)

	_input_name = LineEdit.new()
	_input_name.placeholder_text = "Nome do mundo..."
	_input_name.text = "Aventura"
	_input_name.custom_minimum_size = Vector2(0, 42)
	v.add_child(_input_name)

	var seed_row := HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 8)
	v.add_child(seed_row)
	_input_seed = LineEdit.new()
	_input_seed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_input_seed.placeholder_text = "Seed (vazio = aleatória)"
	_input_seed.custom_minimum_size = Vector2(0, 42)
	seed_row.add_child(_input_seed)
	var dice := Button.new()
	dice.text = "🎲"
	dice.custom_minimum_size = Vector2(48, 42)
	dice.pressed.connect(func() -> void:
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		_input_seed.text = str(rng.randi_range(100000, 999999999))
	)
	seed_row.add_child(dice)

	_opt_outfit = OptionButton.new()
	for p in ExplorerAvatar.OUTFIT_PALETTES:
		_opt_outfit.add_item(str(p["name"]))
	_opt_outfit.selected = int(GameState.settings.get("outfit_color_index", 0)) if GameState != null else 0
	v.add_child(_opt_outfit)

	_opt_hat = OptionButton.new()
	for hn in ExplorerAvatar.HAT_NAMES:
		_opt_hat.add_item(hn)
	_opt_hat.selected = int(GameState.settings.get("hat_style_index", 1)) if GameState != null else 1
	v.add_child(_opt_hat)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	btn_row.add_theme_constant_override("separation", 10)
	v.add_child(btn_row)

	var cancel := Button.new()
	cancel.text = "Cancelar"
	cancel.custom_minimum_size = Vector2(110, 42)
	cancel.pressed.connect(func() -> void:
		_new_world_modal.visible = false
		_home_box.visible = true
	)
	btn_row.add_child(cancel)

	var create := Button.new()
	create.text = "Criar e Jogar"
	create.custom_minimum_size = Vector2(145, 42)
	create.pressed.connect(func() -> void:
		if GameState != null:
			GameState.settings["outfit_color_index"] = _opt_outfit.selected
			GameState.settings["hat_style_index"] = _opt_hat.selected
			GameState.save_settings()
			GameState.create_world(_input_name.text, _input_seed.text)
		_enter_game()
	)
	btn_row.add_child(create)


func _build_saved_worlds_modal() -> void:
	_saved_worlds_modal = _make_modal_panel(Vector2(500, 380))
	_saved_worlds_modal.visible = false
	_ui_root.add_child(_saved_worlds_modal)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_saved_worlds_modal.add_child(v)

	var hdr := HBoxContainer.new()
	v.add_child(hdr)
	var title := Label.new()
	title.text = "Mundos Salvos"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 21)
	hdr.add_child(title)
	var close := Button.new()
	close.text = "✕"
	close.custom_minimum_size = Vector2(44, 38)
	close.pressed.connect(func() -> void:
		_saved_worlds_modal.visible = false
		_home_box.visible = true
	)
	hdr.add_child(close)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	_worlds_list_box = VBoxContainer.new()
	_worlds_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_worlds_list_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_worlds_list_box)


func _open_saved_worlds() -> void:
	_home_box.visible = false
	_saved_worlds_modal.visible = true
	_populate_saved_worlds()
	if AudioManager != null:
		AudioManager.play_sfx("ui_click")


func _populate_saved_worlds() -> void:
	for ch in _worlds_list_box.get_children():
		ch.queue_free()

	var worlds: Array[Dictionary] = GameState.list_worlds() if GameState != null else []
	_btn_continue.visible = not worlds.is_empty()
	if worlds.is_empty():
		var empty := Label.new()
		empty.text = "Nenhum mundo salvo ainda. Crie um novo mundo!"
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_worlds_list_box.add_child(empty)
		return

	for w in worlds:
		var wid: String = str(w["id"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_worlds_list_box.add_child(row)

		var info := Label.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var d_biomes: Array = w.get("discovered_biomes", [])
		info.text = "%s\nSeed: %s • %d/%d biomas" % [
			str(w.get("name", "Mundo")),
			str(w.get("seed_text", "2026")),
			d_biomes.size(),
			WorldGenerator.BIOME_COUNT,
		]
		info.add_theme_font_size_override("font_size", 14)
		row.add_child(info)

		var play := Button.new()
		play.text = "Jogar"
		play.custom_minimum_size = Vector2(76, 40)
		play.pressed.connect(func() -> void:
			GameState.load_world(wid)
			_enter_game()
		)
		row.add_child(play)

		var del := Button.new()
		del.text = "🗑"
		del.custom_minimum_size = Vector2(44, 40)
		del.pressed.connect(func() -> void:
			GameState.delete_world(wid)
			_populate_saved_worlds()
		)
		row.add_child(del)


func _enter_game() -> void:
	if AudioManager != null:
		AudioManager.play_sfx("ui_click")
	get_tree().change_scene_to_file("res://scenes/main_plain.tscn")


func _make_menu_btn(txt: String, bg_col: Color) -> Button:
	var btn := Button.new()
	btn.text = txt
	btn.custom_minimum_size = Vector2(0, 50)
	btn.add_theme_font_size_override("font_size", 19)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.set_corner_radius_all(14)
	sb.set_border_width_all(1)
	sb.border_color = Color(1.0, 1.0, 1.0, 0.24)
	btn.add_theme_stylebox_override("normal", sb)
	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.bg_color = bg_col.lightened(0.12)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_h)
	return btn


func _make_modal_panel(sz: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.offset_left = -sz.x * 0.5
	p.offset_right = sz.x * 0.5
	p.offset_top = -sz.y * 0.5
	p.offset_bottom = sz.y * 0.5
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.11, 0.15, 0.96)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	sb.set_border_width_all(1)
	sb.border_color = Color(1.0, 1.0, 1.0, 0.18)
	p.add_theme_stylebox_override("panel", sb)
	return p
