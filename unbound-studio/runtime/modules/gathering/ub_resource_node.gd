class_name UbResourceNode
extends StaticBody3D
## Nodo recolectable (árbol o roca) de la sección 7.1: vida, cantidad que entrega,
## aviso de golpe y reaparición con temporizador.
##
## Cada golpe entrega una unidad; el golpe final entrega la tanda completa de una vez,
## así el jugador ve avanzar el inventario a cada toque. El estado se guarda y se restaura
## con la partida.


signal golpeado(nodo: UbResourceNode, resto: int)
signal se_agoto(nodo: UbResourceNode)
signal reaparecido(nodo: UbResourceNode)

var id := ""
var tipo := "arbol"
var recurso := "madera"
var vida := 3
var vida_maxima := 3
var cantidad := [2, 4]
var reaparicion := 60.0
var variante := 0
var agotado := false

var _visual: Node3D
var _forma: CollisionShape3D
var _espera := 0.0
var _sacudida := 0.0
var _aleatorio := RandomNumberGenerator.new()


## Construye el nodo a partir de los datos del diseño y el kit de assets.
func configurar(id_nuevo: String, tipo_nuevo: String, datos: Dictionary, assets, variante_nueva: int) -> void:
	id = id_nuevo
	tipo = tipo_nuevo
	variante = variante_nueva
	recurso = str(datos.get("recurso", "madera"))
	vida_maxima = maxi(int(datos.get("vida", 3)), 1)
	vida = vida_maxima
	var c: Array = datos.get("cantidad", [1, 3])
	cantidad = [maxi(int(c[0]), 1), maxi(int(c[1]), int(c[0]))]
	reaparicion = float(datos.get("reaparicion", 60.0))
	_aleatorio.seed = hash(id)
	name = "Recurso_%s" % id
	collision_layer = 2
	collision_mask = 0
	add_to_group("recurso_nodo")
	_forma = CollisionShape3D.new()
	if tipo == "roca":
		var esfera := SphereShape3D.new()
		esfera.radius = 0.85
		_forma.shape = esfera
		_forma.position = Vector3(0, 0.5, 0)
		_visual = assets.crear_roca(variante) if assets != null else Node3D.new()
	else:
		var cilindro := CylinderShape3D.new()
		cilindro.radius = 0.42
		cilindro.height = 3.2
		_forma.shape = cilindro
		_forma.position = Vector3(0, 1.6, 0)
		_visual = assets.crear_arbol(variante) if assets != null else Node3D.new()
	add_child(_forma)
	add_child(_visual)


## Resta vida y devuelve lo que entrega el golpe: {ok, recurso, cantidad, agotado, resto}.
func golpear(dano: int = 1, _fuente: Node = null) -> Dictionary:
	if agotado:
		return {"ok": false, "recurso": recurso, "cantidad": 0, "agotado": true, "resto": 0}
	vida = maxi(vida - maxi(dano, 1), 0)
	_sacudida = 1.0
	var entrega := 1
	if vida <= 0:
		entrega = _aleatorio.randi_range(int(cantidad[0]), int(cantidad[1]))
		agotado = true
		_espera = reaparicion
		_visual.visible = false
		_forma.set_deferred("disabled", true)
		se_agoto.emit(self)
	golpeado.emit(self, vida)
	return {"ok": true, "recurso": recurso, "cantidad": entrega, "agotado": agotado, "resto": vida}


func _process(delta: float) -> void:
	if _sacudida > 0.0:
		_sacudida = maxf(_sacudida - delta * 3.2, 0.0)
		_visual.rotation.z = sin(_sacudida * 34.0) * 0.045 * _sacudida
	if agotado:
		_espera -= delta
		if _espera <= 0.0:
			vida = vida_maxima
			agotado = false
			_visual.visible = true
			_forma.set_deferred("disabled", false)
			reaparecido.emit(self)
	# Sin nada que animar ni que reponer, el nodo deja de procesar (ahorro en gama baja).
	if _sacudida <= 0.0 and not agotado:
		set_process(false)


func a_dicc() -> Dictionary:
	return {"id": id, "tipo": tipo, "variante": variante, "posicion": [position.x, position.y, position.z],
		"vida": vida, "agotado": agotado, "espera": _espera}


## Restaura el estado guardado sobre un nodo ya configurado.
func cargar(datos: Dictionary) -> void:
	vida = clampi(int(datos.get("vida", vida_maxima)), 0, vida_maxima)
	agotado = bool(datos.get("agotado", false)) and vida <= 0
	_espera = float(datos.get("espera", 0.0))
	_visual.visible = not agotado
	_forma.disabled = agotado
	set_process(agotado)
