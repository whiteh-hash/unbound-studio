class_name UbPlayer
extends CharacterBody3D
## Jugador de la plantilla de supervivencia (sección 7.1): primera o tercera persona,
## cámara táctil, desplazamiento sobre el terreno, pasos, recolección y salud.
##
## La entrada no se lee aquí: la interfaz táctil y la herramienta game_input del agente
## escriben en el mismo UbInputState, así que las pruebas automáticas ejercitan el mismo
## camino que el jugador. El suelo no tiene forma de colisión: la altura sale de muestrear
## el terreno, y solo chocan los obstáculos (árboles, rocas y construcciones, capa 2).


signal recurso_obtenido(recurso: String, cantidad: int)
signal golpe_dado(objetivo: Node)

const ALTURA_OJOS := 1.62
const DISTANCIA_CAMARA := 4.8
const INTERVALO_GOLPE := 0.65
const METROS_POR_PASO := 2.0
const PENDIENTE_MAXIMA := 1.15
const CAMPO_VISION := 72.0
const GIRO_POR_UNIDAD := 0.0042

var entrada := UbInputState.new()
var inventario := UbInventory.new()
var salud: UbHealth
var terreno: UbTerrain
var pivote := Node3D.new()
var mastil := Node3D.new()
var camara := Camera3D.new()
var cuerpo := Node3D.new()
var primera_persona := false
var velocidad := 5.0
var alcance := 3.2
var regeneracion := 0.5
var sensibilidad := 1.0
var distancia_camara := DISTANCIA_CAMARA
var metros_recorridos := 0.0

var _inclinacion := -0.32
var _temporizador_golpe := 0.0
var _desde_paso := 0.0
var _desde_dano := 100.0
var _fase_paso := 0.0
var _piernas: Array[Node3D] = []
var _brazos: Array[Node3D] = []
var _impulso_brazo := 0.0


func _ready() -> void:
	name = "Jugador"
	add_to_group("jugador")
	collision_layer = 1
	collision_mask = 2
	var forma := CollisionShape3D.new()
	var capsula := CapsuleShape3D.new()
	capsula.radius = 0.35
	capsula.height = 1.7
	forma.shape = capsula
	forma.position = Vector3(0, 0.85, 0)
	add_child(forma)
	salud = UbHealth.new()
	salud.name = "Salud"
	add_child(salud)
	pivote.name = "Pivote"
	add_child(pivote)
	mastil.name = "Mastil"
	mastil.position = Vector3(0, 1.5, 0)
	pivote.add_child(mastil)
	camara.name = "Camara"
	camara.near = 0.08
	camara.far = 700.0
	camara.fov = CAMPO_VISION
	camara.current = true
	mastil.add_child(camara)
	_construir_cuerpo()
	salud.dano_recibido.connect(func(_cantidad: float, _fuente: Node) -> void:
		_desde_dano = 0.0
		UbAudio.dano())
	ajustar_camara()


## Toma los parámetros del documento de diseño.
func configurar(datos: UbGameData, terreno_nuevo: UbTerrain) -> void:
	terreno = terreno_nuevo
	velocidad = datos.jugador("velocidad")
	alcance = datos.jugador("alcance_recoleccion")
	regeneracion = datos.jugador("regeneracion")
	sensibilidad = float(UbSettings.obtener("sensibilidad")) * datos.jugador("sensibilidad")
	primera_persona = str(datos.ficha("camara", "tercera_persona")) == "primera_persona"
	salud.maxima = datos.jugador("salud")
	salud.reiniciar()
	global_position = Vector3(0, terreno.get_altura(0, 0), 0)
	pivote.rotation.y = 0.0


## Campo de visión constante en horizontal: en vertical se amplía para que no se vea
## como una cámara con zoom.
func ajustar_camara() -> void:
	var aspecto := camara.get_viewport().get_visible_rect().size.aspect()
	if aspecto >= 1.0:
		camara.fov = CAMPO_VISION
	else:
		var mitad := tan(deg_to_rad(CAMPO_VISION * 0.5))
		camara.fov = minf(rad_to_deg(2.0 * atan(mitad / maxf(aspecto, 0.2))), 108.0)


func _physics_process(delta: float) -> void:
	if terreno == null:
		return
	_aplicar_camara()
	var mov := entrada.movimiento.limit_length(1.0)
	var hacia := -pivote.basis.z
	hacia.y = 0.0
	hacia = hacia.normalized()
	var derecha := pivote.basis.x
	derecha.y = 0.0
	derecha = derecha.normalized()
	var direccion := hacia * mov.y + derecha * mov.x
	var rapidez := velocidad * (1.55 if entrada.correr else 1.0)
	var antes := global_position
	if direccion.length_squared() > 0.0001:
		_desplazar(direccion.normalized(), rapidez * delta)
	var recorrido := Vector2(global_position.x - antes.x, global_position.z - antes.z).length()
	metros_recorridos += recorrido
	_desde_paso += recorrido
	if _desde_paso >= METROS_POR_PASO:
		_desde_paso = 0.0
		UbAudio.paso(terreno.capa_en(global_position.x, global_position.z))
	_animar(recorrido, delta)
	_recolectar(delta)
	_desde_dano += delta
	if _desde_dano > 6.0 and not salud.muerto and regeneracion > 0.0:
		salud.curar(regeneracion * delta)


## Avanza en una dirección sin subir pendientes imposibles, con deslizamiento por ejes.
func _desplazar(direccion: Vector3, distancia: float) -> void:
	var pos := global_position
	if _puede_subir(pos, pos + direccion * distancia):
		velocity = direccion * distancia / maxf(get_physics_process_delta_time(), 0.0001)
		move_and_slide()
	else:
		# Desliza por el eje que sí se pueda subir (paredes del terreno).
		for eje in [Vector3(direccion.x, 0, 0), Vector3(0, 0, direccion.z)]:
			if eje.length_squared() > 0.0001 and _puede_subir(pos, pos + eje.normalized() * distancia):
				velocity = eje.normalized() * distancia / maxf(get_physics_process_delta_time(), 0.0001)
				move_and_slide()
				break
	var limite := terreno.tamano * 0.5 - 2.0
	global_position.x = clampf(global_position.x, -limite, limite)
	global_position.z = clampf(global_position.z, -limite, limite)
	global_position.y = terreno.get_altura(global_position.x, global_position.z)


func _puede_subir(desde: Vector3, hasta: Vector3) -> bool:
	var salto := hasta - desde
	var plano := Vector2(salto.x, salto.z).length()
	if plano < 0.0001:
		return true
	var subida := terreno.get_altura(hasta.x, hasta.z) - terreno.get_altura(desde.x, desde.z)
	return subida / plano <= PENDIENTE_MAXIMA


func _aplicar_camara() -> void:
	pivote.rotation.y -= entrada.mirar.x * GIRO_POR_UNIDAD * sensibilidad
	_inclinacion = clampf(_inclinacion - entrada.mirar.y * GIRO_POR_UNIDAD * sensibilidad, -1.25, 0.55)
	mastil.rotation.x = _inclinacion
	if terreno == null:
		return
	if primera_persona:
		camara.position = Vector3(0, ALTURA_OJOS - 1.5, -0.2)
		cuerpo.visible = false
		return
	cuerpo.visible = true
	# Acerca la cámara si el terreno se interpone entre ella y el jugador.
	var origen := mastil.global_position
	var detras := mastil.global_transform.basis.z
	var deseada := DISTANCIA_CAMARA
	for i in range(1, 9):
		var p := origen + detras * DISTANCIA_CAMARA * float(i) / 8.0
		if p.y < terreno.get_altura(p.x, p.z) + 0.35:
			deseada = maxf(DISTANCIA_CAMARA * float(i - 1) / 8.0 - 0.2, 0.7)
			break
	distancia_camara = deseada if deseada < distancia_camara else move_toward(distancia_camara, deseada, 0.06)
	camara.position = Vector3(0, 0, distancia_camara)


## Objetivo de recolección más cercano: árbol, roca o animal dentro del alcance.
func objetivo_cercano() -> Node:
	var mejor: Node = null
	var mejor_d := alcance + 0.6
	for n in get_tree().get_nodes_in_group("recurso_nodo"):
		if n.agotado:
			continue
		var d := _distancia_a(n)
		if d < mejor_d:
			mejor = n
			mejor_d = d
	for a in get_tree().get_nodes_in_group("animal"):
		if not a.esta_vivo():
			continue
		var d := _distancia_a(a)
		if d < mejor_d:
			mejor = a
			mejor_d = d
	return mejor


func _distancia_a(n: Node3D) -> float:
	return Vector2(n.global_position.x - global_position.x, n.global_position.z - global_position.z).length()


func _recolectar(delta: float) -> void:
	_temporizador_golpe = maxf(_temporizador_golpe - delta, 0.0)
	if not entrada.recolectar or _temporizador_golpe > 0.0:
		return
	_temporizador_golpe = INTERVALO_GOLPE
	_impulso_brazo = 1.0
	var objetivo := objetivo_cercano()
	if objetivo == null:
		return
	var r: Dictionary = objetivo.golpear(1, self)
	if bool(r.get("ok", false)):
		var cantidad := int(r.get("cantidad", 0))
		if cantidad > 0:
			inventario.agregar(str(r.get("recurso", "")), cantidad)
			recurso_obtenido.emit(str(r.get("recurso", "")), cantidad)
		if str(r.get("recurso", "")) != "":
			UbAudio.golpe(str(r.get("recurso", "")))
	golpe_dado.emit(objetivo)


func _animar(recorrido: float, delta: float) -> void:
	if recorrido > 0.0005:
		_fase_paso += recorrido * 2.6
		for i in range(_piernas.size()):
			_piernas[i].rotation.x = sin(_fase_paso + PI * float(i)) * 0.62
		for i in range(_brazos.size()):
			_brazos[i].rotation.x = sin(_fase_paso + PI * float(i + 1)) * 0.45
	else:
		for p in _piernas:
			p.rotation.x = lerpf(p.rotation.x, 0.0, minf(delta * 12.0, 1.0))
		for b in _brazos:
			b.rotation.x = lerpf(b.rotation.x, 0.0, minf(delta * 12.0, 1.0))
	if _brazos.size() > 0 and _impulso_brazo > 0.0:
		_impulso_brazo = maxf(_impulso_brazo - delta * 4.0, 0.0)
		_brazos[0].rotation.x = -sin(_impulso_brazo * PI) * 1.9


## Cuerpo de explorador con materiales de color; el juego lo oculta en primera persona.
func _construir_cuerpo() -> void:
	cuerpo.name = "Cuerpo"
	pivote.add_child(cuerpo)
	var camisa := _material(Color(0.36, 0.46, 0.3))
	var pantalon := _material(Color(0.3, 0.25, 0.2))
	var piel := _material(Color(0.78, 0.6, 0.46))
	var oscuro := _material(Color(0.2, 0.14, 0.1))
	cuerpo.add_child(_caja(Vector3(0.52, 0.6, 0.3), camisa, Vector3(0, 1.2, 0)))
	cuerpo.add_child(_caja(Vector3(0.46, 0.22, 0.28), pantalon, Vector3(0, 0.86, 0)))
	cuerpo.add_child(_caja(Vector3(0.36, 0.42, 0.16), _material(Color(0.5, 0.33, 0.18)), Vector3(0, 1.2, 0.22)))
	var cabeza := MeshInstance3D.new()
	var esfera := SphereMesh.new()
	esfera.radius = 0.155
	esfera.height = 0.33
	esfera.radial_segments = 12
	esfera.rings = 6
	cabeza.mesh = esfera
	cabeza.material_override = piel
	cabeza.position = Vector3(0, 1.68, 0)
	cuerpo.add_child(cabeza)
	cuerpo.add_child(_caja(Vector3(0.3, 0.12, 0.3), oscuro, Vector3(0, 1.81, 0.01)))
	for lado in [-1.0, 1.0]:
		var pierna := Node3D.new()
		pierna.position = Vector3(0.13 * lado, 0.86, 0)
		pierna.add_child(_caja(Vector3(0.2, 0.84, 0.24), pantalon, Vector3(0, -0.42, 0)))
		pierna.add_child(_caja(Vector3(0.22, 0.14, 0.3), oscuro, Vector3(0, -0.79, -0.03)))
		cuerpo.add_child(pierna)
		_piernas.append(pierna)
		var brazo := Node3D.new()
		brazo.position = Vector3(0.35 * lado, 1.44, 0)
		brazo.add_child(_caja(Vector3(0.15, 0.58, 0.17), camisa, Vector3(0, -0.3, 0)))
		brazo.add_child(_caja(Vector3(0.14, 0.14, 0.16), piel, Vector3(0, -0.64, 0)))
		cuerpo.add_child(brazo)
		_brazos.append(brazo)


static func _material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	m.metallic_specular = 0.2
	return m


static func _caja(tam: Vector3, material: Material, pos: Vector3) -> MeshInstance3D:
	var caja := BoxMesh.new()
	caja.size = tam
	var mi := MeshInstance3D.new()
	mi.mesh = caja
	mi.material_override = material
	mi.position = pos
	return mi


## Daño recibido de un animal. Devuelve el daño aplicado (0 si estaba invulnerable).
func recibir_dano_de_animal(cantidad: float, fuente: Node) -> float:
	return salud.recibir_dano(cantidad, fuente)


## Coloca al jugador en un punto del mundo (herramientas del agente y cargas de partida).
func mover_a(pos: Vector3) -> void:
	global_position = Vector3(pos.x, terreno.get_altura(pos.x, pos.z) if terreno != null else pos.y, pos.z)
	velocity = Vector3.ZERO


func a_dicc() -> Dictionary:
	return {"posicion": [global_position.x, global_position.y, global_position.z],
		"giro": pivote.rotation.y, "inclinacion": _inclinacion, "salud": salud.a_dicc(), "inventario": inventario.a_dicc()}


func cargar(datos: Dictionary) -> void:
	var p: Array = datos.get("posicion", [0, 0, 0])
	global_position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	pivote.rotation.y = float(datos.get("giro", 0.0))
	_inclinacion = float(datos.get("inclinacion", _inclinacion))
	salud.cargar(datos.get("salud", {}))
	inventario.cargar(datos.get("inventario", {}))
