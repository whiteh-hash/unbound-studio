class_name UbHealth
extends Node
## Salud y daño de jugadores, animales y construcciones (sección 7.1).


signal cambio(actual: float, maxima: float)
signal dano_recibido(cantidad: float, fuente: Node)
signal murio(fuente: Node)

@export var maxima := 100.0

var actual := 100.0
## Segundos de invulnerabilidad que quedan tras el último golpe.
var invulnerable := 0.0
## Ventana de invulnerabilidad después de cada golpe.
var ventana_invulnerabilidad := 0.0
var muerto := false


func _ready() -> void:
	if actual > maxima:
		actual = maxima


func _process(delta: float) -> void:
	if invulnerable > 0.0:
		invulnerable = maxf(invulnerable - delta, 0.0)


func porcentaje() -> float:
	return 0.0 if maxima <= 0.0 else actual / maxima


## Aplica daño si no está muerto ni en la ventana de invulnerabilidad. Devuelve el daño aplicado.
func recibir_dano(cantidad: float, fuente: Node = null) -> float:
	if muerto or cantidad <= 0.0 or invulnerable > 0.0:
		return 0.0
	var aplicado := minf(cantidad, actual)
	actual = maxf(actual - cantidad, 0.0)
	if ventana_invulnerabilidad > 0.0:
		invulnerable = ventana_invulnerabilidad
	dano_recibido.emit(aplicado, fuente)
	cambio.emit(actual, maxima)
	if actual <= 0.0:
		muerto = true
		murio.emit(fuente)
	return aplicado


func curar(cantidad: float) -> void:
	if muerto or cantidad <= 0.0:
		return
	actual = minf(actual + cantidad, maxima)
	cambio.emit(actual, maxima)


func reiniciar(valor_inicial: float = -1.0) -> void:
	muerto = false
	invulnerable = 0.0
	actual = maxima if valor_inicial < 0.0 else clampf(valor_inicial, 0.0, maxima)
	cambio.emit(actual, maxima)


func a_dicc() -> Dictionary:
	return {"actual": actual, "maxima": maxima}


func cargar(datos: Dictionary) -> void:
	maxima = float(datos.get("maxima", maxima))
	var valor := float(datos.get("actual", maxima))
	muerto = valor <= 0.0
	invulnerable = 0.0
	actual = clampf(valor, 0.0, maxima)
	cambio.emit(actual, maxima)
