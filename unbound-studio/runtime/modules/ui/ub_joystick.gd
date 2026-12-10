class_name UbJoystick
extends Control
## Joystick virtual de la interfaz táctil (sección 7.1, controles).
##
## Aparece donde el jugador apoya el dedo (joystick flotante) y escribe la dirección en
## el estado de entrada compartido. Solo responde a toques reales: el ratón emulado a
## partir de un toque se ignora para no contar el gesto dos veces.


signal cambiado(vector: Vector2)

const RADIO := 62.0
const RECORRIDO := 46.0

var _centro := Vector2.ZERO
var _desplazamiento := Vector2.ZERO
var _toque := -1
var _pulsado := false


func _ready() -> void:
	custom_minimum_size = Vector2(RADIO * 2.0, RADIO * 2.0)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _draw() -> void:
	var centro := size * 0.5
	var anillo := Color(1, 1, 1, 0.45 if _pulsado else 0.22)
	draw_arc(centro, RADIO * 0.86, 0.0, TAU, 48, anillo, 3.0, true)
	draw_circle(centro, RADIO * 0.86, Color(0.05, 0.07, 0.1, 0.18))
	var pomo := centro + (_desplazamiento / RECORRIDO) * RADIO * 0.62 if _pulsado else centro
	draw_circle(pomo, RADIO * 0.3, Color(0.93, 0.95, 0.94, 0.8 if _pulsado else 0.45))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		var es_toque := event is InputEventScreenTouch
		var pulsado: bool = (es_toque and event.pressed) or (not es_toque and event.pressed)
		var indice: int = event.index if es_toque else -2
		if pulsado and not _pulsado:
			_toque = indice
			_comenzar(event.position)
		elif not pulsado and _pulsado and indice == _toque:
			_soltar()
		accept_event()
	elif (event is InputEventScreenDrag) or (event is InputEventMouseMotion):
		var es_arrastre := event is InputEventScreenDrag
		var indice: int = event.index if es_arrastre else -2
		if _pulsado and indice == _toque:
			_mover(event.position)
			accept_event()


func _comenzar(pos: Vector2) -> void:
	_pulsado = true
	_centro = pos
	_desplazamiento = Vector2.ZERO
	queue_redraw()


func _mover(pos: Vector2) -> void:
	_desplazamiento = (pos - _centro).limit_length(RECORRIDO)
	cambiado.emit(_desplazamiento / RECORRIDO)
	queue_redraw()


func _soltar() -> void:
	_pulsado = false
	_toque = -1
	_desplazamiento = Vector2.ZERO
	cambiado.emit(Vector2.ZERO)
	queue_redraw()


## Vector actual (x a la derecha, y hacia delante), de longitud máxima 1.
func vector() -> Vector2:
	return _desplazamiento / RECORRIDO


## Unidades de interfaz que ocupa el control.
static func tamano() -> Vector2:
	return Vector2(RADIO * 2.0, RADIO * 2.0)
