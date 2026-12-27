class_name SettingsMenu
extends Control

## Menu de configurações touch-friendly para mobile.
## Permite ajustar em tempo real:
## 1) Mundo & Seed (estilo Minecraft) e alcance infinito de chunks
## 2) Renderização real do jogo (escala 3D, limite de FPS, MSAA, sombras, densidade/alcance da grama)
## 3) Simulação de física de movimentação da grama e árvores
## 4) Raios de sol interativos

@export var world_manager: WorldManager
@export var sun_rays: SunRaysController
@export var sun_light: DirectionalLight3D
@export var joystick: FloatingJoystick
@export var look_area: TouchLookArea

const RAY_COLOR_PRESETS: Array[Color] = [
	Color(1.0, 0.85, 0.52), # Dourado
	Color(1.0, 0.72, 0.36), # Solar Quente
	Color(1.0, 0.96, 0.86), # Neutro
	Color(1.0, 0.56, 0.34), # Pôr do Sol
]

var _toggle_button: Button
var _fps_badge: Label
var _backdrop: ColorRect
var _panel: PanelContainer
var _is_open: bool = false
var _fps_timer: float = 0.0

# Estado atual das configurações gráficas/física/raios
var _chunk_radius: int = 3
var _render_scale: float = 1.0
var _max_fps_index: int = 1 # 0=30, 1=60, 2=Ilimitado
var _msaa_index: int = 0    # 0=Off, 1=2x, 2=4x
var _shadows_enabled: bool = true
var _grass_density: float = 1.0
var _grass_distance: float = 46.0

var _grass_physics_mode: int = 2     # 0=Estática, 1=Leve, 2=Completa
var _grass_physics_hz_index: int = 0 # 0=Fluida, 1=60Hz, 2=30Hz, 3=15Hz
var _wind_strength: float = 0.22
var _wind_speed: float = 1.9
var _interaction_strength: float = 0.80

var _rays_enabled: bool = true
var _rays_intensity: float = 0.55
var _rays_length: float = 0.72
var _rays_spread: float = 0.78
var _rays_density: float = 1.0
var _rays_color_index: int = 0

# Controles para sincronizar estado
var _ctrl_seed_input: LineEdit
var _ctrl_chunk_radius: HSlider
var _ctrl_render_scale: HSlider
var _ctrl_max_fps: OptionButton
var _ctrl_msaa: OptionButton
var _ctrl_shadows: CheckButton
var _ctrl_grass_density: HSlider
var _ctrl_grass_distance: HSlider

var _ctrl_phys_mode: OptionButton
var _ctrl_phys_hz: OptionButton
var _ctrl_wind_strength: HSlider
var _ctrl_wind_speed: HSlider
var _ctrl_interaction: HSlider

var _ctrl_rays_enabled: CheckButton
var _ctrl_rays_intensity: HSlider
var _ctrl_rays_length: HSlider
var _ctrl_rays_spread: HSlider
var _ctrl_rays_density: HSlider
var _ctrl_rays_color: OptionButton


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	if world_manager != null:
		_chunk_radius = world_manager.chunk_render_radius
		_grass_distance = world_manager.max_grass_distance

	_build_hud_overlay()
	_build_settings_panel()
	_apply_all_settings()

	if world_manager != null:
		world_manager.world_regenerated.connect(_on_world_regenerated)
		if _ctrl_seed_input != null:
			_ctrl_seed_input.text = world_manager.current_seed_text

	if look_area != null:
		look_area.add_blocked_control(_toggle_button)


func _on_world_regenerated(seed_text: String, _seed_int: int, _spawn_pos: Vector3) -> void:
	if _ctrl_seed_input != null:
		_ctrl_seed_input.text = seed_text
	_update_hud_badge()


func _process(delta: float) -> void:
	_fps_timer += delta
	if _fps_timer >= 0.35:
		_fps_timer = 0.0
		_update_hud_badge()


func _update_hud_badge() -> void:
	var fps: int = Engine.get_frames_per_second()
	var scale_pct: int = int(round(_render_scale * 100.0))

	if world_manager != null:
		var focus_pos: Vector3 = world_manager.explorer_node.global_position if world_manager.explorer_node != null else Vector3.ZERO
		var biome_name: String = world_manager.get_biome_name_at(focus_pos.x, focus_pos.z)
		_fps_badge.text = "%d FPS  •  3D %d%%  •  Chunks %d/%d\n%s  •  X:%d Z:%d  •  Seed: %s" % [
			fps,
			scale_pct,
			world_manager.visible_chunk_count,
			world_manager.loaded_chunk_count,
			biome_name,
			int(round(focus_pos.x)),
			int(round(focus_pos.z)),
			world_manager.current_seed_text
		]
	else:
		_fps_badge.text = "%d FPS  •  3D %d%%" % [fps, scale_pct]


func _build_hud_overlay() -> void:
	var fps_box := PanelContainer.new()
	fps_box.position = Vector2(18, 16)
	fps_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fps_box.add_theme_stylebox_override("panel", _make_box_style(Color(0.08, 0.11, 0.14, 0.56), 10, 12, 7))
	add_child(fps_box)

	_fps_badge = Label.new()
	_fps_badge.text = "60 FPS  •  3D 100%  •  Chunks 0/0\nPlanície  •  X:0 Z:0  •  Seed: 2026"
	_fps_badge.add_theme_font_size_override("font_size", 14)
	_fps_badge.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0, 0.94))
	fps_box.add_child(_fps_badge)

	_toggle_button = Button.new()
	_toggle_button.text = "⚙ Config"
	_toggle_button.anchor_left = 1.0
	_toggle_button.anchor_right = 1.0
	_toggle_button.anchor_top = 0.0
	_toggle_button.anchor_bottom = 0.0
	_toggle_button.offset_left = -146
	_toggle_button.offset_right = -18
	_toggle_button.offset_top = 16
	_toggle_button.offset_bottom = 62
	_toggle_button.add_theme_font_size_override("font_size", 18)
	_toggle_button.add_theme_stylebox_override("normal", _make_box_style(Color(0.10, 0.14, 0.18, 0.72), 12, 12, 8))
	_toggle_button.add_theme_stylebox_override("hover", _make_box_style(Color(0.16, 0.22, 0.28, 0.85), 12, 12, 8))
	_toggle_button.add_theme_stylebox_override("pressed", _make_box_style(Color(0.22, 0.34, 0.24, 0.92), 12, 12, 8))
	_toggle_button.pressed.connect(_on_toggle_pressed)
	add_child(_toggle_button)


func _build_settings_panel() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.02, 0.04, 0.06, 0.45)
	_backdrop.visible = false
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.05
	_panel.anchor_bottom = 0.95
	_panel.offset_left = -320
	_panel.offset_right = 320
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.09, 0.12, 0.15, 0.95), 16, 20, 16))
	add_child(_panel)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 10)
	_panel.add_child(root_vbox)

	var header := HBoxContainer.new()
	root_vbox.add_child(header)

	var title := Label.new()
	title.text = "Configurações do Jogo"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(1.0, 0.96, 0.86))
	header.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "✕ Fechar"
	close_btn.custom_minimum_size = Vector2(105, 40)
	close_btn.add_theme_font_size_override("font_size", 16)
	close_btn.pressed.connect(func() -> void: _set_open(false))
	header.add_child(close_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(scroll)

	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	scroll.add_child(content)

	# --- SEÇÃO 1: MUNDO & SEED (MINECRAFT) ---
	_add_section_header(content, "1. Mundo & Seed (Estilo Minecraft)")

	var seed_row := HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 8)
	content.add_child(seed_row)

	_ctrl_seed_input = LineEdit.new()
	_ctrl_seed_input.placeholder_text = "Digite número ou texto..."
	_ctrl_seed_input.text = world_manager.current_seed_text if world_manager != null else "2026"
	_ctrl_seed_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ctrl_seed_input.custom_minimum_size = Vector2(0, 42)
	_ctrl_seed_input.add_theme_font_size_override("font_size", 16)
	_ctrl_seed_input.text_submitted.connect(func(_new_text: String) -> void: _on_generate_seed_pressed())
	seed_row.add_child(_ctrl_seed_input)

	var gen_btn := Button.new()
	gen_btn.text = "Gerar"
	gen_btn.custom_minimum_size = Vector2(92, 42)
	gen_btn.add_theme_font_size_override("font_size", 16)
	gen_btn.pressed.connect(_on_generate_seed_pressed)
	seed_row.add_child(gen_btn)

	var rand_btn := Button.new()
	rand_btn.text = "🎲 Aleatória"
	rand_btn.custom_minimum_size = Vector2(126, 42)
	rand_btn.add_theme_font_size_override("font_size", 16)
	rand_btn.pressed.connect(_on_random_seed_pressed)
	seed_row.add_child(rand_btn)

	_ctrl_chunk_radius = _add_slider_row(
		content, "Alcance de Chunks (Mundo)", 2.0, 5.0, 1.0, float(_chunk_radius),
		func(v: float) -> String: return "%d chunks" % int(round(v)),
		func(v: float) -> void:
			_chunk_radius = int(round(v))
			_apply_render_settings()
	)

	# --- SEÇÃO 2: RENDERIZAÇÃO REAL DO JOGO ---
	_add_section_header(content, "2. Renderização Real do Jogo")

	_ctrl_render_scale = _add_slider_row(
		content, "Escala de Resolução 3D", 0.50, 1.25, 0.05, _render_scale,
		func(v: float) -> String: return "%d%%" % int(round(v * 100.0)),
		func(v: float) -> void:
			_render_scale = v
			_apply_render_settings()
	)

	_ctrl_max_fps = _add_option_row(
		content, "Taxa Alvo (FPS Real)", ["30 FPS", "60 FPS", "Ilimitado"], _max_fps_index,
		func(idx: int) -> void:
			_max_fps_index = idx
			_apply_render_settings()
	)

	_ctrl_msaa = _add_option_row(
		content, "Suavização (MSAA 3D)", ["Desligado", "2x (Leve)", "4x (Alto)"], _msaa_index,
		func(idx: int) -> void:
			_msaa_index = idx
			_apply_render_settings()
	)

	_ctrl_shadows = _add_toggle_row(
		content, "Sombras do Sol", _shadows_enabled,
		func(on: bool) -> void:
			_shadows_enabled = on
			_apply_render_settings()
	)

	_ctrl_grass_density = _add_slider_row(
		content, "Densidade de Grama", 0.25, 1.00, 0.05, _grass_density,
		func(v: float) -> String: return "%d%%" % int(round(v * 100.0)),
		func(v: float) -> void:
			_grass_density = v
			_apply_render_settings()
	)

	_ctrl_grass_distance = _add_slider_row(
		content, "Distância de Render da Grama", 22.0, 75.0, 2.0, _grass_distance,
		func(v: float) -> String: return "%dm" % int(round(v)),
		func(v: float) -> void:
			_grass_distance = v
			_apply_render_settings()
	)

	# --- SEÇÃO 3: FÍSICA DE MOVIMENTAÇÃO DA GRAMA ---
	_add_section_header(content, "3. Simulação de Física da Grama e Árvores")

	_ctrl_phys_mode = _add_option_row(
		content, "Modo da Física", ["Desligada (Estática)", "Leve (Apenas Vento)", "Completa (Vento + Interação)"], _grass_physics_mode,
		func(idx: int) -> void:
			_grass_physics_mode = idx
			_apply_grass_physics()
	)

	_ctrl_phys_hz = _add_option_row(
		content, "Taxa de Atualização da Física", ["Fluida (FPS Real)", "60 Hz", "30 Hz", "15 Hz (Econômico)"], _grass_physics_hz_index,
		func(idx: int) -> void:
			_grass_physics_hz_index = idx
			_apply_grass_physics()
	)

	_ctrl_wind_strength = _add_slider_row(
		content, "Força do Vento", 0.0, 0.60, 0.02, _wind_strength,
		func(v: float) -> String: return "%.2f" % v,
		func(v: float) -> void:
			_wind_strength = v
			_apply_grass_physics()
	)

	_ctrl_wind_speed = _add_slider_row(
		content, "Velocidade do Vento", 0.0, 4.5, 0.1, _wind_speed,
		func(v: float) -> String: return "%.1fx" % v,
		func(v: float) -> void:
			_wind_speed = v
			_apply_grass_physics()
	)

	_ctrl_interaction = _add_slider_row(
		content, "Interação ao Caminhar", 0.0, 1.8, 0.05, _interaction_strength,
		func(v: float) -> String: return "%d%%" % int(round(v * 100.0)),
		func(v: float) -> void:
			_interaction_strength = v
			_apply_grass_physics()
	)

	# --- SEÇÃO 4: RAIOS DE SOL ---
	_add_section_header(content, "4. Raios de Sol (Cenário)")

	_ctrl_rays_enabled = _add_toggle_row(
		content, "Ativar Raios de Sol", _rays_enabled,
		func(on: bool) -> void:
			_rays_enabled = on
			_apply_sun_rays()
	)

	_ctrl_rays_intensity = _add_slider_row(
		content, "Intensidade dos Raios", 0.0, 2.0, 0.05, _rays_intensity,
		func(v: float) -> String: return "%d%%" % int(round(v * 100.0)),
		func(v: float) -> void:
			_rays_intensity = v
			_apply_sun_rays()
	)

	_ctrl_rays_length = _add_slider_row(
		content, "Comprimento dos Feixes", 0.25, 1.50, 0.05, _rays_length,
		func(v: float) -> String: return "%.2f" % v,
		func(v: float) -> void:
			_rays_length = v
			_apply_sun_rays()
	)

	_ctrl_rays_spread = _add_slider_row(
		content, "Abertura / Alcance", 0.30, 1.50, 0.05, _rays_spread,
		func(v: float) -> String: return "%.2f" % v,
		func(v: float) -> void:
			_rays_spread = v
			_apply_sun_rays()
	)

	_ctrl_rays_density = _add_slider_row(
		content, "Densidade das Faixas", 0.40, 2.20, 0.10, _rays_density,
		func(v: float) -> String: return "%.1f" % v,
		func(v: float) -> void:
			_rays_density = v
			_apply_sun_rays()
	)

	_ctrl_rays_color = _add_option_row(
		content, "Tonalidade dos Raios", ["Dourado", "Solar Quente", "Neutro", "Pôr do Sol"], _rays_color_index,
		func(idx: int) -> void:
			_rays_color_index = idx
			_apply_sun_rays()
	)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	root_vbox.add_child(footer)

	var reset_btn := Button.new()
	reset_btn.text = "Restaurar Padrões"
	reset_btn.custom_minimum_size = Vector2(180, 42)
	reset_btn.add_theme_font_size_override("font_size", 16)
	reset_btn.pressed.connect(_reset_defaults)
	footer.add_child(reset_btn)


func _on_generate_seed_pressed() -> void:
	if world_manager == null:
		return
	var raw: String = _ctrl_seed_input.text.strip_edges()
	world_manager.set_seed_and_rebuild(raw)
	_set_open(false)


func _on_random_seed_pressed() -> void:
	if world_manager == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var rand_seed_str: String = str(rng.randi_range(100000, 999999999))
	_ctrl_seed_input.text = rand_seed_str
	world_manager.set_seed_and_rebuild(rand_seed_str)
	_set_open(false)


func _on_toggle_pressed() -> void:
	_set_open(not _is_open)


func _set_open(open_state: bool) -> void:
	_is_open = open_state
	_backdrop.visible = _is_open
	_panel.visible = _is_open
	_toggle_button.visible = not _is_open

	if _is_open and _ctrl_seed_input != null and world_manager != null:
		_ctrl_seed_input.text = world_manager.current_seed_text

	if joystick != null:
		joystick.set_input_enabled(not _is_open)
	if look_area != null:
		look_area.set_input_enabled(not _is_open)


func _apply_all_settings() -> void:
	_apply_render_settings()
	_apply_grass_physics()
	_apply_sun_rays()


func _apply_render_settings() -> void:
	var vp: Viewport = get_viewport()
	if vp != null:
		vp.scaling_3d_scale = _render_scale
		match _msaa_index:
			0:
				vp.msaa_3d = Viewport.MSAA_DISABLED
			1:
				vp.msaa_3d = Viewport.MSAA_2X
			_:
				vp.msaa_3d = Viewport.MSAA_4X

	match _max_fps_index:
		0:
			Engine.max_fps = 30
		1:
			Engine.max_fps = 60
		_:
			Engine.max_fps = 0

	if sun_light != null:
		sun_light.shadow_enabled = _shadows_enabled

	if world_manager != null:
		world_manager.set_chunk_render_radius(_chunk_radius)
		world_manager.set_grass_density_scale(_grass_density)
		world_manager.set_grass_render_distance(_grass_distance)


func _apply_grass_physics() -> void:
	if world_manager == null:
		return

	var hz: float = 0.0
	match _grass_physics_hz_index:
		1:
			hz = 60.0
		2:
			hz = 30.0
		3:
			hz = 15.0
		_:
			hz = 0.0

	world_manager.apply_physics_settings(
		_grass_physics_mode,
		hz,
		_wind_strength,
		_wind_speed,
		_interaction_strength
	)


func _apply_sun_rays() -> void:
	if sun_rays == null:
		return

	var chosen_color: Color = RAY_COLOR_PRESETS[clampi(_rays_color_index, 0, RAY_COLOR_PRESETS.size() - 1)]
	sun_rays.apply_ray_settings(
		_rays_enabled,
		_rays_intensity,
		_rays_length,
		_rays_spread,
		_rays_density,
		chosen_color
	)


func _reset_defaults() -> void:
	_chunk_radius = 3
	_render_scale = 1.0
	_max_fps_index = 1
	_msaa_index = 0
	_shadows_enabled = true
	_grass_density = 1.0
	_grass_distance = 46.0

	_grass_physics_mode = 2
	_grass_physics_hz_index = 0
	_wind_strength = 0.22
	_wind_speed = 1.9
	_interaction_strength = 0.80

	_rays_enabled = true
	_rays_intensity = 0.55
	_rays_length = 0.72
	_rays_spread = 0.78
	_rays_density = 1.0
	_rays_color_index = 0

	_ctrl_chunk_radius.value = float(_chunk_radius)
	_ctrl_render_scale.value = _render_scale
	_ctrl_max_fps.selected = _max_fps_index
	_ctrl_msaa.selected = _msaa_index
	_ctrl_shadows.button_pressed = _shadows_enabled
	_ctrl_grass_density.value = _grass_density
	_ctrl_grass_distance.value = _grass_distance

	_ctrl_phys_mode.selected = _grass_physics_mode
	_ctrl_phys_hz.selected = _grass_physics_hz_index
	_ctrl_wind_strength.value = _wind_strength
	_ctrl_wind_speed.value = _wind_speed
	_ctrl_interaction.value = _interaction_strength

	_ctrl_rays_enabled.button_pressed = _rays_enabled
	_ctrl_rays_intensity.value = _rays_intensity
	_ctrl_rays_length.value = _rays_length
	_ctrl_rays_spread.value = _rays_spread
	_ctrl_rays_density.value = _rays_density
	_ctrl_rays_color.selected = _rays_color_index

	_apply_all_settings()


func _add_section_header(parent: VBoxContainer, text_str: String) -> void:
	var sep := HSeparator.new()
	parent.add_child(sep)

	var lbl := Label.new()
	lbl.text = text_str
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", Color(0.65, 0.90, 0.52))
	parent.add_child(lbl)


func _add_slider_row(
	parent: VBoxContainer,
	label_text: String,
	min_v: float,
	max_v: float,
	step_v: float,
	initial_v: float,
	formatter: Callable,
	on_changed: Callable
) -> HSlider:
	var wrapper := VBoxContainer.new()
	wrapper.add_theme_constant_override("separation", 4)
	parent.add_child(wrapper)

	var top := HBoxContainer.new()
	wrapper.add_child(top)

	var name_lbl := Label.new()
	name_lbl.text = label_text
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.add_theme_font_size_override("font_size", 16)
	top.add_child(name_lbl)

	var val_lbl := Label.new()
	val_lbl.text = formatter.call(initial_v)
	val_lbl.add_theme_font_size_override("font_size", 16)
	val_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.62))
	top.add_child(val_lbl)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = initial_v
	slider.custom_minimum_size = Vector2(0, 32)
	slider.value_changed.connect(func(new_v: float) -> void:
		val_lbl.text = formatter.call(new_v)
		on_changed.call(new_v)
	)
	wrapper.add_child(slider)
	return slider


func _add_option_row(
	parent: VBoxContainer,
	label_text: String,
	items: Array[String],
	initial_idx: int,
	on_selected: Callable
) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 16)
	row.add_child(lbl)

	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(230, 38)
	opt.add_theme_font_size_override("font_size", 15)
	for item in items:
		opt.add_item(item)
	opt.selected = initial_idx
	opt.item_selected.connect(func(idx: int) -> void: on_selected.call(idx))
	row.add_child(opt)
	return opt


func _add_toggle_row(
	parent: VBoxContainer,
	label_text: String,
	initial_state: bool,
	on_toggled: Callable
) -> CheckButton:
	var row := HBoxContainer.new()
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 16)
	row.add_child(lbl)

	var chk := CheckButton.new()
	chk.button_pressed = initial_state
	chk.toggled.connect(func(pressed: bool) -> void: on_toggled.call(pressed))
	row.add_child(chk)
	return chk


func _make_box_style(bg: Color, radius: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(1.0, 1.0, 1.0, 0.16)
	return sb
