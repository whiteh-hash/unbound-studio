extends Node
## Assets del runtime (Autoload UbAssets): catálogo, carga en tiempo de ejecución y materiales PBR.
##
## Regla del entorno: nunca una malla sin material. Toda petición de asset cae a un
## respaldo del kit si el identificador no existe, y la falta se registra para el agente.
##
## Los archivos se buscan, en orden, en la carpeta del proyecto, en la caché compartida
## (donde descarga el gestor de assets de la app) y en el kit incluido en el runtime.
## Como no hay importador en tiempo de ejecución, las imágenes se cargan con Image y los
## modelos con GLTFDocument; los formatos comprimidos (KTX2, DDS) con ResourceLoader.


signal progreso(actual: int, total: int)

const KIT := "res://assets"
const CACHE := "user://cache_assets"
const FORMATOS_COMPRIMIDOS := ["ktx2", "ktx", "dds"]

## Rol dentro del juego -> identificador del kit inicial.
const ROLES := {
	"suelo_hierba": "suelo_hierba",
	"suelo_tierra": "suelo_tierra",
	"suelo_roca": "suelo_roca",
	"corteza": "corteza",
	"hojas": "hojas",
	"muro_madera": "muro_madera",
	"muro_piedra": "muro_piedra",
	"suelo_madera": "suelo_madera",
	"cielo": "cielo_despejado",
}

## Tintes por bioma para que el mismo kit sirva a distintos biomas manteniendo la coherencia.
const TINTE_BIOMA := {
	"selva": {"hierba": Color(0.62, 0.9, 0.52), "tierra": Color(0.78, 0.72, 0.6), "roca": Color(0.85, 0.88, 0.8)},
	"bosque": {"hierba": Color(0.8, 0.92, 0.6), "tierra": Color(0.85, 0.78, 0.62), "roca": Color(0.92, 0.92, 0.92)},
	"pradera": {"hierba": Color(1.0, 0.98, 0.62), "tierra": Color(0.95, 0.86, 0.66), "roca": Color(0.95, 0.93, 0.88)},
	"desierto": {"hierba": Color(1.05, 0.92, 0.62), "tierra": Color(1.05, 0.9, 0.64), "roca": Color(1.0, 0.86, 0.66)},
	"montana": {"hierba": Color(0.7, 0.8, 0.62), "tierra": Color(0.8, 0.76, 0.7), "roca": Color(0.95, 0.95, 0.98)},
	"tundra": {"hierba": Color(0.82, 0.88, 0.78), "tierra": Color(0.8, 0.76, 0.7), "roca": Color(0.9, 0.93, 0.98)},
}

var catalogo: Dictionary = {}
var rechazados: Array = []
var carpeta_proyecto := ""
## Identificadores pedidos que no se han podido resolver (avisos para el agente).
var faltas: PackedStringArray = []

var _raices: Dictionary = {}      # id -> carpeta raíz de sus archivos
var _texturas: Dictionary = {}
var _materiales: Dictionary = {}
var _escenas_modelo: Dictionary = {}
var _mallas: Dictionary = {}
var _ruido := FastNoiseLite.new()


func _ready() -> void:
	_ruido.seed = 11
	_cargar_catalogo(KIT.path_join("catalog.json"), KIT)
	_cargar_catalogo(CACHE.path_join("manifiesto.json"), CACHE)


## Fija el proyecto actual y registra sus assets propios.
func establecer_proyecto(carpeta: String) -> void:
	carpeta_proyecto = carpeta
	_cargar_catalogo(carpeta.path_join("assets/catalog.json"), carpeta.path_join("assets"))


func _cargar_catalogo(ruta: String, raiz: String) -> void:
	if not FileAccess.file_exists(ruta):
		return
	var datos = JSON.parse_string(FileAccess.get_file_as_string(ruta))
	if not datos is Dictionary:
		push_warning("Catálogo de assets no válido: %s" % ruta)
		return
	for a in datos.get("assets", {}).values():
		if a is Dictionary and a.has("id"):
			var entrada := (a as Dictionary).duplicate()
			entrada["raiz"] = raiz
			catalogo[str(a["id"])] = entrada
	for r in datos.get("rechazados", []):
		rechazados.append(r)


func tiene(id: String) -> bool:
	return catalogo.has(id)


func datos(id: String) -> Dictionary:
	return catalogo.get(id, {})


## Identificador de asset para un rol; el diseño puede proponer uno propio.
func id_de_rol(rol: String, propuesto: String = "") -> String:
	if propuesto != "" and tiene(propuesto):
		return propuesto
	return ROLES.get(rol, "")


## Ruta absoluta del archivo n de un asset, o cadena vacía si no existe.
func ruta_archivo(id: String, indice: int = 0) -> String:
	var d := datos(id)
	var rutas = d.get("ruta", [])
	if not rutas is Array or indice >= rutas.size():
		return ""
	var ruta := str(d.get("raiz", "")).path_join(str(rutas[indice]))
	var absoluta := ruta if ruta.is_absolute_path() else ProjectSettings.globalize_path(ruta)
	return absoluta if FileAccess.file_exists(absoluta) else ""


func _registrar_falta(id: String) -> void:
	if not faltas.has(id):
		faltas.append(id)
		push_warning("Asset no disponible: %s" % id)


func _cargar_textura(ruta: String, mipmaps: bool) -> Texture2D:
	if ruta == "":
		return null
	var extension := ruta.get_extension().to_lower()
	if extension in FORMATOS_COMPRIMIDOS:
		var comprimida = ResourceLoader.load(ruta)
		return comprimida if comprimida is Texture2D else null
	var img := Image.load_from_file(ruta)
	if img == null or img.is_empty():
		return null
	if mipmaps and not img.has_mipmaps():
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Textura PBR por identificador. Si falta, se usa la de respaldo y se anota.
func textura(id: String, respaldo: String = "") -> Texture2D:
	var clave := id if tiene(id) else respaldo
	if clave == "" or not tiene(clave):
		_registrar_falta(id)
		return null
	if _texturas.has(clave):
		return _texturas[clave]
	var tex := _cargar_textura(ruta_archivo(clave, 0), true)
	if tex == null:
		_registrar_falta(clave)
		return null
	_texturas[clave] = tex
	return tex


func cielo(id: String = "") -> Texture2D:
	var clave := id_de_rol("cielo", id)
	var tex := _cargar_textura(ruta_archivo(clave, 0), false)
	if tex == null:
		_registrar_falta(clave)
	return tex


## Mapa de normales que acompaña a una textura del catálogo (segundo archivo).
func _normal_de(id: String) -> Texture2D:
	if not tiene(id):
		return null
	return _cargar_textura(ruta_archivo(id, 1), true)


## Material PBR estándar a partir de una textura del catálogo. Se cachea por parámetros.
func material_texturado(id_textura: String, opciones: Dictionary = {}) -> StandardMaterial3D:
	var respaldo: String = opciones.get("respaldo", "")
	var id := id_textura if tiene(id_textura) else respaldo
	var clave := "%s|%s" % [id, str(opciones)]
	if _materiales.has(clave):
		return _materiales[clave]
	var m := StandardMaterial3D.new()
	m.albedo_texture = textura(id, "")
	if m.albedo_texture == null:
		# Último recurso: color plano, pero nunca un material nulo.
		m.albedo_color = Color(0.5, 0.45, 0.38)
	else:
		m.albedo_color = opciones.get("tinte", Color.WHITE)
	m.roughness = float(opciones.get("rugosidad", 0.95))
	m.metallic_specular = 0.2
	if opciones.get("triplanar", true):
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * float(opciones.get("escala_uv", 0.5))
	var normal := _normal_de(id)
	if normal != null and bool(opciones.get("normales", true)):
		m.normal_enabled = true
		m.normal_texture = normal
		m.normal_scale = float(opciones.get("escala_normal", 1.0))
	_materiales[clave] = m
	return m


## Tinte de una capa del terreno para un bioma.
func tinte(bioma: String, capa: String) -> Color:
	var t: Dictionary = TINTE_BIOMA.get(bioma, TINTE_BIOMA["selva"])
	return t.get(capa, Color.WHITE)


## Escena glTF cargada en tiempo de ejecución, cacheada como PackedScene.
func modelo(id: String) -> Node3D:
	if not tiene(id):
		_registrar_falta(id)
		return null
	if not _escenas_modelo.has(id):
		var ruta := ruta_archivo(id, 0)
		if ruta == "":
			_registrar_falta(id)
			return null
		var doc := GLTFDocument.new()
		var estado := GLTFState.new()
		if doc.append_from_file(ruta, estado) != OK:
			_registrar_falta(id)
			return null
		var escena := doc.generate_scene(estado)
		if not escena is Node3D:
			_registrar_falta(id)
			return null
		var empaquetada := PackedScene.new()
		empaquetada.pack(escena)
		escena.queue_free()
		_escenas_modelo[id] = empaquetada
	return _escenas_modelo[id].instantiate()


## Cuenta las superficies visibles de un nodo y sus hijas que quedan sin material.
static func mallas_sin_material(nodo: Node) -> int:
	var total := 0
	if nodo is MeshInstance3D and nodo.is_visible_in_tree():
		var mi := nodo as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				if mi.get_active_material(s) == null:
					total += 1
	for h in nodo.get_children():
		total += mallas_sin_material(h)
	return total


static func contar_triangulos(nodo: Node) -> int:
	var total := 0
	if nodo is MeshInstance3D and nodo.is_visible_in_tree():
		var mi := nodo as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var arr := mi.mesh.surface_get_arrays(s)
				if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] != null:
					total += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
				elif arr.size() > Mesh.ARRAY_VERTEX and arr[Mesh.ARRAY_VERTEX] != null:
					total += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	for h in nodo.get_children():
		total += contar_triangulos(h)
	return total


# ---------------------------------------------------------------------------
# Mallas de los módulos: geometría simple del runtime con texturas PBR del kit.
# ---------------------------------------------------------------------------

func _mesh_instance(malla: Mesh, material: Material, posicion: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = malla
	mi.material_override = material
	mi.position = posicion
	return mi


## Árbol: tronco con textura de corteza y copa formada por volúmenes con textura de hojas.
## Todo va en una sola malla con dos superficies (corteza y hojas): dos llamadas de
## dibujo por árbol, para que un bosque entero no sature la gama baja.
func crear_arbol(variante: int = 0) -> Node3D:
	var raiz := Node3D.new()
	raiz.name = "Arbol"
	raiz.add_child(_mesh_instance(_malla_arbol(variante), null))
	return raiz


func _malla_arbol(variante: int) -> ArrayMesh:
	var clave := "arbol_%d" % (variante % 4)
	if _mallas.has(clave):
		return _mallas[clave]
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 100 + (variante % 4)
	var altura := 3.2 + 0.5 * float(variante % 3)
	var tronco := CylinderMesh.new()
	tronco.top_radius = 0.14
	tronco.bottom_radius = 0.32
	tronco.height = altura
	tronco.radial_segments = 8
	tronco.rings = 1
	var corteza := SurfaceTool.new()
	corteza.begin(Mesh.PRIMITIVE_TRIANGLES)
	corteza.append_from(tronco, 0, Transform3D(Basis(), Vector3(0, altura * 0.5, 0)))
	var malla := corteza.commit(null)
	var hojas := SurfaceTool.new()
	hojas.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Copa irregular: volúmenes aplastados y desplazados, más grandes abajo.
	for i in range(4):
		var copa := SphereMesh.new()
		var radio := 1.55 + rnd.randf_range(-0.2, 0.4) - 0.12 * float(i)
		copa.radius = radio
		copa.height = radio * 1.3
		copa.radial_segments = 10
		copa.rings = 5
		var offset := Vector3(rnd.randf_range(-0.7, 0.7), altura + 0.1 + i * 0.62, rnd.randf_range(-0.7, 0.7))
		hojas.append_from(copa, 0, Transform3D(Basis(), offset))
	hojas.commit(malla)
	malla.surface_set_material(0, material_texturado(id_de_rol("corteza"), {"escala_uv": 0.9, "rugosidad": 1.0}))
	malla.surface_set_material(1, material_texturado(id_de_rol("hojas"), {"escala_uv": 0.45, "tinte": Color(0.5, 0.78, 0.4), "normales": false}))
	_mallas[clave] = malla
	return malla


## Roca: esfera deformada con ruido y textura de roca en proyección triplanar.
func crear_roca(variante: int = 0) -> Node3D:
	var raiz := Node3D.new()
	raiz.name = "Roca"
	var mi := _mesh_instance(_malla_roca(variante), material_texturado(id_de_rol("suelo_roca"), {"escala_uv": 0.9}))
	raiz.add_child(mi)
	raiz.rotate_y(float(variante) * 1.3)
	return raiz


func _malla_roca(variante: int) -> ArrayMesh:
	var clave := "roca_%d" % (variante % 4)
	if _mallas.has(clave):
		return _mallas[clave]
	var esfera := SphereMesh.new()
	esfera.radius = 0.8
	esfera.height = 1.25
	esfera.radial_segments = 10
	esfera.rings = 5
	var arr := esfera.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in range(verts.size()):
		var v := verts[i]
		var n := 1.0 + 0.28 * _ruido.get_noise_3d(v.x * 2.0 + variante * 7.0, v.y * 2.0, v.z * 2.0)
		verts[i] = v * n
	# Normales de un elipsoide de semi-ejes 0.8, 0.625 y 0.8 (suficientes tras la deformación).
	var normales := PackedVector3Array()
	for v in verts:
		normales.append(Vector3(v.x / 0.64, v.y / 0.390625, v.z / 0.64).normalized())
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normales
	var malla := ArrayMesh.new()
	malla.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_mallas[clave] = malla
	return malla


## Bloque de construcción: caja con el tamaño de la receta y textura según su objeto.
func crear_bloque(receta: Dictionary) -> Node3D:
	var objeto := str(receta.get("objeto", "muro"))
	var id := str(receta.get("id", ""))
	var t: Array = receta.get("tamano", [2.0, 3.0, 0.4])
	var tam := Vector3(float(t[0]), float(t[1]), float(t[2]))
	var raiz := Node3D.new()
	raiz.name = "Bloque"
	if objeto == "refugio":
		var madera := material_texturado(id_de_rol("muro_madera"), {"escala_uv": 0.6})
		var suelo := material_texturado(id_de_rol("suelo_madera"), {"escala_uv": 0.35})
		var techo := CylinderMesh.new()
		techo.top_radius = 0.0
		techo.bottom_radius = tam.x * 0.78
		techo.height = tam.y * 0.5
		techo.radial_segments = 4
		var mi_techo := _mesh_instance(techo, madera, Vector3(0, tam.y * 1.25, 0))
		mi_techo.rotation.y = PI / 4.0
		raiz.add_child(mi_techo)
		var base := BoxMesh.new()
		base.size = Vector3(tam.x, 0.2, tam.x)
		raiz.add_child(_mesh_instance(base, suelo, Vector3(0, 0.1, 0)))
		for i in range(4):
			var muro := BoxMesh.new()
			muro.size = Vector3(tam.x, tam.y, 0.25)
			var mi := _mesh_instance(muro, madera)
			var angulo := float(i) * PI / 2.0
			mi.position = Vector3(sin(angulo), 0, cos(angulo)) * (tam.x * 0.5 - 0.125) + Vector3(0, tam.y * 0.5, 0)
			mi.rotation.y = angulo
			raiz.add_child(mi)
		return raiz
	var rol := "suelo_madera" if objeto == "piso" else ("muro_piedra" if id.contains("piedra") or id.contains("roca") else "muro_madera")
	var caja := BoxMesh.new()
	caja.size = tam
	raiz.add_child(_mesh_instance(caja, material_texturado(id_de_rol(rol), {"escala_uv": 0.5})))
	return raiz


## Vegetación baja (helecho del kit) para decorar el terreno.
func crear_vegetacion(variante: int = 0) -> Node3D:
	var n := modelo(id_de_rol("helecho", "helecho"))
	if n == null:
		var hojas := material_texturado(id_de_rol("hojas"), {"escala_uv": 1.5, "tinte": Color(0.45, 0.75, 0.38), "normales": false})
		var hoja := SphereMesh.new()
		hoja.radius = 0.45
		hoja.height = 0.5
		hoja.radial_segments = 6
		hoja.rings = 3
		n = _mesh_instance(hoja, hojas, Vector3(0, 0.2, 0))
	n.rotate_y(float(variante) * 0.7)
	n.scale = Vector3.ONE * (0.8 + 0.08 * (variante % 5))
	return n


## Lista de assets usados, con fuente, autor y licencia, para los créditos automáticos.
func creditos() -> Array:
	var out := []
	var ids := catalogo.keys()
	ids.sort()
	for id in ids:
		var a: Dictionary = catalogo[id]
		out.append({"id": id, "tipo": a.get("tipo", ""), "origen": a.get("origen", ""), "autor": a.get("autor", ""),
			"licencia": a.get("licencia", ""), "url": a.get("url", "")})
	return out
