class_name UbHUD
extends CanvasLayer
## Interfaz de la partida (secciones 7.1 y 15.4): joystick virtual, cámara táctil, salud,
## recursos, reloj, objetivo, avisos y botones de recolectar, correr, construir y pausar.
##
## Todo va anclado a los bordes, así que funciona en vertical y en horizontal. La
## interfaz no toca el juego: solo escribe en el estado de entrada compartido y emite
## señales que atiende la raíz de la partida.

signal pausa_pedida
signal receta_elegida(id: String)

const MARGEN := 14.0
const SENSIBILIDAD_MIRAR := 0.9

var entrada: UbInputState
var idioma := "es"
## Recetas del diseño, para el panel de construcción.
var recetas: Dictionary = {}
var raiz: Control
var mostrar_fps := false

var _zona_mirar: Control
var _joystick: UbJoystick
var _toque_mirar := -1
var _salud: ProgressBar
var _salud_texto: Label
var _recursos: Label
var _reloj: Label
var _objetivo: Label
var _aviso: Label
var _consejo: Label
var _fps: Label
var _boton_correr: Button
var _boton_construir: Button
var _boton_recolectar: Button
var _panel_construccion: PanelContainer
var _recetas_caja: VBoxContainer
var _texto_construccion: Label
var _aviso_tween: Tween
var _acento := UbUI.ACENTO


func _ready() -> void:
	layer = 1
	# Sigue funcionando con el juego en pausa (botón de pausa y menús).
	process_mode = Node.PROCESS_MODE_ALWAYS
	raiz = Control.new()
	raiz.name = "Interfaz"
	raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.theme = UbUI.tema(_acento)
	add_child(raiz)
	_construir_zona_de_mirar()
	_construir_panel_superior()
	_construir_controles()
	_construir_construccion()
	_aviso = UbUI.etiqueta("", 22, UbUI.TEXTO)
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.set_anchors_preset(Control.PRESET_CENTER)
	_aviso.offset_left = -200.0
	_aviso.offset_right = 200.0
	_aviso.offset_top = -120.0
	_aviso.offset_bottom = -70.0
	_aviso.modulate.a = 0.0
	raiz.add_child(_aviso)
	_consejo = UbUI.etiqueta("", 16, UbUI.TEXTO)
	_consejo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_consejo.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_consejo.offset_left = MARGEN
	_consejo.offset_right = -MARGEN
	_consejo.offset_top = -92.0
	_consejo.offset_bottom = -62.0
	raiz.add_child(_consejo)
	_fps = UbUI.etiqueta("", 14, UbUI.TEXTO_SUAVE)
	_fps.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_fps.offset_left = MARGEN
	_fps.offset_right = MARGEN + 120.0
	_fps.offset_top = -152.0
	_fps.offset_bottom = -130.0
	raiz.add_child(_fps)


## Zona que convierte los arrastres en giro de cámara. Está detrás del resto de controles,
## que se quedan con sus propios gestos.
func _construir_zona_de_mirar() -> void:
	_zona_mirar = Control.new()
	_zona_mirar.name = "ZonaMirar"
	_zona_mirar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_zona_mirar.mouse_filter = Control.MOUSE_FILTER_STOP
	_zona_mirar.gui_input.connect(_en_zona_de_mirar)
	raiz.add_child(_zona_mirar)


## El gesto queda consumido: la escena 3D no lo recibe también como rueda o clic.
func _marcar_consumido() -> void:
	var viewport := get_viewport()
	if viewport != null:
		viewport.set_input_as_handled()


func _en_zona_de_mirar(event: InputEvent) -> void:
	if entrada == null:
		return
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var es_toque := event is InputEventScreenTouch
	var es_boton: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT
	if es_toque or es_boton:
		var indice: int = event.index if es_toque else -2
		if event.pressed:
			_toque_mirar = indice
		elif _toque_mirar == indice:
			_toque_mirar = -1
		_marcar_consumido()
	elif _toque_mirar != -1 and ((event is InputEventScreenDrag and event.index == _toque_mirar) \
			or (event is InputEventMouseMotion and _toque_mirar == -2)):
		entrada.mirar += event.relative * SENSIBILIDAD_MIRAR
		_marcar_consumido()


func _construir_panel_superior() -> void:
	var salud_caja := VBoxContainer.new()
	salud_caja.set_anchors_preset(Control.PRESET_TOP_LEFT)
	salud_caja.position = Vector2(MARGEN, MARGEN)
	salud_caja.add_theme_constant_override("separation", 4)
	raiz.add_child(salud_caja)
	salud_caja.add_child(UbUI.etiqueta(UbI18n.texto("salud", idioma), 14, UbUI.TEXTO_SUAVE))
	_salud = ProgressBar.new()
	_salud.custom_minimum_size = Vector2(150.0, 16.0)
	_salud.show_percentage = false
	_salud.max_value = 100.0
	_salud.value = 100.0
	salud_caja.add_child(_salud)
	_salud_texto = UbUI.etiqueta("100 / 100", 14, UbUI.TEXTO)
	salud_caja.add_child(_salud_texto)

	var reloj_caja := VBoxContainer.new()
	reloj_caja.set_anchors_preset(Control.PRESET_CENTER_TOP)
	reloj_caja.offset_left = -110.0
	reloj_caja.offset_right = 110.0
	reloj_caja.offset_top = MARGEN
	reloj_caja.add_theme_constant_override("separation", 2)
	raiz.add_child(reloj_caja)
	_reloj = UbUI.etiqueta("", 19, UbUI.TEXTO)
	_reloj.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reloj_caja.add_child(_reloj)
	_objetivo = UbUI.etiqueta("", 14, UbUI.TEXTO_SUAVE)
	_objetivo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_objetivo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reloj_caja.add_child(_objetivo)

	var derecha := VBoxContainer.new()
	derecha.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	derecha.offset_left = -MARGEN - 150.0
	derecha.offset_right = -MARGEN
	derecha.offset_top = MARGEN
	derecha.add_theme_constant_override("separation", 6)
	derecha.alignment = BoxContainer.ALIGNMENT_BEGIN
	raiz.add_child(derecha)
	var pausa := UbUI.boton("II", 17, _acento)
	pausa.custom_minimum_size = Vector2(48.0, 44.0)
	pausa.size_flags_horizontal = Control.SIZE_SHRINK_END
	pausa.pressed.connect(func() -> void: pausa_pedida.emit())
	derecha.add_child(pausa)
	_recursos = UbUI.etiqueta("", 16, UbUI.TEXTO)
	_recursos.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	derecha.add_child(_recursos)


func _construir_controles() -> void:
	_joystick = UbJoystick.new()
	_joystick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_joystick.offset_left = MARGEN
	_joystick.offset_top = -MARGEN - UbJoystick.tamano().y
	_joystick.offset_bottom = -MARGEN
	_joystick.cambiado.connect(func(v: Vector2) -> void:
		if entrada != null:
			entrada.movimiento = Vector2(v.x, -v.y))
	raiz.add_child(_joystick)

	var botones := HBoxContainer.new()
	botones.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	botones.offset_right = -MARGEN
	botones.offset_bottom = -MARGEN
	botones.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	botones.add_theme_constant_override("separation", 8)
	raiz.add_child(botones)
	_boton_construir = _boton_control(UbI18n.texto("construir", idioma))
	_boton_construir.toggle_mode = true
	_boton_construir.toggled.connect(func(activo: bool) -> void:
		if activo:
			abrir_construccion(recetas)
		else:
			cerrar_construccion())
	botones.add_child(_boton_construir)
	_boton_correr = _boton_control(UbI18n.texto("correr", idioma))
	_boton_correr.toggle_mode = true
	_boton_correr.toggled.connect(func(activo: bool) -> void:
		if entrada != null:
			entrada.correr = activo)
	botones.add_child(_boton_correr)
	_boton_recolectar = _boton_control(UbI18n.texto("recolectar", idioma))
	_boton_recolectar.button_down.connect(func() -> void:
		if entrada != null:
			entrada.recolectar = true)
	_boton_recolectar.button_up.connect(func() -> void:
		if entrada != null:
			entrada.recolectar = false)
	botones.add_child(_boton_recolectar)


func _boton_control(texto: String) -> Button:
	var b := UbUI.boton(texto, 16, _acento)
	b.custom_minimum_size = Vector2(102.0, 54.0)
	return b


func _construir_construccion() -> void:
	_panel_construccion = PanelContainer.new()
	_panel_construccion.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_panel_construccion.offset_left = -MARGEN - 236.0
	_panel_construccion.offset_right = -MARGEN
	_panel_construccion.offset_bottom = -MARGEN - 66.0
	_panel_construccion.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel_construccion.visible = false
	raiz.add_child(_panel_construccion)
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 6)
	_panel_construccion.add_child(caja)
	caja.add_child(UbUI.etiqueta(UbI18n.texto("construir", idioma), 17, _acento))
	_recetas_caja = VBoxContainer.new()
	_recetas_caja.add_theme_constant_override("separation", 4)
	caja.add_child(_recetas_caja)
	_texto_construccion = UbUI.etiqueta("", 14, UbUI.TEXTO_SUAVE)
	_texto_construccion.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caja.add_child(_texto_construccion)
	var acciones := HBoxContainer.new()
	acciones.add_theme_constant_override("separation", 6)
	caja.add_child(acciones)
	for par in [["rotar", "rotar"], ["colocar", "colocar"], ["cancelar", "cancelar"]]:
		var b := UbUI.boton(UbI18n.texto(par[0], idioma), 15, _acento if par[1] != "cancelar" else UbUI.ALERTA)
		var accion: String = par[1]
		b.pressed.connect(func() -> void:
			if entrada != null:
				entrada.pulsar(accion))
		acciones.add_child(b)


## Muestra el panel con las recetas del diseño y su coste.
func abrir_construccion(recetas: Dictionary) -> void:
	for h in _recetas_caja.get_children():
		h.queue_free()
	var ids := recetas.keys()
	ids.sort()
	for id in ids:
		var r: Dictionary = recetas[id]
		var partes := PackedStringArray()
		var coste: Dictionary = r.get("coste", {})
		for recurso in coste.keys():
			partes.append("%d %s" % [int(coste[recurso]), UbI18n.nombre_recurso(str(recurso), idioma)])
		var b := UbUI.boton("%s   %s" % [str(r.get("nombre", id)), ", ".join(partes)], 15, _acento)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func() -> void: receta_elegida.emit(str(id)))
		_recetas_caja.add_child(b)
	_texto_construccion.text = ""
	_panel_construccion.visible = true


func cerrar_construccion() -> void:
	_panel_construccion.visible = false
	_boton_construir.set_pressed_no_signal(false)


## Muestra u oculta el panel de construcción. Devuelve true si queda abierto.
func alternar_panel_construccion() -> bool:
	if _panel_construccion.visible:
		_boton_construir.button_pressed = false
	else:
		_boton_construir.button_pressed = true
	return _panel_construccion.visible


## Mensaje del modo construcción: por qué no se puede colocar.
func estado_construccion(estado: Dictionary) -> void:
	if estado.get("activo", false) and str(estado.get("motivo", "")) != "":
		_texto_construccion.text = UbI18n.texto(str(estado["motivo"]), idioma)


func fijar_salud(actual: float, maxima: float) -> void:
	_salud.max_value = maxf(maxima, 1.0)
	_salud.value = clampf(actual, 0.0, _salud.max_value)
	_salud_texto.text = "%d / %d" % [int(ceilf(actual)), int(maxima)]
	var tinte := UbUI.EXITO if actual > maxima * 0.35 else UbUI.ALERTA
	var relleno: StyleBoxFlat = _salud.get_theme_stylebox("fill").duplicate()
	relleno.bg_color = tinte
	_salud.add_theme_stylebox_override("fill", relleno)


func fijar_recursos(inventario: UbInventory) -> void:
	var lineas := PackedStringArray()
	for id in inventario.ids():
		lineas.append("%s  %d" % [UbI18n.nombre_recurso(id, idioma), inventario.cantidad(id)])
	_recursos.text = "\n".join(lineas) if not lineas.is_empty() else " "


func fijar_reloj(hora: String, dia: int) -> void:
	_reloj.text = "%s %d  %s" % [UbI18n.texto("dia", idioma), dia, hora]


## Texto del objetivo, bajo el reloj.
func fijar_objetivo(texto: String) -> void:
	_objetivo.text = texto


## Aviso grande en el centro que se desvanece (depredador, objetivo cumplido…).
func avisar(texto: String, color: Color = UbUI.TEXTO) -> void:
	if texto == "":
		return
	_aviso.text = texto
	_aviso.add_theme_color_override("font_color", color)
	if _aviso_tween != null:
		_aviso_tween.kill()
	_aviso.modulate.a = 1.0
	_aviso_tween = create_tween()
	_aviso_tween.tween_interval(2.2)
	_aviso_tween.tween_property(_aviso, "modulate:a", 0.0, 1.2)


## Consejo contextual sobre los controles.
func consejo(texto: String) -> void:
	_consejo.text = texto


func fijar_fps(fps: float) -> void:
	_fps.text = "%s  %d" % [UbI18n.texto("fps", idioma), int(roundf(fps))] if mostrar_fps else ""
