class_name SettingsMenu
extends Control

## Menu completo de Pausa e Configurações em abas, responsivo para telas de celular.
## Persiste tudo via GameState (user://settings.cfg), suporta Presets, DRS (Escala Dinâmica),
## Ciclo Dia/Noite, Clima, Controles/Canhoto, Áudio e Personalização do Personagem.

signal menu_state_changed(is_open: bool)
signal save_world_requested
signal return_to_menu_requested
signal closed_standalone

@export var world_manager: WorldManager
@export var sun_rays: SunRaysController
@export var sun_light: DirectionalLight3D
@export var day_night: DayNightController
@export var weather: WeatherController
@export var explorer: PlainExplorer
@export var joystick: FloatingJoystick
@export var look_area: TouchLookArea
@export var standalone_menu_mode: bool = false

const RAY_COLOR_PRESETS: Array[Color] = [
	Color(1.0, 0.85, 0.52),
	Color(1.0, 0.72, 0.36),
	Color(1.0, 0.96, 0.86),
	Color(1.0, 0.56, 0.34),
]

var _backdrop: ColorRect
var _panel: PanelContainer
var _is_open: bool = false
var _syncing: bool = false
var _drs_timer: float = 0.0

# Controles
var _ctrl_seed_input: LineEdit
var _ctrl_chunk_radius: HSlider
var _ctrl_preset: OptionButton
var _ctrl_drs: CheckButton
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
var _ctrl_day_cycle: CheckButton
var _ctrl_day_speed: HSlider
var _ctrl_weather_on: CheckButton
var _ctrl_weather_mode: OptionButton

var _ctrl_sens: HSlider
var _ctrl_invert_y: CheckButton
var _ctrl_joy_size: HSlider
var _ctrl_joy_alpha: HSlider
var _ctrl_left_handed: CheckButton
var _ctrl_third_person: CheckButton
var _ctrl_show_debug: CheckButton
var _ctrl_show_minimap: CheckButton

var _ctrl_vol_master: HSlider
var _ctrl_vol_music: HSlider
var _ctrl_vol_sfx: HSlider
var _ctrl_outfit: OptionButton
var _ctrl_hat: OptionButton


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS

	_build_panel()
	_sync_controls_from_state()
	_apply_all_to_engine()

	if world_manager != null:
		world_manager.world_regenerated.connect(_on_world_regenerated)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if standalone_menu_mode:
			if _is_open:
				set_open(false)
		else:
			set_open(not _is_open)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if standalone_menu_mode:
			if _is_open:
				set_open(false)
		else:
			set_open(not _is_open)


func set_open(open_state: bool) -> void:
	_is_open = open_state
	_backdrop.visible = _is_open
	_panel.visible = _is_open

	if _is_open:
		_fit_panel_to_viewport()
		_sync_controls_from_state()
		if _ctrl_seed_input != null and world_manager != null:
			_ctrl_seed_input.text = world_manager.current_seed_text

	if not standalone_menu_mode:
		get_tree().paused = _is_open
		if joystick != null: joystick.set_input_enabled(not _is_open)
		if look_area != null: look_area.set_input_enabled(not _is_open)
		menu_state_changed.emit(_is_open)
	elif not _is_open:
		closed_standalone.emit()


func _fit_panel_to_viewport() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var half_w: float = minf(340.0, vp.x * 0.46)
	_panel.offset_left = -half_w
	_panel.offset_right = half_w


func _on_world_regenerated(seed_text: String, _seed_int: int, _spawn_pos: Vector3) -> void:
	if _ctrl_seed_input != null:
		_ctrl_seed_input.text = seed_text


func _process(delta: float) -> void:
	if standalone_menu_mode or _is_open or GameState == null:
		return
	if not bool(GameState.settings.get("dynamic_res_enabled", false)):
		return
	_drs_timer += delta
	if _drs_timer < 1.2:
		return
	_drs_timer = 0.0

	var target_fps: float = 30.0 if int(GameState.settings.get("max_fps_index", 1)) == 0 else 58.0
	var cur_fps: float = float(Engine.get_frames_per_second())
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var cur_scale: float = vp.scaling_3d_scale
	if cur_fps < target_fps - 7.0 and cur_scale > 0.55:
		vp.scaling_3d_scale = maxf(0.55, cur_scale - 0.05)
	elif cur_fps >= target_fps - 1.0 and cur_scale < 1.0:
		vp.scaling_3d_scale = minf(1.0, cur_scale + 0.05)


func _build_panel() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.02, 0.04, 0.06, 0.52)
	_backdrop.visible = false
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.05
	_panel.anchor_bottom = 0.95
	_panel.offset_left = -330
	_panel.offset_right = 330
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.08, 0.11, 0.15, 0.96), 16, 16, 14))
	add_child(_panel)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 8)
	_panel.add_child(root_vbox)

	var header := HBoxContainer.new()
	root_vbox.add_child(header)

	var title := Label.new()
	title.text = "Configurações" if standalone_menu_mode else "Pausa & Configurações"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", Color(1.0, 0.95, 0.84))
	header.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "✕ Fechar" if standalone_menu_mode else "▶ Continuar"
	close_btn.custom_minimum_size = Vector2(118, 40)
	close_btn.pressed.connect(func() -> void: set_open(false))
	header.add_child(close_btn)

	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(tabs)

	if not standalone_menu_mode:
		_build_tab_world(tabs)
	_build_tab_graphics(tabs)
	_build_tab_physics_env(tabs)
	_build_tab_controls(tabs)
	_build_tab_audio_char(tabs)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 10)
	root_vbox.add_child(footer)

	var reset_btn := Button.new()
	reset_btn.text = "Restaurar Padrões"
	reset_btn.custom_minimum_size = Vector2(165, 38)
	reset_btn.pressed.connect(func() -> void:
		if GameState != null:
			GameState.reset_default_settings()
		_sync_controls_from_state()
		_apply_all_to_engine()
	)
	footer.add_child(reset_btn)


func _make_tab_scroll(tabs: TabContainer, tab_name: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = tab_name
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	scroll.add_child(box)
	return box


func _build_tab_world(tabs: TabContainer) -> void:
	var c := _make_tab_scroll(tabs, "Mundo")

	var save_btn := Button.new()
	save_btn.text = "💾 Salvar Progresso Agora"
	save_btn.custom_minimum_size = Vector2(0, 42)
	save_btn.pressed.connect(func() -> void: save_world_requested.emit())
	c.add_child(save_btn)

	_add_header(c, "Seed do Mundo (Estilo Minecraft)")
	var seed_row := HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 8)
	c.add_child(seed_row)

	_ctrl_seed_input = LineEdit.new()
	_ctrl_seed_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ctrl_seed_input.custom_minimum_size = Vector2(0, 40)
	_ctrl_seed_input.placeholder_text = "Número ou texto..."
	seed_row.add_child(_ctrl_seed_input)

	var gen_btn := Button.new()
	gen_btn.text = "Gerar"
	gen_btn.custom_minimum_size = Vector2(82, 40)
	gen_btn.pressed.connect(_on_generate_seed_pressed)
	seed_row.add_child(gen_btn)

	var rand_btn := Button.new()
	rand_btn.text = "🎲"
	rand_btn.custom_minimum_size = Vector2(46, 40)
	rand_btn.pressed.connect(_on_random_seed_pressed)
	seed_row.add_child(rand_btn)

	_ctrl_chunk_radius = _add_slider(c, "Alcance de Chunks", 2.0, 5.0, 1.0,
		func(v: float) -> String: return "%d chunks" % int(round(v)),
		func(v: float) -> void: _set_cfg("chunk_radius", int(round(v))))

	var menu_btn := Button.new()
	menu_btn.text = "🏠 Salvar e Voltar ao Menu Principal"
	menu_btn.custom_minimum_size = Vector2(0, 44)
	menu_btn.pressed.connect(func() -> void:
		save_world_requested.emit()
		set_open(false)
		return_to_menu_requested.emit()
	)
	c.add_child(menu_btn)


func _build_tab_graphics(tabs: TabContainer) -> void:
	var c := _make_tab_scroll(tabs, "Gráficos")
	_ctrl_preset = _add_option(c, "Preset Rápido", ["Personalizado", "Ultra Leve", "Baixo", "Médio", "Alto", "Automático (DRS)"],
		func(idx: int) -> void:
			if _syncing: return
			if idx > 0 and GameState != null:
				GameState.apply_quality_preset(idx)
				_sync_controls_from_state()
				_apply_all_to_engine()
			else:
				_set_cfg("quality_preset", 0))

	_ctrl_drs = _add_toggle(c, "Escala Dinâmica (DRS)", func(on: bool) -> void: _set_cfg("dynamic_res_enabled", on))
	_ctrl_render_scale = _add_slider(c, "Escala de Resolução 3D", 0.50, 1.25, 0.05,
		func(v: float) -> String: return "%d%%" % int(round(v * 100.0)),
		func(v: float) -> void: _set_cfg("render_scale", v))
	_ctrl_max_fps = _add_option(c, "Taxa Alvo (FPS)", ["30 FPS", "60 FPS", "Ilimitado"],
		func(idx: int) -> void: _set_cfg("max_fps_index", idx))
	_ctrl_msaa = _add_option(c, "Suavização (MSAA 3D)", ["Desligado", "2x (Leve)", "4x (Alto)"],
		func(idx: int) -> void: _set_cfg("msaa_index", idx))
	_ctrl_shadows = _add_toggle(c, "Sombras do Sol", func(on: bool) -> void: _set_cfg("shadows_enabled", on))
	_ctrl_grass_density = _add_slider(c, "Densidade de Grama", 0.25, 1.00, 0.05,
		func(v: float) -> String: return "%d%%" % int(round(v * 100.0)),
		func(v: float) -> void: _set_cfg("grass_density", v))
	_ctrl_grass_distance = _add_slider(c, "Distância da Grama", 22.0, 75.0, 2.0,
		func(v: float) -> String: return "%dm" % int(round(v)),
		func(v: float) -> void: _set_cfg("grass_distance", v))


func _build_tab_physics_env(tabs: TabContainer) -> void:
	var c := _make_tab_scroll(tabs, "Física & Clima")
	_add_header(c, "Simulação da Grama e Árvores")
	_ctrl_phys_mode = _add_option(c, "Modo da Física", ["Desligada", "Leve (Vento)", "Completa (+Interação)"],
		func(idx: int) -> void: _set_cfg("grass_physics_mode", idx))
	_ctrl_phys_hz = _add_option(c, "Atualização da Física", ["Fluida (FPS)", "60 Hz", "30 Hz", "15 Hz"],
		func(idx: int) -> void: _set_cfg("grass_physics_hz_index", idx))
	_ctrl_wind_strength = _add_slider(c, "Força do Vento", 0.0, 0.60, 0.02,
		func(v: float) -> String: return "%.2f" % v,
		func(v: float) -> void: _set_cfg("wind_strength", v))
	_ctrl_wind_speed = _add_slider(c, "Velocidade do Vento", 0.0, 4.5, 0.1,
		func(v: float) -> String: return "%.1fx" % v,
		func(v: float) -> void: _set_cfg("wind_speed", v))
	_ctrl_interaction = _add_slider(c, "Interação ao Caminhar", 0.0, 1.8, 0.05,
		func(v: float) -> String: return "%d%%" % int(round(v * 100.0)),
		func(v: float) -> void: _set_cfg("interaction_strength", v))

	_add_header(c, "Raios de Sol")
	_ctrl_rays_enabled = _add_toggle(c, "Ativar Raios de Sol", func(on: bool) -> void: _set_cfg("rays_enabled", on))
	_ctrl_rays_intensity = _add_slider(c, "Intensidade", 0.0, 2.0, 0.05,
		func(v: float) -> String: return "%d%%" % int(round(v * 100.0)),
		func(v: float) -> void: _set_cfg("rays_intensity", v))
	_ctrl_rays_length = _add_slider(c, "Comprimento", 0.25, 1.50, 0.05,
		func(v: float) -> String: return "%.2f" % v,
		func(v: float) -> void: _set_cfg("rays_length", v))
	_ctrl_rays_spread = _add_slider(c, "Abertura", 0.30, 1.50, 0.05,
		func(v: float) -> String: return "%.2f" % v,
		func(v: float) -> void: _set_cfg("rays_spread", v))
	_ctrl_rays_density = _add_slider(c, "Densidade", 0.40, 2.20, 0.10,
		func(v: float) -> String: return "%.1f" % v,
		func(v: float) -> void: _set_cfg("rays_density", v))
	_ctrl_rays_color = _add_option(c, "Tonalidade", ["Dourado", "Solar Quente", "Neutro", "Pôr do Sol"],
		func(idx: int) -> void: _set_cfg("rays_color_index", idx))

	_add_header(c, "Ciclo Dia/Noite & Clima")
	_ctrl_day_cycle = _add_toggle(c, "Ciclo Dia/Noite Automático", func(on: bool) -> void: _set_cfg("day_cycle_enabled", on))
	_ctrl_day_speed = _add_slider(c, "Velocidade do Dia", 0.2, 6.0, 0.2,
		func(v: float) -> String: return "%.1fx" % v,
		func(v: float) -> void: _set_cfg("day_cycle_speed", v))

	if day_night != null:
		var q_row := HBoxContainer.new()
		q_row.add_theme_constant_override("separation", 6)
		c.add_child(q_row)
		for entry in [["🌅 06h", 0.26], ["☀ 12h", 0.50], ["🌇 18h", 0.74], ["🌙 00h", 0.02]]:
			var b := Button.new()
			b.text = str(entry[0])
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var t_val: float = float(entry[1])
			b.pressed.connect(func() -> void: day_night.set_time_of_day(t_val))
			q_row.add_child(b)

	_ctrl_weather_on = _add_toggle(c, "Clima Dinâmico", func(on: bool) -> void: _set_cfg("weather_enabled", on))
	_ctrl_weather_mode = _add_option(c, "Estado do Clima", ["Automático", "Limpo", "Nublado", "Chuva / Neve"],
		func(idx: int) -> void: _set_cfg("weather_override", idx))


func _build_tab_controls(tabs: TabContainer) -> void:
	var c := _make_tab_scroll(tabs, "Controles")
	_ctrl_sens = _add_slider(c, "Sensibilidade da Câmera", 0.08, 0.70, 0.02,
		func(v: float) -> String: return "%.2f" % v,
		func(v: float) -> void: _set_cfg("look_sensitivity", v))
	_ctrl_invert_y = _add_toggle(c, "Inverter Eixo Y", func(on: bool) -> void: _set_cfg("invert_y", on))
	_ctrl_joy_size = _add_slider(c, "Tamanho do Joystick", 56.0, 124.0, 4.0,
		func(v: float) -> String: return "%dpx" % int(round(v)),
		func(v: float) -> void: _set_cfg("joystick_size", v))
	_ctrl_joy_alpha = _add_slider(c, "Opacidade do Joystick", 0.30, 1.0, 0.05,
		func(v: float) -> String: return "%d%%" % int(round(v * 100.0)),
		func(v: float) -> void: _set_cfg("joystick_alpha", v))
	_ctrl_left_handed = _add_toggle(c, "Modo Canhoto (Inverter lados)", func(on: bool) -> void: _set_cfg("left_handed", on))
	_ctrl_third_person = _add_toggle(c, "Iniciar em 3ª Pessoa", func(on: bool) -> void:
		_set_cfg("third_person_default", on)
		if explorer != null: explorer.set_third_person(on))
	_ctrl_show_debug = _add_toggle(c, "Mostrar FPS / Coordenadas / Seed", func(on: bool) -> void: _set_cfg("show_debug_stats", on))
	_ctrl_show_minimap = _add_toggle(c, "Mostrar Minimapa", func(on: bool) -> void: _set_cfg("show_minimap", on))


func _build_tab_audio_char(tabs: TabContainer) -> void:
	var c := _make_tab_scroll(tabs, "Áudio & Visual")
	_add_header(c, "Áudio")
	_ctrl_vol_master = _add_slider(c, "Volume Geral", 0.0, 1.0, 0.05,
		func(v: float) -> String: return "%d%%" % int(round(v * 100.0)),
		func(v: float) -> void: _set_cfg("master_volume", v))
	_ctrl_vol_music = _add_slider(c, "Música Ambiente", 0.0, 1.0, 0.05,
		func(v: float) -> String: return "%d%%" % int(round(v * 100.0)),
		func(v: float) -> void: _set_cfg("music_volume", v))
	_ctrl_vol_sfx = _add_slider(c, "Efeitos e Passos", 0.0, 1.0, 0.05,
		func(v: float) -> String: return "%d%%" % int(round(v * 100.0)),
		func(v: float) -> void: _set_cfg("sfx_volume", v))

	_add_header(c, "Personagem (3ª Pessoa)")
	var outfit_names: Array[String] = []
	for p in ExplorerAvatar.OUTFIT_PALETTES:
		outfit_names.append(str(p["name"]))
	_ctrl_outfit = _add_option(c, "Cor da Roupa", outfit_names, func(idx: int) -> void: _set_cfg("outfit_color_index", idx))
	_ctrl_hat = _add_option(c, "Acessório / Chapéu", ExplorerAvatar.HAT_NAMES, func(idx: int) -> void: _set_cfg("hat_style_index", idx))


func _set_cfg(key: String, val: Variant) -> void:
	if _syncing or GameState == null:
		return
	GameState.settings[key] = val
	GameState.save_settings()
	_apply_all_to_engine()


func _sync_controls_from_state() -> void:
	if GameState == null:
		return
	_syncing = true
	var s: Dictionary = GameState.settings
	if _ctrl_chunk_radius != null: _ctrl_chunk_radius.value = float(s.get("chunk_radius", 3))
	_ctrl_preset.selected = clampi(int(s.get("quality_preset", 3)), 0, 5)
	_ctrl_drs.button_pressed = bool(s.get("dynamic_res_enabled", false))
	_ctrl_render_scale.value = float(s.get("render_scale", 1.0))
	_ctrl_max_fps.selected = int(s.get("max_fps_index", 1))
	_ctrl_msaa.selected = int(s.get("msaa_index", 0))
	_ctrl_shadows.button_pressed = bool(s.get("shadows_enabled", true))
	_ctrl_grass_density.value = float(s.get("grass_density", 1.0))
	_ctrl_grass_distance.value = float(s.get("grass_distance", 46.0))

	_ctrl_phys_mode.selected = int(s.get("grass_physics_mode", 2))
	_ctrl_phys_hz.selected = int(s.get("grass_physics_hz_index", 0))
	_ctrl_wind_strength.value = float(s.get("wind_strength", 0.22))
	_ctrl_wind_speed.value = float(s.get("wind_speed", 1.9))
	_ctrl_interaction.value = float(s.get("interaction_strength", 0.80))

	_ctrl_rays_enabled.button_pressed = bool(s.get("rays_enabled", true))
	_ctrl_rays_intensity.value = float(s.get("rays_intensity", 0.55))
	_ctrl_rays_length.value = float(s.get("rays_length", 0.72))
	_ctrl_rays_spread.value = float(s.get("rays_spread", 0.78))
	_ctrl_rays_density.value = float(s.get("rays_density", 1.0))
	_ctrl_rays_color.selected = int(s.get("rays_color_index", 0))

	_ctrl_day_cycle.button_pressed = bool(s.get("day_cycle_enabled", true))
	_ctrl_day_speed.value = float(s.get("day_cycle_speed", 1.0))
	_ctrl_weather_on.button_pressed = bool(s.get("weather_enabled", true))
	_ctrl_weather_mode.selected = int(s.get("weather_override", 0))

	_ctrl_sens.value = float(s.get("look_sensitivity", 0.24))
	_ctrl_invert_y.button_pressed = bool(s.get("invert_y", false))
	_ctrl_joy_size.value = float(s.get("joystick_size", 82.0))
	_ctrl_joy_alpha.value = float(s.get("joystick_alpha", 0.85))
	_ctrl_left_handed.button_pressed = bool(s.get("left_handed", false))
	_ctrl_third_person.button_pressed = bool(s.get("third_person_default", true))
	_ctrl_show_debug.button_pressed = bool(s.get("show_debug_stats", true))
	_ctrl_show_minimap.button_pressed = bool(s.get("show_minimap", true))

	_ctrl_vol_master.value = float(s.get("master_volume", 0.85))
	_ctrl_vol_music.value = float(s.get("music_volume", 0.45))
	_ctrl_vol_sfx.value = float(s.get("sfx_volume", 0.80))
	_ctrl_outfit.selected = int(s.get("outfit_color_index", 0))
	_ctrl_hat.selected = int(s.get("hat_style_index", 1))
	_syncing = false


func _apply_all_to_engine() -> void:
	if GameState == null:
		return
	var s: Dictionary = GameState.settings
	var vp: Viewport = get_viewport()
	if vp != null:
		vp.scaling_3d_scale = float(s.get("render_scale", 1.0))
		match int(s.get("msaa_index", 0)):
			0: vp.msaa_3d = Viewport.MSAA_DISABLED
			1: vp.msaa_3d = Viewport.MSAA_2X
			_: vp.msaa_3d = Viewport.MSAA_4X

	match int(s.get("max_fps_index", 1)):
		0: Engine.max_fps = 30
		1: Engine.max_fps = 60
		_: Engine.max_fps = 0

	var shadows_on: bool = bool(s.get("shadows_enabled", true))
	if sun_light != null:
		sun_light.shadow_enabled = shadows_on

	if world_manager != null and not standalone_menu_mode:
		world_manager.set_chunk_render_radius(int(s.get("chunk_radius", 3)))
		world_manager.set_grass_density_scale(float(s.get("grass_density", 1.0)))
		world_manager.set_grass_render_distance(float(s.get("grass_distance", 46.0)))
		world_manager.set_shadows_enabled(shadows_on)

		var hz: float = 0.0
		match int(s.get("grass_physics_hz_index", 0)):
			1: hz = 60.0
			2: hz = 30.0
			3: hz = 15.0
		world_manager.apply_physics_settings(
			int(s.get("grass_physics_mode", 2)),
			hz,
			float(s.get("wind_strength", 0.22)),
			float(s.get("wind_speed", 1.9)),
			float(s.get("interaction_strength", 0.80))
		)

	if sun_rays != null:
		var c_idx: int = clampi(int(s.get("rays_color_index", 0)), 0, RAY_COLOR_PRESETS.size() - 1)
		sun_rays.apply_ray_settings(
			bool(s.get("rays_enabled", true)),
			float(s.get("rays_intensity", 0.55)),
			float(s.get("rays_length", 0.72)),
			float(s.get("rays_spread", 0.78)),
			float(s.get("rays_density", 1.0)),
			RAY_COLOR_PRESETS[c_idx]
		)

	if day_night != null:
		day_night.apply_cycle_settings(bool(s.get("day_cycle_enabled", true)), float(s.get("day_cycle_speed", 1.0)))
	if weather != null:
		weather.apply_weather_settings(bool(s.get("weather_enabled", true)), int(s.get("weather_override", 0)))


func _on_generate_seed_pressed() -> void:
	if world_manager == null or _ctrl_seed_input == null:
		return
	var raw: String = _ctrl_seed_input.text.strip_edges()
	if GameState != null:
		GameState.reset_active_world_seed(raw)
	world_manager.set_seed_and_rebuild(raw)
	set_open(false)


func _on_random_seed_pressed() -> void:
	if world_manager == null or _ctrl_seed_input == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var rand_seed_str: String = str(rng.randi_range(100000, 999999999))
	_ctrl_seed_input.text = rand_seed_str
	if GameState != null:
		GameState.reset_active_world_seed(rand_seed_str)
	world_manager.set_seed_and_rebuild(rand_seed_str)
	set_open(false)


func _add_header(parent: VBoxContainer, txt: String) -> void:
	parent.add_child(HSeparator.new())
	var lbl := Label.new()
	lbl.text = txt
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", Color(0.68, 0.92, 0.56))
	parent.add_child(lbl)


func _add_slider(parent: VBoxContainer, label_text: String, min_v: float, max_v: float, step_v: float, formatter: Callable, on_changed: Callable) -> HSlider:
	var wrapper := VBoxContainer.new()
	wrapper.add_theme_constant_override("separation", 2)
	parent.add_child(wrapper)

	var top := HBoxContainer.new()
	wrapper.add_child(top)
	var name_lbl := Label.new()
	name_lbl.text = label_text
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.add_theme_font_size_override("font_size", 14)
	top.add_child(name_lbl)

	var val_lbl := Label.new()
	val_lbl.add_theme_font_size_override("font_size", 14)
	val_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.56))
	top.add_child(val_lbl)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.custom_minimum_size = Vector2(0, 30)
	slider.value_changed.connect(func(nv: float) -> void:
		val_lbl.text = formatter.call(nv)
		on_changed.call(nv)
	)
	wrapper.add_child(slider)
	val_lbl.text = formatter.call(min_v)
	return slider


func _add_option(parent: VBoxContainer, label_text: String, items: Array[String], on_selected: Callable) -> OptionButton:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 14)
	row.add_child(lbl)

	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(190, 36)
	for item in items:
		opt.add_item(item)
	opt.item_selected.connect(func(idx: int) -> void: on_selected.call(idx))
	row.add_child(opt)
	return opt


func _add_toggle(parent: VBoxContainer, label_text: String, on_toggled: Callable) -> CheckButton:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 14)
	row.add_child(lbl)
	var chk := CheckButton.new()
	chk.toggled.connect(func(pressed: bool) -> void: on_toggled.call(pressed))
	row.add_child(chk)
	return chk


func _make_box_style(bg: Color, radius: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	sb.set_border_width_all(1)
	sb.border_color = Color(1.0, 1.0, 1.0, 0.16)
	return sb
