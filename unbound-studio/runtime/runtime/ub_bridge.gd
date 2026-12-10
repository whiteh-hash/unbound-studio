extends Node
## Puente entre la app y el runtime (Autoload UbBridge), secciones 4 y 16.
##
## La app no toca los nodos del juego: deja peticiones {id, herramienta, argumentos}
## y recoge {id, resultado}. Así el agente (Kotlin) y el motor (Godot) pueden vivir en
## procesos distintos y el servicio de Android no queda expuesto a otras aplicaciones.
##
## Dos transportes, elegidos automáticamente:
##   · Complemento de Godot para Android «UnboundPuente»: la app pregunta por peticiones
##     pendientes y recibe los resultados (entrega inmediata).
##   · Archivos en una carpeta compartida (peticiones/, respuestas/, eventos.jsonl):
##     sirve en escritorio, en las pruebas automáticas y como respaldo.
##
## Además registra los errores del motor para que el agente pueda leerlos con la
## herramienta game_errors.

const MAX_ERRORES := 200
const INTERVALO := 0.1
const NOMBRE_PLUGIN := "UnboundPuente"
const TIPOS_ERROR := ["error", "aviso", "script", "shader"]


## Receptor de errores del motor (Logger). Godot entrega aquí los errores de scripts,
## de nodos y de motor que de otro modo solo saldrían por la consola.
class RegistroDeErrores extends Logger:
	var _puente: Node

	func _init(puente: Node) -> void:
		_puente = puente

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		_puente.registrar_error("%s (%s)" % [code, rationale] if rationale != "" else code, "%s:%d" % [file, line],
			function, int(error_type))

	func _log_message(message: String, error: bool) -> void:
		if error:
			_puente.registrar_error(message, "", "", 0)


var carpeta := ""
var _errores: Array = []
var _registrador: RegistroDeErrores
var _ocupado := false
var _contador := 0
## Veces que se ha encontrado un archivo de petición sin terminar de escribir.
var _reintentos: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_registrador = RegistroDeErrores.new(self)
	OS.add_logger(_registrador)
	usar_carpeta("user://puente")
	var temporizador := Timer.new()
	temporizador.wait_time = INTERVALO
	temporizador.autostart = true
	temporizador.timeout.connect(_atender)
	add_child(temporizador)
	UbShell.partida_iniciada.connect(func(ranura: int) -> void:
		emitir_evento("partida_iniciada", {"ranura": ranura}))
	UbShell.partida_cerrada.connect(func() -> void:
		emitir_evento("partida_cerrada", {}))


func _exit_tree() -> void:
	if _registrador != null:
		OS.remove_logger(_registrador)


## Carpeta del transporte por archivos.
func usar_carpeta(ruta: String) -> void:
	carpeta = ruta
	for sub in ["peticiones", "respuestas"]:
		DirAccess.make_dir_recursive_absolute(carpeta.path_join(sub))


func registrar_error(mensaje: String, archivo: String, funcion: String, tipo: int) -> void:
	if _errores.size() >= MAX_ERRORES * 2:
		_errores = _errores.slice(MAX_ERRORES)
	_errores.append({"mensaje": mensaje.left(600), "archivo": archivo, "funcion": funcion,
		"tipo": TIPOS_ERROR[tipo] if tipo >= 0 and tipo < TIPOS_ERROR.size() else str(tipo),
		"fecha": Time.get_datetime_string_from_system()})


## Errores registrados desde la última limpieza. Los avisos del analizador de GDScript
## se incluyen solo si se piden, para no ocultar fallos de verdad entre ruido.
func errores(incluir_avisos: bool = false) -> Array:
	if incluir_avisos:
		return _errores.slice(maxi(_errores.size() - MAX_ERRORES, 0))
	var out := []
	for e in _errores:
		if str(e["tipo"]) != "aviso":
			out.append(e)
	return out.slice(maxi(out.size() - MAX_ERRORES, 0))


func limpiar_errores() -> void:
	_errores.clear()


# ---------------------------------------------------------------------------
# Transporte
# ---------------------------------------------------------------------------

static func _plugin() -> Object:
	return Engine.get_singleton(NOMBRE_PLUGIN) if Engine.has_singleton(NOMBRE_PLUGIN) else null


## Atiende una a una las peticiones pendientes (una corrutina por temporizador).
func _atender() -> void:
	if _ocupado:
		return
	var peticiones := _tomar_peticiones()
	if peticiones.is_empty():
		return
	_ocupado = true
	for peticion in peticiones:
		if not peticion is Dictionary or not peticion.has("id"):
			continue
		var id := str(peticion["id"])
		var argumentos = peticion.get("argumentos", {})
		var resultado: Dictionary = await UbTools.ejecutar(str(peticion.get("herramienta", "")),
			argumentos if argumentos is Dictionary else {})
		resultado["id"] = id
		_entregar(id, JSON.stringify(resultado))
	_ocupado = false


## Devuelve las peticiones pendientes ya interpretadas. Un archivo vacío o incompleto
## (su escritor aún no ha terminado) se deja para el siguiente giro; si sigue roto
## durante cinco segundos se descarta y se registra el problema.
func _tomar_peticiones() -> Array:
	var out := []
	var complemento := _plugin()
	if complemento != null:
		var crudas = complemento.tomar_peticiones()
		if crudas is PackedStringArray or crudas is Array:
			for c in crudas:
				var leida := _interpretar(str(c))
				if not leida.is_empty():
					out.append(leida)
		return out
	var dir := carpeta.path_join("peticiones")
	var nombres := []
	for nombre in DirAccess.get_files_at(dir):
		if nombre.ends_with(".json"):
			nombres.append(nombre)
	nombres.sort()
	for nombre in nombres:
		var ruta := dir.path_join(nombre)
		var leida := _interpretar(FileAccess.get_file_as_string(ruta))
		if leida.is_empty():
			_reintentos[nombre] = int(_reintentos.get(nombre, 0)) + 1
			if _reintentos[nombre] > 50:
				DirAccess.remove_absolute(ruta)
				_reintentos.erase(nombre)
				registrar_error("Petición ilegible descartada: %s" % nombre, ruta, "", 0)
			continue
		_reintentos.erase(nombre)
		DirAccess.remove_absolute(ruta)
		out.append(leida)
	return out


## Interpreta el JSON de una petición; devuelve {} si todavía no está completa.
func _interpretar(texto: String) -> Dictionary:
	var analisis := JSON.new()
	if texto.strip_edges() == "" or analisis.parse(texto) != OK:
		return {}
	if not analisis.data is Dictionary or not analisis.data.has("id"):
		return {}
	return analisis.data


func _entregar(id: String, json: String) -> void:
	var complemento := _plugin()
	if complemento != null:
		complemento.entregar_resultado(id, json)
		return
	# Escritura atómica: quien lee nunca ve un archivo a medias.
	var final := carpeta.path_join("respuestas").path_join("%s.json" % id)
	var temporal := final + ".tmp"
	var f := FileAccess.open(temporal, FileAccess.WRITE)
	if f != null:
		f.store_string(json)
		f.close()
		DirAccess.rename_absolute(temporal, final)


## Avisa a la app de algo que ha pasado dentro del juego (partida iniciada, problema
## reportado, fin de partida…).
func emitir_evento(tipo: String, datos: Dictionary = {}) -> void:
	var evento := {"tipo": tipo, "fecha": Time.get_datetime_string_from_system(), "datos": datos}
	var json := JSON.stringify(evento)
	var complemento := _plugin()
	if complemento != null:
		complemento.entregar_evento(json)
		return
	var f := FileAccess.open(carpeta.path_join("eventos.jsonl"), FileAccess.READ_WRITE)
	if f == null:
		f = FileAccess.open(carpeta.path_join("eventos.jsonl"), FileAccess.WRITE)
	if f != null:
		f.seek_end()
		f.store_line(json)
		f.close()


## Identificador de petición ordenable por tiempo de llegada.
func nuevo_id() -> String:
	_contador += 1
	return "%013d_%04d" % [int(Time.get_unix_time_from_system() * 1000.0), _contador % 10000]
