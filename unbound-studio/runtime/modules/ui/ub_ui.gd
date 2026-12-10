class_name UbUI
extends RefCounted
## Ayudas de interfaz compartidas por los menús del runtime y por la interfaz de la
## partida (sección 11): un solo tema de colores, tipografía y botones para que todos
## los juegos se vean coherentes, con el color de acento que elija su diseño.


const FONDO := Color(0.043, 0.051, 0.075)
const PANEL := Color(0.085, 0.105, 0.15, 0.94)
const TEXTO := Color(0.94, 0.96, 0.95)
const TEXTO_SUAVE := Color(0.7, 0.76, 0.78)
const ACENTO := Color(0.91, 0.64, 0.23)
const ALERTA := Color(0.96, 0.42, 0.36)
const EXITO := Color(0.38, 0.8, 0.5)

static var _temas: Dictionary = {}


static func _estilo(tinte: Color, radio: float = 10.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = tinte
	s.set_corner_radius_all(int(radio))
	s.content_margin_left = 18.0
	s.content_margin_right = 18.0
	s.content_margin_top = 10.0
	s.content_margin_bottom = 10.0
	return s


## Tema del runtime. El color de acento puede cambiarlo el menú de cada juego.
static func tema(acento: Color = ACENTO) -> Theme:
	var clave := acento.to_html()
	if _temas.has(clave):
		return _temas[clave]
	var t := Theme.new()
	t.default_font_size = 17
	var normal := _estilo(PANEL)
	normal.border_width_bottom = 2
	normal.border_color = acento * Color(1, 1, 1, 0.55)
	var resaltado := _estilo(PANEL.lightened(0.07))
	resaltado.border_width_bottom = 3
	resaltado.border_color = acento
	var pulsado := _estilo(PANEL.darkened(0.2))
	pulsado.border_width_bottom = 1
	pulsado.border_color = acento
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", resaltado)
	t.set_stylebox("pressed", "Button", pulsado)
	t.set_stylebox("hover_pressed", "Button", pulsado)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_stylebox("disabled", "Button", _estilo(PANEL * Color(1, 1, 1, 0.5)))
	t.set_color("font_color", "Button", TEXTO)
	t.set_color("font_hover_color", "Button", acento)
	t.set_color("font_pressed_color", "Button", acento)
	t.set_color("font_hover_pressed_color", "Button", acento)
	t.set_color("font_disabled_color", "Button", TEXTO_SUAVE * Color(1, 1, 1, 0.6))
	t.set_font_size("font_size", "Button", 18)
	t.set_color("font_color", "Label", TEXTO)
	t.set_font_size("font_size", "Label", 17)
	var barra := _estilo(Color(0, 0, 0, 0.45), 5.0)
	barra.content_margin_top = 0.0
	barra.content_margin_bottom = 0.0
	barra.content_margin_left = 0.0
	barra.content_margin_right = 0.0
	var relleno := barra.duplicate()
	relleno.bg_color = acento
	t.set_stylebox("background", "ProgressBar", barra)
	t.set_stylebox("fill", "ProgressBar", relleno)
	var panel := _estilo(PANEL, 14.0)
	panel.content_margin_left = 22.0
	panel.content_margin_right = 22.0
	panel.content_margin_top = 18.0
	panel.content_margin_bottom = 18.0
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	var pista := _estilo(Color(1, 1, 1, 0.12), 4.0)
	pista.content_margin_top = 4.0
	pista.content_margin_bottom = 4.0
	pista.content_margin_left = 0.0
	pista.content_margin_right = 0.0
	var area := pista.duplicate()
	area.bg_color = acento
	area.content_margin_top = 0.0
	area.content_margin_bottom = 0.0
	t.set_stylebox("slider", "HSlider", pista)
	t.set_stylebox("grabber_area", "HSlider", area)
	t.set_stylebox("grabber_area_highlight", "HSlider", area)
	t.set_icon("grabber", "HSlider", _pomo(acento))
	t.set_icon("grabber_highlight", "HSlider", _pomo(acento.lightened(0.2)))
	t.set_icon("grabber_disabled", "HSlider", _pomo(TEXTO_SUAVE))
	t.set_color("font_color", "PopupMenu", TEXTO)
	t.set_color("font_hover_color", "PopupMenu", acento)
	t.set_stylebox("panel", "PopupMenu", panel)
	t.set_stylebox("hover", "PopupMenu", _estilo(acento * Color(1, 1, 1, 0.18), 6.0))
	_temas[clave] = t
	return t


static func _pomo(color: Color) -> ImageTexture:
	var img := Image.create(18, 18, false, Image.FORMAT_RGBA8)
	var c := Vector2(8.5, 8.5)
	for y in range(18):
		for x in range(18):
			if Vector2(x + 0.5, y + 0.5).distance_to(c) <= 8.0:
				img.set_pixel(x, y, color)
	return ImageTexture.create_from_image(img)


static func etiqueta(texto: String, tamano: int = 17, color: Color = TEXTO) -> Label:
	var l := Label.new()
	l.text = texto
	l.add_theme_font_size_override("font_size", tamano)
	l.add_theme_color_override("font_color", color)
	return l


static func boton(texto: String, tamano: int = 18, acento: Color = ACENTO) -> Button:
	var b := Button.new()
	b.text = texto
	b.theme = tema(acento)
	b.add_theme_font_size_override("font_size", tamano)
	return b


static func deslizador(valor: float, acento: Color = ACENTO) -> HSlider:
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = valor
	s.custom_minimum_size = Vector2(220.0, 34.0)
	s.theme = tema(acento)
	return s


static func fila(etiqueta_texto: String, control: Control, tamano: int = 17, acento: Color = ACENTO) -> HBoxContainer:
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 16)
	var l := etiqueta(etiqueta_texto, tamano)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.add_child(l)
	fila.add_child(control)
	return fila


## Pantalla completa con título, subtítulo y una columna centrada para los controles.
static func pantalla(titulo: String, subtitulo: String = "", acento: Color = ACENTO) -> Dictionary:
	var raiz := Control.new()
	raiz.name = "Pantalla"
	raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	raiz.theme = tema(acento)
	var fondo := ColorRect.new()
	fondo.color = FONDO
	fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	raiz.add_child(fondo)
	var centrado := CenterContainer.new()
	centrado.set_anchors_preset(Control.PRESET_FULL_RECT)
	raiz.add_child(centrado)
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 12)
	caja.alignment = BoxContainer.ALIGNMENT_CENTER
	centrado.add_child(caja)
	if titulo != "":
		var t := etiqueta(titulo, 34, acento)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caja.add_child(t)
	if subtitulo != "":
		var s := etiqueta(subtitulo, 17, TEXTO_SUAVE)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caja.add_child(s)
		caja.add_child(_separacion(8.0))
	return {"raiz": raiz, "caja": caja, "fondo": fondo, "centrado": centrado}


static func _separacion(alto: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, alto)
	return c


## Aplica un ancho mínimo cómodo en móvil a los botones de una columna.
static func anchura_movil(nodo: Control, unidades: float = 280.0) -> void:
	nodo.custom_minimum_size = Vector2(unidades, 0)
