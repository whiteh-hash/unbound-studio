class_name UbTerrain
extends Node3D
## Terreno del modelo de supervivencia (sección 7.1): capas PBR (hierba, tierra, roca),
## generado con ruido y esculpible con las herramientas world_* del agente.
##
## Diseñado para gama baja: el terreno se divide en bloques con tres niveles de detalle,
## la colisión se resuelve muestreando el mapa de alturas (sin forma de colisión) y cada
## bloque lleva una falda que tapa las costuras entre niveles.


signal cambiado

const CHUNK_CELDAS := 16
const CAPAS := ["hierba", "tierra", "roca"]
const FALDA := 1.6

var tamano := 512.0
var celda := 4.0
var semilla := 1
var relieve := 18.0
var bioma := "selva"
var distancia_dibujo := 220.0
var material: ShaderMaterial

## Muestras por lado del mapa de alturas.
var lado := 0
var alturas := PackedFloat32Array()
## Capa pintada a mano: -1 automática, 0 hierba, 1 tierra, 2 roca.
var pintura := PackedFloat32Array()
var pintura_fuerza := PackedFloat32Array()

var chunks: Dictionary = {}
## Bloques que faltan por construir (para la pantalla de carga).
var pendientes := 0
## Posición del jugador en el mundo, para elegir el nivel de detalle de cada bloque.
var centro_lod := Vector3.ZERO

var _ruido := FastNoiseLite.new()
var _ruido_fino := FastNoiseLite.new()
var _mallas: Dictionary = {}
var _cola: Array[Vector2i] = []
var _pasos: Dictionary = {}
var _chunks_lado := 0


func _ready() -> void:
	_ruido.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_ruido.fractal_octaves = 3
	_ruido_fino.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_ruido_fino.fractal_octaves = 2
	material = ShaderMaterial.new()
	material.shader = load("res://modules/terrain/terreno.gdshader")


func configurar(mundo: Dictionary) -> void:
	if material == null:
		# Fuera del árbol _ready aún no se ha ejecutado (pruebas y montaje diferido).
		material = ShaderMaterial.new()
		material.shader = load("res://modules/terrain/terreno.gdshader")
	tamano = float(mundo.get("tamano", 512.0))
	celda = float(mundo.get("celda", 4.0))
	semilla = int(mundo.get("semilla", 1))
	relieve = float(mundo.get("relieve", 18.0))
	bioma = str(mundo.get("bioma", "selva"))
	lado = int(tamano / celda) + 1
	_chunks_lado = int(ceil(float(lado - 1) / CHUNK_CELDAS))
	position = Vector3(-tamano * 0.5, 0, -tamano * 0.5)
	_ruido.seed = semilla
	_ruido_fino.seed = semilla + 7919
	generar()


func generar() -> void:
	alturas.resize(lado * lado)
	pintura.resize(lado * lado)
	pintura_fuerza.resize(lado * lado)
	pintura.fill(-1.0)
	pintura_fuerza.fill(0.0)
	var centro := _altura_base(tamano * 0.5, tamano * 0.5)
	for iz in range(lado):
		for ix in range(lado):
			var x := ix * celda
			var z := iz * celda
			var h := _altura_base(x, z)
			# Zona inicial llana para que el jugador empiece cómodo.
			var d := Vector2(x - tamano * 0.5, z - tamano * 0.5).length()
			var plano := clampf(1.0 - d / 26.0, 0.0, 1.0)
			alturas[iz * lado + ix] = lerpf(h, centro, plano * plano * (3.0 - 2.0 * plano))


func _altura_base(x: float, z: float) -> float:
	var ondulado := _ruido.get_noise_2d(x * 0.004, z * 0.004) * 0.55
	ondulado += _ruido.get_noise_2d(x * 0.013, z * 0.013) * 0.25
	ondulado += _ruido_fino.get_noise_2d(x * 0.05, z * 0.05) * 0.08
	var h := ondulado * relieve + relieve * 0.55
	# Cordilleras hacia el borde: límite natural del mundo.
	var dx := (x - tamano * 0.5) / (tamano * 0.5)
	var dz := (z - tamano * 0.5) / (tamano * 0.5)
	var borde := clampf((sqrt(dx * dx + dz * dz) - 0.6) / 0.4, 0.0, 1.0)
	var cresta := 1.0 - absf(_ruido.get_noise_2d(x * 0.002 + 31.7, z * 0.002 - 12.3))
	h += borde * borde * (8.0 + cresta * cresta * relieve * 2.6)
	return h


func dentro(x: float, z: float) -> bool:
	return x >= -tamano * 0.5 and x <= tamano * 0.5 and z >= -tamano * 0.5 and z <= tamano * 0.5


## Altura del terreno en coordenadas del mundo (fuera del mundo devuelve el borde).
func get_altura(x: float, z: float) -> float:
	var lx := clampf(x + tamano * 0.5, 0.0, tamano - 0.001)
	var lz := clampf(z + tamano * 0.5, 0.0, tamano - 0.001)
	var ix := int(lx / celda)
	var iz := int(lz / celda)
	var fx := lx / celda - ix
	var fz := lz / celda - iz
	var i := iz * lado + ix
	var h00 := alturas[i]
	var h10 := alturas[i + 1]
	var h01 := alturas[i + lado]
	var h11 := alturas[i + lado + 1]
	return lerpf(lerpf(h00, h10, fx), lerpf(h01, h11, fx), fz)


## Normal del terreno en un punto del mundo.
func get_normal(x: float, z: float) -> Vector3:
	var e := celda
	var hl := get_altura(x - e, z)
	var hr := get_altura(x + e, z)
	var hu := get_altura(x, z - e)
	var hd := get_altura(x, z + e)
	return Vector3(hl - hr, 2.0 * e, hu - hd).normalized()


## Pesos de capa (hierba, tierra, roca) de una muestra del mapa.
func pesos_capa(ix: int, iz: int) -> Vector3:
	var i := iz * lado + ix
	var ix0 := maxi(ix - 1, 0)
	var ix1 := mini(ix + 1, lado - 1)
	var iz0 := maxi(iz - 1, 0)
	var iz1 := mini(iz + 1, lado - 1)
	var nx := alturas[iz * lado + ix0] - alturas[iz * lado + ix1]
	var nz := alturas[iz0 * lado + ix] - alturas[iz1 * lado + ix]
	var ny := 2.0 * celda
	var pendiente := 1.0 - ny / sqrt(nx * nx + ny * ny + nz * nz)
	var h := alturas[i]
	var hierba := clampf(1.0 - pendiente * 5.5, 0.0, 1.0)
	var roca := clampf((pendiente - 0.16) * 7.0, 0.0, 1.0)
	roca = maxf(roca, clampf((h - relieve * 1.75) / maxf(relieve, 0.01), 0.0, 1.0) * 0.8)
	var tierra := maxf(1.0 - hierba - roca, 0.0)
	var w := Vector3(hierba, tierra, roca)
	var capa := pintura[i]
	if capa >= 0.0 and capa <= 2.0:
		var fuerza := clampf(pintura_fuerza[i], 0.0, 1.0)
		var objetivo := Vector3.ZERO
		objetivo[int(capa)] = 1.0
		w = w.lerp(objetivo, fuerza)
	return w


## Nombre de la capa dominante en un punto del mundo (para los pasos, por ejemplo).
func capa_en(x: float, z: float) -> String:
	var ix := clampi(int((x + tamano * 0.5) / celda), 0, lado - 1)
	var iz := clampi(int((z + tamano * 0.5) / celda), 0, lado - 1)
	var w := pesos_capa(ix, iz)
	if w.z >= w.x and w.z >= w.y:
		return "roca"
	return "tierra" if w.y >= w.x else "hierba"


## world_paint: pinta una capa en un radio, con degradado hacia el borde.
func pintar(x: float, z: float, radio: float, capa: String, fuerza: float = 1.0) -> void:
	if not capa in CAPAS or radio <= 0.0:
		return
	_recorrer_radio(x, z, radio, func(ix: int, iz: int, peso: float) -> void:
		var i := iz * lado + ix
		pintura[i] = float(CAPAS.find(capa))
		pintura_fuerza[i] = clampf(maxf(pintura_fuerza[i], peso * fuerza), 0.0, 1.0))
	_reconstruir_alrededor(x, z, radio)


## world_sculpt: eleva, baja o alisa el terreno en un radio.
func esculpir(x: float, z: float, radio: float, altura: float, operacion: String) -> void:
	if radio <= 0.0:
		return
	if operacion == "alisar":
		var centro := get_altura(x, z)
		_recorrer_radio(x, z, radio, func(ix: int, iz: int, peso: float) -> void:
			var i := iz * lado + ix
			alturas[i] = lerpf(alturas[i], centro, peso))
	elif operacion == "elevar" or operacion == "bajar":
		var signo := 1.0 if operacion == "elevar" else -1.0
		_recorrer_radio(x, z, radio, func(ix: int, iz: int, peso: float) -> void:
			var i := iz * lado + ix
			alturas[i] += signo * altura * peso)
	else:
		return
	_reconstruir_alrededor(x, z, radio)


func _recorrer_radio(x: float, z: float, radio: float, accion: Callable) -> void:
	var cx := (x + tamano * 0.5) / celda
	var cz := (z + tamano * 0.5) / celda
	var rc := radio / celda
	for iz in range(maxi(int(ceil(cz - rc)), 0), mini(int(floor(cz + rc)), lado - 1) + 1):
		for ix in range(maxi(int(ceil(cx - rc)), 0), mini(int(floor(cx + rc)), lado - 1) + 1):
			var d := Vector2(ix - cx, iz - cz).length() / rc
			if d <= 1.0:
				accion.call(ix, iz, 1.0 - d * d * (3.0 - 2.0 * d))


func _reconstruir_alrededor(x: float, z: float, radio: float) -> void:
	var r := radio + CHUNK_CELDAS * celda
	for c in chunks.keys():
		var centro := _centro_chunk(c)
		if Vector2(centro.x - x, centro.z - z).length() <= r:
			_mallas.erase(Vector3i(c.x, c.y, _pasos.get(c, 1)))
			_construir_chunk(c, _pasos.get(c, 1))
	cambiado.emit()


func _centro_chunk(c: Vector2i) -> Vector3:
	return Vector3((c.x + 0.5) * CHUNK_CELDAS * celda - tamano * 0.5, 0.0, (c.y + 0.5) * CHUNK_CELDAS * celda - tamano * 0.5)


## Construye todos los bloques, devolviendo el control cada cierto número para no congelar la pantalla.
func construir_incremental() -> void:
	_cola.clear()
	for cz in range(_chunks_lado):
		for cx in range(_chunks_lado):
			_cola.append(Vector2i(cx, cz))
	pendientes = _cola.size()
	var hechos := 0
	while not _cola.is_empty():
		var c: Vector2i = _cola.pop_front()
		_construir_chunk(c, _paso_para(c, _centro_chunk(Vector2i(_chunks_lado / 2, _chunks_lado / 2))))
		hechos += 1
		pendientes = _cola.size()
		if hechos % 12 == 0:
			await get_tree().process_frame


## Elige el nivel de detalle de un bloque según su distancia al jugador.
func _paso_para(c: Vector2i, centro_jugador: Vector3) -> int:
	var d := _centro_chunk(c).distance_to(centro_jugador)
	if d < distancia_dibujo * 0.3:
		return 1
	if d < distancia_dibujo * 0.62:
		return 2
	return 4


## Llamado de forma periódica por el juego para actualizar detalle y visibilidad.
func actualizar(centro_jugador: Vector3) -> void:
	var radio_chunk := CHUNK_CELDAS * celda * 0.75
	for cz in range(_chunks_lado):
		for cx in range(_chunks_lado):
			var c := Vector2i(cx, cz)
			var d := _centro_chunk(c).distance_to(centro_jugador)
			var visible := d <= distancia_dibujo + radio_chunk
			var paso := _paso_para(c, centro_jugador)
			if chunks.has(c):
				chunks[c].visible = visible
			if not chunks.has(c) or _pasos.get(c, 0) != paso:
				if not _cola.has(c):
					_cola.append(c)
	pendientes = _cola.size()


func _process(_delta: float) -> void:
	# Como mucho cuatro bloques por fotograma para no producir tirones.
	var n := mini(_cola.size(), 4)
	for i in range(n):
		var c: Vector2i = _cola.pop_front()
		_construir_chunk(c, _paso_para(c, centro_lod))
	pendientes = _cola.size()


func _construir_chunk(c: Vector2i, paso: int) -> void:
	var clave := Vector3i(c.x, c.y, paso)
	var malla: ArrayMesh = _mallas.get(clave)
	if malla == null:
		malla = _malla_chunk(c, paso)
		_mallas[clave] = malla
	if chunks.has(c):
		chunks[c].mesh = malla
	else:
		var mi := MeshInstance3D.new()
		mi.name = "Terreno_%d_%d" % [c.x, c.y]
		mi.mesh = malla
		mi.material_override = material
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		chunks[c] = mi
	_pasos[c] = paso


func _malla_chunk(c: Vector2i, paso: int) -> ArrayMesh:
	var n := CHUNK_CELDAS / paso + 1
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	verts.resize(n * n)
	norms.resize(n * n)
	colors.resize(n * n)
	for j in range(n):
		var iz := mini(c.y * CHUNK_CELDAS + j * paso, lado - 1)
		for i in range(n):
			var ix := mini(c.x * CHUNK_CELDAS + i * paso, lado - 1)
			var k := j * n + i
			verts[k] = Vector3(ix * celda, alturas[iz * lado + ix], iz * celda)
			var w := pesos_capa(ix, iz)
			colors[k] = Color(w.x, w.y, w.z)
	for j in range(n):
		for i in range(n):
			var k := j * n + i
			var ix := mini(c.x * CHUNK_CELDAS + i * paso, lado - 1)
			var iz := mini(c.y * CHUNK_CELDAS + j * paso, lado - 1)
			var nx := alturas[iz * lado + maxi(ix - paso, 0)] - alturas[iz * lado + mini(ix + paso, lado - 1)]
			var nz := alturas[maxi(iz - paso, 0) * lado + ix] - alturas[mini(iz + paso, lado - 1) * lado + ix]
			norms[k] = Vector3(nx, 2.0 * celda * paso, nz).normalized()
			if i < n - 1 and j < n - 1:
				indices.append_array([k, k + 1, k + n + 1, k, k + n + 1, k + n])
	# Falda: copia del borde rebajada para tapar las costuras entre niveles de detalle.
	var borde := PackedInt32Array()
	for i in range(n):
		borde.append(i)
	for j in range(1, n):
		borde.append(j * n + n - 1)
	for i in range(n - 2, -1, -1):
		borde.append((n - 1) * n + i)
	for j in range(n - 2, 0, -1):
		borde.append(j * n)
	var base := verts.size()
	for k in range(borde.size()):
		verts.append(verts[borde[k]] + Vector3(0, -FALDA, 0))
		norms.append(Vector3.DOWN)
		colors.append(colors[borde[k]])
	for k in range(borde.size()):
		var a := borde[k]
		var b := borde[(k + 1) % borde.size()]
		var la := base + k
		var lb := base + (k + 1) % borde.size()
		indices.append_array([a, b, la, b, lb, la])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = colors
	arr[Mesh.ARRAY_INDEX] = indices
	var malla := ArrayMesh.new()
	malla.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return malla


## Asigna las texturas del kit y los tintes del bioma al material del terreno.
func aplicar_material(assets) -> void:
	if assets == null:
		return
	for capa in CAPAS:
		material.set_shader_parameter("tex_" + capa, assets.textura(assets.id_de_rol("suelo_" + capa)))
		material.set_shader_parameter("tinte_" + capa, assets.tinte(bioma, capa))
