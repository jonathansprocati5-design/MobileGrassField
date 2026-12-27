class_name FloatingJoystick
extends Control

## Controle flutuante multitouch para mobile.
## Suporta tamanho, opacidade configuráveis e modo canhoto (lado direito/esquerdo).

signal interacted

@export_range(40.0, 160.0, 2.0) var max_radius: float = 82.0
@export_range(16.0, 64.0, 1.0) var knob_radius: float = 34.0
@export_range(0.0, 0.4, 0.02) var dead_zone: float = 0.10
@export var follow_finger_beyond_radius: bool = true
@export_range(0.0, 1.0, 0.05) var active_alpha: float = 0.85
@export_range(2.0, 25.0, 0.5) var fade_speed: float = 12.0
@export var allow_keyboard_fallback: bool = true

var _active_touch_id: int = -1
var _mouse_active: bool = false
var _is_pressed: bool = false
var _input_enabled: bool = true
var _center_local: Vector2 = Vector2.ZERO
var _knob_offset: Vector2 = Vector2.ZERO
var _touch_input: Vector2 = Vector2.ZERO
var _visual_alpha: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_input_enabled(enabled: bool) -> void:
	_input_enabled = enabled
	if not _input_enabled and _is_pressed:
		_end_press()


func set_joystick_size(radius: float) -> void:
	max_radius = clampf(radius, 52.0, 130.0)
	knob_radius = clampf(max_radius * 0.41, 22.0, 52.0)
	queue_redraw()


func set_joystick_alpha(alpha_val: float) -> void:
	active_alpha = clampf(alpha_val, 0.25, 1.0)
	queue_redraw()


func set_left_handed(left_handed: bool) -> void:
	if left_handed:
		anchor_left = 0.45
		anchor_right = 1.0
	else:
		anchor_left = 0.0
		anchor_right = 0.55
	offset_left = 0.0
	offset_right = 0.0
	anchor_top = 0.0
	anchor_bottom = 1.0
	offset_top = 0.0
	offset_bottom = 0.0


func _process(delta: float) -> void:
	var target_alpha: float = active_alpha if _is_pressed else 0.0
	if not is_equal_approx(_visual_alpha, target_alpha):
		_visual_alpha = move_toward(_visual_alpha, target_alpha, fade_speed * delta)
		queue_redraw()


func _input(event: InputEvent) -> void:
	if not _input_enabled:
		return
	if event is InputEventScreenTouch:
		_handle_screen_touch(event)
	elif event is InputEventScreenDrag:
		_handle_screen_drag(event)
	elif event is InputEventMouseButton:
		_handle_mouse_button(event)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event)


func _handle_screen_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		if _is_pressed:
			return
		if get_global_rect().has_point(event.position):
			_begin_press(event.position, event.index, false)
	else:
		if _is_pressed and not _mouse_active and event.index == _active_touch_id:
			_end_press()


func _handle_screen_drag(event: InputEventScreenDrag) -> void:
	if _is_pressed and not _mouse_active and event.index == _active_touch_id:
		_update_drag(event.position)


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		if _is_pressed:
			return
		if get_global_rect().has_point(event.position):
			_begin_press(event.position, -1, true)
	else:
		if _is_pressed and _mouse_active:
			_end_press()


func _handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if _is_pressed and _mouse_active:
		_update_drag(event.position)


func _begin_press(global_pos: Vector2, touch_id: int, is_mouse: bool) -> void:
	_is_pressed = true
	_active_touch_id = touch_id
	_mouse_active = is_mouse
	_center_local = global_pos - global_position
	_knob_offset = Vector2.ZERO
	_touch_input = Vector2.ZERO
	interacted.emit()
	queue_redraw()


func _update_drag(global_pos: Vector2) -> void:
	var local_pos: Vector2 = global_pos - global_position
	var delta: Vector2 = local_pos - _center_local
	var dist: float = delta.length()

	if follow_finger_beyond_radius and dist > max_radius:
		var dir: Vector2 = delta / dist
		_center_local = local_pos - dir * max_radius
		delta = dir * max_radius
		dist = max_radius

	_knob_offset = delta.limit_length(max_radius)
	var normalized_mag: float = _knob_offset.length() / max_radius if max_radius > 0.001 else 0.0

	if normalized_mag < dead_zone:
		_touch_input = Vector2.ZERO
	else:
		var remapped: float = clampf((normalized_mag - dead_zone) / (1.0 - dead_zone), 0.0, 1.0)
		_touch_input = _knob_offset.normalized() * remapped

	queue_redraw()


func _end_press() -> void:
	_is_pressed = false
	_active_touch_id = -1
	_mouse_active = false
	_knob_offset = Vector2.ZERO
	_touch_input = Vector2.ZERO
	queue_redraw()


func get_move_vector() -> Vector2:
	if not _input_enabled:
		return Vector2.ZERO

	if _touch_input.length_squared() > 0.0001:
		return Vector2(_touch_input.x, -_touch_input.y)

	if allow_keyboard_fallback:
		var key_x: float = float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
		var key_y: float = float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)) - float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN))
		return Vector2(key_x, key_y).limit_length(1.0)

	return Vector2.ZERO


func _draw() -> void:
	if _visual_alpha <= 0.005:
		return

	var fill_color := Color(1.0, 1.0, 1.0, 0.12 * _visual_alpha)
	var ring_color := Color(1.0, 1.0, 1.0, 0.65 * _visual_alpha)
	var knob_color := Color(1.0, 1.0, 1.0, 0.92 * _visual_alpha)

	draw_circle(_center_local, max_radius, fill_color)
	draw_arc(_center_local, max_radius, 0.0, TAU, 48, ring_color, 4.0, true)
	draw_circle(_center_local + _knob_offset, knob_radius, knob_color)
