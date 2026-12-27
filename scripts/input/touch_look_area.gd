class_name TouchLookArea
extends Control

## Área multitouch para girar a câmera arrastando o dedo.
## Suporta sensibilidade, inversão de eixo Y e modo canhoto.

signal interacted

@export_range(0.05, 1.5, 0.01) var sensitivity: float = 0.24
@export var invert_y: bool = false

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


func set_sensitivity(val: float) -> void:
	sensitivity = clampf(val, 0.08, 0.85)


func set_invert_y(inv: bool) -> void:
	invert_y = inv


func set_left_handed(left_handed: bool) -> void:
	if left_handed:
		anchor_left = 0.0
		anchor_right = 0.45
	else:
		anchor_left = 0.55
		anchor_right = 1.0
	offset_left = 0.0
	offset_right = 0.0
	anchor_top = 0.0
	anchor_bottom = 1.0
	offset_top = 0.0
	offset_bottom = 0.0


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
			_accumulated_delta += Vector2(event.relative.x, -event.relative.y if invert_y else event.relative.y) * sensitivity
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
			_accumulated_delta += Vector2(event.relative.x, -event.relative.y if invert_y else event.relative.y) * sensitivity


func consume_look_delta() -> Vector2:
	var delta := _accumulated_delta
	_accumulated_delta = Vector2.ZERO
	return delta


func _reset_drag() -> void:
	_is_dragging = false
	_active_touch_id = -1
	_mouse_active = false
