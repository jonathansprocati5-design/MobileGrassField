extends Label

## Oculta suavemente a dica inicial de toque assim que o jogador começa a interagir.

@export var joystick: FloatingJoystick
@export var look_area: TouchLookArea

var _fading: bool = false


func _ready() -> void:
	if joystick != null:
		joystick.interacted.connect(_start_fade)
	if look_area != null:
		look_area.interacted.connect(_start_fade)


func _start_fade() -> void:
	_fading = true


func _process(delta: float) -> void:
	if not _fading:
		return
	modulate.a = move_toward(modulate.a, 0.0, 2.2 * delta)
	if modulate.a <= 0.01:
		visible = false
		set_process(false)
