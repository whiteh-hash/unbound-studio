class_name UbBuilder
extends Node3D
## Construcción (sección 7.1): rejilla, previsualización en fantasma, comprobación
## del coste y descuento exacto del inventario antes de colocar el bloque.
##
## Las recetas son datos del documento de diseño: el agente puede cambiar costes y
## tamaños sin tocar este módulo.


signal construido(construccion: UbBuilding, coste: Dictionary)
signal estado_cambiado(estado: Dictionary)

const DISTANCIA_COLOCACION := 3.2
const PENDIENTE_MAXIMA := 0.72

var inventario: UbInventory
var terreno: UbTerrain
var jugador: UbPlayer
var recetas: Dictionary = {}
var activo := false
var receta_id := ""
var valido := false
var motivo := ""
var rotacion := 0
var paso_rejilla := 1.0
var construcciones: Array[UbBuilding] = []

var _fantasma: Node3D
var _receta_actual: Dictionary = {}
var _material_valido := StandardMaterial3D.new()
var _material_invalido := StandardMaterial3D.new()
var _ultimos: Dictionary = {}


func _ready() -> void:
	_material_valido.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material_valido.albedo_color = Color(0.35, 0.9, 0.5, 0.42)
	_material_valido.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material_invalido.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material_invalido.albedo_color = Color(0.95, 0.3, 0.22, 0.42)
	_material_invalido.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


## Abre el modo construcción con una receta del diseño. Devuelve false si no existe.
func abrir(id: String, assets) -> bool:
	if not recetas.has(id):
		return false
	cerrar()
	receta_id = id
	_receta_actual = recetas[id]
	activo = true
	if assets != null:
		_fantasma = assets.crear_bloque(_receta_actual)
		_pintar_fantasma(_material_valido)
		add_child(_fantasma)
	return true


func cerrar() -> void:
	activo = false
	receta_id = ""
	motivo = ""
	if _fantasma != null:
		_fantasma.queue_free()
		_fantasma = null


func rotar() -> void:
	rotacion = (rotacion + 1) % 4
	if _fantasma != null:
		_fantasma.rotation.y = float(rotacion) * PI * 0.5


## Recetas que el jugador puede pagar ahora.
func recetas_disponibles() -> Array:
	var out := []
	for id in recetas.keys():
		if inventario != null and inventario.puede_pagar(recetas[id]["coste"]):
			out.append(id)
	return out


func _process(_delta: float) -> void:
	if not activo or jugador == null:
		return
	actualizar()


## Coloca el fantasma delante del jugador, ajustado a la rejilla, y calcula si es válido.
func actualizar() -> void:
	if not activo or terreno == null:
		return
	var t: Array = _receta_actual.get("tamano", [2.0, 3.0, 0.4])
	var ancho := float(t[0])
	var fondo := float(t[2])
	var girado := rotacion % 2 == 1
	var delante := fondo * 0.5 + 1.4 if not girado else ancho * 0.5 + 1.4
	var origen := jugador.global_position
	var direccion := -jugador.pivote.basis.z
	direccion.y = 0.0
	direccion = direccion.normalized()
	var p := origen + direccion * delante
	var rejilla := maxf(paso_rejilla, 0.5)
	p.x = roundf(p.x / rejilla) * rejilla
	p.z = roundf(p.z / rejilla) * rejilla
	p.y = terreno.get_altura(p.x, p.z)
	valido = true
	motivo = ""
	if not terreno.dentro(p.x, p.z):
		valido = false
		motivo = "no_se_puede_colocar"
	elif terreno.get_normal(p.x, p.z).y < PENDIENTE_MAXIMA:
		valido = false
		motivo = "no_se_puede_colocar"
	else:
		var radio := Vector2(ancho, fondo).length() * 0.5
		for c in construcciones:
			if Vector2(c.position.x - p.x, c.position.z - p.z).length() < radio + c._radio() - 0.35:
				valido = false
				motivo = "no_se_puede_colocar"
				break
		if valido:
			for n in get_tree().get_nodes_in_group("recurso_nodo"):
				if not n.agotado and Vector2(n.position.x - p.x, n.position.z - p.z).length() < radio + 0.7:
					valido = false
					motivo = "no_se_puede_colocar"
					break
	if inventario != null and not inventario.puede_pagar(_receta_actual["coste"]):
		motivo = "faltan_recursos"
	if _fantasma != null:
		_fantasma.visible = true
		_fantasma.position = p
		_fantasma.rotation.y = float(rotacion) * PI * 0.5
		_pintar_fantasma(_material_valido if motivo != "no_se_puede_colocar" else _material_invalido)
	var estado := {"activo": true, "receta": receta_id, "posicion": [p.x, p.y, p.z], "rotacion": rotacion,
		"valido": motivo != "no_se_puede_colocar", "motivo": motivo, "coste": _receta_actual["coste"]}
	if str(estado) != str(_ultimos):
		_ultimos = estado
		estado_cambiado.emit(estado)


## Posición actual del fantasma (o delante del jugador si aún no hay fantasma).
func posicion_fantasma() -> Array:
	var p := _fantasma.position if _fantasma != null else jugador.global_position
	return [p.x, p.y, p.z]


## Lo que falta para pagar la receta actual.
func faltante() -> Dictionary:
	var out := {}
	if inventario == null:
		return out
	for recurso in _receta_actual.get("coste", {}).keys():
		var falta: int = int(_receta_actual["coste"][recurso]) - inventario.cantidad(str(recurso))
		if falta > 0:
			out[str(recurso)] = falta
	return out


## Comprueba el coste exacto, lo descuenta y coloca el bloque. No modifica nada si no se puede.
func colocar(assets) -> Dictionary:
	if not activo:
		return {"ok": false, "motivo": "sin_receta"}
	actualizar()
	if motivo == "no_se_puede_colocar":
		return {"ok": false, "motivo": motivo}
	if motivo == "faltan_recursos":
		return {"ok": false, "motivo": motivo, "faltante": faltante()}
	var coste: Dictionary = _receta_actual["coste"]
	if not inventario.pagar(coste):
		return {"ok": false, "motivo": "faltan_recursos", "faltante": faltante()}
	var bloque := UbBuilding.new()
	bloque.configurar(_receta_actual, assets)
	bloque.position = _fantasma.position if _fantasma != null else jugador.global_position
	bloque.rotation.y = float(rotacion) * PI * 0.5
	add_child(bloque)
	construcciones.append(bloque)
	construido.emit(bloque, coste)
	actualizar()
	return {"ok": true, "receta": receta_id, "coste": coste,
		"restante": inventario.a_dicc(), "posicion": [bloque.position.x, bloque.position.y, bloque.position.z]}


func _pintar_fantasma(material: Material) -> void:
	if _fantasma == null:
		return
	_pintar(_fantasma, material)


func _pintar(nodo: Node, material: Material) -> void:
	if nodo is MeshInstance3D:
		(nodo as MeshInstance3D).material_override = material
	for h in nodo.get_children():
		_pintar(h, material)


func a_dicc() -> Array:
	var out := []
	for c in construcciones:
		out.append(c.a_dicc())
	return out


## Restaura las construcciones guardadas.
func cargar(lista: Array, assets) -> void:
	for c in construcciones:
		c.queue_free()
	construcciones.clear()
	for d in lista:
		if not recetas.has(str(d.get("receta", ""))):
			continue
		var bloque := UbBuilding.new()
		bloque.configurar(recetas[str(d["receta"])], assets)
		var p: Array = d.get("posicion", [0, 0, 0])
		bloque.position = Vector3(float(p[0]), float(p[1]), float(p[2]))
		bloque.rotation.y = float(int(d.get("rotacion", 0))) * PI * 0.5
		add_child(bloque)
		if bloque.salud != null:
			bloque.salud.actual = clampf(float(d.get("salud", bloque.salud.maxima)), 0.0, bloque.salud.maxima)
		construcciones.append(bloque)
