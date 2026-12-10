extends Node
## Herramientas del runtime para el agente (Autoload UbTools), sección 8.2.
##
## Cada herramienta declara en qué fases del agente está disponible, qué parámetros
## recibe y qué hace. La app pide la lista con listar() para construir el array «tools»
## de la API de chat y las ejecuta de una en una con ejecutar(). El agente solo ve las
## herramientas de su fase actual: quien filtra es la app, que conoce la fase.
##
## Las herramientas de assets (asset_resolve, asset_search, asset_info) y las de
## proyectos viven en la app; aquí solo están las que necesitan el motor.
##
## Contrato de resultado: todo devuelve un Dictionary. Si sale bien lleva «ok: true» y
## sus datos; si falla, «ok: false» y «error: {codigo, mensaje, detalles}».

const FASES := ["diseno", "construccion", "edicion", "verificacion"]
const DISCO := "diseno"
const MOTOR := "construccion"
const TODAS := "edicion"
const JUEGO := "verificacion"

var _herramientas: Dictionary = {}
var _ultimos_resultados: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_registrar()


## Descriptores de las herramientas disponibles en las fases indicadas
## (vacío = todas). Es lo que la app convierte al formato de herramientas del proveedor.
func listar(fases: Array = []) -> Array:
	var out := []
	for nombre in _orden():
		var h: Dictionary = _herramientas[nombre]
		if fases.is_empty() or _se_cruzan(h["fases"], fases):
			out.append({"nombre": nombre, "descripcion": h["descripcion"], "fases": h["fases"],
				"parametros": h["parametros"], "resultado": h["resultado"]})
	return out


static func _se_cruzan(a: Array, b: Array) -> bool:
	for x in a:
		if x in b:
			return true
	return false


## Ejecuta una herramienta. Los errores de argumentos se devuelven, no se lanzan,
## para que el agente pueda corregirlos en el paso siguiente.
func ejecutar(nombre: String, argumentos: Dictionary = {}) -> Dictionary:
	var inicio := Time.get_ticks_msec()
	if not _herramientas.has(nombre):
		return _error("herramienta_desconocida", "La herramienta «%s» no existe" % nombre,
			{"disponibles": _orden()})
	var h: Dictionary = _herramientas[nombre]
	var revisados := _revisar_argumentos(nombre, h["parametros"], argumentos)
	if not bool(revisados.get("ok", true)):
		return revisados
	var resultado: Dictionary = await h["accion"].call(revisados["valores"])
	resultado["herramienta"] = nombre
	resultado["duracion_ms"] = Time.get_ticks_msec() - inicio
	_ultimos_resultados[nombre] = resultado
	return resultado


func _orden() -> Array:
	var nombres := _herramientas.keys()
	nombres.sort()
	return nombres


static func _error(codigo: String, mensaje: String, detalles: Dictionary = {}) -> Dictionary:
	var e := {"codigo": codigo, "mensaje": mensaje}
	if not detalles.is_empty():
		e["detalles"] = detalles
	return {"ok": false, "error": e}


## Comprueba tipos y obligatoriedad según el descriptor y aplica los valores por defecto.
static func _revisar_argumentos(nombre: String, esquema: Dictionary, argumentos: Dictionary) -> Dictionary:
	var valores := {}
	for clave in esquema.get("obligatorios", []):
		if not argumentos.has(clave):
			return _error("argumento_faltante", "Falta el argumento «%s» en %s" % [clave, nombre])
	for clave in esquema.get("propiedades", {}).keys():
		var spec: Dictionary = esquema["propiedades"][clave]
		if argumentos.has(clave):
			var v = argumentos[clave]
			var problema := _problema_de_tipo(str(spec.get("tipo", "any")), v)
			if problema != "":
				return _error("argumento_invalido", "El argumento «%s» de %s %s" % [clave, nombre, problema])
			valores[clave] = v
		elif spec.has("defecto"):
			valores[clave] = spec["defecto"]
	for clave in argumentos.keys():
		if not esquema.get("propiedades", {}).has(clave):
			return _error("argumento_desconocido", "El argumento «%s» no existe en %s" % [clave, nombre])
	return {"ok": true, "valores": valores}


static func _problema_de_tipo(tipo: String, valor) -> String:
	match tipo:
		"string": return "" if valor is String else "debe ser texto"
		"number": return "" if (valor is float or valor is int) else "debe ser un número"
		"integer": return "" if (valor is int or (valor is float and valor == floor(valor))) else "debe ser un entero"
		"boolean": return "" if valor is bool else "debe ser verdadero o falso"
		"array": return "" if valor is Array else "debe ser una lista"
		"object": return "" if valor is Dictionary else "debe ser un objeto"
		"any": return ""
	return ""


# ---------------------------------------------------------------------------
# Registro
# ---------------------------------------------------------------------------

func _registrar() -> void:
	var herramienta := func(nombre: String, fases: Array, descripcion: String, parametros: Dictionary, resultado: String, accion: Callable) -> void:
		_herramientas[nombre] = {"nombre": nombre, "fases": fases, "descripcion": descripcion,
			"parametros": parametros, "resultado": resultado, "accion": accion}

	herramienta.call("template_apply", [DISCO], "Aplica la plantilla de supervivencia al documento de diseño: valida el diseño (si se pasa uno nuevo lo guarda como diseno.json), monta el juego y lo deja funcionando. Es el primer paso de toda construcción.",
		{"tipo": "object", "obligatorios": [], "propiedades": {
			"diseno": {"tipo": "object", "descripcion": "Documento de diseño completo (sección 12). Omitir para aplicar el diseño ya guardado."}}},
		"{ok, nombre, avisos, recetas, entidades, duracion_ms}", _h_template_apply)

	herramienta.call("data_get", [DISCO, MOTOR, TODAS], "Lee un valor del documento de diseño. ruta usa puntos (mundo.tamano, recetas.muro_madera, animales.0.cantidad); vacío devuelve el documento completo.",
		{"tipo": "object", "obligatorios": [], "propiedades": {"ruta": {"tipo": "string", "defecto": ""}}},
		"{ok, ruta, valor}", _h_data_get)

	herramienta.call("data_set", [DISCO, MOTOR, TODAS], "Cambia un dato del diseño (recetas, especies, mundo, objetivo, jugador…). La lógica no se toca: solo datos. Si hay partida montada y reiniciar es true, vuelve a montar el juego con el cambio.",
		{"tipo": "object", "obligatorios": ["ruta", "valor"], "propiedades": {
			"ruta": {"tipo": "string", "descripcion": "Ruta con puntos, por ejemplo recetas.muro_madera.piedra"},
			"valor": {"tipo": "any", "descripcion": "Nuevo valor"},
			"reiniciar": {"tipo": "boolean", "defecto": true}}},
		"{ok, ruta, valor, reiniciado}", _h_data_set)

	herramienta.call("world_info", [DISCO, MOTOR, TODAS], "Describe el mundo montado: tamaño, bioma, alturas alrededor del jugador, tipo de suelo y cuántos árboles, rocas y animales hay por especie.",
		{"tipo": "object", "obligatorios": [], "propiedades": {"alcance": {"tipo": "number", "defecto": 30.0, "descripcion": "Metro de radio de la muestra de alturas"}}},
		"{ok, mundo, muestra, entidades}", _h_world_info)

	herramienta.call("world_set", [DISCO, MOTOR, TODAS], "Cambia el mundo: tamaño, bioma, relieve, semilla, duración del día o altura de inicio. Vuelve a montar el juego con el cambio.",
		{"tipo": "object", "obligatorios": [], "propiedades": {
			"tamano": {"tipo": "number"}, "bioma": {"tipo": "string", "descripcion": "selva, bosque, pradera, desierto, montana o tundra"},
			"relieve": {"tipo": "number"}, "semilla": {"tipo": "integer"},
			"duracion_min": {"tipo": "number", "descripcion": "Minutos que dura un día completo"},
			"hora_inicial": {"tipo": "number", "descripcion": "Hora de arranque, de 0 a 24"}}},
		"{ok, cambiado, reiniciado}", _h_world_set)

	herramienta.call("world_sculpt", [MOTOR, TODAS], "Eleva, baja o alisa el terreno en un radio. El cambio se guarda en el diseño y se reaplica en cada partida.",
		{"tipo": "object", "obligatorios": ["posicion", "radio", "operacion"], "propiedades": {
			"posicion": {"tipo": "array", "descripcion": "[x, z] en metros"},
			"radio": {"tipo": "number", "descripcion": "Radio en metros (1 a 60)"},
			"operacion": {"tipo": "string", "descripcion": "elevar, bajar o alisar"},
			"altura": {"tipo": "number", "defecto": 1.0, "descripcion": "Metros que se elevan o bajan en el centro"}}},
		"{ok, altura}", _h_world_sculpt)

	herramienta.call("world_paint", [MOTOR, TODAS], "Pinta el tipo de suelo (hierba, tierra, roca) en un radio. Se guarda en el diseño.",
		{"tipo": "object", "obligatorios": ["posicion", "radio", "capa"], "propiedades": {
			"posicion": {"tipo": "array", "descripcion": "[x, z] en metros"},
			"radio": {"tipo": "number", "descripcion": "Radio en metros (1 a 80)"},
			"capa": {"tipo": "string", "descripcion": "hierba, tierra o roca"},
			"fuerza": {"tipo": "number", "defecto": 1.0}}},
		"{ok}", _h_world_paint)

	herramienta.call("entity_create", [MOTOR, TODAS], "Crea una entidad en el mundo y la guarda en el diseño: un nodo de recurso (arbol, roca), un animal (parametros especie y comportamiento) o un modelo del catálogo (parametros asset y escala).",
		{"tipo": "object", "obligatorios": ["tipo", "posicion"], "propiedades": {
			"tipo": {"tipo": "string", "descripcion": "arbol, roca, animal o modelo"},
			"posicion": {"tipo": "array", "descripcion": "[x, y, z] en metros; y se apoya en el terreno"},
			"parametros": {"tipo": "object", "defecto": {}}}},
		"{ok, id, tipo, posicion}", _h_entity_create)

	herramienta.call("entity_list", [MOTOR, TODAS], "Lista las entidades creadas por el agente (y el jugador) con su posición; tipo filtra.",
		{"tipo": "object", "obligatorios": [], "propiedades": {"tipo": {"tipo": "string", "defecto": ""}}},
		"{ok, entidades}", _h_entity_list)

	herramienta.call("entity_get", [MOTOR, TODAS], "Ficha de una entidad: especie, comportamiento, estado, salud, recurso o triángulos.",
		{"tipo": "object", "obligatorios": ["id"], "propiedades": {"id": {"tipo": "string"}}},
		"{ok, entidad}", _h_entity_get)

	herramienta.call("entity_move", [MOTOR, TODAS], "Mueve una entidad (o al jugador con id \"jugador\") a una posición del mundo.",
		{"tipo": "object", "obligatorios": ["id", "posicion"], "propiedades": {
			"id": {"tipo": "string"}, "posicion": {"tipo": "array", "descripcion": "[x, y, z] en metros"}}},
		"{ok, id, posicion}", _h_entity_move)

	herramienta.call("entity_set", [MOTOR, TODAS], "Cambia parámetros de una entidad: de un animal comportamiento, velocidad, dano, radio_deteccion, angulo_vision, radio_ataque, intervalo_ataque, distancia_acecho, umbral_huida; de un modelo, escala.",
		{"tipo": "object", "obligatorios": ["id", "parametros"], "propiedades": {
			"id": {"tipo": "string"}, "parametros": {"tipo": "object"}}},
		"{ok, id, aplicados}", _h_entity_set)

	herramienta.call("entity_delete", [MOTOR, TODAS], "Borra una entidad del mundo y del diseño.",
		{"tipo": "object", "obligatorios": ["id"], "propiedades": {"id": {"tipo": "string"}}},
		"{ok, id}", _h_entity_delete)

	herramienta.call("script_write", [MOTOR, TODAS], "Escribe un script GDScript del agente en scripts/. Antes de compilarlo se analiza con la lista de API permitadas (sección 7.3): si usa algo no permitido se rechaza con la línea y el motivo. Si el juego está montado, lo carga en caliente.",
		{"tipo": "object", "obligatorios": ["ruta", "codigo"], "propiedades": {
			"ruta": {"tipo": "string", "descripcion": "scripts/nombre.gd"},
			"codigo": {"tipo": "string"}}},
		"{ok, ruta, lineas, cargado, error}", _h_script_write)

	herramienta.call("script_read", [MOTOR, TODAS], "Devuelve el código de un script del proyecto.",
		{"tipo": "object", "obligatorios": ["ruta"], "propiedades": {"ruta": {"tipo": "string"}}},
		"{ok, ruta, codigo}", _h_script_read)

	herramienta.call("script_list", [MOTOR, TODAS], "Lista los scripts del proyecto con sus líneas y si están cargados en la partida.",
		{"tipo": "object", "obligatorios": [], "propiedades": {}},
		"{ok, scripts}", _h_script_list)

	herramienta.call("game_run", [MOTOR, TODAS, JUEGO], "Monta el juego con el diseño guardado si no está montado.",
		{"tipo": "object", "obligatorios": [], "propiedades": {}},
		"{ok, montado}", _h_game_run)

	herramienta.call("game_stop", [DISCO, MOTOR, TODAS, JUEGO], "Cierra la partida montada (sin guardar, porque las partidas de construcción no tienen ranura).",
		{"tipo": "object", "obligatorios": [], "propiedades": {}},
		"{ok}", _h_game_stop)

	herramienta.call("game_state", [DISCO, MOTOR, TODAS, JUEGO], "Estado de la partida: jugador, inventario, hora, objetivo, animales, construcciones, calidad y tensión.",
		{"tipo": "object", "obligatorios": [], "propiedades": {}},
		"{ok, estado, construccion}", _h_game_state)

	herramienta.call("game_errors", [DISCO, MOTOR, TODAS, JUEGO], "Errores del motor desde la última consulta (scripts, nodos, físicas). limpiar = false los conserva para la siguiente consulta.",
		{"tipo": "object", "obligatorios": [], "propiedades": {"limpiar": {"tipo": "boolean", "defecto": true}}},
		"{ok, errores}", _h_game_errors)

	herramienta.call("game_capture", [MOTOR, TODAS, JUEGO], "Guarda una captura de la vista del juego en capturas/<nombre>.png y la devuelve codificada para que el agente la revise.",
		{"tipo": "object", "obligatorios": [], "propiedades": {"nombre": {"tipo": "string", "defecto": "captura"}}},
		"{ok, ruta, png_base64}", _h_game_capture)

	herramienta.call("game_input", [JUEGO, TODAS], "Simula la entrada del jugador para probar el juego: mover [x, y], mirar [dx, dy], correr bool, recolectar bool, construir receta, o las acciones de un solo uso rotar, colocar y cancelar.",
		{"tipo": "object", "obligatorios": ["accion", "valor"], "propiedades": {
			"accion": {"tipo": "string"}, "valor": {"tipo": "any"}}},
		"{ok, accion}", _h_game_input)

	herramienta.call("runtime_info", [DISCO, MOTOR, TODAS, JUEGO], "Identifica el runtime y su estado: versión de Godot, versión de Unbound Studio, proyecto abierto, partida montada, cantidad de assets del catálogo y errores pendientes.",
		{"tipo": "object", "obligatorios": [], "propiedades": {}},
		"{ok, godot, version, proyecto, montado, assets}", _h_runtime_info)

	herramienta.call("game_verify", [JUEGO], "Ejecuta la verificación automática de la sección 8.3 sobre el proyecto: arranca, comprueba el menú, corre 60 segundos, recolecta madera y piedra, construye con descuento exacto, provoca a un depredador y comprueba guardar y cargar. Escribe verificacion.json.",
		{"tipo": "object", "obligatorios": [], "propiedades": {}},
		"{ok, aprobadas, total, comprobaciones, ayudas, errores}", _h_game_verify)


# ---------------------------------------------------------------------------
# Plantilla y datos
# ---------------------------------------------------------------------------

func _h_template_apply(a: Dictionary) -> Dictionary:
	var carpeta := UbShell.carpeta_proyecto
	if a.has("diseno"):
		var datos := UbGameData.desde_diccionario(a["diseno"])
		if datos == null:
			return _error("diseno_invalido", "El diseño debe ser un objeto")
		var problemas := datos.errores()
		if not problemas.is_empty():
			return _error("diseno_invalido", "El documento de diseño tiene errores", {"problemas": problemas})
		if carpeta == "":
			# Sin proyecto abierto se crea uno de trabajo para poder probar la plantilla.
			carpeta = "user://proyecto_prueba"
			DirAccess.make_dir_recursive_absolute(carpeta)
		UbShell.proyecto = datos
		UbShell.carpeta_proyecto = carpeta
		_guardar_diseno()
		var cargado: Dictionary = UbShell.cargar_proyecto(carpeta)
		if not bool(cargado.get("ok", false)):
			return _error("diseno_invalido", "El diseño guardado no es válido", {"problemas": cargado.get("errores", [])})
	elif UbShell.proyecto == null:
		return _error("sin_proyecto", "No hay ningún proyecto abierto: pasa «diseno» o abre un proyecto en la app")
	var inicio := Time.get_ticks_msec()
	var r: Dictionary = await UbShell.iniciar_partida(0, false)
	if not bool(r.get("ok", false)):
		return _error("no_montado", "El juego no se pudo montar", {"motivo": r.get("motivo", "")})
	var juego := UbShell.juego
	var por_especie := {}
	for animal in juego.animales:
		if is_instance_valid(animal):
			por_especie[animal.especie] = int(por_especie.get(animal.especie, 0)) + 1
	return {"ok": true, "nombre": UbShell.proyecto.nombre(), "avisos": UbShell.proyecto.avisos,
		"recetas": UbShell.proyecto.recetas().keys(), "mundo": UbShell.proyecto.mundo("tamano", 0),
		"entidades": {"arboles": _contar_nodos("arbol"), "rocas": _contar_nodos("roca"), "animales": por_especie},
		"sin_material": juego.nodos_sin_material(), "duracion_ms": Time.get_ticks_msec() - inicio}


func _contar_nodos(tipo: String) -> int:
	var n := 0
	for nodo in UbShell.juego.nodos:
		if is_instance_valid(nodo) and nodo.tipo == tipo:
			n += 1
	return n


func _h_data_get(a: Dictionary) -> Dictionary:
	if UbShell.proyecto == null:
		return _sin_proyecto()
	var ruta := str(a["ruta"])
	if ruta == "":
		return {"ok": true, "ruta": "", "valor": UbShell.proyecto.doc}
	if not _existe_ruta(UbShell.proyecto.doc, ruta):
		return _error("ruta_invalida", "La ruta «%s» no existe en el diseño" % ruta)
	return {"ok": true, "ruta": ruta, "valor": _leer_ruta(UbShell.proyecto.doc, ruta)}


func _h_data_set(a: Dictionary) -> Dictionary:
	if UbShell.proyecto == null:
		return _sin_proyecto()
	var ruta := str(a["ruta"])
	var copia: Dictionary = UbShell.proyecto.doc.duplicate(true)
	if not _escribir_ruta(copia, ruta, a["valor"]):
		return _error("ruta_invalida", "No se puede escribir en la ruta «%s»" % ruta)
	var datos := UbGameData.desde_diccionario(copia)
	if datos == null:
		return _error("diseno_invalido", "El diseño ya no es un objeto")
	var problemas := datos.errores()
	if not problemas.is_empty():
		return _error("diseno_invalido", "El cambio deja el diseño inválido; no se ha aplicado", {"problemas": problemas})
	# Solo hasta aquí se modifica el diseño real: con la copia ya validada y normalizada.
	UbShell.proyecto.doc = datos.doc
	_guardar_diseno()
	UbShell.cargar_proyecto(UbShell.carpeta_proyecto)
	var reiniciado := false
	if bool(a["reiniciar"]) and _hay_juego():
		var r := await _reiniciar()
		reiniciado = bool(r.get("ok", false))
	return {"ok": true, "ruta": ruta, "valor": _leer_ruta(UbShell.proyecto.doc, ruta), "reiniciado": reiniciado}


func _h_world_info(a: Dictionary) -> Dictionary:
	if not _hay_juego():
		return _sin_juego()
	var juego := UbShell.juego
	var terreno := juego.terreno
	var jugador := juego.jugador.global_position
	var alcance := clampf(float(a["alcance"]), 5.0, 200.0)
	var muestra := []
	var paso := alcance / 2.0
	for iz in range(-2, 3):
		for ix in range(-2, 3):
			var x := jugador.x + ix * paso
			var z := jugador.z + iz * paso
			muestra.append({"x": snappedf(x, 0.1), "z": snappedf(z, 0.1), "altura": snappedf(terreno.get_altura(x, z), 0.1),
				"capa": terreno.capa_en(x, z)})
	var por_especie := {}
	for animal in juego.animales:
		if is_instance_valid(animal):
			por_especie[animal.especie] = int(por_especie.get(animal.especie, 0)) + 1
	return {"ok": true, "mundo": {"tamano": terreno.tamano, "bioma": terreno.bioma, "relieve": terreno.relieve,
			"semilla": terreno.semilla, "celda": terreno.celda},
		"muestra": muestra, "entidades": {"arboles": _contar_nodos("arbol"), "rocas": _contar_nodos("roca"), "animales": por_especie}}


func _h_world_set(a: Dictionary) -> Dictionary:
	var cambios := {}
	var mundo := {}
	for clave in ["tamano", "bioma", "relieve", "semilla"]:
		if a.has(clave):
			mundo[clave] = a[clave]
	var ciclo := {}
	if a.has("duracion_min"):
		ciclo["duracion_min"] = a["duracion_min"]
	if a.has("hora_inicial"):
		ciclo["inicio"] = a["hora_inicial"]
	if mundo.is_empty() and ciclo.is_empty():
		return _error("sin_cambios", "Indica al menos un valor de mundo que cambiar")
	if not mundo.is_empty():
		cambios["mundo"] = mundo
	if not ciclo.is_empty():
		cambios["ciclo"] = ciclo
	return await _aplicar_cambios(cambios)


## Aplica cambios a secciones del primer nivel del diseño (mundo, ciclo, jugador,
## objetivo…) y vuelve a montar la partida si hace falta.
func _aplicar_cambios(cambios: Dictionary) -> Dictionary:
	if UbShell.proyecto == null:
		return _sin_proyecto()
	var copia: Dictionary = UbShell.proyecto.doc.duplicate(true)
	for seccion in cambios.keys():
		if not copia.get(seccion) is Dictionary:
			copia[seccion] = {}
		var destino: Dictionary = copia[seccion]
		for clave in cambios[seccion].keys():
			destino[clave] = cambios[seccion][clave]
	var datos := UbGameData.desde_diccionario(copia)
	var problemas := datos.errores()
	if not problemas.is_empty():
		return _error("diseno_invalido", "El cambio deja el diseño inválido; no se ha aplicado", {"problemas": problemas})
	_guardar_diseno()
	UbShell.cargar_proyecto(UbShell.carpeta_proyecto)
	var reiniciado := false
	if _hay_juego():
		var r := await _reiniciar()
		reiniciado = bool(r.get("ok", false))
	return {"ok": true, "cambiado": cambios.keys(), "reiniciado": reiniciado}


func _h_world_sculpt(a: Dictionary) -> Dictionary:
	if not _hay_juego():
		return _sin_juego()
	var p: Variant = _xz(a["posicion"])
	if p == null:
		return _error("posicion_invalida", "posicion debe ser [x, z]")
	var operacion := str(a["operacion"])
	if not operacion in ["elevar", "bajar", "alisar"]:
		return _error("operacion_invalida", "operacion debe ser elevar, bajar o alisar", {"recibido": operacion})
	var radio := clampf(float(a["radio"]), 1.0, 60.0)
	var altura := clampf(float(a["altura"]), -20.0, 20.0)
	UbShell.juego.terreno.esculpir(p.x, p.z, radio, altura, operacion)
	_guardar_edicion_de_terreno("ediciones", {"x": p.x, "z": p.z, "radio": radio, "altura": altura, "operacion": operacion})
	_guardar_diseno()
	return {"ok": true, "altura": UbShell.juego.terreno.get_altura(p.x, p.z)}


func _h_world_paint(a: Dictionary) -> Dictionary:
	if not _hay_juego():
		return _sin_juego()
	var p: Variant = _xz(a["posicion"])
	if p == null:
		return _error("posicion_invalida", "posicion debe ser [x, z]")
	var capa := str(a["capa"])
	if not capa in UbTerrain.CAPAS:
		return _error("capa_invalida", "capa debe ser hierba, tierra o roca", {"recibido": capa})
	var radio := clampf(float(a["radio"]), 1.0, 80.0)
	var fuerza := clampf(float(a["fuerza"]), 0.1, 1.0)
	UbShell.juego.terreno.pintar(p.x, p.z, radio, capa, fuerza)
	_guardar_edicion_de_terreno("pinturas", {"x": p.x, "z": p.z, "radio": radio, "capa": capa, "fuerza": fuerza})
	_guardar_diseno()
	return {"ok": true, "capa": UbShell.juego.terreno.capa_en(p.x, p.z)}


## Añade una edición del terreno al diseño (se reaplica al montar cada partida).
func _guardar_edicion_de_terreno(coleccion: String, entrada: Dictionary) -> void:
	var mundo: Dictionary = UbShell.proyecto.doc["mundo"]
	if not mundo.get(coleccion) is Array:
		mundo[coleccion] = []
	mundo[coleccion].append(entrada)


# ---------------------------------------------------------------------------
# Entidades
# ---------------------------------------------------------------------------

func _h_entity_create(a: Dictionary) -> Dictionary:
	if not _hay_juego():
		return _sin_juego()
	var r: Dictionary = UbShell.juego.crear_entidad(str(a["tipo"]), a["posicion"], a["parametros"])
	if not bool(r.get("ok", false)):
		return _error(str(r.get("motivo", "error")), "No se pudo crear la entidad", r)
	_guardar_diseno()
	return r


func _h_entity_list(a: Dictionary) -> Dictionary:
	if not _hay_juego():
		return _sin_juego()
	return {"ok": true, "entidades": UbShell.juego.listar_entidades(str(a["tipo"]))}


func _h_entity_get(a: Dictionary) -> Dictionary:
	if not _hay_juego():
		return _sin_juego()
	var r: Dictionary = UbShell.juego.obtener_entidad(str(a["id"]))
	if not bool(r.get("ok", true)):
		return _error(str(r.get("motivo", "error")), "No se encontró la entidad «%s»" % str(a["id"]), {"id": a["id"]})
	return {"ok": true, "entidad": r}


func _h_entity_move(a: Dictionary) -> Dictionary:
	if not _hay_juego():
		return _sin_juego()
	var r: Dictionary = UbShell.juego.mover_entidad(str(a["id"]), a["posicion"])
	if not bool(r.get("ok", false)):
		return _error(str(r.get("motivo", "error")), "No se pudo mover la entidad «%s»" % str(a["id"]), {"id": a["id"]})
	_guardar_diseno()
	return r


func _h_entity_set(a: Dictionary) -> Dictionary:
	if not _hay_juego():
		return _sin_juego()
	var r: Dictionary = UbShell.juego.configurar_entidad(str(a["id"]), a["parametros"])
	if not bool(r.get("ok", false)):
		return _error("parametros_no_aplicados", "Ningún parámetro se pudo aplicar a la entidad", r)
	_guardar_diseno()
	return r


func _h_entity_delete(a: Dictionary) -> Dictionary:
	if not _hay_juego():
		return _sin_juego()
	var r: Dictionary = UbShell.juego.borrar_entidad(str(a["id"]))
	if not bool(r.get("ok", false)):
		return _error(str(r.get("motivo", "error")), "No se pudo borrar la entidad", r)
	_guardar_diseno()
	return r


# ---------------------------------------------------------------------------
# Scripts
# ---------------------------------------------------------------------------

func _h_script_write(a: Dictionary) -> Dictionary:
	if UbShell.proyecto == null or UbShell.carpeta_proyecto == "":
		return _sin_proyecto()
	var normalizada := UbScriptGuard.normalizar_ruta(str(a["ruta"]))
	if not bool(normalizada.get("ok", false)):
		return _error("ruta_invalida", str(normalizada["error"]))
	var ruta := str(normalizada["ruta"])
	var codigo := str(a["codigo"])
	var analisis: Dictionary = UbScriptGuard.analizar(codigo)
	if not bool(analisis.get("ok", false)):
		return _error("analisis", "El script usa API que no está permitida y no se ha guardado",
			{"problemas": analisis.get("problemas", [])})
	var carpeta_scripts := UbShell.carpeta_proyecto.path_join("scripts")
	DirAccess.make_dir_recursive_absolute(carpeta_scripts)
	var archivo := UbShell.carpeta_proyecto.path_join(ruta)
	var f := FileAccess.open(archivo, FileAccess.WRITE)
	if f == null:
		return _error("escritura", "No se pudo escribir el script", {"archivo": archivo})
	f.store_string(codigo)
	f.close()
	var lista: Array = UbShell.proyecto.doc["scripts"]
	if not ruta in lista:
		lista.append(ruta)
	_guardar_diseno()
	var cargado := {}
	if _hay_juego():
		# Un script ya cargado se sustituye; uno nuevo se añade a la partida.
		var juego := UbShell.juego
		for i in range(juego.scripts_agente.size() - 1, -1, -1):
			if str(juego.scripts_agente[i].get_meta("ruta", "")) == ruta:
				juego.scripts_agente[i].queue_free()
				juego.scripts_agente.remove_at(i)
		cargado = juego.cargar_script(ruta)
	var ok := bool(cargado.get("ok", true)) and not cargado.has("error")
	var r := {"ok": ok, "ruta": ruta, "lineas": int(analisis.get("lineas", 0)), "cargado": ok and _hay_juego()}
	if not ok:
		r["error"] = {"codigo": str(cargado.get("error", "compilacion")), "mensaje": "El script se ha guardado pero no compila",
			"detalles": cargado}
	return r


func _h_script_read(a: Dictionary) -> Dictionary:
	if UbShell.proyecto == null:
		return _sin_proyecto()
	var normalizada := UbScriptGuard.normalizar_ruta(str(a["ruta"]))
	if not bool(normalizada.get("ok", false)):
		return _error("ruta_invalida", str(normalizada["error"]))
	var archivo := UbShell.carpeta_proyecto.path_join(str(normalizada["ruta"]))
	if not FileAccess.file_exists(archivo):
		return _error("no_existe", "El script no existe", {"ruta": normalizada["ruta"]})
	return {"ok": true, "ruta": normalizada["ruta"], "codigo": FileAccess.get_file_as_string(archivo)}


func _h_script_list(_a: Dictionary) -> Dictionary:
	if UbShell.proyecto == null:
		return _sin_proyecto()
	var out := []
	for ruta in UbShell.proyecto.scripts():
		var archivo := UbShell.carpeta_proyecto.path_join(ruta)
		var cargado := false
		if _hay_juego():
			for s in UbShell.juego.scripts_agente:
				if is_instance_valid(s) and str(s.get_meta("ruta", "")) == ruta:
					cargado = true
		out.append({"ruta": ruta, "existe": FileAccess.file_exists(archivo),
			"lineas": FileAccess.get_file_as_string(archivo).count("\n") + 1 if FileAccess.file_exists(archivo) else 0,
			"cargado": cargado})
	return {"ok": true, "scripts": out}


# ---------------------------------------------------------------------------
# Juego
# ---------------------------------------------------------------------------

func _h_game_run(_a: Dictionary) -> Dictionary:
	if _hay_juego():
		return {"ok": true, "montado": true}
	if UbShell.proyecto == null:
		return _sin_proyecto()
	var r: Dictionary = await UbShell.iniciar_partida(0, false)
	return {"ok": bool(r.get("ok", false)), "montado": bool(r.get("ok", false)), "motivo": r.get("motivo", "")}


func _h_game_stop(_a: Dictionary) -> Dictionary:
	UbShell.cerrar_partida()
	return {"ok": true}


func _h_game_state(_a: Dictionary) -> Dictionary:
	if not _hay_juego():
		return _sin_juego()
	return {"ok": true, "estado": UbShell.juego.info(), "construccion": UbShell.juego.constructor_estado()}


func _h_game_errors(a: Dictionary) -> Dictionary:
	var errores := UbBridge.errores()
	if bool(a["limpiar"]):
		UbBridge.limpiar_errores()
	return {"ok": true, "errores": errores}


func _h_game_capture(a: Dictionary) -> Dictionary:
	if not _hay_juego():
		return _sin_juego()
	var nombre := str(a["nombre"]).validate_filename()
	var carpeta := UbShell.carpeta_proyecto.path_join("capturas")
	DirAccess.make_dir_recursive_absolute(carpeta)
	var ruta := carpeta.path_join("%s.png" % nombre)
	var r: Dictionary = UbShell.juego.capturar(ruta)
	if not bool(r.get("ok", false)):
		return _error(str(r.get("motivo", "error")), "No se pudo capturar la imagen", r)
	var png := FileAccess.get_file_as_bytes(ruta)
	r["png_base64"] = Marshalls.raw_to_base64(png)
	r.erase("ancho")
	return r


func _h_game_input(a: Dictionary) -> Dictionary:
	if not _hay_juego():
		return _sin_juego()
	var r: Dictionary = UbShell.juego.inyectar(str(a["accion"]), a["valor"])
	if not bool(r.get("ok", false)):
		return _error(str(r.get("motivo", "error")), "Entrada no válida", r)
	return r


const VERSION := "0.2.0"


func _h_runtime_info(_a: Dictionary) -> Dictionary:
	return {"ok": true, "godot": Engine.get_version_info(), "version": VERSION,
		"proyecto": UbShell.proyecto.nombre() if UbShell.proyecto != null else "",
		"montado": _hay_juego(), "assets": UbAssets.catalogo.size(), "errores": UbBridge.errores().size()}


func _h_game_verify(_a: Dictionary) -> Dictionary:
	if UbShell.proyecto == null:
		return _sin_proyecto()
	var informe: Dictionary = await UbVerifier.new().ejecutar(UbShell.carpeta_proyecto)
	var f := FileAccess.open(UbShell.carpeta_proyecto.path_join("verificacion.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(informe, "\t"))
		f.close()
	return informe


# ---------------------------------------------------------------------------
# Utilidades
# ---------------------------------------------------------------------------

func _hay_juego() -> bool:
	return is_instance_valid(UbShell.juego) and UbShell.juego.montado


func _sin_juego() -> Dictionary:
	return _error("sin_juego", "No hay ninguna partida montada: ejecuta antes template_apply o game_run")


func _sin_proyecto() -> Dictionary:
	return _error("sin_proyecto", "No hay ningún proyecto abierto en Unbound Studio")


func _reiniciar() -> Dictionary:
	return await UbShell.iniciar_partida(0, false)


func _guardar_diseno() -> Error:
	if UbShell.proyecto == null or UbShell.carpeta_proyecto == "":
		return ERR_UNCONFIGURED
	return UbSave.guardar_json(UbShell.carpeta_proyecto.path_join("diseno.json"), UbShell.proyecto.doc)


## Convierte [x, z] del agente en un punto del mundo (y se apoya luego en el terreno).
static func _xz(valor) -> Variant:
	if valor is Array and valor.size() >= 2 and (valor[0] is float or valor[0] is int) and (valor[1] is float or valor[1] is int):
		return Vector3(float(valor[0]), 0.0, float(valor[1]))
	return null


## Divide una ruta con puntos en sus tramos; "animales.0.cantidad" -> ["animales", "0", "cantidad"].
static func _tramos(ruta: String) -> PackedStringArray:
	return ruta.strip_edges().split(".", false)


static func _existe_ruta(doc: Dictionary, ruta: String) -> bool:
	var actual: Variant = doc
	for tramo in _tramos(ruta):
		if actual is Dictionary and (actual as Dictionary).has(tramo):
			actual = actual[tramo]
		elif actual is Array and tramo.is_valid_int() and int(tramo) >= 0 and int(tramo) < (actual as Array).size():
			actual = actual[int(tramo)]
		else:
			return false
	return true


static func _leer_ruta(doc: Dictionary, ruta: String) -> Variant:
	var actual: Variant = doc
	for tramo in _tramos(ruta):
		if actual is Dictionary:
			actual = (actual as Dictionary).get(tramo)
		elif actual is Array and tramo.is_valid_int():
			actual = (actual as Array)[clampi(int(tramo), 0, (actual as Array).size() - 1)]
		else:
			return null
	return actual


static func _escribir_ruta(doc: Dictionary, ruta: String, valor) -> bool:
	var tramos := _tramos(ruta)
	if tramos.is_empty():
		return false
	var actual: Variant = doc
	for i in range(tramos.size() - 1):
		var tramo := tramos[i]
		if actual is Dictionary:
			if not (actual as Dictionary).has(tramo) or not ((actual as Dictionary)[tramo] is Dictionary or (actual as Dictionary)[tramo] is Array):
				(actual as Dictionary)[tramo] = {}
			actual = (actual as Dictionary)[tramo]
		elif actual is Array and tramo.is_valid_int() and int(tramo) >= 0 and int(tramo) < (actual as Array).size():
			actual = (actual as Array)[int(tramo)]
		else:
			return false
	var ultimo := tramos[tramos.size() - 1]
	if actual is Dictionary:
		(actual as Dictionary)[ultimo] = valor
		return true
	if actual is Array and ultimo.is_valid_int() and int(ultimo) >= 0 and int(ultimo) <= (actual as Array).size():
		if int(ultimo) == (actual as Array).size():
			(actual as Array).append(valor)
		else:
			(actual as Array)[int(ultimo)] = valor
		return true
	return false
