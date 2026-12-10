extends Node
## Ajustes del runtime, compartidos por todos los juegos (Autoload UbSettings).

signal cambiado(clave: String, valor)

const RUTA := "user://ajustes_runtime.json"

## Valores por defecto: coinciden con la tabla de Ajustes de la sección 15.6.
const POR_DEFECTO := {
	"idioma": "es",
	"volumen_musica": 0.8,
	"volumen_efectos": 1.0,
	"calidad": "media",
	"sensibilidad": 1.0,
	"objetivo_fps": 30,
	"calidad_adaptable": true,
	"autoguardado_min": 5,
	"mostrar_fps": false,
	"resolucion_texturas": "1k",
}

var valores := {}


func _ready() -> void:
	valores = POR_DEFECTO.duplicate()
	cargar()


func obtener(clave: String):
	return valores.get(clave, POR_DEFECTO.get(clave))


func poner(clave: String, valor) -> void:
	if not valores.has(clave) or valores[clave] == valor:
		return
	valores[clave] = valor
	guardar()
	cambiado.emit(clave, valor)


func idioma() -> String:
	return UbI18n.validar_idioma(str(obtener("idioma")))


func cargar() -> void:
	if not FileAccess.file_exists(RUTA):
		return
	var datos = JSON.parse_string(FileAccess.get_file_as_string(RUTA))
	if datos is Dictionary:
		for clave in POR_DEFECTO.keys():
			if datos.has(clave):
				valores[clave] = datos[clave]


func guardar() -> void:
	var f := FileAccess.open(RUTA + ".tmp", FileAccess.WRITE)
	if f == null:
		push_error("No se pudieron guardar los ajustes: %s" % error_string(FileAccess.get_open_error()))
		return
	f.store_string(JSON.stringify(valores, "\t"))
	f.close()
	DirAccess.rename_absolute(RUTA + ".tmp", RUTA)
