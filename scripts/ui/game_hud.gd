class_name GameHUD
extends Control

## Coordena todos os elementos de HUD mobile com suporte a safe-area, modo canhoto,
## modo foto (ocultar HUD), bússola, minimapa, hotbar, stamina, banners e botões de ação.

signal menu_requested

@export var world_manager: WorldManager
@export var explorer: PlainExplorer
@export var day_night: DayNightController
@export var weather: WeatherController
@export var interaction: InteractionSystem
@export var fishing_system: FishingSystem
@export var joystick: FloatingJoystick
@export var look_area: TouchLookArea

var _hud_group: Control
var _restore_hud_btn: Button
var _debug_panel: PanelContainer
var _debug_label: Label
var _compass: CompassBar
var _minimap: MinimapWidget
var _hotbar: HotbarUI
var _journal: JournalModal
var _crafting_modal: CraftingModal
var _furnace_modal: FurnaceModal
var _inventory_modal: InventoryModal
var _stamina_bar: ProgressBar

var _fish_panel: PanelContainer
var _fish_label: Label
var _fish_track: ColorRect
var _fish_zone: ColorRect
var _fish_cursor: ColorRect

var _action_cluster: Control
var _btn_jump: Button
var _btn_sprint: Button
var _btn_action: Button
var _btn_camera: Button
var _btn_menu: Button
var _btn_journal: Button
var _btn_photo: Button

var _banner_panel: PanelContainer
var _banner_title: Label
var _banner_sub: Label
var _banner_timer: float = 0.0

var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_timer: float = 0.0

var _dialogue_panel: PanelContainer
var _dialogue_name: Label
var _dialogue_text: Label
var _dialogue_timer: float = 0.0

var _photo_mode: bool = false
var _update_accum: float = 0.0
var _top_right_row: HBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_hud_group = Control.new()
	_hud_group.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud_group)

	_build_top_bar()
	_build_debug_and_minimap()
	_build_bottom_widgets()
	_build_action_cluster()
	_build_banners_and_dialogue()

	_journal = JournalModal.new()
	_journal.closed.connect(_on_modal_closed)
	add_child(_journal)

	_crafting_modal = CraftingModal.new()
	_crafting_modal.closed.connect(_on_modal_closed)
	_crafting_modal.crafted.connect(func(lbl: String) -> void:
		if interaction != null: interaction.emit_inventory()
		_show_toast("Criado: %s" % lbl)
	)
	add_child(_crafting_modal)

	_furnace_modal = FurnaceModal.new()
	_furnace_modal.closed.connect(_on_modal_closed)
	_furnace_modal.smelted.connect(func(lbl: String) -> void:
		if interaction != null: interaction.emit_inventory()
		_show_toast("Refinado: %s" % lbl)
	)
	add_child(_furnace_modal)

	_inventory_modal = InventoryModal.new()
	_inventory_modal.closed.connect(_on_modal_closed)
	add_child(_inventory_modal)

	_restore_hud_btn = Button.new()
	_restore_hud_btn.text = "👁"
	_restore_hud_btn.visible = false
	_restore_hud_btn.custom_minimum_size = Vector2(46, 44)
	_restore_hud_btn.add_theme_stylebox_override("normal", _make_box(Color(0.08, 0.11, 0.15, 0.55), 12))
	_restore_hud_btn.pressed.connect(func() -> void: _set_photo_mode(false))
	add_child(_restore_hud_btn)

	if interaction != null:
		interaction.inventory_changed.connect(_hotbar.update_inventory)
		interaction.context_prompt_changed.connect(_on_context_prompt)
		interaction.toast_message.connect(_show_toast)
		interaction.npc_dialogue.connect(_show_dialogue)
		interaction.discovery_unlocked.connect(_show_banner)
		interaction.open_workbench_requested.connect(_open_workbench)
		interaction.open_furnace_requested.connect(_open_furnace)
		interaction.open_inventory_requested.connect(_open_inventory)
		_hotbar.slot_selected.connect(interaction.set_active_slot)
		_hotbar.build_kind_selected.connect(interaction.set_active_build_kind)
		_hotbar.update_inventory(interaction.get_inventory())

	if fishing_system != null:
		fishing_system.fishing_ui_updated.connect(_on_fishing_ui_updated)

	if explorer != null:
		explorer.camera_mode_changed.connect(_on_camera_mode_changed)
		_on_camera_mode_changed(explorer.is_third_person)

	if GameState != null:
		GameState.settings_changed.connect(_apply_hud_settings)
	_apply_hud_settings()
	_register_blocked_controls()


func _register_blocked_controls() -> void:
	if look_area == null:
		return
	var list: Array[Control] = [_btn_jump, _btn_sprint, _btn_action, _btn_camera, _btn_menu, _btn_journal, _btn_photo, _restore_hud_btn]
	list.append_array(_hotbar.get_interactive_controls())
	for c in list:
		if c != null:
			look_area.add_blocked_control(c)


func set_hud_dimmed_for_menu(menu_open: bool) -> void:
	_hud_group.visible = not menu_open and not _photo_mode
	_restore_hud_btn.visible = not menu_open and _photo_mode


func _apply_hud_settings() -> void:
	if GameState == null:
		return
	var s: Dictionary = GameState.settings
	_debug_panel.visible = bool(s.get("show_debug_stats", true))
	_minimap.visible = bool(s.get("show_minimap", true))
	var lh: bool = bool(s.get("left_handed", false))
	if joystick != null:
		joystick.set_left_handed(lh)
		joystick.set_joystick_size(float(s.get("joystick_size", 82.0)))
		joystick.set_joystick_alpha(float(s.get("joystick_alpha", 0.85)))
	if look_area != null:
		look_area.set_left_handed(lh)
		look_area.set_sensitivity(float(s.get("look_sensitivity", 0.24)))
		look_area.set_invert_y(bool(s.get("invert_y", false)))
	_apply_safe_layout(lh)


func _apply_safe_layout(left_handed: bool) -> void:
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var insets: Dictionary = GameState.get_safe_insets(vp_size) if GameState != null else { "left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0 }
	var il: float = float(insets["left"]) + 14.0
	var it: float = float(insets["top"]) + 12.0
	var ir: float = float(insets["right"]) + 14.0
	var ib: float = float(insets["bottom"]) + 12.0

	_compass.anchor_left = 0.5
	_compass.anchor_right = 0.5
	_compass.offset_left = -150.0
	_compass.offset_right = 150.0
	_compass.offset_top = it
	_compass.offset_bottom = it + 38.0

	_top_right_row.anchor_left = 1.0
	_top_right_row.anchor_right = 1.0
	_top_right_row.offset_right = -ir
	_top_right_row.offset_left = -ir - 220.0
	_top_right_row.offset_top = it
	_top_right_row.offset_bottom = it + 42.0

	_restore_hud_btn.anchor_left = 1.0
	_restore_hud_btn.anchor_right = 1.0
	_restore_hud_btn.offset_right = -ir
	_restore_hud_btn.offset_left = -ir - 48.0
	_restore_hud_btn.offset_top = it
	_restore_hud_btn.offset_bottom = it + 44.0

	_minimap.position = Vector2(il, it)
	_debug_panel.position = Vector2(il, it + 106.0)

	_hotbar.anchor_left = 0.5
	_hotbar.anchor_right = 0.5
	_hotbar.anchor_top = 1.0
	_hotbar.anchor_bottom = 1.0
	_hotbar.offset_left = -248.0
	_hotbar.offset_right = 248.0
	_hotbar.offset_bottom = -ib
	_hotbar.offset_top = -ib - 128.0

	_stamina_bar.anchor_left = 0.5
	_stamina_bar.anchor_right = 0.5
	_stamina_bar.anchor_top = 1.0
	_stamina_bar.anchor_bottom = 1.0
	_stamina_bar.offset_left = -96.0
	_stamina_bar.offset_right = 96.0
	_stamina_bar.offset_bottom = -ib - 130.0
	_stamina_bar.offset_top = -ib - 138.0

	if _fish_panel != null:
		_fish_panel.anchor_left = 0.5
		_fish_panel.anchor_right = 0.5
		_fish_panel.anchor_top = 1.0
		_fish_panel.anchor_bottom = 1.0
		_fish_panel.offset_left = -160.0
		_fish_panel.offset_right = 160.0
		_fish_panel.offset_bottom = -ib - 144.0
		_fish_panel.offset_top = -ib - 208.0

	if left_handed:
		_action_cluster.anchor_left = 0.0
		_action_cluster.anchor_right = 0.0
		_action_cluster.offset_left = il
		_action_cluster.offset_right = il + 158.0
	else:
		_action_cluster.anchor_left = 1.0
		_action_cluster.anchor_right = 1.0
		_action_cluster.offset_right = -ir
		_action_cluster.offset_left = -ir - 158.0
	_action_cluster.anchor_top = 1.0
	_action_cluster.anchor_bottom = 1.0
	_action_cluster.offset_bottom = -ib - 12.0
	_action_cluster.offset_top = -ib - 154.0


func _build_top_bar() -> void:
	_compass = CompassBar.new()
	_hud_group.add_child(_compass)

	_top_right_row = HBoxContainer.new()
	_top_right_row.alignment = BoxContainer.ALIGNMENT_END
	_top_right_row.add_theme_constant_override("separation", 6)
	_top_right_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_group.add_child(_top_right_row)

	_btn_photo = _make_chip_btn("👁", Vector2(44, 42))
	_btn_photo.pressed.connect(func() -> void: _set_photo_mode(true))
	_top_right_row.add_child(_btn_photo)

	_btn_journal = _make_chip_btn("📖", Vector2(44, 42))
	_btn_journal.pressed.connect(_open_journal)
	_top_right_row.add_child(_btn_journal)

	_btn_menu = _make_chip_btn("⚙ Menu", Vector2(106, 42))
	_btn_menu.pressed.connect(func() -> void:
		if AudioManager != null: AudioManager.play_sfx("ui_click")
		menu_requested.emit()
	)
	_top_right_row.add_child(_btn_menu)


func _build_debug_and_minimap() -> void:
	_minimap = MinimapWidget.new()
	_hud_group.add_child(_minimap)

	_debug_panel = PanelContainer.new()
	_debug_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_debug_panel.add_theme_stylebox_override("panel", _make_box(Color(0.06, 0.09, 0.12, 0.56), 10))
	_hud_group.add_child(_debug_panel)

	_debug_label = Label.new()
	_debug_label.text = "60 FPS  •  3D 100%\nPlanície  •  X:0 Z:0"
	_debug_label.add_theme_font_size_override("font_size", 11)
	_debug_label.add_theme_color_override("font_color", Color(0.94, 0.97, 1.0, 0.92))
	_debug_panel.add_child(_debug_label)


func _build_bottom_widgets() -> void:
	_hotbar = HotbarUI.new()
	_hud_group.add_child(_hotbar)

	_stamina_bar = ProgressBar.new()
	_stamina_bar.min_value = 0.0
	_stamina_bar.max_value = 100.0
	_stamina_bar.value = 100.0
	_stamina_bar.show_percentage = false
	_stamina_bar.visible = false
	_stamina_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.96, 0.80, 0.28, 0.92)
	fill.set_corner_radius_all(4)
	_stamina_bar.add_theme_stylebox_override("fill", fill)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.10, 0.12, 0.65)
	bg.set_corner_radius_all(4)
	_stamina_bar.add_theme_stylebox_override("background", bg)
	_hud_group.add_child(_stamina_bar)

	# Painel do mini-game de pesca (aparece apenas quando a linha está na água)
	_fish_panel = PanelContainer.new()
	_fish_panel.visible = false
	_fish_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fish_panel.add_theme_stylebox_override("panel", _make_box(Color(0.05, 0.10, 0.16, 0.86), 12))
	_hud_group.add_child(_fish_panel)

	var fv := VBoxContainer.new()
	fv.alignment = BoxContainer.ALIGNMENT_CENTER
	fv.add_theme_constant_override("separation", 6)
	fv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fish_panel.add_child(fv)

	_fish_label = Label.new()
	_fish_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fish_label.add_theme_font_size_override("font_size", 12)
	_fish_label.add_theme_color_override("font_color", Color(0.84, 0.96, 1.0))
	fv.add_child(_fish_label)

	var track_wrap := Control.new()
	track_wrap.custom_minimum_size = Vector2(280, 18)
	track_wrap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	track_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fv.add_child(track_wrap)

	_fish_track = ColorRect.new()
	_fish_track.position = Vector2(0, 3)
	_fish_track.size = Vector2(280, 12)
	_fish_track.color = Color(0.14, 0.18, 0.24, 0.95)
	_fish_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track_wrap.add_child(_fish_track)

	_fish_zone = ColorRect.new()
	_fish_zone.position = Vector2(84, 2)
	_fish_zone.size = Vector2(112, 14)
	_fish_zone.color = Color(0.24, 0.86, 0.42, 0.95)
	_fish_zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track_wrap.add_child(_fish_zone)

	_fish_cursor = ColorRect.new()
	_fish_cursor.position = Vector2(137, 0)
	_fish_cursor.size = Vector2(6, 18)
	_fish_cursor.color = Color(1.0, 0.96, 0.48, 1.0)
	_fish_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track_wrap.add_child(_fish_cursor)


func _build_action_cluster() -> void:
	_action_cluster = Control.new()
	_action_cluster.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_group.add_child(_action_cluster)

	_btn_camera = _make_chip_btn("🎥 3ª", Vector2(68, 42))
	_btn_camera.position = Vector2(90, 0)
	_btn_camera.pressed.connect(func() -> void:
		if explorer != null: explorer.toggle_camera_mode()
		if AudioManager != null: AudioManager.play_sfx("ui_click")
	)
	_action_cluster.add_child(_btn_camera)

	_btn_action = _make_chip_btn("✋ Ação", Vector2(96, 48))
	_btn_action.position = Vector2(0, 48)
	_btn_action.pressed.connect(func() -> void:
		if interaction != null: interaction.perform_primary_action()
	)
	_action_cluster.add_child(_btn_action)

	_btn_sprint = _make_chip_btn("⚡", Vector2(54, 48))
	_btn_sprint.position = Vector2(104, 48)
	_btn_sprint.button_down.connect(func() -> void:
		if explorer != null: explorer.set_sprint_held(true)
	)
	_btn_sprint.button_up.connect(func() -> void:
		if explorer != null: explorer.set_sprint_held(false)
	)
	_action_cluster.add_child(_btn_sprint)

	_btn_jump = _make_chip_btn("⬆ Pular", Vector2(158, 42))
	_btn_jump.position = Vector2(0, 102)
	_btn_jump.pressed.connect(func() -> void:
		if explorer != null: explorer.request_jump()
	)
	_action_cluster.add_child(_btn_jump)


func _build_banners_and_dialogue() -> void:
	_banner_panel = PanelContainer.new()
	_banner_panel.anchor_left = 0.5
	_banner_panel.anchor_right = 0.5
	_banner_panel.offset_left = -165
	_banner_panel.offset_right = 165
	_banner_panel.offset_top = 64
	_banner_panel.offset_bottom = 122
	_banner_panel.visible = false
	_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_panel.add_theme_stylebox_override("panel", _make_box(Color(0.08, 0.12, 0.16, 0.80), 14))
	_hud_group.add_child(_banner_panel)

	var bv := VBoxContainer.new()
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner_panel.add_child(bv)

	_banner_title = Label.new()
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.add_theme_font_size_override("font_size", 12)
	_banner_title.add_theme_color_override("font_color", Color(0.98, 0.84, 0.44))
	bv.add_child(_banner_title)

	_banner_sub = Label.new()
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.add_theme_font_size_override("font_size", 18)
	_banner_sub.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	bv.add_child(_banner_sub)

	_toast_panel = PanelContainer.new()
	_toast_panel.anchor_left = 0.5
	_toast_panel.anchor_right = 0.5
	_toast_panel.anchor_top = 1.0
	_toast_panel.anchor_bottom = 1.0
	_toast_panel.offset_left = -170
	_toast_panel.offset_right = 170
	_toast_panel.offset_top = -182
	_toast_panel.offset_bottom = -144
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_theme_stylebox_override("panel", _make_box(Color(0.08, 0.12, 0.16, 0.80), 10))
	_hud_group.add_child(_toast_panel)

	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 13)
	_toast_panel.add_child(_toast_label)

	_dialogue_panel = PanelContainer.new()
	_dialogue_panel.anchor_left = 0.5
	_dialogue_panel.anchor_right = 0.5
	_dialogue_panel.anchor_top = 1.0
	_dialogue_panel.anchor_bottom = 1.0
	_dialogue_panel.offset_left = -220
	_dialogue_panel.offset_right = 220
	_dialogue_panel.offset_top = -244
	_dialogue_panel.offset_bottom = -150
	_dialogue_panel.visible = false
	_dialogue_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dialogue_panel.add_theme_stylebox_override("panel", _make_box(Color(0.08, 0.12, 0.16, 0.90), 12))
	_hud_group.add_child(_dialogue_panel)

	var dv := VBoxContainer.new()
	_dialogue_panel.add_child(dv)
	_dialogue_name = Label.new()
	_dialogue_name.add_theme_font_size_override("font_size", 14)
	_dialogue_name.add_theme_color_override("font_color", Color(0.76, 0.94, 0.54))
	dv.add_child(_dialogue_name)
	_dialogue_text = Label.new()
	_dialogue_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialogue_text.add_theme_font_size_override("font_size", 13)
	dv.add_child(_dialogue_text)


func _on_context_prompt(label_text: String, available: bool) -> void:
	_btn_action.text = label_text
	_btn_action.modulate = Color(1.0, 1.0, 1.0, 1.0) if available else Color(0.78, 0.80, 0.84, 0.72)


func _on_fishing_ui_updated(active: bool, fstate: String, hint_text: String, bar_pos: float, sweet_center: float, sweet_half: float) -> void:
	if _fish_panel == null:
		return
	_fish_panel.visible = active and not _photo_mode
	if not active:
		return
	_fish_label.text = hint_text
	var is_bite: bool = (fstate == "biting")
	_fish_track.visible = is_bite
	_fish_zone.visible = is_bite
	_fish_cursor.visible = is_bite
	if is_bite:
		_fish_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.36))
		var tw: float = 280.0
		var z_left: float = clampf(sweet_center - sweet_half, 0.0, 1.0) * tw
		var z_right: float = clampf(sweet_center + sweet_half, 0.0, 1.0) * tw
		_fish_zone.position.x = z_left
		_fish_zone.size.x = maxf(z_right - z_left, 20.0)
		_fish_cursor.position.x = clampf(bar_pos, 0.0, 1.0) * tw - 3.0
	else:
		_fish_label.add_theme_color_override("font_color", Color(0.84, 0.96, 1.0))


func _on_camera_mode_changed(is_tp: bool) -> void:
	_btn_camera.text = "🎥 3ª" if is_tp else "🎥 1ª"


func _set_photo_mode(on: bool) -> void:
	_photo_mode = on
	_hud_group.visible = not on
	_restore_hud_btn.visible = on
	if AudioManager != null:
		AudioManager.play_sfx("ui_click")


func _pause_touch_for_modal() -> void:
	if joystick != null: joystick.set_input_enabled(false)
	if look_area != null: look_area.set_input_enabled(false)


func _open_journal() -> void:
	_pause_touch_for_modal()
	_journal.open_journal()
	if AudioManager != null:
		AudioManager.play_sfx("ui_click")


func _open_workbench() -> void:
	_pause_touch_for_modal()
	_crafting_modal.open_modal()


func _open_furnace() -> void:
	_pause_touch_for_modal()
	_furnace_modal.open_modal()


func _open_inventory() -> void:
	_pause_touch_for_modal()
	_inventory_modal.open_modal()


func _on_modal_closed() -> void:
	if joystick != null: joystick.set_input_enabled(true)
	if look_area != null: look_area.set_input_enabled(true)


func _show_banner(title_txt: String, sub_txt: String) -> void:
	_banner_title.text = title_txt
	_banner_sub.text = sub_txt
	_banner_panel.visible = true
	_banner_panel.modulate.a = 1.0
	_banner_timer = 3.2


func _show_toast(msg: String) -> void:
	_toast_label.text = msg
	_toast_panel.visible = true
	_toast_panel.modulate.a = 1.0
	_toast_timer = 2.6


func _show_dialogue(npc_name: String, txt: String) -> void:
	_dialogue_name.text = npc_name
	_dialogue_text.text = txt
	_dialogue_panel.visible = true
	_dialogue_timer = 6.0


func _process(delta: float) -> void:
	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer < 0.8:
			_banner_panel.modulate.a = clampf(_banner_timer / 0.8, 0.0, 1.0)
		if _banner_timer <= 0.0:
			_banner_panel.visible = false

	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer < 0.6:
			_toast_panel.modulate.a = clampf(_toast_timer / 0.6, 0.0, 1.0)
		if _toast_timer <= 0.0:
			_toast_panel.visible = false

	if _dialogue_timer > 0.0:
		_dialogue_timer -= delta
		if _dialogue_timer <= 0.0:
			_dialogue_panel.visible = false

	if explorer != null:
		_stamina_bar.value = explorer.stamina
		_stamina_bar.visible = (not _photo_mode) and explorer.stamina < 98.5

	_update_accum += delta
	if _update_accum >= 0.14:
		_update_accum = 0.0
		_refresh_live_widgets()


func _refresh_live_widgets() -> void:
	if world_manager == null or explorer == null:
		return

	var wp: Vector3 = explorer.get_world_position()
	var yaw_deg: float = explorer.get_yaw_deg()

	var time_str: String = "☀ 07:00"
	if day_night != null:
		time_str = "%s %s" % [day_night.get_day_phase_icon(), day_night.get_formatted_time()]
	if weather != null:
		var wl: String = weather.get_weather_label()
		if wl != "Limpo":
			time_str += " • " + wl

	var markers: Array[Dictionary] = []
	var poi: Dictionary = world_manager.find_nearest_poi_world(wp.x, wp.z, 3)
	if not poi.is_empty():
		var pp: Vector3 = poi["pos"]
		var ang: float = atan2(pp.x - wp.x, -(pp.z - wp.z))
		markers.append({ "angle": ang, "color": Color(1.0, 0.84, 0.22), "tag": "POI" })

	var cave: Dictionary = world_manager.find_nearest_cave_world(wp.x, wp.z, 3)
	if not cave.is_empty():
		var cp: Vector3 = cave["pos"]
		var c_ang: float = atan2(cp.x - wp.x, -(cp.z - wp.z))
		markers.append({ "angle": c_ang, "color": Color(0.32, 0.92, 1.0), "tag": "CAV" })

	_compass.update_compass(yaw_deg, time_str, markers)
	if _minimap.visible:
		_minimap.refresh_map(world_manager, wp, yaw_deg)

	if _debug_panel.visible:
		var fps: int = Engine.get_frames_per_second()
		var scale_pct: int = int(round(get_viewport().scaling_3d_scale * 100.0))
		var bname: String = world_manager.get_biome_name_at(explorer.global_position.x, explorer.global_position.z)
		_debug_label.text = "%d FPS • 3D %d%% • Ch %d/%d\n%s • X:%d Z:%d\nSeed: %s" % [
			fps,
			scale_pct,
			world_manager.visible_chunk_count,
			world_manager.loaded_chunk_count,
			bname,
			int(round(wp.x)),
			int(round(wp.z)),
			world_manager.current_seed_text
		]


func _make_chip_btn(txt: String, min_sz: Vector2) -> Button:
	var btn := Button.new()
	btn.text = txt
	btn.custom_minimum_size = min_sz
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_stylebox_override("normal", _make_box(Color(0.08, 0.12, 0.16, 0.72), 11))
	btn.add_theme_stylebox_override("hover", _make_box(Color(0.16, 0.22, 0.28, 0.85), 11))
	btn.add_theme_stylebox_override("pressed", _make_box(Color(0.22, 0.36, 0.24, 0.92), 11))
	return btn


func _make_box(bg: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	sb.set_border_width_all(1)
	sb.border_color = Color(1.0, 1.0, 1.0, 0.16)
	return sb
