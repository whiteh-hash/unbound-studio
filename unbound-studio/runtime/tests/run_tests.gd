extends Node
## Pruebas automáticas del runtime de Unbound Studio.
##
##   godot --headless --path runtime --fixed-fps 60 res://tests/pruebas.tscn
##
## Cubren los módulos de la sección 7.1, el análisis de scripts (7.3), las herramientas
## del agente (8.2), el puente, los menús obligatorios (11) y, al final, la verificación
## completa de la sección 8.3. Termina con código 0 si pasan todas y 1 si falla alguna.
## La última línea de salida es «UB_PRUEBAS {...}» con el detalle de cada prueba.

## Ejemplo de documento de diseño de la sección 12, tal cual aparece en la especificación.
const EJEMPLO_ESPECIFICACION := """{"ficha": {"nombre": "Selva Salvaje", "logo": "logo.png", "orientacion": "horizontal", "camara": "tercera_persona", "calidad": "media", "idiomas": ["es","en"]}, "plantilla": "supervivencia_mundo_abierto", "mundo": {"tamano": 1024, "bioma": "selva"}, "recursos": ["madera","piedra"], "recetas": {"muro_madera": {"madera": 5, "piedra": 2}}, "animales": [{"especie":"tigre","comportamiento":"acechador","cantidad":4},{"especie":"leon","comportamiento":"manada","cantidad":3}], "assets": [{"id":"suelo_selva","tipo":"textura"},{"id":"tigre","tipo":"animal_animado"},{"id":"hacha","tipo":"objeto_estatico"}], "scripts": ["scripts/lluvia_tropical.gd"]}"""

var _pruebas: Array = []
var _carpeta := ""
var _fotogramas := 0


func _ready() -> void:
	_todo()


func _todo() -> void:
	var inicio := Time.get_ticks_msec()
	# La raíz termina de montar sus hijos antes de que las pruebas añadan los suyos.
	await get_tree().process_frame
	await _seccion("datos", _datos)
	await _seccion("inventario", _inventario)
	await _seccion("salud", _salud)
	await _seccion("analisis_de_scripts", _analisis)
	await _seccion("assets", _assets)
	await _seccion("ciclo_y_calidad", _ciclo_y_calidad)
	await _seccion("mundo", _mundo)
	await _seccion("recoleccion", _recoleccion)
	await _seccion("construccion", _construccion)
	await _seccion("depredador", _depredador)
	await _seccion("guardado", _guardado)
	await _seccion("herramientas", _herramientas)
	await _seccion("script_del_agente", _script_del_agente)
	await _seccion("puente", _puente)
	await _seccion("menus", _menus)
	await _seccion("verificacion_8_3", _verificacion)
	var aprobadas := 0
	for p in _pruebas:
		if bool(p["ok"]):
			aprobadas += 1
	var informe := {"ok": aprobadas == _pruebas.size(), "aprobadas": aprobadas, "total": _pruebas.size(),
		"duracion_ms": Time.get_ticks_msec() - inicio, "pruebas": _pruebas}
	var f := FileAccess.open("user://informe_pruebas.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(informe, "\t"))
		f.close()
	print("UB_PRUEBAS " + JSON.stringify(informe))
	get_tree().quit(0 if bool(informe["ok"]) else 1)


## Ejecuta una sección y comprueba además que el motor no haya registrado errores.
func _seccion(nombre: String, accion: Callable) -> void:
	UbBridge.limpiar_errores()
	var arranque := Time.get_ticks_msec()
	print("SECCION %s" % nombre)
	await accion.call()
	var errores := UbBridge.errores()
	print("SECCION %s terminada en %d ms" % [nombre, Time.get_ticks_msec() - arranque])
	_ok("sin_errores_del_motor_%s" % nombre, errores.is_empty(), str(errores.slice(0, 3)))


func _ok(nombre: String, condicion: bool, detalle: String = "") -> void:
	_pruebas.append({"nombre": nombre, "ok": condicion, "detalle": detalle})
	if not condicion:
		print("FALLO: %s — %s" % [nombre, detalle])


## Espera fotogramas de física hasta que se cumpla la condición.
func _esperar(condicion: Callable, fotogramas: int) -> bool:
	for _i in range(fotogramas):
		if condicion.call():
			return true
		await get_tree().physics_frame
	return bool(condicion.call())


func _avanzar(fotogramas: int) -> void:
	for _i in range(fotogramas):
		await get_tree().physics_frame


# ---------------------------------------------------------------------------
# Documento de diseño
# ---------------------------------------------------------------------------

func _datos() -> void:
	var d := UbGameData.desde_json(EJEMPLO_ESPECIFICACION)
	_ok("diseno_nombre", d != null and d.nombre() == "Selva Salvaje", d.nombre() if d != null else "null")
	var recetas := d.recetas()
	_ok("diseno_receta_especificacion", int(recetas["muro_madera"]["coste"]["madera"]) == 5
		and int(recetas["muro_madera"]["coste"]["piedra"]) == 2, str(recetas["muro_madera"]["coste"]))
	var animales := d.animales()
	_ok("diseno_animales", animales.size() == 2 and int(animales[0]["cantidad"]) == 4
		and str(animales[1]["especie"]) == "leon" and float(animales[0]["dano"]) == 18.0)
	_ok("diseno_idiomas", d.idiomas() == PackedStringArray(["es", "en"]))
	_ok("diseno_mundo", int(d.mundo("tamano", 0)) == 1024 and str(d.mundo("bioma", "")) == "selva")
	_ok("diseno_sin_errores", d.errores().is_empty(), str(d.errores()))

	var minimo := UbGameData.desde_json('{"ficha": {"nombre": "Prueba"}}')
	_ok("diseno_minimo_valido", minimo.errores().is_empty())
	_ok("diseno_rellena_por_defecto", int(minimo.mundo("tamano", 0)) == 512 and minimo.recetas().is_empty()
		and minimo.scripts().is_empty() and not minimo.avisos.is_empty(),
		"tamano=%s recetas=%d scripts=%d avisos=%d" % [str(minimo.mundo("tamano")), minimo.recetas().size(),
		minimo.scripts().size(), minimo.avisos.size()])

	var roto := UbGameData.desde_json('{"ficha": {"orientacion": "vertical"}, "plantilla": "plataformas"}')
	_ok("diseno_invalido_detectado", roto.errores().size() == 2, str(roto.errores()))
	_ok("diseno_json_roto", UbGameData.desde_json("[1, 2]") == null)

	var extra := UbGameData.desde_json('{"ficha": {"nombre": "X"}, "recetas": {"casa": {"coste": {"madera": 12}, "objeto": "refugio", "vida": 400}}}')
	var casa: Dictionary = extra.recetas()["casa"]
	_ok("diseno_receta_completa", str(casa["objeto"]) == "refugio" and float(casa["vida"]) == 400.0
		and int(casa["coste"]["madera"]) == 12)


# ---------------------------------------------------------------------------
# Módulos aislados
# ---------------------------------------------------------------------------

func _inventario() -> void:
	var inv := UbInventory.new()
	var cambios := [0]
	inv.cambiado.connect(func(_i: UbInventory) -> void: cambios[0] += 1)
	inv.agregar("madera", 7)
	inv.agregar("madera", 3)
	inv.agregar("piedra", 2)
	_ok("inventario_agregar", inv.cantidad("madera") == 10 and inv.total() == 12)
	_ok("inventario_avisa_cambio", int(cambios[0]) == 3, str(cambios[0]))
	var coste := {"madera": 5, "piedra": 2}
	_ok("inventario_puede_pagar", inv.puede_pagar(coste) and UbInventory.coste_valido(coste))
	_ok("inventario_paga_exacto", inv.pagar(coste) and inv.cantidad("madera") == 5 and inv.cantidad("piedra") == 0)
	_ok("inventario_no_paga_sin_recursos", not inv.pagar(coste) and inv.cantidad("madera") == 5)
	_ok("inventario_coste_invalido", not UbInventory.coste_valido({"madera": -1}) and not UbInventory.coste_valido({})
		and not UbInventory.coste_valido({"madera": 1.5}))
	_ok("inventario_quitar", inv.quitar("madera", 2) and not inv.quitar("madera", 10) and inv.cantidad("madera") == 3)
	inv.agregar("piedra", 4)
	var copia := UbInventory.new()
	copia.cargar(inv.a_dicc())
	_ok("inventario_guarda_y_carga", copia.cantidad("piedra") == 4 and copia.cantidad("madera") == 3
		and copia.ids() == PackedStringArray(["madera", "piedra"]))
	inv.vaciar()
	_ok("inventario_vacia", inv.total() == 0)


func _salud() -> void:
	var n := Node.new()
	get_tree().root.add_child(n)
	var salud := UbHealth.new()
	n.add_child(salud)
	salud.maxima = 100.0
	salud.actual = 100.0
	var recibidos := [0.0]
	var muertes := [0]
	salud.dano_recibido.connect(func(cantidad: float, _f: Node) -> void: recibidos[0] += cantidad)
	salud.murio.connect(func(_f: Node) -> void: muertes[0] += 1)
	var aplicado := salud.recibir_dano(30.0)
	_ok("salud_recibe_dano", is_equal_approx(aplicado, 30.0) and is_equal_approx(salud.actual, 70.0)
		and is_equal_approx(float(recibidos[0]), 30.0))
	salud.recibir_dano(500.0)
	_ok("salud_muere_una_vez", salud.muerto and int(muertes[0]) == 1 and salud.actual == 0.0)
	_ok("salud_muerto_no_regenera", is_zero_approx(salud.actual))
	salud.reiniciar()
	salud.recibir_dano(40.0)
	salud.curar(100.0)
	_ok("salud_cura_hasta_maximo", is_equal_approx(salud.actual, 100.0) and not salud.muerto)
	_ok("salud_porcentaje", is_equal_approx(salud.porcentaje(), 1.0))
	n.queue_free()


# ---------------------------------------------------------------------------
# Análisis de scripts (7.3)
# ---------------------------------------------------------------------------

func _analisis() -> void:
	var bueno := "extends Node\nvar _n: Node3D\nfunc _al_iniciar(juego) -> void:\n\t_n = Node3D.new()\n\tadd_child(_n)\n\tUb.avisar(Ub.texto(\"correr\"))\n\tvar v := Vector3(1, 2, 3)\n\tvar p := CPUParticles3D.new()\n\t_n.add_child(p)\n"
	var r := UbScriptGuard.analizar(bueno)
	_ok("analisis_acepta_script_valido", bool(r["ok"]), str(r["problemas"]))
	var prohibidos := {
		"archivo": "var f = FileAccess.open(\"/sdcard/datos.txt\", 1)",
		"cargaruta": "var s = load(\"res://modulo.gd\")",
		"arbol": "var t = get_tree()",
		"proceso": "OS.shell_open(\"https://ejemplo.org\")",
		"expresion": "var e = Expression.new()",
		"singleton": "var a = UbAssets.textura(\"suelo_hierba\")",
		"cadena_ruta": "var r = \"res://secreto.txt\"",
		"nodo_padre": "var p = get_parent()",
		"reflexion": "self.set(\"velocidad\", 99)",
		"script": "self.script = null",
		"directorio": "var d = DirAccess.open(\"user://\")",
		"http": "var h = HTTPClient.new()",
		"fuera_de_lista": "var c = ConfigFile.new()",
	}
	for nombre in prohibidos:
		var res := UbScriptGuard.analizar("extends Node\nfunc _procesar(delta: float) -> void:\n\t%s\n" % prohibidos[nombre])
		_ok("analisis_rechaza_%s" % nombre, not bool(res["ok"]), str(res["problemas"]))
	var ruta := UbScriptGuard.normalizar_ruta("lluvia_tropical")
	_ok("ruta_normaliza", bool(ruta["ok"]) and str(ruta["ruta"]) == "scripts/lluvia_tropical.gd", str(ruta))
	_ok("ruta_rechaza_espacios", not bool(UbScriptGuard.normalizar_ruta("dos palabras.gd")["ok"]))
	for mala in ["../x.gd", "/etc/x.gd", "scripts/../x.gd", "scripts/a/b.gd", "a:b.gd"]:
		var m := UbScriptGuard.normalizar_ruta(mala)
		_ok("ruta_rechaza_%s" % mala, not bool(m["ok"]), str(m))
	# Los agentes suelen escribir rutas de Godot: se aceptan y se normalizan a scripts/.
	_ok("ruta_normaliza_res", bool(UbScriptGuard.normalizar_ruta("res://x.gd")["ok"])
		and str(UbScriptGuard.normalizar_ruta("res://x.gd")["ruta"]) == "scripts/x.gd")
	_ok("ruta_normaliza_scripts", str(UbScriptGuard.normalizar_ruta("scripts/mi_script")["ruta"]) == "scripts/mi_script.gd")
	var grande := UbScriptGuard.analizar("# x\n".repeat(UbScriptGuard.TAMANO_MAX / 4 + 10))
	_ok("analisis_limite_de_tamano", not bool(grande["ok"]))
	_ok("analisis_cuenta_lineas", int(r["lineas"]) == 9 and int(r["bytes"]) > 0,
		"%d líneas, %d bytes" % [int(r["lineas"]), int(r["bytes"])])
	# Diccionario.get() es imprescindible; self.get() y self.set() no.
	_ok("analisis_permite_diccionario_get", bool(UbScriptGuard.analizar(
		"extends Node\nfunc _procesar(_d: float) -> void:\n\tvar d := {\"a\": 1}\n\tvar v = d.get(\"a\", 0)\n")["ok"]))
	_ok("analisis_rechaza_get_y_set_propios", not bool(UbScriptGuard.analizar(
		"extends Node\nfunc _procesar(_d: float) -> void:\n\tvar v = get(\"script\")\n")["ok"])
		and not bool(UbScriptGuard.analizar("extends Node\nfunc _procesar(_d: float) -> void:\n\tset(\"name\", \"x\")\n")["ok"]))
	_ok("analisis_rechaza_callable_por_nombre", not bool(UbScriptGuard.analizar(
		"extends Node\nfunc _procesar(_d: float) -> void:\n\tvar c = Callable(self, \"get_tree\")\n")["ok"]))


# ---------------------------------------------------------------------------
# Catálogo y generación de mallas
# ---------------------------------------------------------------------------

func _assets() -> void:
	var ids := UbAssets.catalogo.keys()
	_ok("assets_catalogo", ids.size() >= 12, str(ids.size()))
	var completos := true
	for id in ids:
		var a: Dictionary = UbAssets.datos(id)
		if str(a.get("licencia", "")) != "CC0" or str(a.get("autor", "")) == "" or str(a.get("url", "")) == "":
			completos = false
	_ok("assets_todos_con_licencia_autor_y_fuente", completos)
	_ok("assets_creditos_listos", UbAssets.creditos().size() == ids.size())
	var textura := UbAssets.textura("suelo_hierba")
	_ok("assets_textura_carga", textura != null and textura.get_width() > 0)
	var material := UbAssets.material_texturado("corteza", {"escala_uv": 0.5})
	_ok("assets_material_pbr", material is StandardMaterial3D and material.albedo_texture != null
		and material.normal_enabled)
	_ok("assets_falta_registrada", UbAssets.textura("no_existe") == null and not UbAssets.faltas.is_empty())

	var arbol := UbAssets.crear_arbol(1)
	get_tree().root.add_child(arbol)
	_ok("assets_arbol_con_material", UbAssets.mallas_sin_material(arbol) == 0 and UbAssets.contar_triangulos(arbol) > 0)
	var mallas := 0
	_contar(arbol, func(n: Node) -> void:
		if n is MeshInstance3D:
			mallas += 1)
	_ok("assets_arbol_pocas_llamadas_de_dibujo", mallas <= 2, str(mallas))
	arbol.queue_free()
	var roca := UbAssets.crear_roca(0)
	get_tree().root.add_child(roca)
	_ok("assets_roca_con_material", UbAssets.mallas_sin_material(roca) == 0)
	roca.queue_free()
	var bloque := UbAssets.crear_bloque({"objeto": "muro", "tamano": [2.0, 3.0, 0.4]})
	get_tree().root.add_child(bloque)
	_ok("assets_bloque_con_material", UbAssets.mallas_sin_material(bloque) == 0)
	bloque.queue_free()
	var planta := UbAssets.crear_vegetacion(0)
	get_tree().root.add_child(planta)
	_ok("assets_vegetacion", UbAssets.contar_triangulos(planta) > 0)
	planta.queue_free()
	var modelo := UbAssets.modelo("hacha")
	_ok("assets_modelo_gltf", modelo != null)
	if modelo != null:
		get_tree().root.add_child(modelo)
		_ok("assets_modelo_triangulos", UbAssets.contar_triangulos(modelo) == 3348, str(UbAssets.contar_triangulos(modelo)))
		modelo.queue_free()
	_ok("assets_cielo_hdri", UbAssets.cielo("cielo_selva") != null)


func _contar(nodo: Node, accion: Callable) -> void:
	accion.call(nodo)
	for h in nodo.get_children():
		_contar(h, accion)


# ---------------------------------------------------------------------------
# Ciclo de día y calidad
# ---------------------------------------------------------------------------

func _ciclo_y_calidad() -> void:
	_ok("ciclo_mediodia_mas_alto_que_medianoche", UbDayCycle.altura_sol(12.0) > UbDayCycle.altura_sol(0.0))
	_ok("ciclo_fases", UbDayCycle.fase_de(6.0) == "amanecer" and UbDayCycle.fase_de(14.0) == "dia"
		and UbDayCycle.fase_de(19.0) == "atardecer" and UbDayCycle.fase_de(23.0) == "noche")
	_ok("calidad_nivel_inicial", UbQuality.nivel_inicial("baja") == 1 and UbQuality.nivel_inicial("media") == 2
		and UbQuality.nivel_inicial("alta") == 3 and UbQuality.nivel_inicial("desconocida") == 2)
	UbEnv.crear("selva")
	for n in range(5):
		UbQuality.fijar_nivel(n)
		_ok("calidad_nivel_%d" % n, UbQuality.nivel == n and UbEnv.nivel == n
			and UbEnv.sol.shadow_enabled == bool(UbQuality.NIVELES[n]["sombras"]))
	var orbita := UbQuality.ajustes()
	_ok("calidad_la_minima_reduce_distancia", float(UbQuality.NIVELES[0]["distancia"]) < float(UbQuality.NIVELES[4]["distancia"])
		and float(UbQuality.NIVELES[0]["escala_render"]) < 1.0 and orbita.has("vegetacion"))


# ---------------------------------------------------------------------------
# Mundo montado
# ---------------------------------------------------------------------------

## Copia el proyecto de ejemplo a una carpeta de trabajo para no ensuciarlo.
func _preparar_copia() -> String:
	var destino := "user://pruebas/selva-salvaje"
	if DirAccess.dir_exists_absolute(destino):
		_borrar_carpeta(destino)
	DirAccess.make_dir_recursive_absolute(destino.path_join("scripts"))
	var origen := ProjectSettings.globalize_path("res://").path_join("../ejemplos/selva-salvaje")
	for relativo in ["diseno.json", "logo.png", "scripts/lluvia_tropical.gd"]:
		DirAccess.copy_absolute(origen.path_join(relativo), destino.path_join(relativo))
	return destino


func _borrar_carpeta(carpeta: String) -> void:
	for nombre in DirAccess.get_files_at(carpeta):
		DirAccess.remove_absolute(carpeta.path_join(nombre))
	for nombre in DirAccess.get_directories_at(carpeta):
		_borrar_carpeta(carpeta.path_join(nombre))
	DirAccess.remove_absolute(carpeta)


func _mundo() -> void:
	_carpeta = _preparar_copia()
	var cargado: Dictionary = UbShell.cargar_proyecto(_carpeta)
	_ok("proyecto_cargado", bool(cargado.get("ok", false)) and str(cargado.get("nombre", "")) == "Selva Salvaje", str(cargado))
	var montaje: Dictionary = await UbShell.iniciar_partida(0, false)
	_ok("partida_montada", bool(montaje.get("ok", false)), str(montaje))
	var juego := UbShell.juego
	_ok("mundo_terreno_generado", juego.terreno.lado == 129 and juego.terreno.chunks.size() == 64,
		"%d celdas, %d bloques" % [juego.terreno.lado, juego.terreno.chunks.size()])
	_ok("mundo_jugador_en_el_suelo", absf(juego.jugador.global_position.y - juego.terreno.get_altura(0.0, 0.0)) < 0.3,
		"y=%.2f terreno=%.2f" % [juego.jugador.global_position.y, juego.terreno.get_altura(0.0, 0.0)])
	var arboles := 0
	var rocas := 0
	for n in juego.nodos:
		if n.tipo == "arbol":
			arboles += 1
		else:
			rocas += 1
	_ok("mundo_recursos_sembrados", arboles > 50 and rocas > 20, "%d árboles, %d rocas" % [arboles, rocas])
	_ok("mundo_animales_del_diseno", juego.animales.size() == 7, str(juego.animales.size()))
	_ok("mundo_sin_mallas_sin_material", juego.nodos_sin_material().is_empty(), str(juego.nodos_sin_material()))
	_ok("mundo_script_de_ejemplo_cargado", juego.scripts_agente.size() == 1
		and str(juego.scripts_agente[0].get_meta("ruta", "")) == "scripts/lluvia_tropical.gd")
	_ok("mundo_zona_de_arranque_despejada", juego.jugador.objetivo_cercano() == null)
	await _avanzar(120)
	_ok("mundo_el_tiempo_avanza", juego.minutos_jugados > 0.02, "%.3f min en 2 s" % juego.minutos_jugados)
	_ok("mundo_hud_actualizada", juego.hud != null and juego.hud.visible)


# ---------------------------------------------------------------------------
# Recolección, construcción, depredador, guardado
# ---------------------------------------------------------------------------

func _recoleccion() -> void:
	var juego := UbShell.juego
	for pareja in [["arbol", "madera"], ["roca", "piedra"]]:
		var nodo: UbResourceNode = null
		for n in juego.nodos:
			if not n.agotado and n.tipo == pareja[0]:
				nodo = n
				break
		var antes := juego.jugador.inventario.cantidad(pareja[1])
		juego.jugador.mover_a(nodo.position + Vector3(1.5, 0, 0))
		juego.inyectar("recolectar", true)
		var logrado := await _esperar(func() -> bool: return juego.jugador.inventario.cantidad(pareja[1]) > antes, 400)
		juego.inyectar("recolectar", false)
		_ok("recolecta_%s" % pareja[1], logrado, "%d -> %d" % [antes, juego.jugador.inventario.cantidad(pareja[1])])
		_ok("recoleccion_nodo_pierde_vida_%s" % pareja[0], nodo.vida < nodo.vida_maxima or nodo.agotado)
	var madera := juego.jugador.inventario.cantidad("madera")
	juego.jugador.mover_a(Vector3(0, 0, 0))
	juego.inyectar("recolectar", true)
	await _avanzar(30)
	juego.inyectar("recolectar", false)
	_ok("recoleccion_sin_objetivo_no_entrega", juego.jugador.inventario.cantidad("madera") == madera)


func _construccion() -> void:
	var juego := UbShell.juego
	var inv := juego.jugador.inventario
	var coste: Dictionary = juego.constructor.recetas["muro_madera"]["coste"]
	inv.agregar("madera", 20)
	inv.agregar("piedra", 20)
	var antes_madera := inv.cantidad("madera")
	var antes_piedra := inv.cantidad("piedra")
	juego.jugador.mover_a(Vector3(0, 0, 0))
	var abierto: Dictionary = juego.abrir_construccion("muro_madera")
	await _avanzar(5)
	var estado: Dictionary = juego.constructor_estado()
	var colocado: Dictionary = juego.colocar()
	_ok("construccion_coloca", bool(abierto.get("ok", false)) and bool(colocado.get("ok", false)), "%s / %s" % [str(estado), str(colocado)])
	_ok("construccion_descuento_exacto", inv.cantidad("madera") == antes_madera - int(coste["madera"])
		and inv.cantidad("piedra") == antes_piedra - int(coste["piedra"]),
		"madera %d -> %d, piedra %d -> %d" % [antes_madera, inv.cantidad("madera"), antes_piedra, inv.cantidad("piedra")])
	_ok("construccion_existe", juego.constructor.construcciones.size() == 1
		and UbAssets.mallas_sin_material(juego.constructor.construcciones[0]) == 0)
	juego.abrir_construccion("muro_madera")
	await _avanzar(5)
	var segunda: Dictionary = juego.colocar()
	_ok("construccion_no_se_solapa", not bool(segunda.get("ok", false)), str(segunda))
	juego.cerrar_construccion()
	_ok("construccion_cierra", not juego.constructor.activo)
	inv.quitar("madera", inv.cantidad("madera"))
	inv.quitar("piedra", inv.cantidad("piedra"))
	juego.abrir_construccion("muro_madera")
	await _avanzar(5)
	_ok("construccion_sin_recursos_avisa", juego.constructor.motivo == "faltan_recursos", juego.constructor.motivo)
	juego.cerrar_construccion()


func _depredador() -> void:
	var juego := UbShell.juego
	var jugador := juego.jugador
	jugador.mover_a(Vector3(0, 0, 0))
	var creado: Dictionary = juego.crear_entidad("animal", [18.0, 0.0, 0.0], {"especie": "tigre", "comportamiento": "acechador"})
	var animal: UbAnimal = juego.entidades[str(creado["id"])]
	animal.rotation.y = PI * 0.5
	var vistos := {}
	var ataques := [0]
	animal.detecto.connect(func(_a: UbAnimal) -> void: vistos["detectar"] = true)
	animal.ataco.connect(func(_a: UbAnimal, _d: float) -> void: ataques[0] += 1)
	var logrado := await _esperar(func() -> bool:
		vistos[animal.estado_nombre()] = true
		# Mientras acecha, el juego avisa al jugador y sube la música de tensión.
		if animal.estado_nombre() == "acechar" and juego.depredador_acechando() and UbAudio.tension() >= 0.5:
			vistos["aviso_y_tension"] = true
		if jugador.salud.actual < jugador.salud.maxima:
			jugador.salud.curar(jugador.salud.maxima)
		return ataques[0] >= 2, 3600)
	_ok("depredador_detecta", vistos.has("detectar"), str(vistos.keys()))
	_ok("depredador_acecha", vistos.has("acechar"), str(vistos.keys()))
	_ok("depredador_ataca", logrado and vistos.has("atacar"), "ataques: %d, estados: %s" % [ataques[0], str(vistos.keys())])
	_ok("depredador_aviso_y_tension", vistos.has("aviso_y_tension"), str(vistos.keys()))
	juego.borrar_entidad(str(creado["id"]))
	jugador.salud.curar(jugador.salud.maxima)
	# Una presa huye en vez de atacar.
	var presa_creada: Dictionary = juego.crear_entidad("animal", [4.0, 0.0, 0.0], {"especie": "conejo", "comportamiento": "presa"})
	var presa: UbAnimal = juego.entidades[str(presa_creada["id"])]
	presa.rotation.y = PI * 0.5
	var huyo := await _esperar(func() -> bool: return presa.estado_nombre() == "huir", 600)
	_ok("presa_huye", huyo, presa.estado_nombre())
	juego.borrar_entidad(str(presa_creada["id"]))


func _guardado() -> void:
	var juego := UbShell.juego
	juego.guardar(1)
	var esperado := juego.jugador.inventario.a_dicc()
	var construcciones := juego.constructor.construcciones.size()
	juego.jugador.mover_a(Vector3(20.0, 0.0, 15.0))
	juego.jugador.inventario.agregar("madera", 9)
	await _avanzar(5)
	var cargado: Dictionary = juego.cargar_partida(1)
	_ok("guardado_carga_inventario", bool(cargado.get("ok", false)) and str(juego.jugador.inventario.a_dicc()) == str(esperado),
		"%s vs %s" % [str(juego.jugador.inventario.a_dicc()), str(esperado)])
	_ok("guardado_carga_posicion", Vector2(juego.jugador.global_position.x, juego.jugador.global_position.z).length() < 1.0,
		str(juego.jugador.global_position))
	_ok("guardado_carga_apoya_en_el_terreno", absf(juego.jugador.global_position.y - juego.terreno.get_altura(0.0, 0.0)) < 0.3)
	_ok("guardado_carga_construcciones", juego.constructor.construcciones.size() == construcciones)
	_ok("guardado_tres_ranuras", UbSave.info_ranuras(_carpeta).size() == 3 and not bool(UbSave.info_ranuras(_carpeta)[0]["vacia"]))
	_ok("guardado_ranura_vacia_avisa", not bool(juego.cargar_partida(3).get("ok", false)))
	_ok("guardado_script_del_agente", UbSave.cargar_json(UbSave.ranura_ruta(_carpeta, 1)).get("scripts", {}).has("scripts/lluvia_tropical.gd"))
	juego.pausar()
	_ok("pausa_detiene_el_juego", get_tree().paused)
	var minutos := juego.minutos_jugados
	await _avanzar(10)
	_ok("pausa_no_avanza_el_tiempo", is_equal_approx(juego.minutos_jugados, minutos))
	juego.reanudar()
	_ok("pausa_se_reanuda", not get_tree().paused)


# ---------------------------------------------------------------------------
# Herramientas del agente (8.2)
# ---------------------------------------------------------------------------

func _nombres(fases: Array) -> Array:
	var out := []
	for h in UbTools.listar(fases):
		out.append(str(h["nombre"]))
	return out


func _herramientas() -> void:
	var diseno := _nombres(["diseno"])
	_ok("herramientas_fase_de_diseno", "template_apply" in diseno and "data_set" in diseno and "game_verify" not in diseno, str(diseno))
	var verificacion := _nombres(["verificacion"])
	_ok("herramientas_fase_de_verificacion", "game_verify" in verificacion and "script_write" not in verificacion
		and "entity_create" not in verificacion, str(verificacion))
	_ok("herramientas_el_agente_no_ve_todo", diseno.size() < _nombres([]).size())
	var descriptores := UbTools.listar([])
	var completos := true
	for h in descriptores:
		if str(h["descripcion"]) == "" or not (h["parametros"] as Dictionary).has("propiedades") or (h["fases"] as Array).is_empty():
			completos = false
	_ok("herramientas_descriptores_completos", completos and descriptores.size() >= 20, str(descriptores.size()))

	var leido: Dictionary = await UbTools.ejecutar("data_get", {"ruta": "mundo.tamano"})
	_ok("herramienta_data_get", bool(leido.get("ok", false)) and int(leido.get("valor", 0)) == 512, str(leido))
	var cambiado: Dictionary = await UbTools.ejecutar("data_set", {"ruta": "recetas.muro_madera.piedra", "valor": 3, "reiniciar": false})
	var comprobado: Dictionary = await UbTools.ejecutar("data_get", {"ruta": "recetas.muro_madera.piedra"})
	var en_disco = UbSave.cargar_json(_carpeta.path_join("diseno.json"))
	_ok("herramienta_data_set", bool(cambiado.get("ok", false)) and int(comprobado.get("valor", 0)) == 3
		and int(en_disco["recetas"]["muro_madera"]["piedra"]) == 3,
		"%s | %s | disco=%s" % [str(cambiado), str(comprobado), str(en_disco.get("recetas", {}))])
	var invalido: Dictionary = await UbTools.ejecutar("data_set", {"ruta": "ficha.nombre", "valor": ""})
	var nombre: Dictionary = await UbTools.ejecutar("data_get", {"ruta": "ficha.nombre"})
	_ok("herramienta_data_set_invalido_no_se_aplica", not bool(invalido.get("ok", false))
		and str(invalido["error"]["codigo"]) == "diseno_invalido" and str(nombre.get("valor", "")) == "Selva Salvaje", str(invalido))
	var faltante: Dictionary = await UbTools.ejecutar("data_set", {"ruta": "mundo.relieve"})
	_ok("herramienta_argumento_faltante", not bool(faltante.get("ok", false)) and str(faltante["error"]["codigo"]) == "argumento_faltante")
	var tipo: Dictionary = await UbTools.ejecutar("entity_create", {"tipo": "roca", "posicion": "cerca"})
	_ok("herramienta_argumento_invalido", not bool(tipo.get("ok", false)) and str(tipo["error"]["codigo"]) == "argumento_invalido")
	var desconocida: Dictionary = await UbTools.ejecutar("no_existe", {})
	_ok("herramienta_desconocida", not bool(desconocida.get("ok", false)) and str(desconocida["error"]["codigo"]) == "herramienta_desconocida")

	var altura_antes := float(UbShell.juego.terreno.get_altura(30.0, -20.0))
	var esculpido: Dictionary = await UbTools.ejecutar("world_sculpt", {"posicion": [30, -20], "radio": 8.0, "operacion": "elevar", "altura": 3.0})
	var altura_despues := float(UbShell.juego.terreno.get_altura(30.0, -20.0))
	_ok("herramienta_world_sculpt", bool(esculpido.get("ok", false)) and altura_despues > altura_antes + 2.0,
		"%.2f -> %.2f" % [altura_antes, altura_despues])
	en_disco = UbSave.cargar_json(_carpeta.path_join("diseno.json"))
	_ok("herramienta_world_sculpt_se_guarda", (en_disco["mundo"].get("ediciones", []) as Array).size() == 1)
	var pintado: Dictionary = await UbTools.ejecutar("world_paint", {"posicion": [30, -20], "radio": 6.0, "capa": "roca"})
	_ok("herramienta_world_paint", bool(pintado.get("ok", false)) and UbShell.juego.terreno.capa_en(30.0, -20.0) == "roca")
	var capa_mala: Dictionary = await UbTools.ejecutar("world_paint", {"posicion": [0, 0], "radio": 6.0, "capa": "lava"})
	_ok("herramienta_world_paint_capa_invalida", not bool(capa_mala.get("ok", false)))

	var creado: Dictionary = await UbTools.ejecutar("entity_create", {"tipo": "roca", "posicion": [6, 0, 6], "parametros": {"variante": 2}})
	var lista: Dictionary = await UbTools.ejecutar("entity_list", {"tipo": "roca"})
	var esta := false
	for e in lista.get("entidades", []):
		if str(e["id"]) == str(creado.get("id", "")):
			esta = true
	_ok("herramienta_entity_create_y_list", bool(creado.get("ok", false)) and esta, str(creado))
	var ficha: Dictionary = await UbTools.ejecutar("entity_get", {"id": creado.get("id", "")})
	_ok("herramienta_entity_get", bool(ficha.get("ok", false)) and str(ficha["entidad"]["recurso"]) == "piedra")
	var movido: Dictionary = await UbTools.ejecutar("entity_move", {"id": creado.get("id", ""), "posicion": [8, 0, 8]})
	var jugador_movido: Dictionary = await UbTools.ejecutar("entity_move", {"id": "jugador", "posicion": [0, 0, 0]})
	_ok("herramienta_entity_move", bool(movido.get("ok", false)) and bool(jugador_movido.get("ok", false)))
	var animal_creado: Dictionary = await UbTools.ejecutar("entity_create", {"tipo": "animal", "posicion": [-40, 0, -40], "parametros": {"especie": "lobo", "comportamiento": "manada"}})
	var afinado: Dictionary = await UbTools.ejecutar("entity_set", {"id": animal_creado.get("id", ""), "parametros": {"velocidad": 4.0, "radio_deteccion": 20.0}})
	_ok("herramienta_entity_set", bool(afinado.get("ok", false)) and (afinado.get("aplicados", []) as Array).size() == 2, str(afinado))
	var borrado: Dictionary = await UbTools.ejecutar("entity_delete", {"id": creado.get("id", "")})
	_ok("herramienta_entity_delete", bool(borrado.get("ok", false)))
	en_disco = UbSave.cargar_json(_carpeta.path_join("diseno.json"))
	_ok("herramientas_guardan_el_diseno", (en_disco["entidades"] as Array).size() == 1, str(en_disco["entidades"]))
	var info: Dictionary = await UbTools.ejecutar("world_info", {})
	_ok("herramienta_world_info", bool(info.get("ok", false)) and (info.get("muestra", []) as Array).size() == 25, str(info).left(300))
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
		str(runtime))


# ---------------------------------------------------------------------------
# Scripts del agente
# ---------------------------------------------------------------------------

func _script_del_agente() -> void:
	var prohibido: Dictionary = await UbTools.ejecutar("script_write", {"ruta": "scripts/leer.gd",
		"codigo": "extends Node\nfunc _al_iniciar(juego) -> void:\n\tvar f = FileAccess.open(\"/sdcard/x.txt\", 1)\n"})
	_ok("script_rechazado_por_analisis", not bool(prohibido.get("ok", false)) and str(prohibido["error"]["codigo"]) == "analisis"
		and not FileAccess.file_exists(_carpeta.path_join("scripts/leer.gd")), str(prohibido.get("error", {})))
	var mal_sitio: Dictionary = await UbTools.ejecutar("script_write", {"ruta": "../fuera.gd", "codigo": "extends Node\n"})
	_ok("script_ruta_invalida", not bool(mal_sitio.get("ok", false)) and str(mal_sitio["error"]["codigo"]) == "ruta_invalida")

	var codigo := "extends Node\nvar _marcas: Label3D\nfunc _al_iniciar(juego) -> void:\n\t_marcas = Label3D.new()\n\t_marcas.text = Ub.texto(\"correr\")\n\tadd_child(_marcas)\n\tset_meta(\"iniciado\", true)\nfunc _procesar(delta: float) -> void:\n\tif _marcas != null and Ub.jugador() != null:\n\t\t_marcas.position = Ub.jugador().global_position + Vector3(0, 3, 0)\nfunc _al_guardar() -> Dictionary:\n\treturn {\"visitas\": 1}\n"
	var escrito: Dictionary = await UbTools.ejecutar("script_write", {"ruta": "scripts/marcador.gd", "codigo": codigo})
	var juego := UbShell.juego
	_ok("script_valido_escrito_y_cargado", bool(escrito.get("ok", false)) and bool(escrito.get("cargado", false))
		and int(escrito.get("lineas", 0)) == 12, str(escrito))
	var cargado := false
	for s in juego.scripts_agente:
		if str(s.get_meta("ruta", "")) == "scripts/marcador.gd" and bool(s.get_meta("iniciado", false)):
			cargado = true
	_ok("script_del_agente_arranca", cargado and juego.scripts_agente.size() == 2)
	var leido: Dictionary = await UbTools.ejecutar("script_read", {"ruta": "scripts/marcador.gd"})
	_ok("script_read", bool(leido.get("ok", false)) and str(leido.get("codigo", "")) == codigo)
	var en_diseno: Array = UbShell.proyecto.doc["scripts"]
	_ok("script_anotado_en_el_diseno", en_diseno.has("scripts/marcador.gd"))
	UbBridge.limpiar_errores()
	var roto: Dictionary = await UbTools.ejecutar("script_write", {"ruta": "scripts/marcador.gd",
		"codigo": "extends Node\nfunc _al_iniciar(juego) -> void:\n\tvar x: int = \"texto\"\n"})
	UbBridge.limpiar_errores()
	_ok("script_con_error_no_se_carga", not bool(roto.get("ok", false)) and str(roto["error"]["codigo"]) == "compilacion"
		and juego.scripts_agente.size() == 1, str(roto.get("error", {})))
	var listado: Dictionary = await UbTools.ejecutar("script_list", {})
	_ok("script_list", bool(listado.get("ok", false)) and (listado.get("scripts", []) as Array).size() == 2)
	var reescrito: Dictionary = await UbTools.ejecutar("script_write", {"ruta": "scripts/marcador.gd", "codigo": codigo})
	_ok("script_reescrito_en_caliente", bool(reescrito.get("ok", false)) and juego.scripts_agente.size() == 2)


# ---------------------------------------------------------------------------
# Puente por archivos
# ---------------------------------------------------------------------------

func _puente() -> void:
	var carpeta := "user://pruebas/puente"
	if DirAccess.dir_exists_absolute(carpeta):
		_borrar_carpeta(carpeta)
	UbBridge.usar_carpeta(carpeta)
	var id := "0000000000001_0001"
	# Escritura atómica, como hace la app: primero temporal y después se renombra.
	var final := carpeta.path_join("peticiones").path_join("%s.json" % id)
	var f := FileAccess.open(final + ".tmp", FileAccess.WRITE)
	f.store_string(JSON.stringify({"id": id, "herramienta": "data_get", "argumentos": {"ruta": "ficha.nombre"}}))
	f.close()
	DirAccess.rename_absolute(final + ".tmp", final)
	# Las lambdas copian las variables locales: el texto se guarda en un diccionario.
	var caja := {"texto": ""}
	var recibido := await _esperar(func() -> bool:
		caja["texto"] = str(FileAccess.get_file_as_string(carpeta.path_join("respuestas").path_join("%s.json" % id)))
		return str(caja["texto"]) != "", 600)
	var respuesta := str(caja["texto"])
	var datos = JSON.parse_string(respuesta) if recibido else null
	_ok("puente_peticion_y_respuesta", recibido and datos is Dictionary and bool(datos.get("ok", false))
		and str(datos.get("valor", "")) == "Selva Salvaje" and str(datos.get("id", "")) == id, respuesta.left(200))
	_ok("puente_consume_la_peticion", DirAccess.get_files_at(carpeta.path_join("peticiones")).is_empty())
	UbBridge.emitir_evento("prueba", {"valor": 1})
	UbBridge.emitir_evento("prueba", {"valor": 2})
	var eventos := FileAccess.get_file_as_string(carpeta.path_join("eventos.jsonl")).strip_edges().split("\n")
	_ok("puente_eventos", eventos.size() >= 2 and (JSON.parse_string(eventos[eventos.size() - 1]) as Dictionary)["datos"]["valor"] == 2)
	UbBridge.usar_carpeta("user://puente")


# ---------------------------------------------------------------------------
# Menús obligatorios (sección 11)
# ---------------------------------------------------------------------------

func _menus() -> void:
	var juego := UbShell.juego
	UbShell.mostrar_arranque()
	_ok("menu_arranque", UbShell.pantalla_actual() == "arranque")
	UbShell.ir_al_menu()
	var botones := UbShell.botones_del_menu()
	_ok("menu_principal_botones", botones == PackedStringArray(["Jugar", "Continuar", "Opciones", "Créditos", "Salir"]), str(botones))
	UbShell.abrir_pantalla("opciones")
	_ok("menu_opciones", UbShell.pantalla_actual() == "opciones")
	UbSettings.poner("idioma", "en")
	_ok("menu_opciones_cambia_idioma", UbShell.pantalla_actual() == "opciones")
	UbShell.ir_al_menu()
	var en_ingles := UbShell.botones_del_menu()
	UbSettings.poner("idioma", "es")
	UbShell.ir_al_menu()
	_ok("menu_traducido_al_ingles", en_ingles == PackedStringArray(["Play", "Continue", "Options", "Credits", "Quit"]), str(en_ingles))
	UbShell.abrir_pantalla("creditos")
	_ok("menu_creditos", UbShell.pantalla_actual() == "creditos")
	UbShell.abrir_pantalla("ranuras")
	_ok("menu_ranuras", UbShell.pantalla_actual() == "ranuras")
	UbShell.pausar()
	_ok("menu_pausa", UbShell.pantalla_actual() == "pausa" and get_tree().paused)
	var reportado: Dictionary = UbShell.reportar_problema("El tigre atraviesa la roca")
	var problemas = UbSave.cargar_json(_carpeta.path_join("problemas.json"))
	_ok("menu_reportar_problema", bool(reportado.get("ok", false)) and problemas is Array and (problemas as Array).size() == 1
		and str(problemas[0]["texto"]) == "El tigre atraviesa la roca", str(reportado))
	UbShell.reanudar()
	_ok("menu_reanudar", UbShell.pantalla_actual() == "" and not get_tree().paused)
	juego.jugador.salud.recibir_dano(9999.0)
	await _avanzar(3)
	_ok("menu_derrota", UbShell.pantalla_actual() == "fin" and get_tree().paused)
	UbShell.cerrar_partida()
	_ok("menu_vuelve_al_menu", not get_tree().paused and UbShell.pantalla_actual() == "menu")


# ---------------------------------------------------------------------------
# Verificación completa (8.3)
# ---------------------------------------------------------------------------

func _verificacion() -> void:
	_carpeta = _preparar_copia()
	var informe: Dictionary = await UbVerifier.new().ejecutar(_carpeta)
	var nombres := []
	for c in informe.get("comprobaciones", []):
		nombres.append("%s:%s" % [str(c["nombre"]), "ok" if bool(c["ok"]) else "FALLO"])
		if not bool(c["ok"]):
			print("VERIFICACIÓN %s: %s" % [str(c["nombre"]), str(c["detalle"])])
	_ok("verificacion_8_3_completa", bool(informe.get("ok", false)) and int(informe.get("aprobadas", 0)) == int(informe.get("total", -1)),
		"%d/%d · %s" % [int(informe.get("aprobadas", 0)), int(informe.get("total", 0)), ", ".join(nombres)])
	UbShell.cerrar_partida()
