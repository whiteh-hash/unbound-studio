extends Node
## Audio del runtime (Autoload UbAudio): pasos según el tipo de suelo, golpes de
## recolección, construcción, ataques, ambiente por bioma y música que pasa a tensión
## cuando un depredador acecha (sección 7.1).
##
## El kit de sonido se carga desde archivos WAV del catálogo sin pasar por el importador.
## Si falta un sonido se anota en "faltas" para que el agente lo sepa, pero el juego sigue.

const BUS_MUSICA := "Musica"
const BUS_EFECTOS := "Efectos"
const BUS_AMBIENTE := "Ambiente"
const REPRODUCTORES_POR_BUS := 8
const SILENCIO_DB := -60.0

var faltas: PackedStringArray = []

var _jugadores: Dictionary = {}
var _ambientes: Dictionary = {}
var _musica: Dictionary = {}
var _tema: AudioStreamPlayer
var _tension := 0.0
var _modo_musica := ""


func _ready() -> void:
	for bus in [BUS_MUSICA, BUS_EFECTOS, BUS_AMBIENTE]:
		if AudioServer.get_bus_index(bus) == -1:
			var i := AudioServer.bus_count
			AudioServer.add_bus(i)
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, "Master")
		_jugadores[bus] = []
		for n in range(REPRODUCTORES_POR_BUS):
			var p := AudioStreamPlayer.new()
			p.bus = bus
			add_child(p)
			_jugadores[bus].append(p)
	_ambiente(BUS_AMBIENTE)
	_tema = _repetido(BUS_MUSICA)
	_musica["calma"] = _repetido(BUS_MUSICA)
	_musica["tension"] = _repetido(BUS_MUSICA)
	_aplicar_volumenes()
	UbSettings.cambiado.connect(_en_ajustes_cambiados)


func _en_ajustes_cambiados(_clave: String, _valor) -> void:
	_aplicar_volumenes()


func _aplicar_volumenes() -> void:
	_fijar_volumen(BUS_MUSICA, float(UbSettings.obtener("volumen_musica")))
	_fijar_volumen(BUS_EFECTOS, float(UbSettings.obtener("volumen_efectos")))
	_fijar_volumen(BUS_AMBIENTE, float(UbSettings.obtener("volumen_efectos")) * 0.7)


func _fijar_volumen(bus: String, lineal: float) -> void:
	var idx := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(lineal, 0.0001)))
	AudioServer.set_bus_mute(idx, lineal <= 0.001)


func _ambiente(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	_ambientes[bus] = p
	return p


func _repetido(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	p.volume_db = SILENCIO_DB
	add_child(p)
	return p


## Decodifica un WAV PCM de 8 o 16 bits (formato del kit de sonido propio).
static func leer_wav(ruta: String) -> AudioStreamWAV:
	if not FileAccess.file_exists(ruta):
		return null
	var bytes := FileAccess.get_file_as_bytes(ruta)
	if bytes.size() < 44 or bytes.slice(0, 4).get_string_from_ascii() != "RIFF":
		return null
	var bits := 16
	var canales := 1
	var tasa := 22050
	var datos := PackedByteArray()
	var pos := 12
	while pos + 8 <= bytes.size():
		var id := bytes.slice(pos, pos + 4).get_string_from_ascii()
		var tam := bytes.decode_u32(pos + 4)
		if id == "fmt ":
			canales = bytes.decode_u16(pos + 10)
			tasa = bytes.decode_u32(pos + 12)
			bits = bytes.decode_u16(pos + 22)
		elif id == "data":
			datos = bytes.slice(pos + 8, mini(pos + 8 + tam, bytes.size()))
		pos += 8 + tam + (tam % 2)
	if datos.is_empty() or (bits != 8 and bits != 16):
		return null
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS if bits == 16 else AudioStreamWAV.FORMAT_8_BITS
	s.mix_rate = tasa
	s.stereo = canales == 2
	s.data = datos
	return s


func _stream(id: String) -> AudioStream:
	var ruta := UbAssets.ruta_archivo(id, 0)
	if ruta == "":
		if not faltas.has(id):
			faltas.append(id)
		return null
	return leer_wav(ruta)


## Reproduce un sonido del catálogo. variacion_tono desvía el tono al azar para que
## los pasos y los golpes no suenen siempre igual.
func reproducir(id: String, bus: String = BUS_EFECTOS, volumen_db: float = 0.0, variacion_tono: float = 0.0) -> void:
	var stream := _stream(id)
	if stream == null:
		return
	var jugador: AudioStreamPlayer = null
	for p in _jugadores[bus]:
		if not p.playing:
			jugador = p
			break
	if jugador == null:
		jugador = _jugadores[bus][0]
	jugador.stream = stream
	jugador.volume_db = volumen_db
	jugador.pitch_scale = 1.0 + randf_range(-variacion_tono, variacion_tono)
	jugador.play()


## Lazo de ambiente o música con fundido.
func _lazo(id: String, jugador: AudioStreamPlayer, volumen_db: float, fundido: float) -> void:
	if jugador == null:
		return
	var stream := _stream(id)
	if stream == null:
		return
	if not (jugador.stream is AudioStreamWAV and jugador.stream.data == stream.data) or not jugador.playing:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = wav.data.size() / (2 if wav.stereo else 1) / (2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1)
		jugador.stream = wav
		jugador.volume_db = SILENCIO_DB
		jugador.play()
	var tw := create_tween()
	tw.tween_property(jugador, "volume_db", volumen_db, fundido)


func paso(capa: String) -> void:
	reproducir("paso_" + capa, BUS_EFECTOS, -8.0, 0.1)


func golpe(recurso: String) -> void:
	reproducir("golpe_" + recurso, BUS_EFECTOS, -2.0, 0.06)


func construccion() -> void:
	reproducir("construccion", BUS_EFECTOS, -1.0, 0.04)


func ataque() -> void:
	reproducir("ataque_depredador", BUS_EFECTOS, 1.0, 0.08)


func dano() -> void:
	reproducir("dano_jugador", BUS_EFECTOS, 0.0, 0.05)


func clic() -> void:
	reproducir("clic", BUS_EFECTOS, -6.0)


## Ambiente sonoro según el bioma, con fundido desde el anterior.
func ambiente(bioma: String) -> void:
	_lazo("ambiente_" + bioma, _ambientes.get(BUS_AMBIENTE), -10.0, 2.0)


## Música del menú del juego (ficha.menu.musica del catálogo). Una cadena vacía la detiene.
func tema(id: String) -> void:
	if id == "":
		if _tema != null and _tema.playing:
			var tw := create_tween()
			tw.tween_property(_tema, "volume_db", SILENCIO_DB, 0.8)
			tw.tween_callback(_tema.stop)
		return
	_lazo(id, _tema, -10.0, 1.2)


## Música: "calma", "tension" o "ninguna".
## Modo de música activo: "calma", "tension" o "ninguna".
func modo_musica() -> String:
	return _modo_musica


func musica(modo: String) -> void:
	if modo == _modo_musica:
		return
	_modo_musica = modo
	if modo == "ninguna":
		for p in _musica.values():
			var tw := create_tween()
			tw.tween_property(p, "volume_db", SILENCIO_DB, 1.0)
		return
	if modo == "calma":
		_lazo("musica_calma", _musica["calma"], -9.0, 1.5)
		_lazo("musica_tension", _musica["tension"], SILENCIO_DB, 0.5)
	else:
		_lazo("musica_tension", _musica["tension"], -7.0, 1.5)
		_lazo("musica_calma", _musica["calma"], -14.0, 1.5)


## Nivel de tensión de 0 (calma) a 1 (un depredador ataca). Mezcla las dos músicas.
func fijar_tension(nivel: float) -> void:
	nivel = clampf(nivel, 0.0, 1.0)
	if absf(nivel - _tension) < 0.05 and nivel < 0.5 and _tension < 0.5:
		return
	_tension = nivel
	if _modo_musica == "ninguna":
		return
	_mezclar(_musica["calma"], lerpf(-9.0, SILENCIO_DB, nivel))
	_mezclar(_musica["tension"], lerpf(SILENCIO_DB, -6.0, nivel))


func _mezclar(jugador: AudioStreamPlayer, db: float) -> void:
	if jugador == null or jugador.stream == null:
		return
	var tw := create_tween()
	tw.tween_property(jugador, "volume_db", db, 0.8)


## Volumen actual de la música de tensión (para las pruebas automáticas).
func tension() -> float:
	return _tension


## Detiene toda la reproducción al volver al estudio.
func silenciar() -> void:
	for bus in _jugadores:
		for p in _jugadores[bus]:
			p.stop()
	for p in _ambientes.values():
		p.stop()
		p.stream = null
	for p in _musica.values():
		p.stop()
		p.stream = null
	if _tema != null:
		_tema.stop()
		_tema.stream = null
	_modo_musica = ""
	_tension = 0.0
