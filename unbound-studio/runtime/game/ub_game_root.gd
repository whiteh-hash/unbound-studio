class_name UbGameRoot
extends Node3D
## Raíz de una partida: aplica la plantilla de supervivencia sobre el documento de diseño
## (es la herramienta template_apply del agente) y expone el estado del juego a las
## herramientas world_*, entity_*, data_*, script_* y game_*.
##
## La lógica de los módulos no cambia de un juego a otro: cambian los datos. El agente
## edita recetas, especies, mundo y objetivo en el documento, y este nodo los aplica.


signal terminado(resultado: String)
signal progreso_carga(texto: String, proporcion: float)
signal pausa_pedida
signal partida_montada

const RADIO_SIEMBRA := 0.55
const AREA_POR_NODO := 260.0
const MAX_ARBOLES := 240
const MAX_ROCAS := 140
const MAX_VEGETACION := 48
const DISTANCIA_VEGETACION := 90.0

var datos: UbGameData
var carpeta := ""
var terreno: UbTerrain
var jugador: UbPlayer
var constructor: UbBuilder
var ciclo: UbDayCycle
var hud: UbHUD
var nodos: Array[UbResourceNode] = []
var animales: Array[UbAnimal] = []
var vegetacion: Array[Node3D] = []
var entidades: Dictionary = {}
var scripts_agente: Array = []
var ranura := 0
var minutos_jugados := 0.0
var montado := false

var _contador_entidades := 0
var _acumulado_guardado := 0.0
var _acumulado_lod := 0.0
var _acumulado_hud := 0.0
var _total_recolectado := {}
var _terminado := false
var _tension := 0.0
var _aleatorio := RandomNumberGenerator.new()
var _escala_vegetacion := 1.8


## Construye el juego a partir del documento de diseño. Es una corrutina: devuelve el
## control mientras se generan los bloques del terreno para que la pantalla de carga
## siga animándose.
func montar(datos_nuevos: UbGameData, carpeta_nueva: String) -> void:
	if montado or datos_nuevos == null:
		return
	datos = datos_nuevos
	carpeta = carpeta_nueva
	var idioma_juego := idioma()
	UbAssets.establecer_proyecto(carpeta)
	UbQuality.reiniciar(UbQuality.nivel_inicial(str(datos.ficha("calidad", "media"))))
	_aleatorio.seed = int(datos.mundo("semilla", 1))
	progreso_carga.emit(UbI18n.texto("cargando", idioma_juego), 0.05)

	UbEnv.crear(str(datos.mundo("bioma", "selva")), str(datos.ficha("cielo", "")))
	ciclo = UbDayCycle.new()
	ciclo.name = "Ciclo"
	add_child(ciclo)
	ciclo.configurar(datos)

	terreno = UbTerrain.new()
	terreno.name = "Terreno"
	add_child(terreno)
	terreno.configurar(_mundo())
	terreno.aplicar_material(UbAssets)
	await terreno.construir_incremental()
	_aplicar_ediciones_de_terreno()
	progreso_carga.emit(UbI18n.texto("cargando", idioma_juego), 0.65)

	_sembrar_recursos()
	progreso_carga.emit(UbI18n.texto("cargando", idioma_juego), 0.8)
	_sembrar_animales()
	_crear_entidades_del_diseno()
	# Los identificadores creados por el agente no deben repetirse al recargar el diseño.
	for id in entidades.keys():
		var partes := str(id).rsplit("_", false, 1)
		if partes.size() == 2 and partes[1].is_valid_int():
			_contador_entidades = maxi(_contador_entidades, int(partes[1]))

	jugador = UbPlayer.new()
	add_child(jugador)
	jugador.configurar(datos, terreno)
	jugador.recurso_obtenido.connect(_en_recurso_obtenido)
	jugador.salud.murio.connect(func(_fuente: Node) -> void: _terminar("derrota"))

	constructor = UbBuilder.new()
	constructor.name = "Construcciones"
	add_child(constructor)
	constructor.inventario = jugador.inventario
	constructor.terreno = terreno
	constructor.jugador = jugador
	constructor.recetas = datos.recetas()
	constructor.construido.connect(_en_construido)

	hud = UbHUD.new()
	hud.name = "Interfaz"
	add_child(hud)
	hud.entrada = jugador.entrada
	hud.idioma = idioma_juego
	hud.recetas = constructor.recetas
	hud.mostrar_fps = bool(UbSettings.obtener("mostrar_fps"))
	hud.pausa_pedida.connect(func() -> void: pausa_pedida.emit())
	hud.receta_elegida.connect(func(id: String) -> void: constructor.abrir(id, UbAssets))
	hud.fijar_objetivo(texto_objetivo())

	_sembrar_vegetacion()
	cargar_scripts()
	jugador.inventario.cambiado.connect(func(i: UbInventory) -> void: hud.fijar_recursos(i))
	jugador.salud.cambio.connect(func(actual: float, maxima: float) -> void: hud.fijar_salud(actual, maxima))
	jugador.ajustar_camara()
	get_viewport().size_changed.connect(_en_cambio_de_tamano)
	UbAudio.ambiente(str(datos.mundo("bioma", "selva")))
	UbAudio.musica("calma")
	_refrescar_hud()
	montado = true
	partida_montada.emit()


## Terreno modificado con world_sculpt y world_paint: el relieve se regenera desde la
## semilla en cada partida, así que los cambios del agente se reaplican aquí.
func _aplicar_ediciones_de_terreno() -> void:
	for e in datos.mundo("ediciones", []):
		if e is Dictionary:
			terreno.esculpir(float(e.get("x", 0.0)), float(e.get("z", 0.0)), float(e.get("radio", 5.0)),
				float(e.get("altura", 1.0)), str(e.get("operacion", "alisar")))
	for p in datos.mundo("pinturas", []):
		if p is Dictionary:
			terreno.pintar(float(p.get("x", 0.0)), float(p.get("z", 0.0)), float(p.get("radio", 5.0)),
				str(p.get("capa", "hierba")), float(p.get("fuerza", 1.0)))


func _mundo() -> Dictionary:
	var m: Dictionary = datos.doc.get("mundo", {}).duplicate()
	m["semilla"] = int(datos.mundo("semilla", 1))
	return m


func idioma() -> String:
	var idiomas := datos.idiomas()
	var elegido := UbSettings.idioma()
	if idiomas.has(elegido):
		return elegido
	return idiomas[0] if not idiomas.is_empty() else "es"


# ---------------------------------------------------------------------------
# Siembra del mundo
# ---------------------------------------------------------------------------

## Punto aleatorio del mundo apto para colocar algo: dentro del radio de siembra, lejos
## del arranque, con poca pendiente y por debajo de la altura de la roca.
func _punto_de_siembra(despeje: float) -> Vector3:
	var mitad := terreno.tamano * 0.5
	for _i in range(30):
		var angulo := _aleatorio.randf_range(0.0, TAU)
		var radio := sqrt(_aleatorio.randf()) * mitad * RADIO_SIEMBRA
		if radio < despeje:
			continue
		var p := Vector3(cos(angulo) * radio, 0, sin(angulo) * radio)
		p.y = terreno.get_altura(p.x, p.z)
		if terreno.get_normal(p.x, p.z).y >= 0.8 and p.y < terreno.relieve * 1.8:
			return p
	return Vector3(INF, 0, 0)


func _sembrar_recursos() -> void:
	var ajustes: Dictionary = UbQuality.ajustes()
	var area := PI * pow(terreno.tamano * 0.5 * RADIO_SIEMBRA, 2)
	var base := area / AREA_POR_NODO
	var vegetacion_factor := float(ajustes["vegetacion"])
	for tipo in datos.nodos().keys():
		var definicion: Dictionary = datos.nodos()[tipo]
		var es_arbol: bool = str(tipo) == "arbol"
		var factor := (0.4 + 0.6 * vegetacion_factor) if es_arbol else (0.6 + 0.4 * vegetacion_factor)
		var cantidad := int(floor(base * float(definicion.get("densidad", 0.3)) * factor))
		cantidad = mini(cantidad, MAX_ARBOLES if es_arbol else MAX_ROCAS)
		for _i in range(cantidad):
			var p := _punto_de_siembra(5.5)
			if p.x == INF:
				continue
			_crear_nodo(tipo, p, definicion, _aleatorio.randi_range(0, 3))


func _crear_nodo(tipo: String, p: Vector3, definicion: Dictionary, variante: int, id: String = "") -> UbResourceNode:
	if id == "":
		_contador_entidades += 1
		id = "%s_%d" % [tipo, _contador_entidades]
	var nodo := UbResourceNode.new()
	add_child(nodo)
	nodo.configurar(id, tipo, definicion, UbAssets, variante)
	nodo.position = p
	nodo.set_process(false)
	nodo.golpeado.connect(func(_n: UbResourceNode, _resto: int) -> void: nodo.set_process(true))
	nodos.append(nodo)
	entidades[nodo.id] = nodo
	return nodo


func _sembrar_animales() -> void:
	for grupo in datos.animales():
		for _i in range(int(grupo.get("cantidad", 1))):
			var p := _punto_de_siembra(30.0)
			if p.x == INF:
				continue
			_crear_animal(p, grupo)


func _crear_animal(p: Vector3, parametros: Dictionary, id: String = "") -> UbAnimal:
	if id == "":
		_contador_entidades += 1
		id = "animal_%d" % _contador_entidades
	var animal := UbAnimal.new()
	add_child(animal)
	animal.configurar(id, parametros, terreno, jugador, UbAssets)
	animal.position = p
	animal.hogar = p
	animal.ataco.connect(_en_ataque)
	animal.detecto.connect(_en_deteccion)
	animales.append(animal)
	entidades[animal.id] = animal
	return animal


func _sembrar_vegetacion() -> void:
	var ajustes: Dictionary = UbQuality.ajustes()
	var cantidad := mini(int(float(MAX_VEGETACION) * float(ajustes["vegetacion"])), MAX_VEGETACION)
	for _i in range(cantidad):
		var p := _punto_de_siembra(4.0)
		if p.x == INF:
			continue
		var planta := UbAssets.crear_vegetacion(_aleatorio.randi_range(0, 4))
		if planta == null:
			break
		planta.position = p
		planta.scale = Vector3.ONE * _escala_vegetacion * _aleatorio.randf_range(0.8, 1.3)
		add_child(planta)
		vegetacion.append(planta)


## Carga los scripts del agente listados en el diseño. Un script rechazado por el
## análisis no se compila: se anota el motivo y el juego sigue.
func cargar_scripts() -> void:
	for ruta in datos.scripts():
		cargar_script(ruta)


## Analiza, compila y arranca un script del proyecto. Devuelve {ok, error, problemas}.
func cargar_script(ruta: String) -> Dictionary:
	var codigo := _leer_script(ruta)
	if codigo == "":
		return {"ok": false, "error": "no_existe", "ruta": ruta}
	var analisis: Dictionary = UbScriptGuard.analizar(codigo)
	if not bool(analisis.get("ok", false)):
		return {"ok": false, "error": "analisis", "ruta": ruta, "problemas": analisis.get("problemas", [])}
	var script := GDScript.new()
	script.source_code = codigo
	var err := script.reload()
	if err != OK:
		return {"ok": false, "error": "compilacion", "codigo_error": int(err), "ruta": ruta}
	if not script.can_instantiate():
		return {"ok": false, "error": "no_instanciable", "ruta": ruta}
	var instancia = script.new()
	if not instancia is Node:
		return {"ok": false, "error": "no_es_nodo", "ruta": ruta}
	var nodo: Node = instancia
	nodo.name = ruta.get_file().get_basename()
	nodo.set_meta("ruta", ruta)
	add_child(nodo)
	scripts_agente.append(nodo)
	_llamar(nodo, "_al_iniciar", [self])
	return {"ok": true, "ruta": ruta, "nodo": nodo}


static func _llamar(nodo: Node, metodo: String, argumentos: Array = []) -> void:
	if nodo != null and is_instance_valid(nodo) and nodo.has_method(metodo):
		nodo.callv(metodo, argumentos)


func _leer_script(ruta: String) -> String:
	var normalizada := UbScriptGuard.normalizar_ruta(ruta)
	if not bool(normalizada.get("ok", false)):
		return ""
	var archivo := carpeta.path_join(str(normalizada["ruta"]))
	if not FileAccess.file_exists(archivo):
		return ""
	return FileAccess.get_file_as_string(archivo)


# ---------------------------------------------------------------------------
# Bucle de la partida
# ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not montado:
		return
	var e := jugador.entrada
	if e.consumir("rotar"):
		constructor.rotar()
	if e.consumir("colocar"):
		colocar()
	if e.consumir("cancelar"):
		cerrar_construccion()
	if e.consumir("pausar"):
		pausa_pedida.emit()
	if not get_tree().paused:
		minutos_jugados += delta / 60.0
		for s in scripts_agente:
			_llamar(s, "_procesar", [delta])
		_acumulado_guardado += delta
		var minutos_autoguardado := float(UbSettings.obtener("autoguardado_min"))
		if ranura > 0 and minutos_autoguardado > 0.0 and _acumulado_guardado >= minutos_autoguardado * 60.0:
			guardar(ranura)
		if not _terminado and objetivo_cumplido():
			_terminar("victoria")
	UbQuality.medir(delta)
	_actualizar_entorno(delta)


func _process(_delta: float) -> void:
	if not montado:
		return
	# Al final del fotograma se limpian los gestos de un solo uso.
	jugador.entrada.fin_de_fotograma()
	_acumulado_hud += _delta
	if _acumulado_hud >= 0.2:
		_acumulado_hud = 0.0
		_refrescar_hud()


## Detalle del terreno, visibilidad de la vegetación y música de tensión, tres veces por segundo.
func _actualizar_entorno(delta: float) -> void:
	_acumulado_lod += delta
	if _acumulado_lod < 0.33:
		return
	_acumulado_lod = 0.0
	var p := jugador.global_position
	terreno.centro_lod = p
	terreno.actualizar(p)
	var distancia := float(UbQuality.ajustes()["distancia"])
	for v in vegetacion:
		v.visible = p.distance_to(v.position) <= minf(distancia, DISTANCIA_VEGETACION)
	var objetivo_tension := 0.0
	for a in animales:
		if not is_instance_valid(a) or not a.esta_vivo():
			continue
		objetivo_tension = maxf(objetivo_tension, 1.0 if a.estado == UbAnimal.Estado.ATACAR else (0.65 if a.acecha() else 0.0))
	_tension = move_toward(_tension, objetivo_tension, 0.33)
	UbAudio.fijar_tension(_tension)


func _refrescar_hud() -> void:
	hud.fijar_reloj(ciclo.texto_hora(), ciclo.dia)
	hud.fijar_recursos(jugador.inventario)
	hud.fijar_fps(Engine.get_frames_per_second())


func _en_recurso_obtenido(recurso: String, cantidad: int) -> void:
	_total_recolectado[recurso] = int(_total_recolectado.get(recurso, 0)) + cantidad
	for s in scripts_agente:
		_llamar(s, "_al_golpear_recurso", [recurso, cantidad])
	if not _terminado and objetivo_cumplido():
		_terminar("victoria")


func _en_construido(construccion: UbBuilding, _coste: Dictionary) -> void:
	UbAudio.construccion()
	for s in scripts_agente:
		_llamar(s, "_al_construir", [construccion.receta_id])


func _en_ataque(animal: UbAnimal, dano: float) -> void:
	for s in scripts_agente:
		_llamar(s, "_al_atacado", [dano, animal])


func _en_deteccion(animal: UbAnimal) -> void:
	if animal.comportamiento != "presa":
		hud.avisar(UbI18n.texto("aviso_depredador", idioma()), UbUI.ALERTA)
		# La música de tensión entra en el mismo momento en que el depredador empieza a acechar.
		_tension = maxf(_tension, 0.65)
		UbAudio.fijar_tension(_tension)
	for s in scripts_agente:
		_llamar(s, "_al_detectar", [animal])


func _en_cambio_de_tamano() -> void:
	jugador.ajustar_camara()


# ---------------------------------------------------------------------------
# Objetivo y fin de partida
# ---------------------------------------------------------------------------

## Progreso del objetivo del diseño: {actual, objetivo}.
func progreso_objetivo() -> Dictionary:
	var o := datos.objetivo()
	match str(o.get("tipo", "sobrevivir")):
		"construir":
			var receta := str(o.get("receta", ""))
			var n := 0
			for c in constructor.construcciones:
				if c.receta_id == receta:
					n += 1
			return {"actual": n, "objetivo": int(o.get("cantidad", 1))}
		"recolectar":
			var recurso := str(o.get("recurso", "madera"))
			return {"actual": int(_total_recolectado.get(recurso, 0)), "objetivo": int(o.get("cantidad", 10))}
		_:
			return {"actual": snappedf(minutos_jugados, 0.1), "objetivo": float(o.get("minutos", 10.0))}
	return {}


func objetivo_cumplido() -> bool:
	var p := progreso_objetivo()
	return float(p.get("actual", 0.0)) >= float(p.get("objetivo", 1.0))


## Texto del objetivo para la interfaz, con el progreso entre paréntesis.
func texto_objetivo() -> String:
	var o := datos.objetivo()
	var p := progreso_objetivo()
	var objetivo := float(p.get("objetivo", 1.0))
	var texto := "%s (%s / %s)" % [str(o.get("descripcion", "")), _numero(p.get("actual", 0)), _numero(objetivo)]
	if str(o.get("tipo", "sobrevivir")) == "sobrevivir" and not o.has("descripcion"):
		texto = "Sobrevive %s min (%s / %s)" % [_numero(objetivo), _numero(p.get("actual", 0.0)), _numero(objetivo)]
	return texto


static func _numero(v: float) -> String:
	return str(int(v)) if absf(v - roundf(v)) < 0.05 else "%.1f" % v


func _terminar(resultado: String) -> void:
	if _terminado:
		return
	_terminado = true
	if resultado == "victoria":
		hud.avisar(UbI18n.texto("victoria", idioma()), UbUI.EXITO)
	terminado.emit(resultado)


# ---------------------------------------------------------------------------
# Construcción
# ---------------------------------------------------------------------------

## Abre el modo construcción con una receta; sin receta, muestra u oculta el panel.
func abrir_construccion(receta: String) -> Dictionary:
	if receta == "":
		return {"ok": true, "panel": hud.alternar_panel_construccion()}
	if not constructor.abrir(receta, UbAssets):
		return {"ok": false, "motivo": "receta_desconocida", "recetas": constructor.recetas.keys()}
	hud.abrir_construccion(constructor.recetas)
	return {"ok": true, "receta": receta}


func colocar() -> Dictionary:
	var r := constructor.colocar(UbAssets)
	hud.estado_construccion(constructor_estado())
	return r


func cerrar_construccion() -> void:
	constructor.cerrar()
	hud.cerrar_construccion()


func constructor_estado() -> Dictionary:
	var estado := {"activo": constructor.activo, "receta": constructor.receta_id, "valido": constructor.valido,
		"motivo": constructor.motivo, "faltante": constructor.faltante(), "rotacion": constructor.rotacion,
		"posicion": constructor.posicion_fantasma()}
	return estado


# ---------------------------------------------------------------------------
# Pausa y salida
# ---------------------------------------------------------------------------

func pausado() -> bool:
	return get_tree().paused


func pausar() -> void:
	get_tree().paused = true
	UbAudio.musica("ninguna")


func reanudar() -> void:
	get_tree().paused = false
	UbAudio.musica("calma")


## Guarda si hay ranura y devuelve el control al estudio.
func salir() -> Dictionary:
	var r := {"ok": true, "guardado": false}
	if ranura > 0:
		r = guardar(ranura)
		r["guardado"] = bool(r.get("ok", false))
	get_tree().paused = false
	UbAudio.silenciar()
	return r


# ---------------------------------------------------------------------------
# Guardado y carga
# ---------------------------------------------------------------------------

## Estado completo de la partida, listo para guardar en una de las tres ranuras.
func estado() -> Dictionary:
	var lista_nodos := []
	for n in nodos:
		if is_instance_valid(n):
			lista_nodos.append(n.a_dicc())
	var lista_animales := []
	for a in animales:
		if is_instance_valid(a):
			lista_animales.append(a.a_dicc())
	var estado_scripts := {}
	for i in range(scripts_agente.size()):
		var s: Node = scripts_agente[i]
		if is_instance_valid(s) and s.has_method("_al_guardar"):
			var guardado = s.call("_al_guardar")
			if guardado is Dictionary:
				estado_scripts[str(s.get_meta("ruta", "script_%d" % i))] = guardado
	return {"version": 1, "fecha_guardado": Time.get_datetime_string_from_system(), "minutos_jugados": minutos_jugados,
		"hora": ciclo.hora, "dia": ciclo.dia, "jugador": jugador.a_dicc(), "nodos": lista_nodos,
		"construcciones": constructor.a_dicc(), "animales": lista_animales, "total_recolectado": _total_recolectado,
		"scripts": estado_scripts}


func guardar(ranura_nueva: int = 0) -> Dictionary:
	if ranura_nueva > 0:
		ranura = ranura_nueva
	if ranura <= 0:
		return {"ok": false, "motivo": "sin_ranura"}
	var err := UbSave.guardar_json(UbSave.ranura_ruta(carpeta, ranura), estado())
	_acumulado_guardado = 0.0
	return {"ok": err == OK, "ranura": ranura, "error": error_string(err) if err != OK else ""}


## Restaura una partida guardada sobre el juego ya montado. Devuelve {ok, restaurados}.
func cargar_partida(ranura_nueva: int) -> Dictionary:
	var guardado = UbSave.cargar_json(UbSave.ranura_ruta(carpeta, ranura_nueva))
	if not guardado is Dictionary:
		return {"ok": false, "motivo": "ranura_vacia", "ranura": ranura_nueva}
	ranura = ranura_nueva
	var jugador_guardado: Dictionary = guardado.get("jugador", {})
	jugador.cargar(jugador_guardado)
	jugador.mover_a(jugador.global_position)
	minutos_jugados = float(guardado.get("minutos_jugados", 0.0))
	ciclo.dia = int(guardado.get("dia", 1))
	ciclo.hora = float(guardado.get("hora", ciclo.hora))
	ciclo.actualizar()
	_total_recolectado = guardado.get("total_recolectado", {})
	# Nodos: se restaura el estado buscando por identificador.
	var por_id := {}
	for n in nodos:
		if is_instance_valid(n):
			por_id[n.id] = n
	for d in guardado.get("nodos", []):
		if por_id.has(str(d.get("id", ""))):
			por_id[str(d["id"])].cargar(d)
	# Animales: si el diseño cambió, se conservan los que sigan existiendo.
	var animales_por_id := {}
	for a in animales:
		if is_instance_valid(a):
			animales_por_id[a.id] = a
	for d in guardado.get("animales", []):
		var id := str(d.get("id", ""))
		if animales_por_id.has(id):
			animales_por_id[id].cargar(d)
		elif d.has("especie") and d.has("salud") and int(d.get("salud", {}).get("actual", 0)) > 0:
			var grupo: Dictionary = UbGameData.ESPECIES_BASE.get(str(d["especie"]), UbGameData.ESPECIES_BASE["lobo"]).duplicate(true)
			grupo["especie"] = str(d["especie"])
			_crear_animal(Vector3(0, 0, 0), grupo).cargar(d)
	constructor.cargar(guardado.get("construcciones", []), UbAssets)
	var estado_scripts: Dictionary = guardado.get("scripts", {})
	for s in scripts_agente:
		var ruta := str(s.get_meta("ruta", ""))
		if estado_scripts.has(ruta):
			_llamar(s, "_al_cargar", [estado_scripts[ruta]])
	_refrescar_hud()
	hud.fijar_salud(jugador.salud.actual, jugador.salud.maxima)
	hud.fijar_objetivo(texto_objetivo())
	return {"ok": true, "ranura": ranura, "nodos": por_id.size(), "animales": animales.size()}


# ---------------------------------------------------------------------------
# Entidades (herramientas entity_* del agente)
# ---------------------------------------------------------------------------

## Entidades que el agente creó con sus herramientas y que deben reaparecer en cada
## partida. La siembra automática no se guarda: se regenera con la semilla del mundo.
func _entidades_del_diseno() -> Array:
	if not datos.doc.get("entidades") is Array:
		datos.doc["entidades"] = []
	return datos.doc["entidades"]


func _crear_entidades_del_diseno() -> void:
	for e in _entidades_del_diseno():
		var p: Variant = _vector3(e.get("posicion", [0, 0, 0]))
		var tipo := str(e.get("tipo", ""))
		var parametros: Dictionary = e.get("parametros", {})
		if tipo == "animal":
			_crear_animal(p, _parametros_animal(parametros), str(e.get("id", "")))
		elif tipo == "modelo":
			_crear_modelo(p, parametros, str(e.get("id", "")))
		elif datos.nodos().has(tipo):
			_crear_nodo(tipo, p, datos.nodos()[tipo], int(parametros.get("variante", 0)), str(e.get("id", "")))


## Parámetros completos de un animal a partir de la especie y los del agente.
func _parametros_animal(parametros: Dictionary) -> Dictionary:
	var p := datos.especie_parametros(str(parametros.get("especie", "tigre")))
	for k in parametros.keys():
		p[str(k)] = parametros[k]
	return p


## Crea una entidad. tipo: un nodo del diseño (arbol, roca…), "animal" o "modelo".
## posicion es [x, y, z] en coordenadas del mundo (y se ignora: se apoya en el terreno).
func crear_entidad(tipo: String, posicion, parametros: Dictionary = {}) -> Dictionary:
	var p: Variant = _vector3(posicion)
	if p == null:
		return {"ok": false, "motivo": "posicion_invalida"}
	p.y = terreno.get_altura(p.x, p.z)
	if not terreno.dentro(p.x, p.z):
		return {"ok": false, "motivo": "fuera_del_mundo", "tamano": terreno.tamano}
	_contador_entidades += 1
	var id := "entidad_%d" % _contador_entidades
	var nodo: Node3D
	if tipo == "animal":
		nodo = _crear_animal(p, _parametros_animal(parametros), id)
	elif tipo == "modelo":
		nodo = _crear_modelo(p, parametros, id)
		if nodo == null:
			return {"ok": false, "motivo": "asset_no_disponible", "asset": str(parametros.get("asset", ""))}
	elif datos.nodos().has(tipo):
		nodo = _crear_nodo(tipo, p, datos.nodos()[tipo], int(parametros.get("variante", 0)), id)
	else:
		return {"ok": false, "motivo": "tipo_desconocido", "tipos": datos.nodos().keys() + ["animal", "modelo"]}
	var guardado := {"id": id, "tipo": tipo, "posicion": [p.x, p.y, p.z], "parametros": parametros.duplicate(true)}
	_entidades_del_diseno().append(guardado)
	return {"ok": true, "id": id, "tipo": tipo, "posicion": [p.x, p.y, p.z]}


func _crear_modelo(p: Vector3, parametros: Dictionary, id: String) -> Node3D:
	var instancia := UbAssets.modelo(str(parametros.get("asset", "")))
	if instancia == null:
		return null
	instancia.position = p
	instancia.scale = Vector3.ONE * float(parametros.get("escala", 1.0))
	instancia.rotation.y = float(parametros.get("rotacion", 0.0))
	add_child(instancia)
	entidades[id] = instancia
	return instancia


func mover_entidad(id: String, posicion) -> Dictionary:
	var p: Variant = _vector3(posicion)
	if p == null:
		return {"ok": false, "motivo": "posicion_invalida"}
	if id == "jugador":
		jugador.mover_a(Vector3(p.x, terreno.get_altura(p.x, p.z), p.z))
		return {"ok": true, "id": id, "posicion": [jugador.global_position.x, jugador.global_position.y, jugador.global_position.z]}
	if not entidades.has(id) or not is_instance_valid(entidades[id]):
		return {"ok": false, "motivo": "entidad_desconocida", "id": id}
	var n: Node3D = entidades[id]
	p.y = terreno.get_altura(p.x, p.z)
	n.position = p
	if n is UbAnimal:
		(n as UbAnimal).hogar = p
	_actualizar_en_diseno(id, "posicion", [p.x, p.y, p.z])
	return {"ok": true, "id": id, "posicion": [p.x, p.y, p.z]}


## Cambia parámetros de una entidad existente (recurso, vida, especie, escala…).
func configurar_entidad(id: String, parametros: Dictionary) -> Dictionary:
	if not entidades.has(id) or not is_instance_valid(entidades[id]):
		return {"ok": false, "motivo": "entidad_desconocida", "id": id}
	var n: Node = entidades[id]
	var aplicados := []
	for k in parametros.keys():
		var clave := str(k)
		if clave == "posicion":
			continue
		if n is UbAnimal and clave in ["comportamiento", "velocidad", "dano", "radio_deteccion", "angulo_vision",
				"radio_ataque", "intervalo_ataque", "distancia_acecho", "umbral_huida", "radio_hogar"]:
			n.set(clave, parametros[k])
			aplicados.append(clave)
		elif n is UbResourceNode and clave in ["vida"]:
			(n as UbResourceNode).vida = clampi(int(parametros[k]), 0, (n as UbResourceNode).vida_maxima)
			aplicados.append(clave)
		elif not n is UbResourceNode and not n is UbAnimal and clave == "escala":
			(n as Node3D).scale = Vector3.ONE * float(parametros[k])
			aplicados.append(clave)
	_actualizar_en_diseno(id, "parametros", parametros)
	return {"ok": not aplicados.is_empty() or parametros.is_empty(), "id": id, "aplicados": aplicados}


func borrar_entidad(id: String) -> Dictionary:
	if not entidades.has(id) or not is_instance_valid(entidades[id]):
		return {"ok": false, "motivo": "entidad_desconocida", "id": id}
	var n: Node = entidades[id]
	entidades.erase(id)
	n.queue_free()
	if n is UbResourceNode:
		nodos.erase(n)
	elif n is UbAnimal:
		animales.erase(n)
	var lista := _entidades_del_diseno()
	for i in range(lista.size()):
		if str(lista[i].get("id", "")) == id:
			lista.remove_at(i)
			break
	return {"ok": true, "id": id}


func listar_entidades(tipo: String = "") -> Array:
	var out := []
	if tipo in ["", "jugador"]:
		out.append({"id": "jugador", "tipo": "jugador", "posicion": [jugador.global_position.x, jugador.global_position.y, jugador.global_position.z]})
	for id in entidades.keys():
		var n: Node = entidades[id]
		if not is_instance_valid(n):
			continue
		var t := "animal" if n is UbAnimal else ("modelo" if not n is UbResourceNode else (n as UbResourceNode).tipo)
		if tipo == "" or tipo == t:
			out.append({"id": id, "tipo": t, "posicion": [(n as Node3D).position.x, (n as Node3D).position.y, (n as Node3D).position.z]})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["id"]) < str(b["id"]))
	return out


func obtener_entidad(id: String) -> Dictionary:
	if id == "jugador":
		return (info() as Dictionary)["jugador"]
	if not entidades.has(id) or not is_instance_valid(entidades[id]):
		return {"ok": false, "motivo": "entidad_desconocida", "id": id}
	var n: Node = entidades[id]
	var d := {"id": id, "posicion": [(n as Node3D).position.x, (n as Node3D).position.y, (n as Node3D).position.z]}
	if n is UbAnimal:
		var a := n as UbAnimal
		d.merge({"tipo": "animal", "especie": a.especie, "comportamiento": a.comportamiento, "estado": a.estado_nombre(),
			"salud": a.salud.actual, "velocidad": a.velocidad, "radio_deteccion": a.radio_deteccion, "dano": a.dano}, true)
	elif n is UbResourceNode:
		var r := n as UbResourceNode
		d.merge({"tipo": r.tipo, "recurso": r.recurso, "vida": r.vida, "agotado": r.agotado}, true)
	else:
		d.merge({"tipo": "modelo", "triangulos": UbAssets.contar_triangulos(n),
			"sin_material": UbAssets.mallas_sin_material(n)}, true)
	return d


## Guarda un cambio de una entidad en el documento de diseño para que persista.
func _actualizar_en_diseno(id: String, clave: String, valor) -> void:
	for e in _entidades_del_diseno():
		if str(e.get("id", "")) == id:
			if clave == "parametros" and e.get("parametros") is Dictionary:
				(e["parametros"] as Dictionary).merge(valor, true)
			else:
				e[clave] = valor


static func _vector3(valor) -> Variant:
	if valor is Vector3:
		return valor
	if valor is Array and valor.size() == 3:
		var v := Vector3.ZERO
		for i in range(3):
			if not (valor[i] is float or valor[i] is int):
				return null
			v[i] = float(valor[i])
		return v
	return null


# ---------------------------------------------------------------------------
# Consultas para el agente (game_errors, game_capture, verificación 8.3)
# ---------------------------------------------------------------------------

## Resumen del estado actual de la partida.
func info() -> Dictionary:
	var lista_animales := []
	for a in animales:
		if is_instance_valid(a):
			lista_animales.append({"id": a.id, "especie": a.especie, "comportamiento": a.comportamiento,
				"estado": a.estado_nombre(), "vida": a.salud.actual,
				"posicion": [snappedf(a.global_position.x, 0.1), snappedf(a.global_position.y, 0.1), snappedf(a.global_position.z, 0.1)]})
	var activos := 0
	for n in nodos:
		if is_instance_valid(n) and not n.agotado:
			activos += 1
	return {"nombre": datos.nombre(), "montado": montado, "pausado": get_tree().paused,
		"jugador": {"posicion": [snappedf(jugador.global_position.x, 0.1), snappedf(jugador.global_position.y, 0.1), snappedf(jugador.global_position.z, 0.1)],
			"salud": jugador.salud.actual, "salud_maxima": jugador.salud.maxima, "inventario": jugador.inventario.a_dicc()},
		"tiempo": {"hora": snappedf(ciclo.hora, 0.01), "dia": ciclo.dia, "fase": ciclo.fase, "minutos_jugados": snappedf(minutos_jugados, 0.1)},
		"objetivo": progreso_objetivo().merged({"texto": texto_objetivo(), "cumplido": objetivo_cumplido()}, true),
		"construcciones": constructor.construcciones.size(), "recursos_activos": activos, "animales": lista_animales,
		"calidad": UbQuality.nivel, "fps": Engine.get_frames_per_second(), "tension": snappedf(_tension, 0.05),
		"resultado": "victoria" if _terminado and objetivo_cumplido() else ("derrota" if _terminado else "")}


## Superficies visibles que han quedado sin material (deben ser cero).
func nodos_sin_material() -> Array:
	var out := []
	for hijo in get_children():
		if hijo is Node3D:
			var n := UbAssets.mallas_sin_material(hijo)
			if n > 0:
				out.append({"nodo": String(hijo.name), "superficies": n})
	return out


## True si algún depredador está observando o acechando al jugador.
func depredador_acechando() -> bool:
	for a in animales:
		if is_instance_valid(a) and a.acecha() and a.comportamiento != "presa":
			return true
	return false


## Guarda una captura de la vista actual en un PNG. Sin renderizador (modo headless)
## no hay imagen que capturar y se informa del motivo.
func capturar(ruta: String) -> Dictionary:
	if DisplayServer.get_name() == "headless" or get_viewport() == null:
		return {"ok": false, "motivo": "sin_render"}
	var textura := get_viewport().get_texture()
	var img := textura.get_image() if textura != null else null
	if img == null or img.is_empty():
		return {"ok": false, "motivo": "sin_render"}
	var err := img.save_png(ruta)
	return {"ok": err == OK, "ruta": ruta, "ancho": img.get_width(), "alto": img.get_height(), "error": error_string(err) if err != OK else ""}


## Escribe una entrada de entrada para el jugador (herramienta game_input del agente).
##   mover       [x, y]      dirección mantenida (x derecha, y adelante), longitud máxima 1
##   mirar       [dx, dy]    giro de cámara de una vez, en unidades de interfaz
##   correr      bool        mantener la carrera
##   recolectar  bool        mantener el golpe de recolección
##   construir   receta      abrir el modo construcción con una receta
##   rotar / colocar / cancelar        acciones de un solo uso
func inyectar(accion: String, valor) -> Dictionary:
	var e := jugador.entrada
	match accion:
		"mover":
			var v = _vector2(valor)
			if v == null:
				return {"ok": false, "motivo": "valor_invalido"}
			e.movimiento = (v as Vector2).limit_length(1.0)
		"mirar":
			var v = _vector2(valor)
			if v == null:
				return {"ok": false, "motivo": "valor_invalido"}
			e.mirar += v
		"correr":
			e.correr = bool(valor)
		"recolectar":
			e.recolectar = bool(valor)
		"construir":
			return abrir_construccion(str(valor))
		"rotar", "colocar", "cancelar":
			e.pulsar(accion)
		_:
			return {"ok": false, "motivo": "accion_desconocida", "acciones": ["mover", "mirar", "correr", "recolectar", "construir", "rotar", "colocar", "cancelar"]}
	return {"ok": true, "accion": accion}


static func _vector2(valor) -> Variant:
	if valor is Vector2:
		return valor
	if valor is Array and valor.size() == 2 and (valor[0] is float or valor[0] is int) and (valor[1] is float or valor[1] is int):
		return Vector2(float(valor[0]), float(valor[1]))
	return null
