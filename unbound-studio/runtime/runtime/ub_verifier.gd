class_name UbVerifier
extends RefCounted
## Verificación automática de la sección 8.3: el runtime la ejecuta antes de dar un juego
## por terminado. Comprueba lo que la especificación exige, en este orden:
##   1. el documento de diseño es válido y el juego arranca
##   2. el menú principal ofrece Jugar, Opciones, Créditos y Salir
##   3. se entra en la partida sin errores
##   4. la partida corre 60 segundos sin errores
##   5. el jugador recolecta madera y piedra y aparecen en el inventario
##   6. construye un bloque y se descuenta exactamente el coste
##   7. un depredador lo detecta, lo acecha y lo ataca
##   8. ninguna malla visible queda sin material
##   9. guardar y cargar restaura el estado
##
## Para que el resultado no dependa de la suerte, la verificación coloca al jugador junto
## a los recursos, aporta los que falten para pagar la receta y cura al jugador mientras
## observa al depredador. Cada una de esas ayudas queda anotada en el informe.

const SEGUNDOS_DE_JUEGO := 60.0

var _comprobaciones: Array = []
var _ayudas: PackedStringArray = []
var _errores: Dictionary = {}


## Ejecuta todas las comprobaciones sobre un proyecto y devuelve el informe.
func ejecutar(carpeta: String) -> Dictionary:
	_comprobaciones = []
	_ayudas = []
	_errores = {}
	var inicio := Time.get_ticks_msec()
	UbBridge.limpiar_errores()
	UbShell.cargar_proyecto(carpeta)
	var datos := UbShell.proyecto
	if datos == null or UbShell.carpeta_proyecto != carpeta:
		_anota("documento_valido", false, "No se ha podido leer diseno.json de %s" % carpeta)
		return _informe(inicio)
	var problemas := datos.errores()
	_anota("documento_valido", problemas.is_empty(), "Sin errores" if problemas.is_empty() else "; ".join(problemas))
	if not problemas.is_empty():
		return _informe(inicio)

	# Arranque: pantalla de bienvenida y, desde ella, el menú principal, como los vería
	# quien abre el juego. La verificación no depende de la pantalla que hubiera abierta.
	UbShell.mostrar_arranque()
	var hay_arranque := UbShell.pantalla_actual() == "arranque"
	await UbShell.get_tree().process_frame
	UbShell.ir_al_menu()
	await UbShell.get_tree().process_frame
	var botones := UbShell.botones_del_menu()
	var esperados := ["jugar", "opciones", "creditos", "salir"]
	var faltan := []
	for id in esperados:
		if not UbI18n.texto(id, datos.idiomas()[0] if not datos.idiomas().is_empty() else "es") in botones:
			faltan.append(id)
	_anota("menu_principal", hay_arranque and faltan.is_empty(),
		"Pantalla de arranque y botones: %s" % ", ".join(botones) if hay_arranque and faltan.is_empty()
		else ("No hay pantalla de arranque; " if not hay_arranque else "") + ("Faltan: %s" % str(faltan) if not faltan.is_empty() else "botones correctos"))

	# Entra en la partida.
	await UbShell.iniciar_partida(1, false)
	var juego := UbShell.juego
	var montado := juego != null and juego.montado
	_anota("entra_en_partida", montado and _errores_recientes().is_empty(), "Partida montada" if montado else "La partida no se montó")
	if not montado:
		return _informe(inicio)

	# 60 segundos de juego sin errores.
	var arranque := juego.minutos_jugados * 60.0
	await _esperar_juego(juego, SEGUNDOS_DE_JUEGO)
	var corrido := juego.minutos_jugados * 60.0 - arranque
	_anota("corre_60_segundos_sin_errores", corrido >= SEGUNDOS_DE_JUEGO - 0.5 and _errores_recientes().is_empty(),
		"%.1f s de juego, %d errores" % [corrido, _errores_recientes().size()])

	# Recolección de madera y piedra.
	for pareja in [["arbol", "madera"], ["roca", "piedra"]]:
		await _comprobar_recoleccion(juego, pareja[0], pareja[1])
	await _comprobar_construccion(juego)
	await _comprobar_depredador(juego)

	var sin_material := juego.nodos_sin_material()
	_anota("sin_mallas_sin_material", sin_material.is_empty(), "0 superficies sin material" if sin_material.is_empty() else str(sin_material))
	await _comprobar_guardado(juego)
	return _informe(inicio)


func _errores_recientes() -> Array:
	return UbBridge.errores()


func _anota(nombre: String, ok: bool, detalle: String) -> void:
	_comprobaciones.append({"nombre": nombre, "ok": ok, "detalle": detalle})


func _informe(inicio: int) -> Dictionary:
	var aprobadas := 0
	for c in _comprobaciones:
		if bool(c["ok"]):
			aprobadas += 1
	var errores := UbBridge.errores()
	return {"ok": aprobadas == _comprobaciones.size() and errores.is_empty(), "aprobadas": aprobadas,
		"total": _comprobaciones.size(), "comprobaciones": _comprobaciones, "ayudas": _ayudas, "errores": errores,
		"duracion_ms": Time.get_ticks_msec() - inicio}


## Espera un número de segundos de juego (no de reloj), con un tope de fotogramas.
func _esperar_juego(juego: UbGameRoot, segundos: float) -> void:
	var inicio := juego.minutos_jugados * 60.0
	var tope := int(segundos * 60.0 * 8.0) + 120
	for _i in range(tope):
		if juego.minutos_jugados * 60.0 - inicio >= segundos or not is_instance_valid(juego):
			return
		await juego.get_tree().physics_frame


## Espera hasta que se cumpla una condición o se acabe el tiempo de juego.
func _esperar_condicion(juego: UbGameRoot, condicion: Callable, segundos: float) -> bool:
	var inicio := juego.minutos_jugados * 60.0
	var tope := int(segundos * 60.0 * 8.0) + 120
	for _i in range(tope):
		if condicion.call():
			return true
		if juego.minutos_jugados * 60.0 - inicio >= segundos or not is_instance_valid(juego):
			break
		await juego.get_tree().physics_frame
	return condicion.call()


func _comprobar_recoleccion(juego: UbGameRoot, tipo: String, recurso: String) -> void:
	var nodo: UbResourceNode = null
	for n in juego.nodos:
		if is_instance_valid(n) and not n.agotado and n.tipo == tipo:
			nodo = n
			break
	if nodo == null:
		_anota("recolecta_%s" % recurso, false, "No hay ningún nodo de tipo %s en el mundo" % tipo)
		return
	var antes := juego.jugador.inventario.cantidad(recurso)
	juego.jugador.mover_a(nodo.position + Vector3(1.6, 0, 0))
	juego.inyectar("recolectar", true)
	var logrado := await _esperar_condicion(juego, func() -> bool:
		return juego.jugador.inventario.cantidad(recurso) > antes, 6.0)
	juego.inyectar("recolectar", false)
	var despues := juego.jugador.inventario.cantidad(recurso)
	_anota("recolecta_%s" % recurso, logrado and despues > antes, "%s: %d -> %d" % [recurso, antes, despues])


func _comprobar_construccion(juego: UbGameRoot) -> void:
	var recetas: Dictionary = juego.constructor.recetas
	if recetas.is_empty():
		_anota("construye_con_coste_exacto", false, "El diseño no tiene recetas")
		return
	var id: String = recetas.keys()[0]
	var coste: Dictionary = recetas[id]["coste"]
	# Se aporta solo lo que falte para poder comprobar el descuento exacto.
	for recurso in coste.keys():
		var falta: int = int(coste[recurso]) - juego.jugador.inventario.cantidad(str(recurso))
		if falta > 0:
			juego.jugador.inventario.agregar(str(recurso), falta)
			_ayudas.append("ha aportado %d de %s para la construcción" % [falta, recurso])
	juego.jugador.mover_a(Vector3(0, 0, 0))
	var antes := juego.jugador.inventario.a_dicc()
	var n_antes := juego.constructor.construcciones.size()
	var abierto: Dictionary = juego.abrir_construccion(id)
	if not bool(abierto.get("ok", false)):
		_anota("construye_con_coste_exacto", false, "No se pudo abrir la receta %s: %s" % [id, str(abierto)])
		return
	await _esperar_juego(juego, 0.2)
	var colocado: Dictionary = juego.colocar()
	var exacto := true
	var detalle := []
	for recurso in coste.keys():
		var esperado: int = int(antes.get(str(recurso), 0)) - int(coste[recurso])
		var real: int = juego.jugador.inventario.cantidad(str(recurso))
		detalle.append("%s %d -> %d" % [recurso, int(antes.get(str(recurso), 0)), real])
		if esperado != real:
			exacto = false
	juego.cerrar_construccion()
	_anota("construye_con_coste_exacto", bool(colocado.get("ok", false)) and exacto
		and juego.constructor.construcciones.size() == n_antes + 1, "%s: %s" % [id, ", ".join(detalle)])


func _comprobar_depredador(juego: UbGameRoot) -> void:
	var jugador := juego.jugador
	jugador.mover_a(Vector3(0, 0, 0))
	var crear: Dictionary = juego.crear_entidad("animal", [18.0, 0.0, 0.0], {"especie": "tigre", "comportamiento": "acechador"})
	if not bool(crear.get("ok", false)):
		_anota("depredador_detecta_acecha_ataca", false, "No se pudo crear el depredador: %s" % str(crear))
		return
	var animal: UbAnimal = juego.entidades[str(crear["id"])]
	animal.rotation.y = PI * 0.5
	_ayudas.append("ha colocado un tigre a 18 m mirando al jugador")
	var vistos := {}
	var ataques := [0]
	animal.detecto.connect(func(_a: UbAnimal) -> void:
		vistos["detectar"] = true)
	animal.ataco.connect(func(_a: UbAnimal, _dano: float) -> void:
		ataques[0] += 1)
	var logrado := await _esperar_condicion(juego, func() -> bool:
		if not is_instance_valid(animal):
			return false
		vistos[animal.estado_nombre()] = true
		# Se cura al jugador para poder observar varios ataques sin terminar la partida.
		if jugador.salud.actual < jugador.salud.maxima:
			jugador.salud.curar(jugador.salud.maxima)
		return ataques[0] >= 2, 45.0)
	var salud_final := jugador.salud.actual
	var acecha := vistos.has("detectar") and vistos.has("acechar") and vistos.has("atacar")
	_anota("depredador_detecta_acecha_ataca", logrado and acecha,
		"Estados vistos: %s; ataques recibidos: %d; salud final: %d" % [str(vistos.keys()), ataques[0], int(salud_final)])


func _comprobar_guardado(juego: UbGameRoot) -> void:
	var antes := {"inventario": juego.jugador.inventario.a_dicc(), "minutos": juego.minutos_jugados,
		"construcciones": juego.constructor.construcciones.size(), "hora": juego.ciclo.hora,
		"posicion": [juego.jugador.global_position.x, juego.jugador.global_position.z]}
	var guardado: Dictionary = juego.guardar(2)
	juego.jugador.mover_a(Vector3(12.0, 0.0, 9.0))
	juego.jugador.inventario.agregar("madera", 7)
	await _esperar_juego(juego, 0.5)
	var cargado: Dictionary = juego.cargar_partida(2)
	var igual_inventario: bool = str(juego.jugador.inventario.a_dicc()) == str(antes["inventario"])
	var pos := [juego.jugador.global_position.x, juego.jugador.global_position.z]
	var igual_posicion: bool = absf(float(pos[0]) - float(antes["posicion"][0])) < 0.5 and absf(float(pos[1]) - float(antes["posicion"][1])) < 0.5
	_anota("guardar_y_cargar_restauran", bool(guardado.get("ok", false)) and bool(cargado.get("ok", false))
		and igual_inventario and igual_posicion and juego.constructor.construcciones.size() == int(antes["construcciones"]),
		"Inventario %s, posición %s, construcciones %d" % ["igual" if igual_inventario else "distinto",
			"igual" if igual_posicion else "distinta", juego.constructor.construcciones.size()])
