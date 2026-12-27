class_name TouchLookArea
extends Control

## Área multitouch na metade direita da tela para girar a câmera arrastando o dedo.

signal interacted

@export_range(0.05, 1.5, 0.01) var sensitivity: float = 0.24

var _active_touch_id: int = -1
var _mouse_active: bool = false
var _is_dragging: bool = false
var _input_enabled: bool = true
var _accumulated_delta: Vector2 = Vector2.ZERO
var _blocked_controls: Array[Control] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_input_enabled(enabled: bool) -> void:
	_input_enabled = enabled
	if not _input_enabled:
		_reset_drag()
		_accumulated_delta = Vector2.ZERO


func add_blocked_control(ctrl: Control) -> void:
	if ctrl != null and not _blocked_controls.has(ctrl):
		_blocked_controls.append(ctrl)


func _is_point_blocked(pos: Vector2) -> bool:
	for ctrl in _blocked_controls:
		if is_instance_valid(ctrl) and ctrl.visible and ctrl.get_global_rect().has_point(pos):
			return true
	return false


func _input(event: InputEvent) -> void:
	if not _input_enabled:
		return

	if event is InputEventScreenTouch:
		if event.pressed:
			if not _is_dragging and get_global_rect().has_point(event.position) and not _is_point_blocked(event.position):
				_is_dragging = true
				_active_touch_id = event.index
				_mouse_active = false
				interacted.emit()
		elif _is_dragging and not _mouse_active and event.index == _active_touch_id:
			_reset_drag()
	elif event is InputEventScreenDrag:
		if _is_dragging and not _mouse_active and event.index == _active_touch_id:
			_accumulated_delta += event.relative * sensitivity
	elif event is InputEventMouseButton:
		if event.button_index != MOUSE_BUTTON_LEFT:
			return
		if event.pressed:
			if not _is_dragging and get_global_rect().has_point(event.position) and not _is_point_blocked(event.position):
				_is_dragging = true
				_active_touch_id = -1
				_mouse_active = true
				interacted.emit()
		elif _is_dragging and _mouse_active:
			_reset_drag()
	elif event is InputEventMouseMotion:
		if _is_dragging and _mouse_active:
			_accumulated_delta += event.relative * sensitivity


func consume_look_delta() -> Vector2:
	var delta := _accumulated_delta
	_accumulated_delta = Vector2.ZERO
	return delta


func _reset_drag() -> void:
	_is_dragging = false
	_active_touch_id = -1
	_mouse_active = false
