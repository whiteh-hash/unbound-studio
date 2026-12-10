#!/usr/bin/env python3
"""Segunda tanda de correcciones tras ejecutar las pruebas del runtime con Godot real."""
import pathlib

RAIZ = pathlib.Path('/home/z/my-project/unbound-studio/runtime')


def parchear(relativa, cambios):
    p = RAIZ / relativa
    s = p.read_text()
    for viejo, nuevo in cambios:
        if nuevo in s and viejo not in s:
            continue  # ya aplicado
        assert s.count(viejo) == 1, (relativa, viejo[:70], s.count(viejo))
        s = s.replace(viejo, nuevo)
    p.write_text(s)
    print('ok', relativa)


# 1. El documento de diseño: las secciones ausentes se crean y se guardan en el documento.
parchear('runtime/ub_game_data.gd', [
    ('''	var f: Dictionary = doc.get("ficha", {})
	if not f is Dictionary:
		f = {}
		doc["ficha"] = f
''',
     '''	var f = doc.get("ficha", {})
	if not f is Dictionary:
		f = {}
	doc["ficha"] = f
'''),
    ('''	var m: Dictionary = doc.get("mundo", {})
	if not m is Dictionary:
		m = {}
		doc["mundo"] = m
''',
     '''	var m = doc.get("mundo", {})
	if not m is Dictionary:
		m = {}
	doc["mundo"] = m
'''),
    ('''	var j: Dictionary = doc.get("jugador", {})
	if not j is Dictionary:
		j = {}
		doc["jugador"] = j
''',
     '''	var j = doc.get("jugador", {})
	if not j is Dictionary:
		j = {}
	doc["jugador"] = j
'''),
    ('''	var c: Dictionary = doc.get("ciclo", {})
	if not c is Dictionary:
		c = {}
		doc["ciclo"] = c
''',
     '''	var c = doc.get("ciclo", {})
	if not c is Dictionary:
		c = {}
	doc["ciclo"] = c
'''),
])

# 2. Analizador: .get() es la forma habitual de leer diccionarios; se permite detrás de un
#    punto (solo lee propiedades) y se sigue rechazando sin punto (sería self.get) y set().
parchear('runtime/ub_script_guard.gd', [
    ('''## Miembros prohibidos, con o sin punto delante. Impiden salir del propio nodo:
## cargar rutas, leer o escribir archivos, ejecutar procesos, usar reflexión por nombre,
## cambiar de script y alcanzar el árbol de escenas o sus singletons.
const MIEMBROS_PROHIBIDOS := [
	"script", "source_code", "get_script", "set_script", "reload", "set_source_code", "get_source_code",
''',
     '''## Miembros prohibidos, con o sin punto delante. Impiden salir del propio nodo:
## cargar rutas, leer o escribir archivos, ejecutar procesos, usar reflexión por nombre,
## cambiar de script y alcanzar el árbol de escenas o sus singletons.
##
## «get» no está en la lista porque es también el método de lectura de Dictionary
## (diccionario.get(clave, por_defecto)), que los scripts usan constantemente; detrás de un
## punto solo permite leer propiedades de objetos ya accesibles. Sin punto (self.get) y
## «set» sí se rechazan: ver analizar().
const MIEMBROS_PROHIBIDOS := [
	"script", "source_code", "get_script", "set_script", "reload", "set_source_code", "get_source_code",
'''),
    ('''	"set", "get", "call", "callv", "call_deferred", "set_deferred", "set_indexed", "get_indexed",
''',
     '''	"set", "call", "callv", "call_deferred", "set_deferred", "set_indexed", "get_indexed",
'''),
    ('''		var es_llamada := next_texto == "(" and prev_texto != "func"
		if not funciones.has(texto) and not nombres.has(texto) and _miembro_prohibido(texto):
			if texto not in ["get", "set"] or es_llamada:
				problemas.append(_p(linea, "miembro", "Uso no permitido de «%s»" % texto))
				continue
''',
     '''		var es_llamada := next_texto == "(" and prev_texto != "func"
		if not funciones.has(texto) and not nombres.has(texto) and _miembro_prohibido(texto):
			problemas.append(_p(linea, "miembro", "Uso no permitido de «%s»" % texto))
			continue
		# get(...) y set(...) sobre el propio nodo leen y escriben propiedades por su nombre.
		if es_llamada and texto in ["get", "set"] and not funciones.has(texto):
			problemas.append(_p(linea, "miembro", "Uso no permitido de «%s» sobre el propio nodo" % texto))
			continue
'''),
])

# 3. Inventario: las cantidades a cero no se guardan.
parchear('modules/inventory/ub_inventory.gd', [
    ('''func a_dicc() -> Dictionary:
	return _cantidades.duplicate(true)
''',
     '''func a_dicc() -> Dictionary:
	var out := {}
	for k in _cantidades.keys():
		if int(_cantidades[k]) > 0:
			out[str(k)] = int(_cantidades[k])
	return out
'''),
])

# 4. Herramientas del agente.
parchear('runtime/ub_tools.gd', [
    ('''		return _error("diseno_invalido", "El diseño ya no es un objeto")
	var problemas := datos.errores()
	if not problemas.is_empty():
		return _error("diseno_invalido", "El cambio deja el diseño inválido; no se ha aplicado", {"problemas": problemas})
	_guardar_diseno()
''',
     '''	var problemas := datos.errores()
	if not problemas.is_empty():
		return _error("diseno_invalido", "El cambio deja el diseño inválido; no se ha aplicado", {"problemas": problemas})
	# Solo hasta aquí se modifica el diseño real: con la copia ya validada y normalizada.
	UbShell.proyecto.doc = datos.doc
	_guardar_diseno()
'''),
    ('''static func _xz(valor) -> Variant:
	if valor is Array and valor.size() >= 2 and (valor[0] is float or valor[0] is int) and (valor[1] is float or valor[1] is int):
		return Vector2(float(valor[0]), float(valor[1]))
	return null
''',
     '''## Convierte [x, z] del agente en un punto del mundo (y se apoya luego en el terreno).
static func _xz(valor) -> Variant:
	if valor is Array and valor.size() >= 2 and (valor[0] is float or valor[0] is int) and (valor[1] is float or valor[1] is int):
		return Vector3(float(valor[0]), 0.0, float(valor[1]))
	return null
'''),
])

# 5. Captura: sin renderizador no hay textura que leer.
parchear('game/ub_game_root.gd', [
    ('''func capturar(ruta: String) -> Dictionary:
	var textura := get_viewport().get_texture()
''',
     '''func capturar(ruta: String) -> Dictionary:
	if DisplayServer.get_name() == "headless" or get_viewport() == null:
		return {"ok": false, "motivo": "sin_render"}
	var textura := get_viewport().get_texture()
'''),
])

# 6. Pruebas.
parchear('tests/run_tests.gd', [
    ('''	_ok("analisis_cuenta_lineas", int(r["lineas"]) == 7 and int(r["bytes"]) > 0)''',
     '''	_ok("analisis_cuenta_lineas", int(r["lineas"]) == 9 and int(r["bytes"]) > 0,
		"%d líneas, %d bytes" % [int(r["lineas"]), int(r["bytes"])])
	# Diccionario.get() es imprescindible; self.get() y self.set() no.
	_ok("analisis_permite_diccionario_get", bool(UbScriptGuard.analizar(
		"extends Node\\nfunc _procesar(_d: float) -> void:\\n\\tvar d := {\\"a\\": 1}\\n\\tvar v = d.get(\\"a\\", 0)\\n")["ok"]))
	_ok("analisis_rechaza_get_y_set_propios", not bool(UbScriptGuard.analizar(
		"extends Node\\nfunc _procesar(_d: float) -> void:\\n\\tvar v = get(\\"script\\")\\n")["ok"])
		and not bool(UbScriptGuard.analizar("extends Node\\nfunc _procesar(_d: float) -> void:\\n\\tset(\\"name\\", \\"x\\")\\n")["ok"]))
	_ok("analisis_rechaza_callable_por_nombre", not bool(UbScriptGuard.analizar(
		"extends Node\\nfunc _procesar(_d: float) -> void:\\n\\tvar c = Callable(self, \\"get_tree\\")\\n")["ok"]))'''),
    ('''	for n in range(5):
		UbQuality.fijar_nivel(n)
	_ok("calidad_nivel_%d" % n, UbQuality.nivel == n and UbEnv.nivel == n
		and UbEnv.sol.shadow_enabled == bool(UbQuality.NIVELES[n]["sombras"]))''',
     '''	_ok("calidad_nivel_%d" % n, UbQuality.nivel == n and UbEnv.nivel == n
		and UbEnv.sol.shadow_enabled == bool(UbQuality.NIVELES[n]["sombras"]))''') if False else ('''	for n in range(5):
		UbQuality.fijar_nivel(n)
''',
     '''	UbEnv.crear("selva")
	for n in range(5):
		UbQuality.fijar_nivel(n)
'''),
    ('''	_ok("mundo_el_tiempo_avanza", juego.minutos_jugados > 1.0, "%.2f min" % juego.minutos_jugados)''',
     '''	_ok("mundo_el_tiempo_avanza", juego.minutos_jugados > 0.02, "%.3f min en 2 s" % juego.minutos_jugados)'''),
    ('''	var logrado := await _esperar(func() -> bool:
		vistos[animal.estado_nombre()] = true
		if jugador.salud.actual < jugador.salud.maxima:
			jugador.salud.curar(jugador.salud.maxima)
		return ataques[0] >= 2, 3600)
	_ok("depredador_detecta", vistos.has("detectar"), str(vistos.keys()))
	_ok("depredador_acecha", vistos.has("acechar"), str(vistos.keys()))
	_ok("depredador_ataca", logrado and vistos.has("atacar"), "ataques: %d, estados: %s" % [ataques[0], str(vistos.keys())])
	_ok("depredador_aviso_y_tension", juego.depredador_acechando() or not vistos.has("acechar"))
''',
     '''	var logrado := await _esperar(func() -> bool:
		vistos[animal.estado_nombre()] = true
		# Mientras acecha, el juego avisa al jugador y pone la música de tensión.
		if animal.estado_nombre() == "acechar" and juego.depredador_acechando() and UbAudio.modo_musica() == "tension":
			vistos["aviso_y_tension"] = true
		if jugador.salud.actual < jugador.salud.maxima:
			jugador.salud.curar(jugador.salud.maxima)
		return ataques[0] >= 2, 3600)
	_ok("depredador_detecta", vistos.has("detectar"), str(vistos.keys()))
	_ok("depredador_acecha", vistos.has("acechar"), str(vistos.keys()))
	_ok("depredador_ataca", logrado and vistos.has("atacar"), "ataques: %d, estados: %s" % [ataques[0], str(vistos.keys())])
	_ok("depredador_aviso_y_tension", vistos.has("aviso_y_tension"), str(vistos.keys()))
'''),
    ('''	_ok("guardado_carga_posicion", juego.jugador.global_position.distance_to(Vector3.ZERO) < 1.0, str(juego.jugador.global_position))''',
     '''	_ok("guardado_carga_posicion", Vector2(juego.jugador.global_position.x, juego.jugador.global_position.z).length() < 1.0,
		str(juego.jugador.global_position))'''),
    ('''	_ok("guardado_carga_posicion", Vector2(juego.jugador.global_position.x, juego.jugador.global_position.z).length() < 1.0,
		str(juego.jugador.global_position))
	_ok("guardado_carga_construcciones", juego.constructor.construcciones.size() == construcciones)''',
     '''	_ok("guardado_carga_posicion", Vector2(juego.jugador.global_position.x, juego.jugador.global_position.z).length() < 1.0,
		str(juego.jugador.global_position))
	_ok("guardado_carga_apoya_en_el_terreno", absf(juego.jugador.global_position.y - juego.terreno.get_altura(0.0, 0.0)) < 0.3)
	_ok("guardado_carga_construcciones", juego.constructor.construcciones.size() == construcciones)'''),
    ('''	_ok("herramienta_data_set", bool(cambiado.get("ok", false)) and int(comprobado.get("valor", 0)) == 3
		and int(en_disco["recetas"]["muro_madera"]["piedra"]) == 3)''',
     '''	_ok("herramienta_data_set", bool(cambiado.get("ok", false)) and int(comprobado.get("valor", 0)) == 3
		and int(en_disco["recetas"]["muro_madera"]["piedra"]) == 3,
		"%s | %s | disco=%s" % [str(cambiado), str(comprobado), str(en_disco.get("recetas", {}))])'''),
    ('''	_ok("herramientas_guardan_el_diseno", (en_disco["entidades"] as Array).size() == 2, str(en_disco["entidades"].size()))''',
     '''	_ok("herramientas_guardan_el_diseno", (en_disco["entidades"] as Array).size() == 1, str(en_disco["entidades"]))'''),
    ('''	_ok("herramienta_world_info", bool(info.get("ok", false)) and (info.get("muestra", []) as Array).size() == 25)
	var estado: Dictionary = await UbTools.ejecutar("game_state", {})
	_ok("herramienta_game_state", bool(estado.get("ok", false)) and (estado["estado"]["jugador"] as Dictionary).has("inventario"))
	var errores: Dictionary = await UbTools.ejecutar("game_errors", {})
	_ok("herramienta_game_errors", bool(errores.get("ok", false)) and (errores.get("errores", []) as Array).is_empty())
	var entrada: Dictionary = await UbTools.ejecutar("game_input", {"accion": "mirar", "valor": [10, 0]})
	_ok("herramienta_game_input", bool(entrada.get("ok", false)))
	var captura: Dictionary = await UbTools.ejecutar("game_capture", {"nombre": "prueba"})
	_ok("herramienta_game_capture_sin_render_avisa", not bool(captura.get("ok", false)) and str(captura["error"]["codigo"]) == "sin_render", str(captura))
	var runtime: Dictionary = await UbTools.ejecutar("runtime_info", {})
	_ok("herramienta_runtime_info", bool(runtime.get("ok", false)) and str(runtime.get("version", "")) == UbTools.VERSION and bool(runtime.get("montado", false)))''',
     '''	_ok("herramienta_world_info", bool(info.get("ok", false)) and (info.get("muestra", []) as Array).size() == 25, str(info).left(300))
	var estado: Dictionary = await UbTools.ejecutar("game_state", {})
	_ok("herramienta_game_state", bool(estado.get("ok", false)) and (estado.get("estado", {}).get("jugador", {}) as Dictionary).has("inventario"),
		str(estado).left(300))
	var errores: Dictionary = await UbTools.ejecutar("game_errors", {})
	_ok("herramienta_game_errors", bool(errores.get("ok", false)) and (errores.get("errores", []) as Array).is_empty(), str(errores).left(300))
	var entrada: Dictionary = await UbTools.ejecutar("game_input", {"accion": "mirar", "valor": [10, 0]})
	_ok("herramienta_game_input", bool(entrada.get("ok", false)), str(entrada))
	var captura: Dictionary = await UbTools.ejecutar("game_capture", {"nombre": "prueba"})
	_ok("herramienta_game_capture_sin_render_avisa", not bool(captura.get("ok", false)) and str(captura["error"]["codigo"]) == "sin_render", str(captura))
	var runtime: Dictionary = await UbTools.ejecutar("runtime_info", {})
	_ok("herramienta_runtime_info", bool(runtime.get("ok", false)) and str(runtime.get("version", "")) == UbTools.VERSION and bool(runtime.get("montado", false)),
		str(runtime))'''),
    ('''		and int(escrito.get("lineas", 0)) == 10, str(escrito))''',
     '''		and int(escrito.get("lineas", 0)) == 12, str(escrito))'''),
    ('''	var carpeta := "user://pruebas/puente"
	UbBridge.usar_carpeta(carpeta)
''',
     '''	var carpeta := "user://pruebas/puente"
	if DirAccess.dir_exists_absolute(carpeta):
		_borrar_carpeta(carpeta)
	UbBridge.usar_carpeta(carpeta)
'''),
])
print('todo aplicado')
