extends CanvasLayer
## Menús del runtime (Autoload UbShell): la estructura obligatoria de todo juego de la
## sección 11 (pantalla de arranque, menú principal, opciones, pausa, carga, derrota y
## victoria, créditos automáticos) y el formulario para reportar un problema al agente.
##
## El agente no escribe estos menús: salen del documento de diseño (nombre, logo,
## orientación, color del menú, portada y música) y de los ajustes del usuario.
##
## Ficha del diseño que los personaliza:
##   ficha.logo            imagen del juego, relativa a la carpeta del proyecto
##   ficha.menu.color      color de acento de los menús ("#e0a23a" o [r, g, b])
##   ficha.menu.portada    imagen de fondo del menú, relativa a la carpeta del proyecto
##   ficha.menu.musica     identificador de una música del catálogo

signal partida_iniciada(ranura: int)
signal partida_cerrada

## Tamaño lógico de la interfaz: el mismo en portrait y en landscape, girado.
const PANTALLA_HORIZONTAL := Vector2i(915, 412)
const CAPA := 10
const TEXTOS_FUENTE := "https://godotengine.org"

var proyecto: UbGameData
var carpeta_proyecto := ""
var juego: UbGameRoot
var ranura := 0
var en_partida := false

var _raiz: Control
var _pantallas: Dictionary = {}
var _actual := ""
var _acento: Color = UbUI.ACENTO
var _idioma := "es"
var _botones_menu: Dictionary = {}
var _barra_carga: ProgressBar
var _etiqueta_de_carga: Label
var _aviso: PanelContainer
var _aviso_texto: Label
var _ranura_pendiente := 0
var _resultado := ""


func _ready() -> void:
	layer = CAPA
	process_mode = Node.PROCESS_MODE_ALWAYS
	_raiz = Control.new()
	_raiz.name = "Estudio"
	_raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	_raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raiz.theme = UbUI.tema(_acento)
	add_child(_raiz)
	_idioma = UbSettings.idioma()
	UbSettings.cambiado.connect(_en_ajuste_cambiado)
	get_tree().root.size_changed.connect(_en_cambio_de_tamano)
	_en_cambio_de_tamano()
	_crear_aviso()


func _t(id: String) -> String:
	return UbI18n.texto(id, _idioma)


func _en_ajuste_cambiado(clave: String, _valor) -> void:
	if clave == "idioma":
		_idioma = UbSettings.idioma()
		if not _actual in ["", "cargando"]:
			_reconstruir(_actual)
			_mostrar(_actual)


## La interfaz se dibuja en un lienzo lógico de 915 x 412 (o girado en portrait) y el
## motor lo escala al tamaño real del teléfono.
func _en_cambio_de_tamano() -> void:
	var horizontal := true
	if proyecto != null and str(proyecto.ficha("orientacion", "horizontal")) == "vertical":
		horizontal = false
	get_tree().root.content_scale_size = PANTALLA_HORIZONTAL if horizontal else Vector2i(PANTALLA_HORIZONTAL.y, PANTALLA_HORIZONTAL.x)


func _notification(que: int) -> void:
	# Botón «atrás» de Android: cierra la pantalla actual; en partida, abre la pausa.
	if que == NOTIFICATION_WM_GO_BACK_REQUEST:
		_atras()


# ---------------------------------------------------------------------------
# Entrada del agente y de la app
# ---------------------------------------------------------------------------

## Arranque del runtime sin juego cargado: muestra la pantalla de bienvenida.
func mostrar_arranque() -> void:
	_reconstruir("arranque")
	_mostrar("arranque")


## Lee el documento de diseño de un proyecto y prepara sus menús.
func cargar_proyecto(carpeta: String) -> Dictionary:
	var ruta_limpia := carpeta.strip_edges()
	var ruta := ruta_limpia.path_join("diseno.json")
	proyecto = null
	carpeta_proyecto = ""
	if not FileAccess.file_exists(ruta):
		return {"ok": false, "motivo": "sin_diseno", "ruta": ruta}
	var datos := UbGameData.desde_json(FileAccess.get_file_as_string(ruta))
	if datos == null:
		return {"ok": false, "motivo": "json_invalido", "ruta": ruta}
	proyecto = datos
	carpeta_proyecto = ruta_limpia
	# La partida abierta de este proyecto pasa a usar el mismo documento que el estudio;
	# sus cambios (entidades, terreno editado) se guardan así en el mismo diseño.
	if is_instance_valid(juego) and juego.montado and juego.carpeta == ruta_limpia:
		juego.datos = datos
	UbAssets.establecer_proyecto(ruta_limpia)
	_acento = _color_de_menu()
	_raiz.theme = UbUI.tema(_acento)
	_aplicar_orientacion()
	_en_cambio_de_tamano()
	for clave in _pantallas.keys():
		_pantallas[clave].queue_free()
	_pantallas.clear()
	UbAudio.tema(_musica_de_menu())
	var errores := datos.errores()
	return {"ok": errores.is_empty(), "errores": errores, "avisos": datos.avisos, "nombre": datos.nombre()}


## Muestra una pantalla por su nombre (arranque, menu, ranuras, opciones, creditos).
func abrir_pantalla(nombre: String) -> void:
	_mostrar_o_reconstruir(nombre)


## Pantalla visible ahora: arranque, menu, ranuras, opciones, creditos, pausa,
## informe, confirmar, fin, cargando o "" (ninguna: se está jugando).
func pantalla_actual() -> String:
	return _actual


## Textos de los botones del menú principal (lo usa la verificación de la sección 8.3).
func botones_del_menu() -> PackedStringArray:
	var out := PackedStringArray()
	for id in ["jugar", "continuar", "opciones", "creditos", "salir"]:
		if _botones_menu.has(id):
			var b: Button = _botones_menu[id]
			if is_instance_valid(b):
				out.append(b.text)
	return out


## Monta la partida en una ranura. cargar = true restaura la partida guardada.
func iniciar_partida(ranura_nueva: int, cargar: bool) -> Dictionary:
	if proyecto == null or carpeta_proyecto == "":
		return {"ok": false, "motivo": "sin_proyecto"}
	_cerrar_juego()
	UbAudio.tema("")
	_reconstruir_carga(_t("cargando_partida") if cargar else _t("cargando"))
	get_tree().paused = false
	juego = UbGameRoot.new()
	juego.name = "Partida"
	juego.process_mode = Node.PROCESS_MODE_PAUSABLE
	# La raíz no acepta hijos mientras monta la escena principal (arranque en frío y
	# verificación automática): se añade en diferido y se espera a que esté en el árbol.
	get_tree().root.add_child.call_deferred(juego)
	for _i in range(300):
		if not is_instance_valid(juego):
			return {"ok": false, "motivo": "cancelado"}
		if juego.is_inside_tree():
			break
		await get_tree().process_frame
	juego.progreso_carga.connect(_en_progreso_carga)
	juego.pausa_pedida.connect(pausar)
	juego.terminado.connect(_fin_de_partida)
	ranura = ranura_nueva
	juego.ranura = ranura_nueva
	await juego.montar(proyecto, carpeta_proyecto)
	if not is_instance_valid(juego) or not juego.montado:
		return {"ok": false, "motivo": "no_montado"}
	var restaurado := {}
	if cargar:
		restaurado = juego.cargar_partida(ranura_nueva)
		if not bool(restaurado.get("ok", false)):
			_cerrar_juego()
			_reconstruir("menu")
			_mostrar("menu")
			return {"ok": false, "motivo": "ranura_vacia", "ranura": ranura_nueva}
	en_partida = true
	_mostrar("")
	partida_iniciada.emit(ranura_nueva)
	return {"ok": true, "ranura": ranura_nueva, "cargado": restaurado}


func _en_progreso_carga(texto: String, proporcion: float) -> void:
	if is_instance_valid(_barra_carga):
		_barra_carga.value = clampf(proporcion, 0.0, 1.0)
	if is_instance_valid(_etiqueta_de_carga):
		_etiqueta_de_carga.text = texto


## Pausa la partida y muestra su menú.
func pausar() -> void:
	if not en_partida or not is_instance_valid(juego) or get_tree().paused:
		return
	juego.pausar()
	_reconstruir("pausa")
	_mostrar("pausa")


func reanudar() -> void:
	if not is_instance_valid(juego):
		return
	juego.reanudar()
	_mostrar("")


## Cierra la partida montada sin pasar por el menú (lo usa la herramienta game_stop).
func cerrar_partida() -> void:
	_cerrar_juego()
	if not _actual in ["", "cargando"]:
		_reconstruir("menu")
		_mostrar("menu")


## Guarda la partida, cierra el juego y vuelve al menú principal.
func salir_al_estudio() -> Dictionary:
	var r := {"ok": true, "guardado": false}
	if is_instance_valid(juego):
		r = juego.salir()
		r["guardado"] = bool(r.get("ok", false))
	_cerrar_juego()
	_reconstruir("menu")
	_mostrar("menu")
	UbAudio.tema(_musica_de_menu())
	partida_cerrada.emit()
	return r


## Añade el informe del jugador a problemas.json; el agente lo lee al volver al estudio.
func reportar_problema(texto: String) -> Dictionary:
	if proyecto == null or carpeta_proyecto == "":
		return {"ok": false, "motivo": "sin_proyecto"}
	var ruta := carpeta_proyecto.path_join("problemas.json")
	var lista = UbSave.cargar_json(ruta)
	if not lista is Array:
		lista = []
	var estado: Dictionary = juego.info() if is_instance_valid(juego) and juego.montado else {}
	var errores := UbBridge.errores()
	lista.append({"fecha": Time.get_datetime_string_from_system(), "texto": texto.strip_edges(),
		"estado": estado, "errores": errores.slice(maxi(errores.size() - 20, 0)), "diseno": proyecto.a_json().sha256_text()})
	var err := UbSave.guardar_json(ruta, lista)
	var r := {"ok": err == OK, "ruta": ruta, "total": lista.size()}
	if err == OK:
		UbBridge.emitir_evento("problema_reportado", {"texto": texto.strip_edges().left(300)})
	return r


## Verificación automática de la sección 8.3 sobre un proyecto. Escribe el informe en
## la carpeta del proyecto y termina con código 0 (aprobada) o 1 (con fallos).
func ejecutar_verificacion(carpeta: String) -> void:
	var informe: Dictionary = await UbVerifier.new().ejecutar(carpeta)
	var texto := JSON.stringify(informe, "\t")
	var f := FileAccess.open(carpeta.path_join("verificacion.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(texto)
		f.close()
	print("UB_VERIFICACION " + JSON.stringify(informe))
	get_tree().quit(0 if bool(informe.get("ok", false)) else 1)


# ---------------------------------------------------------------------------
# Navegación
# ---------------------------------------------------------------------------

func _cerrar_juego() -> void:
	if is_instance_valid(juego):
		juego.process_mode = Node.PROCESS_MODE_DISABLED
		juego.queue_free()
	juego = null
	en_partida = false
	get_tree().paused = false


func _fin_de_partida(resultado: String) -> void:
	if not is_instance_valid(juego):
		return
	_resultado = resultado
	UbBridge.emitir_evento("fin_de_partida", {"resultado": resultado, "ranura": ranura})
	get_tree().paused = true
	UbAudio.musica("ninguna")
	_reconstruir("fin")
	_mostrar("fin")


func _mostrar(nombre: String) -> void:
	for clave in _pantallas.keys():
		_pantallas[clave].visible = clave == nombre
	_actual = nombre


## Reconstruye una pantalla (sus textos y datos cambian con el idioma y la partida).
func _reconstruir(nombre: String) -> void:
	if _pantallas.has(nombre) and is_instance_valid(_pantallas[nombre]):
		_pantallas[nombre].queue_free()
	_pantallas.erase(nombre)
	var pantalla: Control
	match nombre:
		"arranque": pantalla = _crear_arranque()
		"menu": pantalla = _crear_menu()
		"ranuras": pantalla = _crear_ranuras()
		"opciones": pantalla = _crear_opciones()
		"creditos": pantalla = _crear_creditos()
		"pausa": pantalla = _crear_pausa()
		"informe": pantalla = _crear_informe()
		"confirmar": pantalla = _crear_confirmacion()
		"fin": pantalla = _crear_fin()
	if pantalla != null:
		pantalla.name = "Pantalla_" + nombre
		_raiz.add_child(pantalla)
		_pantallas[nombre] = pantalla


func _reconstruir_carga(texto: String) -> void:
	if _pantallas.has("cargando") and is_instance_valid(_pantallas["cargando"]):
		_pantallas["cargando"].queue_free()
	_pantallas.erase("cargando")
	var p := UbUI.pantalla(_nombre_del_juego(), "", _acento)
	_portada(p.raiz)
	_etiqueta_de_carga = UbUI.etiqueta(texto, 17, UbUI.TEXTO_SUAVE)
	_etiqueta_de_carga.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.caja.add_child(_etiqueta_de_carga)
	_barra_carga = ProgressBar.new()
	_barra_carga.min_value = 0.0
	_barra_carga.max_value = 1.0
	_barra_carga.value = 0.0
	_barra_carga.show_percentage = false
	_barra_carga.custom_minimum_size = Vector2(360.0, 14.0)
	p.caja.add_child(_barra_carga)
	p.raiz.name = "Pantalla_cargando"
	_raiz.add_child(p.raiz)
	_pantallas["cargando"] = p.raiz


func _mostrar_o_reconstruir(nombre: String) -> void:
	_reconstruir(nombre)
	_mostrar(nombre)


func ir_al_menu() -> void:
	_mostrar_o_reconstruir("menu")


func _volver_al_menu() -> void:
	ir_al_menu()


func _atras() -> void:
	match _actual:
		"arranque":
			ir_al_menu()
		"menu":
			_salir()
		"opciones", "creditos", "ranuras", "informe", "confirmar":
			if en_partida:
				_mostrar_o_reconstruir("pausa")
			else:
				ir_al_menu()
		"pausa":
			reanudar()
		"fin":
			salir_al_estudio()
		"cargando", "":
			pass


func _salir() -> void:
	get_tree().quit()


func _elegir_ranura(numero: int, vacia: bool) -> void:
	if vacia:
		iniciar_partida(numero, false)
	else:
		_ranura_pendiente = numero
		_mostrar_o_reconstruir("confirmar")


# ---------------------------------------------------------------------------
# Construcción de pantallas
# ---------------------------------------------------------------------------

func _nombre_del_juego() -> String:
	return proyecto.nombre() if proyecto != null else _t("estudio")


func _boton(texto: String, accion: Callable, tamano: int = 19) -> Button:
	var b := UbUI.boton(texto, tamano, _acento)
	b.custom_minimum_size = Vector2(300.0, 50.0)
	b.pressed.connect(func() -> void:
		UbAudio.clic()
		accion.call())
	return b


func _hueco(alto: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, alto)
	return c


## Tocar en cualquier parte de la pantalla continúa (arranque).
func _al_tocar(control: Control, accion: Callable) -> void:
	control.gui_input.connect(func(event: InputEvent) -> void:
		var continuar := false
		if event is InputEventScreenTouch:
			continuar = (event as InputEventScreenTouch).pressed
		elif event is InputEventMouseButton:
			continuar = (event as InputEventMouseButton).pressed
		if continuar:
			accion.call())


## Logo del juego desde la carpeta del proyecto; null si no hay imagen válida.
func _logo() -> TextureRect:
	if proyecto == null or carpeta_proyecto == "":
		return null
	var relativo := str(proyecto.ficha("logo", ""))
	if relativo == "" or relativo.begins_with("/") or relativo.contains(".."):
		return null
	var ruta := carpeta_proyecto.path_join(relativo)
	if not FileAccess.file_exists(ruta):
		return null
	var img := Image.load_from_file(ruta)
	if img == null or img.is_empty():
		return null
	var rect := TextureRect.new()
	rect.texture = ImageTexture.create_from_image(img)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(0, 110.0)
	return rect


## Portada del menú: imagen a pantalla completa, atenuada para que el texto se lea.
func _portada(raiz: Control) -> void:
	if proyecto != null and carpeta_proyecto != "":
		var menu = proyecto.ficha("menu", {})
		if menu is Dictionary:
			var relativo := str(menu.get("portada", ""))
			if relativo != "" and not relativo.begins_with("/") and not relativo.contains(".."):
				var ruta := carpeta_proyecto.path_join(relativo)
				if FileAccess.file_exists(ruta):
					var img := Image.load_from_file(ruta)
					if img != null and not img.is_empty():
						_fondo_de_imagen(raiz, ImageTexture.create_from_image(img), 0.5)
						return
	_portada_del_kit(raiz)


## Sin portada en la ficha, el fondo de los menús es el suelo del bioma sacado del kit,
## atenuado. El entorno manda también en los menús: nunca un fondo plano.
func _portada_del_kit(raiz: Control) -> void:
	var bioma := str(proyecto.mundo("bioma", "selva")) if proyecto != null else "selva"
	var rol := "suelo_tierra" if bioma == "desierto" else "suelo_hierba"
	var textura := UbAssets.textura(UbAssets.id_de_rol(rol))
	if textura != null:
		_fondo_de_imagen(raiz, textura, 0.34)


func _fondo_de_imagen(raiz: Control, textura: Texture2D, atenuado: float) -> void:
	var fondo := TextureRect.new()
	fondo.texture = textura
	fondo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fondo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	fondo.modulate = Color(atenuado, atenuado, atenuado)
	raiz.add_child(fondo)
	raiz.move_child(fondo, 1)


func _crear_arranque() -> Control:
	var p := UbUI.pantalla("", "", _acento)
	_portada(p.raiz)
	var logo := _logo()
	if logo != null:
		p.caja.add_child(logo)
	var titulo := UbUI.etiqueta(_nombre_del_juego(), 40, _acento)
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.caja.add_child(titulo)
	var sub := UbUI.etiqueta(_t("tocar_continuar"), 17, UbUI.TEXTO_SUAVE)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.caja.add_child(_hueco(10.0))
	p.caja.add_child(sub)
	_al_tocar(p.raiz, ir_al_menu)
	return p.raiz


func _crear_menu() -> Control:
	var p := UbUI.pantalla("", "", _acento)
	_portada(p.raiz)
	var logo := _logo()
	_botones_menu = {}
	if logo != null:
		p.caja.add_child(logo)
	else:
		var titulo := UbUI.etiqueta(_nombre_del_juego(), 36, _acento)
		titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		p.caja.add_child(titulo)
	var hay_guardado := _hay_guardado()
	var continuar := _boton(_t("continuar"), _continuar)
	continuar.disabled = not hay_guardado
	var botones := {
		"jugar": _boton(_t("jugar"), func() -> void: _mostrar_o_reconstruir("ranuras")),
		"continuar": continuar,
		"opciones": _boton(_t("opciones"), func() -> void: _mostrar_o_reconstruir("opciones")),
		"creditos": _boton(_t("creditos"), func() -> void: _mostrar_o_reconstruir("creditos")),
		"salir": _boton(_t("salir"), _salir),
	}
	for id in botones.keys():
		_botones_menu[id] = botones[id]
		p.caja.add_child(botones[id])
	p.caja.add_theme_constant_override("separation", 8)
	return p.raiz


func _hay_guardado() -> bool:
	if carpeta_proyecto == "":
		return false
	for r in UbSave.info_ranuras(carpeta_proyecto):
		if not bool(r["vacia"]):
			return true
	return false


## Ranura con la partida guardada más reciente (para «Continuar»).
func _ultima_ranura() -> int:
	var mejor := 0
	var fecha := ""
	for r in UbSave.info_ranuras(carpeta_proyecto):
		if not bool(r["vacia"]) and str(r["fecha"]) > fecha:
			fecha = str(r["fecha"])
			mejor = int(r["ranura"])
	return mejor


func _continuar() -> void:
	var r := _ultima_ranura()
	if r > 0:
		iniciar_partida(r, true)


func _crear_ranuras() -> Control:
	var p := UbUI.pantalla(_t("eleccion_ranura"), _nombre_del_juego(), _acento)
	_portada(p.raiz)
	var ranuras: Array = UbSave.info_ranuras(carpeta_proyecto) if carpeta_proyecto != "" else []
	for r in ranuras:
		var d: Dictionary = r
		var numero := int(d["ranura"])
		var texto := "%s %d  ·  %s" % [_t("ranura"), numero, _t("ranura_vacia")]
		if not bool(d["vacia"]):
			texto = "%s %d  ·  %s  ·  %s" % [_t("ranura"), numero, _t("minutos_jugados") % int(float(d["minutos"])), _fecha_corta(str(d["fecha"]))]
		p.caja.add_child(_boton(texto, func() -> void: _elegir_ranura(numero, bool(d["vacia"]))))
	p.caja.add_child(_hueco(4.0))
	p.caja.add_child(_boton(_t("volver"), _volver_al_menu))
	p.caja.add_theme_constant_override("separation", 8)
	return p.raiz


func _fecha_corta(iso: String) -> String:
	return iso.replace("T", "  ").left(16) if iso.length() >= 16 else iso


func _crear_confirmacion() -> Control:
	var p := UbUI.pantalla(_t("confirmar"), "", _acento)
	_portada(p.raiz)
	var texto := UbUI.etiqueta(_t("sobrescribir_ranura") % _ranura_pendiente, 17, UbUI.TEXTO)
	texto.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texto.custom_minimum_size = Vector2(_ancho_util(420.0), 0.0)
	texto.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.caja.add_child(texto)
	p.caja.add_child(_hueco(6.0))
	p.caja.add_child(_boton(_t("jugar"), func() -> void: iniciar_partida(_ranura_pendiente, false)))
	p.caja.add_child(_boton(_t("cancelar"), _mostrar_o_reconstruir.bind("ranuras")))
	return p.raiz


func _crear_opciones() -> Control:
	var p := UbUI.pantalla(_t("opciones"), "", _acento)
	_portada(p.raiz)
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 8)
	p.caja.add_child(caja)

	var musica := UbUI.deslizador(float(UbSettings.obtener("volumen_musica")), _acento)
	musica.custom_minimum_size = Vector2(170.0, 34.0)
	musica.value_changed.connect(func(v: float) -> void: UbSettings.poner("volumen_musica", v))
	caja.add_child(UbUI.fila(_t("volumen_musica"), musica, 17, _acento))

	var efectos := UbUI.deslizador(float(UbSettings.obtener("volumen_efectos")), _acento)
	efectos.custom_minimum_size = Vector2(170.0, 34.0)
	efectos.value_changed.connect(func(v: float) -> void: UbSettings.poner("volumen_efectos", v))
	caja.add_child(UbUI.fila(_t("volumen_efectos"), efectos, 17, _acento))

	var calidad := _boton_corto(_texto_calidad(str(UbSettings.obtener("calidad"))), _alternar_calidad)
	caja.add_child(UbUI.fila(_t("calidad"), calidad, 17, _acento))

	var sensibilidad := UbUI.deslizador(float(UbSettings.obtener("sensibilidad")), _acento)
	sensibilidad.min_value = 0.3
	sensibilidad.max_value = 2.0
	sensibilidad.value = clampf(float(UbSettings.obtener("sensibilidad")), 0.3, 2.0)
	sensibilidad.value_changed.connect(func(v: float) -> void: UbSettings.poner("sensibilidad", v))
	caja.add_child(UbUI.fila(_t("sensibilidad"), sensibilidad, 17, _acento))

	var idioma := _boton_corto(_texto_idioma(), _alternar_idioma)
	caja.add_child(UbUI.fila(_t("idioma"), idioma, 17, _acento))

	p.caja.add_child(_hueco(4.0))
	p.caja.add_child(_boton(_t("volver"), func() -> void: _atras()))
	return p.raiz


func _boton_corto(texto: String, accion: Callable) -> Button:
	var b := _boton(texto, accion, 17)
	b.custom_minimum_size = Vector2(190.0, 44.0)
	return b


func _texto_calidad(calidad: String) -> String:
	match calidad:
		"baja": return _t("calidad_baja")
		"alta": return _t("calidad_alta")
	return _t("calidad_media")


func _alternar_calidad() -> void:
	var orden := ["baja", "media", "alta"]
	var actual := orden.find(str(UbSettings.obtener("calidad")))
	UbSettings.poner("calidad", orden[(actual + 1) % orden.size()])
	_reconstruir_y_mostrar("opciones")


func _alternar_idioma() -> void:
	UbSettings.poner("idioma", "en" if _idioma == "es" else "es")
	# El cambio de idioma reconstruye la pantalla desde la señal de UbSettings.


func _texto_idioma() -> String:
	return _t("idioma_es") if _idioma == "es" else _t("idioma_en")


func _reconstruir_y_mostrar(nombre: String) -> void:
	_reconstruir(nombre)
	_mostrar(nombre)


func _crear_creditos() -> Control:
	var p := UbUI.pantalla(_t("creditos"), _nombre_del_juego(), _acento)
	_portada(p.raiz)
	var texto := RichTextLabel.new()
	texto.bbcode_enabled = true
	texto.scroll_active = true
	texto.custom_minimum_size = Vector2(_ancho_util(660.0), 270.0)
	texto.text = _texto_creditos()
	var marco := PanelContainer.new()
	marco.add_child(texto)
	p.caja.add_child(marco)
	p.caja.add_child(_boton(_t("volver"), func() -> void: _atras()))
	return p.raiz


## Créditos generados a partir del catálogo: motor, herramienta y cada asset con su
## autor, su fuente y su licencia (sección 11.4).
func _texto_creditos() -> String:
	var lineas := PackedStringArray()
	var color := "#" + _acento.to_html(false)
	lineas.append("[center][font_size=22][color=%s]%s[/color][/font_size][/center]" % [color, _bb(_nombre_del_juego())])
	lineas.append("[center]%s[/center]" % _bb(_t("hecho_con")))
	lineas.append("")
	lineas.append("[b]Godot Engine 4[/b] — Licencia MIT")
	lineas.append("Copyright (c) 2014-present Godot Engine contributors (see AUTHORS.md).")
	lineas.append("Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur.")
	lineas.append(TEXTOS_FUENTE)
	lineas.append("")
	lineas.append("[b]Unbound Studio[/b] — Licencia MIT")
	lineas.append("")
	lineas.append("[b][color=%s]%s[/color][/b]" % [color, _bb(_t("assets"))])
	for a in UbAssets.creditos():
		lineas.append("")
		lineas.append("[b]%s[/b] (%s)" % [_bb(str(a["id"])), _bb(str(a["tipo"]))])
		lineas.append("%s: %s   ·   %s: %s" % [_t("autor"), _bb(str(a["autor"])), _t("licencia"), _bb(str(a["licencia"]))])
		lineas.append("%s: %s" % [_t("fuente"), _bb(str(a["url"]))])
	return "\n".join(lineas)


## Escapa corchetes para que un nombre no se interprete como código del texto enriquecido.
func _bb(texto: String) -> String:
	return texto.replace("[", "[lb]").replace("]", "[rb]")


func _crear_pausa() -> Control:
	var p := _pantalla_superpuesta(_t("pausa"))
	p.caja.add_child(_boton(_t("reanudar"), reanudar))
	p.caja.add_child(_boton(_t("volver_estudio"), salir_al_estudio))
	p.caja.add_child(_boton(_t("reportar_problema"), func() -> void: _mostrar_o_reconstruir("informe")))
	p.caja.add_theme_constant_override("separation", 8)
	return p.raiz


func _pantalla_superpuesta(titulo: String) -> Dictionary:
	var p := UbUI.pantalla(titulo, "", _acento)
	p.fondo.color = Color(0.02, 0.025, 0.04, 0.8)
	return p


func _crear_informe() -> Control:
	var p := _pantalla_superpuesta(_t("reportar_problema"))
	var descripcion := TextEdit.new()
	descripcion.placeholder_text = _t("describir_problema")
	descripcion.custom_minimum_size = Vector2(_ancho_util(600.0), 150.0)
	descripcion.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	var marco := PanelContainer.new()
	marco.add_child(descripcion)
	p.caja.add_child(marco)
	p.caja.add_child(_hueco(4.0))
	p.caja.add_child(_boton(_t("enviar"), func() -> void:
		var r := reportar_problema(descripcion.text)
		if bool(r.get("ok", false)):
			mostrar_aviso(_t("problema_enviado"))
			_mostrar_o_reconstruir("pausa")
		else:
			mostrar_aviso(_t("sin_proyecto"))))
	p.caja.add_child(_boton(_t("cancelar"), func() -> void: _atras()))
	return p.raiz


func _crear_fin() -> Control:
	var victoria := _resultado == "victoria"
	var p := _pantalla_superpuesta(_t("victoria") if victoria else _t("derrota"))
	p.fondo.color = Color(0.02, 0.025, 0.04, 0.9)
	if is_instance_valid(juego) and juego.montado:
		var info: Dictionary = juego.info()
		var tiempo: Dictionary = info.get("tiempo", {})
		var resumen := "%s %s  ·  %s %s  ·  %s" % [_t("dia"), str(tiempo.get("dia", 1)), _t("tiempo"),
			str(tiempo.get("minutos_jugados", 0.0)), _texto_recolectado(info)]
		var etiqueta := UbUI.etiqueta(resumen, 17, UbUI.TEXTO_SUAVE)
		etiqueta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		p.caja.add_child(etiqueta)
		p.caja.add_child(_hueco(6.0))
	p.caja.add_child(_boton(_t("reintentar"), func() -> void: iniciar_partida(ranura, false)))
	p.caja.add_child(_boton(_t("menu_principal"), salir_al_estudio))
	return p.raiz


## Ancho disponible para un panel, sin pasarse en portrait (412 px lógicos).
func _ancho_util(deseado: float) -> float:
	return minf(deseado, maxf(_raiz.size.x - 48.0, 200.0))


func _texto_recolectado(info: Dictionary) -> String:
	var partes := PackedStringArray()
	var inventario: Dictionary = (info.get("jugador", {}) as Dictionary).get("inventario", {})
	for recurso in inventario.keys():
		partes.append("%s %d" % [UbI18n.nombre_recurso(str(recurso), _idioma), int(inventario[recurso])])
	return ", ".join(partes) if not partes.is_empty() else "—"


func _crear_aviso() -> void:
	_aviso = PanelContainer.new()
	_aviso.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aviso.visible = false
	_aviso.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_aviso.offset_top = 14.0
	_aviso_texto = UbUI.etiqueta("", 16, UbUI.TEXTO)
	_aviso.add_child(_aviso_texto)
	_raiz.add_child(_aviso)
	_raiz.move_child(_aviso, 0)


func mostrar_aviso(texto: String, segundos: float = 2.6) -> void:
	_aviso_texto.text = texto
	_aviso.visible = true
	_aviso.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(segundos)
	tw.tween_property(_aviso, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func() -> void: _aviso.visible = false)


# ---------------------------------------------------------------------------
# Ajustes del juego que vienen del diseño
# ---------------------------------------------------------------------------

func _color_de_menu() -> Color:
	if proyecto == null:
		return UbUI.ACENTO
	var menu = proyecto.ficha("menu", {})
	if not menu is Dictionary:
		return UbUI.ACENTO
	var color = menu.get("color", null)
	if color is String and (color as String).begins_with("#") and (color as String).length() == 7:
		return Color.from_string(str(color), UbUI.ACENTO)
	if color is Array and (color as Array).size() == 3:
		return Color(float(color[0]), float(color[1]), float(color[2]))
	return UbUI.ACENTO


func _musica_de_menu() -> String:
	if proyecto == null:
		return ""
	var menu = proyecto.ficha("menu", {})
	if not menu is Dictionary:
		return ""
	return str(menu.get("musica", ""))


func _aplicar_orientacion() -> void:
	# Solo las pantallas de móvil admiten fijar la orientación (escritorio y headless no).
	if not DisplayServer.get_name() in ["android", "ios"]:
		return
	var vertical := proyecto != null and str(proyecto.ficha("orientacion", "horizontal")) == "vertical"
	DisplayServer.screen_set_orientation(DisplayServer.SCREEN_PORTRAIT if vertical else DisplayServer.SCREEN_LANDSCAPE)
