class_name UbAnimal
extends CharacterBody3D
## Animal del modelo de supervivencia (sección 7.1): patrulla, detecta con visión y
## línea de visión, acecha, ataca y huye según su comportamiento y sus parámetros.
##
## Los cuatro comportamientos de la especificación:
##   acechador   detecta, se acerca agazapado y acomete cuando está cerca.
##   manada      como acechador, y al detectar avisa a los demás animales con el mismo
##               comportamiento que tenga cerca.
##   territorial solo ataca dentro de su territorio; fuera ignora al jugador.
##   presa       al detectar al jugador huye; nunca ataca.
##
## Los valores por especie (vida, daño, velocidad, radio de detección, ángulo de visión,
## radio e intervalo de ataque, distancia de acecho y umbral de huida) son datos del
## documento de diseño: el agente los edita sin tocar este módulo.

enum Estado { PATRULLAR, DETECTAR, ACECHAR, ATACAR, HUIR, MUERTO }

const NOMBRES_ESTADO := ["patrullar", "detectar", "acechar", "atacar", "huir", "muerto"]
const TIEMPO_DETECTAR := 0.9
const TIEMPO_ACECHO := 4.5
const PERDIDA_DE_VISTA := 6.0
const RADIO_MANADA := 22.0

signal estado_cambiado(animal: UbAnimal, estado: int)
signal ataco(animal: UbAnimal, dano: float)
signal detecto(animal: UbAnimal)

var id := ""
var especie := "tigre"
var comportamiento := "acechador"
var objetivo: Node3D
var terreno: UbTerrain
var cuerpo: UbAnimalBody
var animacion: AnimationPlayer
var salud: UbHealth
var hogar := Vector3.ZERO
var radio_hogar := 24.0
var velocidad := 8.0
var velocidad_actual := 0.0
var estado := Estado.PATRULLAR

var dano := 10.0
var radio_deteccion := 40.0
var angulo_vision := 120.0
var radio_ataque := 2.4
var intervalo_ataque := 1.3
var distancia_acecho := 12.0
var umbral_huida := 0.0
var tamano := 2.8

var _destino := Vector3.ZERO
var _espera := 0.0
var _hacia_destino := 0.0
var _vision := 0.0
var _ve := false
var _sin_vista := 0.0
var _tiempo_estado := 0.0
var _ataque := 0.0
var _lado := 1.0
var _evitar := 0.0
var _giro_evitar := 0.0
var _aleatorio := RandomNumberGenerator.new()


## Crea el animal a partir de los parámetros de su especie. assets puede aportar un
## modelo animado (animaciones idle, walk, run, attack, hit, die) o, si no lo hay, se usa
## el cuerpo procedimental.
func configurar(id_nuevo: String, parametros: Dictionary, terreno_nuevo: UbTerrain, objetivo_nuevo: Node3D, assets) -> void:
	id = id_nuevo
	name = "Animal_%s" % id
	especie = str(parametros.get("especie", "tigre"))
	comportamiento = str(parametros.get("comportamiento", "acechador"))
	terreno = terreno_nuevo
	objetivo = objetivo_nuevo
	for clave in ["dano", "radio_deteccion", "angulo_vision", "radio_ataque", "intervalo_ataque",
			"distancia_acecho", "umbral_huida", "tamano"]:
		set(clave, float(parametros.get(clave, get(clave))))
	velocidad = float(parametros.get("velocidad", 8.0))
	radio_hogar = float(parametros.get("radio_hogar", 24.0))
	add_to_group("animal")
	collision_layer = 4
	collision_mask = 2
	var forma := CollisionShape3D.new()
	var capsula := CapsuleShape3D.new()
	capsula.radius = 0.45 * tamano / 2.8
	capsula.height = maxf(tamano * 0.8, 0.9)
	forma.shape = capsula
	forma.rotation.x = PI * 0.5
	forma.position = Vector3(0, tamano * 0.3, 0)
	add_child(forma)
	salud = UbHealth.new()
	salud.name = "Salud"
	salud.maxima = float(parametros.get("vida", 100.0))
	salud.actual = salud.maxima
	add_child(salud)
	var modelo_id := str(parametros.get("modelo", ""))
	var modelo: Node3D = assets.modelo(modelo_id) if assets != null and modelo_id != "" else null
	if modelo != null:
		add_child(modelo)
		modelo.scale = Vector3.ONE * float(parametros.get("escala_modelo", 1.0))
		animacion = modelo.find_child("AnimationPlayer", true, false)
	else:
		cuerpo = UbAnimalBody.new(parametros)
		cuerpo.scale = Vector3.ONE * (tamano / 2.8)
		add_child(cuerpo)
	_aleatorio.seed = hash(id + especie)
	_lado = 1.0 if _aleatorio.randf() < 0.5 else -1.0
	_ir_a(Estado.PATRULLAR)


func _physics_process(delta: float) -> void:
	if terreno == null or estado == Estado.MUERTO:
		return
	_vision -= delta
	if _vision <= 0.0:
		_vision = 0.2
		_ve = puede_ver(objetivo)
	_tiempo_estado += delta
	match estado:
		Estado.PATRULLAR:
			_patrullar(delta)
		Estado.DETECTAR:
			_detectar(delta)
		Estado.ACECHAR:
			_acechar(delta)
		Estado.ATACAR:
			_atacar(delta)
		Estado.HUIR:
			_huir(delta)
	_actualizar_cuerpo(delta)


## Un animal ve al jugador si está dentro del radio de detección y del cono de visión,
## y ni el terreno ni los obstáculos se interponen (línea de visión).
func puede_ver(nodo: Node3D) -> bool:
	if nodo == null or not is_instance_valid(nodo):
		return false
	var ojo := global_position + Vector3.UP * maxf(tamano * 0.33, 0.7)
	var punto := nodo.global_position + Vector3.UP * 1.2
	var a := punto - ojo
	var distancia := a.length()
	if distancia > radio_deteccion:
		return false
	if distancia > 3.5:
		var plano := Vector3(a.x, 0, a.z).normalized()
		var frente := -global_transform.basis.z
		frente.y = 0.0
		if rad_to_deg(plano.angle_to(frente.normalized())) > angulo_vision * 0.5:
			return false
	for i in range(1, 8):
		var q := ojo.lerp(punto, float(i) / 8.0)
		if terreno.get_altura(q.x, q.z) > q.y + 0.25:
			return false
	var consulta := PhysicsRayQueryParameters3D.create(ojo, punto, 2)
	consulta.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(consulta).is_empty()


func _patrullar(delta: float) -> void:
	if _ve:
		match comportamiento:
			"presa":
				_huir_de(delta)
				return
			"territorial":
				if _tiempo_en_territorio():
					_avisa()
					_ir_a(Estado.DETECTAR)
					return
			_:
				_avisa()
				_ir_a(Estado.DETECTAR)
				return
	if _espera > 0.0:
		_espera -= delta
		velocidad_actual = 0.0
		_mirar_a(_destino, delta)
		return
	if _mover_hacia(_destino, velocidad * 0.42, delta) or _hacia_destino > 14.0:
		_espera = _aleatorio.randf_range(2.0, 6.0)
		_nuevo_destino()


## Territorial: persigue solo si el jugador ya está dentro de su territorio.
func _tiempo_en_territorio() -> bool:
	return objetivo != null and is_instance_valid(objetivo) and hogar.distance_to(objetivo.global_position) <= radio_hogar


func _detectar(delta: float) -> void:
	velocidad_actual = 0.0
	if objetivo != null:
		_mirar_a(objetivo.global_position, delta)
	if not _ve and _tiempo_estado > 1.5:
		_ir_a(Estado.PATRULLAR)
	elif _tiempo_estado >= TIEMPO_DETECTAR:
		_ir_a(Estado.HUIR if comportamiento == "presa" else Estado.ACECHAR)


func _acechar(delta: float) -> void:
	if objetivo == null:
		_ir_a(Estado.PATRULLAR)
		return
	if _ve:
		_sin_vista = 0.0
	else:
		_sin_vista += delta
		if _sin_vista > PERDIDA_DE_VISTA:
			_ir_a(Estado.PATRULLAR)
			return
	if _debe_huir():
		_ir_a(Estado.HUIR)
		return
	var al := objetivo.global_position - global_position
	al.y = 0.0
	var distancia := al.length()
	var lado := al.normalized().cross(Vector3.UP) * _lado
	# Rodea acercándose hasta la distancia de acecho, agazapado y a media velocidad.
	var deseado := objetivo.global_position - al.normalized() * distancia_acecho * 0.8 + lado * 2.5
	_mover_hacia(deseado, velocidad * 0.5, delta)
	if _tiempo_estado > TIEMPO_ACECHO or distancia < distancia_acecho * 0.6:
		_ir_a(Estado.ATACAR)


func _atacar(delta: float) -> void:
	if objetivo == null:
		_ir_a(Estado.PATRULLAR)
		return
	if comportamiento == "territorial" and not _tiempo_en_territorio() and global_position.distance_to(hogar) > radio_hogar:
		_ir_a(Estado.PATRULLAR)
		return
	if _debe_huir():
		_ir_a(Estado.HUIR)
		return
	if _ve:
		_sin_vista = 0.0
	else:
		_sin_vista += delta
		if _sin_vista > PERDIDA_DE_VISTA + 2.0:
			_ir_a(Estado.PATRULLAR)
			return
	var distancia := _distancia_a(objetivo)
	if distancia > radio_ataque * 0.9:
		_mover_hacia(objetivo.global_position, velocidad, delta)
		_ataque = 0.0
		return
	velocidad_actual = 0.0
	_mirar_a(objetivo.global_position, delta)
	_ataque -= delta
	if _ataque <= 0.0 and salud.muerto == false:
		_ataque = intervalo_ataque
		var aplicado := 0.0
		if objetivo.has_method("recibir_dano_de_animal"):
			aplicado = objetivo.recibir_dano_de_animal(dano, self)
		elif objetivo.has_node("Salud"):
			aplicado = (objetivo.get_node("Salud") as UbHealth).recibir_dano(dano, self)
		if aplicado > 0.0:
			ataco.emit(self, aplicado)
			UbAudio.ataque()
		if cuerpo != null:
			cuerpo.acometer()


func _debe_huir() -> bool:
	return umbral_huida > 0.0 and salud.porcentaje() < umbral_huida


func _huir(delta: float) -> void:
	_huir_de(delta)


func _huir_de(delta: float) -> void:
	if estado != Estado.HUIR:
		_tiempo_estado = 0.0
		_ir_a(Estado.HUIR)
	if objetivo == null:
		return
	var alejarse := (global_position - objetivo.global_position)
	alejarse.y = 0.0
	_mover_hacia(global_position + alejarse.normalized() * 12.0, velocidad * 1.05, delta)
	if _tiempo_estado > 7.0 and not _ve:
		_ir_a(Estado.PATRULLAR)


## Golpe del jugador. Devuelve {ok, muerto}.
func golpear(dano_golpe: int = 1, _fuente: Node = null) -> Dictionary:
	if estado == Estado.MUERTO:
		return {"ok": false, "muerto": true, "recurso": "", "cantidad": 0}
	salud.recibir_dano(float(maxi(dano_golpe, 1)), _fuente)
	if cuerpo != null:
		cuerpo.recibir_golpe()
	if salud.muerto:
		_morir()
		return {"ok": true, "muerto": true, "recurso": "", "cantidad": 0}
	# Un depredador herido que todavía no ha visto al jugador reacciona y ataca.
	if comportamiento != "presa" and estado in [Estado.PATRULLAR, Estado.DETECTAR]:
		_ir_a(Estado.ATACAR)
	return {"ok": true, "muerto": false, "recurso": "", "cantidad": 0}


func _morir() -> void:
	_ir_a(Estado.MUERTO)
	velocity = Vector3.ZERO
	set_physics_process(false)
	set_collision_layer_value(3, false)
	var temporizador := get_tree().create_timer(15.0)
	temporizador.timeout.connect(queue_free)


## Manada: los animales con el mismo comportamiento que están cerca entran en acecho.
func alertar(nuevo_objetivo: Node3D) -> void:
	if estado in [Estado.PATRULLAR, Estado.DETECTAR] and comportamiento != "presa":
		objetivo = nuevo_objetivo
		_ve = true
		_ir_a(Estado.DETECTAR)


func _avisa() -> void:
	detecto.emit(self)
	if comportamiento == "manada" and get_parent() != null:
		for hermano in get_parent().get_children():
			var otro := hermano as UbAnimal
			if otro != null and otro != self and otro.comportamiento == "manada" \
					and global_position.distance_to(otro.global_position) <= RADIO_MANADA:
				otro.alertar(objetivo)


## Avanza hacia un punto respetando pendientes, obstáculos y los límites del mundo.
## Devuelve true si ha llegado.
func _mover_hacia(punto: Vector3, rapidez: float, delta: float) -> bool:
	var a := punto - global_position
	a.y = 0.0
	if a.length() < 1.1:
		velocidad_actual = 0.0
		return true
	var dir := a.normalized()
	if _evitar > 0.0:
		_evitar -= delta
		dir = dir.rotated(Vector3.UP, _giro_evitar)
	else:
		var ojo := global_position + Vector3.UP * maxf(tamano * 0.3, 0.6)
		var consulta := PhysicsRayQueryParameters3D.create(ojo, ojo + dir * (1.6 + tamano * 0.4), 2)
		consulta.exclude = [get_rid()]
		if not get_world_3d().direct_space_state.intersect_ray(consulta).is_empty():
			_giro_evitar = (PI * 0.6) if _aleatorio.randf() < 0.5 else -(PI * 0.6)
			_evitar = 0.7
			dir = dir.rotated(Vector3.UP, _giro_evitar)
	if not terreno.dentro(global_position.x + dir.x * 6.0, global_position.z + dir.z * 6.0):
		dir = (_centro_mundo() - global_position).normalized()
	# Si delante hay una pendiente imposible, gira hacia el lado que sí se pueda subir.
	if not _puede_subir(global_position, global_position + dir * 1.5):
		dir = dir.rotated(Vector3.UP, _lado * PI * 0.5)
		if not _puede_subir(global_position, global_position + dir * 1.5):
			dir = -dir
			_evitar = 0.5
	velocidad_actual = rapidez
	velocity = dir * rapidez
	move_and_slide()
	global_position.y = terreno.get_altura(global_position.x, global_position.z)
	_hacia_destino += delta
	var giro := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, giro, minf(delta * 7.0, 1.0))
	return false


func _puede_subir(desde: Vector3, hasta: Vector3) -> bool:
	var salto := hasta - desde
	var plano := Vector2(salto.x, salto.z).length()
	if plano < 0.0001:
		return true
	return (terreno.get_altura(hasta.x, hasta.z) - terreno.get_altura(desde.x, desde.z)) / plano <= 1.2


func _mirar_a(punto: Vector3, delta: float) -> void:
	var a := punto - global_position
	if Vector2(a.x, a.z).length() < 0.05:
		return
	rotation.y = lerp_angle(rotation.y, atan2(-a.x, -a.z), minf(delta * 6.0, 1.0))


func _centro_mundo() -> Vector3:
	return terreno.to_global(Vector3(terreno.tamano * 0.5, 0, terreno.tamano * 0.5))


func _nuevo_destino() -> void:
	_hacia_destino = 0.0
	var angulo := _aleatorio.randf_range(0.0, TAU)
	var radio := _aleatorio.randf_range(4.0, radio_hogar)
	var p := hogar + Vector3(cos(angulo) * radio, 0, sin(angulo) * radio)
	p.x = clampf(p.x, -terreno.tamano * 0.5 + 3.0, terreno.tamano * 0.5 - 3.0)
	p.z = clampf(p.z, -terreno.tamano * 0.5 + 3.0, terreno.tamano * 0.5 - 3.0)
	_destino = p


func _ir_a(nuevo: Estado) -> void:
	if nuevo == estado:
		return
	estado = nuevo
	_tiempo_estado = 0.0
	if nuevo in [Estado.PATRULLAR, Estado.HUIR]:
		_sin_vista = 0.0
	if nuevo == Estado.PATRULLAR:
		_nuevo_destino()
		_espera = 0.0
	estado_cambiado.emit(self, nuevo)


func _distancia_a(n: Node3D) -> float:
	return Vector2(n.global_position.x - global_position.x, n.global_position.z - global_position.z).length()


func _actualizar_cuerpo(delta: float) -> void:
	if cuerpo == null:
		_actualizar_animacion()
		return
	var ritmo := velocidad_actual / maxf(velocidad, 0.01)
	var modo := "parado"
	if estado == Estado.ACECHAR:
		modo = "acecho"
	elif velocidad_actual > 0.1:
		modo = "correr" if ritmo > 0.75 else "andar"
	cuerpo.animar(ritmo, modo, delta)


## Con un modelo animado del kit se reproduce la animación que corresponde al estado.
func _actualizar_animacion() -> void:
	if animacion == null:
		return
	var nombre := "idle"
	match estado:
		Estado.ACECHAR:
			nombre = "walk"
		Estado.ATACAR, Estado.HUIR:
			nombre = "run" if velocidad_actual > 0.1 else "attack"
		Estado.MUERTO:
			nombre = "die"
	if animacion.has_animation(nombre) and animacion.current_animation != nombre:
		animacion.play(nombre)


func estado_nombre() -> String:
	return NOMBRES_ESTADO[int(estado)]


func esta_vivo() -> bool:
	return estado != Estado.MUERTO


## True mientras observa o acecha al jugador (para el aviso y la música de tensión).
func acecha() -> bool:
	return estado in [Estado.DETECTAR, Estado.ACECHAR]


func a_dicc() -> Dictionary:
	return {"id": id, "especie": especie, "comportamiento": comportamiento,
		"posicion": [global_position.x, global_position.y, global_position.z],
		"hogar": [hogar.x, hogar.y, hogar.z], "salud": salud.a_dicc()}


func cargar(datos: Dictionary) -> void:
	var p: Array = datos.get("posicion", [0, 0, 0])
	global_position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	var h: Array = datos.get("hogar", [global_position.x, 0, global_position.z])
	hogar = Vector3(float(h[0]), float(h[1]), float(h[2]))
	salud.cargar(datos.get("salud", {}))
	_nuevo_destino()
