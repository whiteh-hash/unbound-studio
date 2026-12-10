class_name UbAnimalBody
extends Node3D
## Cuerpo de cuadrúpedo construido y animado por el runtime.
##
## Es el modelo que usa el runtime para las especies del kit (el kit no trae modelos
## animados de fauna). Está formado por volúmenes redondeados con material de pelaje
## generado a partir del color de la especie, con rayas cuando la especie las tiene:
## nunca superficies sin material ni cajas de color plano. Se anima por código: caminar,
## correr, acechar agazapado, acometer, recibir un golpe y morir.
##
## El frente del cuerpo mira hacia -Z, que es el frente de los modelos en Godot.


## Materiales de pelaje ya generados, por color y rayas (los animales de una misma
## especie comparten textura y material).
static var _materiales: Dictionary = {}

var _raiz := Node3D.new()
var _patas: Array[Node3D] = []
var _cabeza := Node3D.new()
var _cola := Node3D.new()
var _fase := 0.0
var _agachado := 0.0
var _ataque := 0.0
var _golpe := 0.0
var _muerte := 0.0
var _tiempo := 0.0
var _modo := "parado"
var _ritmo := 0.0


func _init(parametros: Dictionary = {}) -> void:
	name = "Cuerpo"
	var base := Color(0.8, 0.52, 0.2)
	var c = parametros.get("color", null)
	if c is Array and c.size() >= 3:
		base = Color(float(c[0]), float(c[1]), float(c[2]))
	var rayas := bool(parametros.get("rayas", false))
	var pelaje := _material(base, rayas)
	var claro := _material(base.lightened(0.38), false)
	var oscuro := _material(Color(0.1, 0.08, 0.07), false)
	add_child(_raiz)
	# Tronco, pecho y vientre.
	_raiz.add_child(_volumen(Vector3(0.52, 0.5, 1.3), pelaje, Vector3(0, 0.86, 0.05)))
	_raiz.add_child(_volumen(Vector3(0.46, 0.44, 0.46), claro, Vector3(0, 0.8, -0.52)))
	_raiz.add_child(_volumen(Vector3(0.42, 0.16, 1.0), claro, Vector3(0, 0.64, 0.05)))
	# Cabeza, hocico, nariz, orejas y ojos.
	_cabeza.position = Vector3(0, 0.98, -0.62)
	_raiz.add_child(_cabeza)
	_cabeza.add_child(_volumen(Vector3(0.34, 0.3, 0.36), pelaje, Vector3(0, 0.1, -0.2)))
	_cabeza.add_child(_volumen(Vector3(0.2, 0.16, 0.26), claro, Vector3(0, 0.02, -0.46)))
	_cabeza.add_child(_volumen(Vector3(0.07, 0.055, 0.07), oscuro, Vector3(0, 0.06, -0.585)))
	for lado in [-1.0, 1.0]:
		_cabeza.add_child(_volumen(Vector3(0.09, 0.12, 0.05), oscuro, Vector3(0.12 * lado, 0.3, -0.1)))
		_cabeza.add_child(_volumen(Vector3(0.05, 0.05, 0.05), oscuro, Vector3(0.1 * lado, 0.14, -0.375)))
	# Patas con su pezuña o pata.
	for i in range(4):
		var pata := Node3D.new()
		pata.position = Vector3(0.19 * (1.0 if i % 2 == 0 else -1.0), 0.8, -0.45 if i < 2 else 0.5)
		pata.add_child(_volumen(Vector3(0.15, 0.8, 0.17), pelaje, Vector3(0, -0.38, 0)))
		pata.add_child(_volumen(Vector3(0.18, 0.1, 0.23), oscuro, Vector3(0, -0.76, -0.02)))
		_raiz.add_child(pata)
		_patas.append(pata)
	_cola.position = Vector3(0, 0.98, 0.66)
	_raiz.add_child(_cola)
	_cola.add_child(_volumen(Vector3(0.1, 0.1, 0.85), pelaje, Vector3(0, 0.02, 0.42)))
	_cola.add_child(_volumen(Vector3(0.12, 0.12, 0.17), oscuro, Vector3(0, 0.02, 0.8)))


## Actualiza la pose. ritmo es la velocidad relativa (0 parado, 1 a toda velocidad).
func animar(ritmo: float, modo: String, delta: float) -> void:
	_modo = modo
	_ritmo = clampf(ritmo, 0.0, 1.0)
	_tiempo += delta
	if modo == "muerto":
		_muerte = minf(_muerte + delta * 1.6, 1.0)
	else:
		var objetivo := 1.0 if modo == "acecho" else 0.0
		_agachado = move_toward(_agachado, objetivo, delta * 2.5)
	_fase += delta * (4.0 + 9.0 * _ritmo) * (1.0 if _ritmo > 0.02 else 0.0)
	var amplitud := _ritmo * (0.5 if _modo != "correr" else 0.75)
	for i in range(_patas.size()):
		var desfase := 0.0 if i == 0 or i == 3 else PI
		_patas[i].rotation.x = sin(_fase + desfase) * amplitud
	var salto := absf(sin(_fase)) * 0.035 * amplitud
	_raiz.position = Vector3(0, salto - 0.17 * _agachado + 0.3 * _muerte, 0)
	_raiz.rotation = Vector3(0, 0, 0)
	_cabeza.position = Vector3(0, 0.98 - 0.14 * _agachado, -0.62 - 0.1 * _agachado)
	_cabeza.rotation = Vector3(sin(_tiempo * 0.9) * 0.04 - 0.15 * _agachado, 0, 0)
	_cola.rotation.y = sin(_tiempo * 1.7) * 0.45 * (1.0 - _muerte)
	if _ataque > 0.0:
		_ataque = maxf(_ataque - delta * 2.4, 0.0)
		var empuje := sin(_ataque * PI)
		_raiz.position.z = -0.38 * empuje
		_cabeza.rotation.x = -0.55 * empuje
	if _golpe > 0.0:
		_golpe = maxf(_golpe - delta * 3.0, 0.0)
		_raiz.rotation.z = sin(_golpe * 24.0) * 0.14 * _golpe
	if _muerte > 0.0:
		var curva := _muerte * _muerte * (3.0 - 2.0 * _muerte)
		_raiz.rotation.z = -PI * 0.5 * curva


func acometer() -> void:
	_ataque = 1.0


func recibir_golpe() -> void:
	_golpe = 1.0


## Material de pelaje: textura pequeña generada con ruido (vetas del pelo) y, si la
## especie tiene rayas, franjas oscuras irregulares. Se aplica en proyección triple para
## que cubra los volúmenes redondeados sin costuras de UV.
static func _material(color: Color, rayas: bool) -> StandardMaterial3D:
	var clave := "%s|%s" % [color.to_html(false), str(rayas)]
	if _materiales.has(clave):
		return _materiales[clave]
	var lado := 96
	var img := Image.create(lado, lado, false, Image.FORMAT_RGBA8)
	var ruido := FastNoiseLite.new()
	ruido.seed = 7
	ruido.frequency = 0.08
	var oscuro := color.darkened(0.72)
	for y in range(lado):
		for x in range(lado):
			var n := ruido.get_noise_2d(float(x), float(y))
			# El pelo no es un color plano: pequeñas variaciones de tono.
			var v := 1.0 + 0.09 * n
			var c := Color(color.r * v, color.g * v, color.b * v)
			if rayas:
				# Franjas finas que se tuercen y se cortan con el ruido.
				var u := float(x) + n * 10.0
				var franja := absf(sin(u * PI * 5.0 / float(lado)))
				var dentro := smoothstep(0.84, 0.96, franja)
				var corte := smoothstep(-0.35, 0.15, ruido.get_noise_2d(float(y) * 0.55, float(x) * 0.3 + 40.0))
				c = c.lerp(oscuro, dentro * corte)
			img.set_pixel(x, y, c)
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 0.95
	m.metallic_specular = 0.12
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 1.1
	_materiales[clave] = m
	return m


## Volumen redondeado (elipsoide) de tamaño «tam» centrado en «pos».
static func _volumen(tam: Vector3, material: Material, pos: Vector3) -> MeshInstance3D:
	var esfera := SphereMesh.new()
	esfera.radius = 0.5
	esfera.height = 1.0
	esfera.radial_segments = 12
	esfera.rings = 6
	var mi := MeshInstance3D.new()
	mi.mesh = esfera
	mi.material_override = material
	mi.scale = tam
	mi.position = pos
	return mi
