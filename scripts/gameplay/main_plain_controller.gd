class_name MainPlainController
extends Node3D

## Coordena inicialização da cena principal, restauração de save (posição, yaw, horário),
## auto-save periódico e ao minimizar o app Android, e ligação entre GameHUD e SettingsMenu.

@export var world_manager: WorldManager
@export var explorer: PlainExplorer
@export var day_night: DayNightController
@export var game_hud: GameHUD
@export var settings_menu: SettingsMenu
@export var interaction: InteractionSystem

var _autosave_timer: float = 0.0


func _ready() -> void:
	get_tree().paused = false

	if GameState != null:
		var w: Dictionary = GameState.ensure_active_world()
		if day_night != null:
			day_night.set_time_of_day(float(w.get("time_of_day", 0.29)))
		if explorer != null and bool(w.get("has_saved_pos", false)):
			var p_arr: Array = w.get("player_pos", [0.0, 2.0, 0.0])
			if p_arr.size() >= 3 and world_manager != null:
				var wp := Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2]))
				var lp: Vector3 = world_manager.world_to_local(wp)
				var safe_y: float = world_manager.get_walkable_height_at(lp.x, lp.z)
				if world_manager.has_water_at(lp.x, lp.z):
					safe_y = maxf(safe_y, world_manager.get_water_level() - 0.35)
				explorer.teleport_to(Vector3(lp.x, maxf(lp.y, safe_y), lp.z), float(w.get("player_yaw", 0.0)))

	if game_hud != null and settings_menu != null:
		game_hud.menu_requested.connect(func() -> void: settings_menu.set_open(true))
		settings_menu.menu_state_changed.connect(game_hud.set_hud_dimmed_for_menu)

	if settings_menu != null:
		settings_menu.save_world_requested.connect(func() -> void: save_now(true))
		settings_menu.return_to_menu_requested.connect(_return_to_main_menu)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_now(false)


func _process(delta: float) -> void:
	_autosave_timer += delta
	if _autosave_timer >= 30.0:
		_autosave_timer = 0.0
		save_now(false)


func save_now(show_feedback: bool) -> void:
	if GameState == null or GameState.active_world.is_empty():
		return
	if explorer != null:
		var wp: Vector3 = explorer.get_world_position()
		GameState.active_world["has_saved_pos"] = true
		GameState.active_world["player_pos"] = [wp.x, wp.y, wp.z]
		GameState.active_world["player_yaw"] = explorer.get_yaw_deg()
	if day_night != null:
		GameState.active_world["time_of_day"] = day_night.time_of_day
	GameState.save_active_world()
	if show_feedback and interaction != null:
		interaction.toast_message.emit("Progresso salvo!")


func _return_to_main_menu() -> void:
	save_now(false)
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
