class_name UbDayCycle
extends Node
## Ciclo de día y noche (sección 7.1): el reloj del juego mueve el sol, el color de la
## luz, el ambiente y la niebla a través del entorno común (UbEnv).
##
## duracion_min son los minutos reales que tarda un día completo del juego. Las fases
## son amanecer, día, atardecer y noche.


signal fase_cambiada(fase: String)

const FASES := ["amanecer", "dia", "atardecer", "noche"]

var hora := 8.5
var dia := 1
var duracion_min := 12.0
var avanzando := true
var fase := "dia"


func configurar(datos: UbGameData, hora_inicial: float = -1.0) -> void:
	duracion_min = maxf(datos.ciclo("duracion_min", 12.0), 0.5)
	hora = datos.ciclo("inicio", 8.5) if hora_inicial < 0.0 else hora_inicial
	dia = 1
	actualizar()


func _process(delta: float) -> void:
	if not avanzando:
		return
	hora += delta * 24.0 / (duracion_min * 60.0)
	if hora >= 24.0:
		hora -= 24.0
		dia += 1
	actualizar()


## Altura del sol: 1 al mediodía, 0 a las 6 y a las 18, -1 a medianoche.
static func altura_sol(hora_del_dia: float) -> float:
	return sin((hora_del_dia - 6.0) / 24.0 * TAU)


static func fase_de(hora_del_dia: float) -> String:
	if hora_del_dia >= 5.0 and hora_del_dia < 8.0:
		return "amanecer"
	if hora_del_dia >= 8.0 and hora_del_dia < 18.0:
		return "dia"
	if hora_del_dia >= 18.0 and hora_del_dia < 20.5:
		return "atardecer"
	return "noche"


func actualizar() -> void:
	var altura := altura_sol(hora)
	if UbEnv.sol != null:
		# El sol entra por el este a las 6 y sale por el oeste a las 18. De noche la misma
		# luz hace de luna: se eleva con la luna (opuesta al sol) y así alumbra el terreno.
		var hora_luz := hora if altura >= 0.0 else (hora - 12.0 if hora >= 12.0 else hora + 12.0)
		var rumbo := lerpf(PI * 0.5, -PI * 0.5, clampf((hora_luz - 6.0) / 12.0, 0.0, 1.0))
		UbEnv.sol.rotation = Vector3(-asin(clampf(absf(altura), 0.0, 1.0)), rumbo, 0.0)
	UbEnv.fijar_sol(altura)
	var nueva := fase_de(hora)
	if nueva != fase:
		fase = nueva
		fase_cambiada.emit(fase)


func es_noche() -> bool:
	return fase == "noche"


## Texto del reloj en formato 24 horas.
func texto_hora() -> String:
	return "%02d:%02d" % [int(hora), int((hora - floorf(hora)) * 60.0)]
