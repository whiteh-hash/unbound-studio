class_name UbCapture
extends RefCounted
## Capturas del juego de ejemplo con el renderizador real (Compatibility / GLES3).
##
## Las pruebas automáticas corren sin ventana, así que no pueden demostrar cómo se ve
## el juego. Esta clase recorre las pantallas obligatorias de la sección 11 y varias
## situaciones de juego (construcción, depredador, noche, pausa) y guarda una imagen PNG
## de cada una. Es una herramienta de verificación, no forma parte de lo que ve el jugador.


func ejecutar(carpeta_salida: String) -> Dictionary:
	var tree := UbShell.get_tree()
	DirAccess.make_dir_recursive_absolute(carpeta_salida)
	var informe := {"ok": true, "carpeta": carpeta_salida, "capturas": [], "errores": []}
	if UbShell.proyecto == null:
		informe["ok"] = false
		informe["errores"].append("No hay ningún proyecto cargado")
		return informe
	var juego := UbShell.juego

	# Sección 11: arranque, menú principal, opciones y créditos.
	UbShell.mostrar_arranque()
	await _fotogramas(tree, 8)
	await _fotografiar(tree, carpeta_salida.path_join("01_arranque.png"), informe)
	UbShell.ir_al_menu()
	await _fotogramas(tree, 8)
	await _fotografiar(tree, carpeta_salida.path_join("02_menu.png"), informe)
	UbShell.abrir_pantalla("opciones")
	await _fotogramas(tree, 8)
	await _fotografiar(tree, carpeta_salida.path_join("03_opciones.png"), informe)
	UbShell.abrir_pantalla("creditos")
	await _fotogramas(tree, 8)
	await _fotografiar(tree, carpeta_salida.path_join("04_creditos.png"), informe)
	UbShell.ir_al_menu()

	# Partida: tercera persona sobre el terreno con textura.
	var iniciada: Dictionary = await UbShell.iniciar_partida(1, false)
	if not bool(iniciada.get("ok", false)):
		informe["ok"] = false
		informe["errores"].append("La partida no se montó: %s" % str(iniciada))
		return informe
	juego = UbShell.juego
	await _segundos_de_juego(juego, 1.5)
	await _fotografiar(tree, carpeta_salida.path_join("05_partida.png"), informe)

	# Construcción: vista previa fantasma de la receta.
	if not juego.constructor.recetas.is_empty():
		var receta: String = juego.constructor.recetas.keys()[0]
		juego.abrir_construccion(receta)
		await _segundos_de_juego(juego, 0.5)
		await _fotografiar(tree, carpeta_salida.path_join("06_construccion.png"), informe)
		juego.cerrar_construccion()

	# Recolección: el jugador golpea un árbol.
	var arbol: UbResourceNode = null
	for n in juego.nodos:
		if is_instance_valid(n) and not n.agotado and n.tipo == "arbol":
			arbol = n
			break
	if arbol != null:
		juego.jugador.mover_a(arbol.position + Vector3(1.6, 0.0, 0.0))
		juego.inyectar("recolectar", true)
		await _segundos_de_juego(juego, 0.6)
		await _fotografiar(tree, carpeta_salida.path_join("07_recoleccion.png"), informe)
		juego.inyectar("recolectar", false)

	# Depredador: se coloca un tigre delante de la cámara (a donde mira el jugador) y se
	# espera a que lo detecte y empiece a acechar.
	juego.jugador.mover_a(Vector3.ZERO)
	var delante := -juego.jugador.global_transform.basis.z
	delante.y = 0.0
	delante = delante.normalized()
	var posicion := juego.jugador.global_position + delante * 12.0
	var creado: Dictionary = juego.crear_entidad("animal", [posicion.x, 0.0, posicion.z], {"especie": "tigre", "comportamiento": "acechador"})
	if bool(creado.get("ok", false)):
		var animal: UbAnimal = juego.entidades[str(creado["id"])]
		animal.rotation.y = PI * 0.5
		var aviso := false
		for _i in range(900):
			await tree.physics_frame
			if not is_instance_valid(animal):
				break
			if juego.depredador_acechando() and animal.estado_nombre() == "acechar":
				aviso = true
				break
		informe["depredador_detectado"] = aviso
		if not aviso:
			informe["errores"].append("El depredador no llegó a acechar en 15 segundos de juego")
		await _fotogramas(tree, 3)
		await _fotografiar(tree, carpeta_salida.path_join("08_depredador.png"), informe)

	# Noche y pausa.
	juego.ciclo.hora = 23.0
	juego.ciclo.actualizar()
	await _segundos_de_juego(juego, 0.3)
	await _fotografiar(tree, carpeta_salida.path_join("09_noche.png"), informe)
	juego.ciclo.hora = 9.0
	juego.ciclo.actualizar()
	UbShell.pausar()
	await _fotogramas(tree, 8)
	await _fotografiar(tree, carpeta_salida.path_join("10_pausa.png"), informe)
	UbShell.salir_al_estudio()
	informe["errores_del_motor"] = UbBridge.errores()
	if not (informe["errores_del_motor"] as Array).is_empty():
		informe["ok"] = false
	return informe


func _fotogramas(tree: SceneTree, cuantos: int) -> void:
	for _i in range(cuantos):
		await tree.process_frame


## Espera un tiempo de juego (el reloj del juego, no el de pared).
func _segundos_de_juego(juego: UbGameRoot, segundos: float) -> void:
	var inicio := juego.minutos_jugados
	for _i in range(2400):
		if juego.minutos_jugados - inicio >= segundos / 60.0:
			return
		await juego.get_tree().physics_frame


## Guarda lo que muestra la ventana en ese momento y no vuelve hasta que el archivo está
## escrito: si no se espera, la pantalla siguiente se captura en su lugar. Se espera a que
## el fotograma se haya dibujado; sin ventana (headless) no hay imagen y se anota el motivo.
func _fotografiar(tree: SceneTree, ruta: String, informe: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		informe["ok"] = false
		informe["capturas"].append({"ruta": ruta, "ok": false, "motivo": "sin_render"})
		return
	await RenderingServer.frame_post_draw
	var imagen := tree.root.get_texture().get_image()
	var err := imagen.save_png(ruta)
	var entrada := {"ruta": ruta, "ok": err == OK, "ancho": imagen.get_width(), "alto": imagen.get_height()}
	if err != OK:
		informe["ok"] = false
		entrada["motivo"] = error_string(err)
	informe["capturas"].append(entrada)
