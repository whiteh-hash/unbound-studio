extends Node
## Calidad adaptable (sección 7.1): el juego mide sus FPS y reduce sombras, distancia de dibujo,
## vegetación y resolución de render si bajan del objetivo (Autoload UbQuality).

signal cambio_nivel(nivel: int)

## Niveles de 0 (mínimo) a 4 (máximo).
const NIVELES := [
	{"nombre": "minima", "sombras": false, "distancia": 110.0, "vegetacion": 0.0, "escala_render": 0.6, "niebla": 1.3},
	{"nombre": "baja", "sombras": false, "distancia": 160.0, "vegetacion": 0.25, "escala_render": 0.75, "niebla": 1.15},
	{"nombre": "media", "sombras": true, "distancia": 220.0, "vegetacion": 0.5, "escala_render": 1.0, "niebla": 1.0},
	{"nombre": "alta", "sombras": true, "distancia": 300.0, "vegetacion": 0.75, "escala_render": 1.0, "niebla": 0.85},
	{"nombre": "maxima", "sombras": true, "distancia": 400.0, "vegetacion": 1.0, "escala_render": 1.0, "niebla": 0.7},
]

const VENTANA_FOTOGRAMAS := 90
const MARGEN_BAJADA := 0.9
const MARGEN_SUBIDA := 1.35

var objetivo_fps := 30
var adaptable := true
var nivel := 2
var fps_medida := 0.0
var _acumulado := 0.0
var _fotogramas := 0
var _ventanas_bajas := 0
var _ventanas_altas := 0
var _ajustes := {}


func _ready() -> void:
	aplicar_desde_ajustes()
	UbSettings.cambiado.connect(_en_ajustes_cambiados)


func _en_ajustes_cambiados(_clave: String, _valor) -> void:
	aplicar_desde_ajustes()
	cambio_nivel.emit(nivel)


func aplicar_desde_ajustes() -> void:
	objetivo_fps = int(UbSettings.obtener("objetivo_fps"))
	adaptable = bool(UbSettings.obtener("calidad_adaptable"))
	match str(UbSettings.obtener("calidad")):
		"baja":
			nivel = 1
		"alta":
			nivel = 3
		_:
			nivel = 2


## Nivel de partida de un juego según la calidad objetivo de su ficha.
static func nivel_inicial(calidad: String) -> int:
	match calidad:
		"baja":
			return 1
		"alta":
			return 3
		_:
			return 2


func ajustes() -> Dictionary:
	return NIVELES[clampi(nivel, 0, NIVELES.size() - 1)]


## Llamado por el juego en cada fotograma con el delta real.
func medir(delta: float) -> void:
	if not adaptable:
		return
	_acumulado += delta
	_fotogramas += 1
	if _fotogramas < VENTANA_FOTOGRAMAS:
		return
	fps_medida = float(_fotogramas) / maxf(_acumulado, 0.0001)
	_acumulado = 0.0
	_fotogramas = 0
	if fps_medida < objetivo_fps * MARGEN_BAJADA:
		_ventanas_bajas += 1
		_ventanas_altas = 0
	else:
		_ventanas_bajas = 0
		if fps_medida > objetivo_fps * MARGEN_SUBIDA:
			_ventanas_altas += 1
		else:
			_ventanas_altas = 0
	# Baja rápido (dos ventanas seguidas) y sube despacio (seis), para no oscilar.
	if _ventanas_bajas >= 2 and nivel > 0:
		_ventanas_bajas = 0
		fijar_nivel(nivel - 1)
	elif _ventanas_altas >= 6 and nivel < NIVELES.size() - 1:
		_ventanas_altas = 0
		fijar_nivel(nivel + 1)


func fijar_nivel(nuevo: int) -> void:
	nuevo = clampi(nuevo, 0, NIVELES.size() - 1)
	if nuevo == nivel:
		return
	nivel = nuevo
	cambio_nivel.emit(nivel)


## Reinicia la medición al entrar en una partida.
func reiniciar(nivel_de_partida: int) -> void:
	nivel = clampi(nivel_de_partida, 0, NIVELES.size() - 1)
	_acumulado = 0.0
	_fotogramas = 0
	_ventanas_bajas = 0
	_ventanas_altas = 0
	cambio_nivel.emit(nivel)
