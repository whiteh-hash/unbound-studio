class_name UbInputState
extends RefCounted
## Estado de entrada compartido por los controles táctiles y por la inyección de pruebas.
##
## La interfaz táctil y la herramienta game_input del agente escriben en el mismo objeto,
## así que las pruebas automáticas ejercitan el mismo camino que el jugador.


var movimiento := Vector2.ZERO
## Delta de cámara del fotograma (x: giro, y: inclinación), en unidades normalizadas.
var mirar := Vector2.ZERO
var correr := false
## Acción mantenida: recolectar mientras se mantenga pulsado.
var recolectar := false

var _pulsaciones: Dictionary = {}


## Registra una pulsación de un solo fotograma (construir, rotar, colocar, pausa, cancelar).
func pulsar(accion: String) -> void:
	_pulsaciones[accion] = true


## Devuelve true una sola vez por pulsación.
func consumir(accion: String) -> bool:
	if _pulsaciones.get(accion, false):
		_pulsaciones.erase(accion)
		return true
	return false


## Se llama al final de cada fotograma de física.
func fin_de_fotograma() -> void:
	mirar = Vector2.ZERO
	_pulsaciones.clear()


func reiniciar() -> void:
	movimiento = Vector2.ZERO
	mirar = Vector2.ZERO
	correr = false
	recolectar = false
	_pulsaciones.clear()
