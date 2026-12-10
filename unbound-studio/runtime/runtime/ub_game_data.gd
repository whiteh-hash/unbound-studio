class_name UbGameData
extends RefCounted
## Documento de diseño de un juego (sección 12 de la especificación).
##
## El agente edita datos, no lógica: los módulos leen este documento y aplican
## valores por defecto cuando el diseño no especifica algo. El ejemplo resumido de
## la especificación es un documento válido tal cual.


const ESQUEMA_VERSION := 1
const PLANTILLA := "supervivencia_mundo_abierto"
const ORIENTACIONES := ["vertical", "horizontal"]
const CAMARAS := ["primera_persona", "tercera_persona"]
const CALIDADES := ["baja", "media", "alta"]
const BIOMAS := ["selva", "bosque", "pradera", "desierto", "montana", "tundra"]
const COMPORTAMIENTOS := ["acechador", "manada", "territorial", "presa"]
const CAPAS := ["hierba", "tierra", "roca"]
const TIPOS_ASSET := ["textura", "cielo", "modelo", "objeto_estatico", "animal_animado", "sonido", "musica"]
const OBJETIVOS := ["construir", "recolectar", "sobrevivir"]
const SLOTS_PARTIDA := 3

## Parámetros por especie. Son valores de juego, no datos biológicos exactos.
const ESPECIES_BASE := {
	"tigre": {"nombre": "Tigre", "comportamiento": "acechador", "vida": 140.0, "dano": 18.0, "velocidad": 8.5,
		"radio_deteccion": 45.0, "angulo_vision": 120.0, "radio_ataque": 2.6, "intervalo_ataque": 1.4,
		"distancia_acecho": 14.0, "umbral_huida": 0.0, "tamano": 2.8, "color": [0.82, 0.52, 0.2], "rayas": true},
	"leon": {"nombre": "León", "comportamiento": "manada", "vida": 160.0, "dano": 20.0, "velocidad": 9.0,
		"radio_deteccion": 50.0, "angulo_vision": 130.0, "radio_ataque": 2.8, "intervalo_ataque": 1.5,
		"distancia_acecho": 16.0, "umbral_huida": 0.0, "tamano": 3.0, "color": [0.76, 0.58, 0.3], "rayas": false},
	"leopardo": {"nombre": "Leopardo", "comportamiento": "acechador", "vida": 110.0, "dano": 15.0, "velocidad": 9.5,
		"radio_deteccion": 48.0, "angulo_vision": 120.0, "radio_ataque": 2.4, "intervalo_ataque": 1.2,
		"distancia_acecho": 15.0, "umbral_huida": 0.15, "tamano": 2.3, "color": [0.85, 0.68, 0.36], "rayas": true},
	"lobo": {"nombre": "Lobo", "comportamiento": "manada", "vida": 80.0, "dano": 10.0, "velocidad": 9.5,
		"radio_deteccion": 42.0, "angulo_vision": 140.0, "radio_ataque": 2.2, "intervalo_ataque": 1.1,
		"distancia_acecho": 12.0, "umbral_huida": 0.2, "tamano": 1.8, "color": [0.52, 0.5, 0.48], "rayas": false},
	"oso": {"nombre": "Oso", "comportamiento": "territorial", "vida": 220.0, "dano": 25.0, "velocidad": 8.0,
		"radio_deteccion": 30.0, "angulo_vision": 110.0, "radio_ataque": 3.0, "intervalo_ataque": 1.8,
		"distancia_acecho": 8.0, "umbral_huida": 0.0, "tamano": 2.6, "color": [0.36, 0.25, 0.16], "rayas": false},
	"jabali": {"nombre": "Jabalí", "comportamiento": "territorial", "vida": 90.0, "dano": 12.0, "velocidad": 7.5,
		"radio_deteccion": 26.0, "angulo_vision": 120.0, "radio_ataque": 2.2, "intervalo_ataque": 1.6,
		"distancia_acecho": 6.0, "umbral_huida": 0.25, "tamano": 1.7, "color": [0.33, 0.25, 0.18], "rayas": false},
	"ciervo": {"nombre": "Ciervo", "comportamiento": "presa", "vida": 60.0, "dano": 0.0, "velocidad": 9.0,
		"radio_deteccion": 36.0, "angulo_vision": 200.0, "radio_ataque": 0.0, "intervalo_ataque": 0.0,
		"distancia_acecho": 0.0, "umbral_huida": 1.0, "tamano": 2.0, "color": [0.55, 0.4, 0.25], "rayas": false},
	"conejo": {"nombre": "Conejo", "comportamiento": "presa", "vida": 20.0, "dano": 0.0, "velocidad": 8.0,
		"radio_deteccion": 28.0, "angulo_vision": 220.0, "radio_ataque": 0.0, "intervalo_ataque": 0.0,
		"distancia_acecho": 0.0, "umbral_huida": 1.0, "tamano": 0.5, "color": [0.72, 0.66, 0.58], "rayas": false},
}

## Tipos de recurso recolectable del modelo de supervivencia.
const NODOS_BASE := {
	"arbol": {"nombre": "Árbol", "recurso": "madera", "vida": 3, "cantidad": [2, 4], "reaparicion": 60.0, "densidad": 0.8},
	"roca": {"nombre": "Roca", "recurso": "piedra", "vida": 4, "cantidad": [1, 3], "reaparicion": 90.0, "densidad": 0.45},
}

var doc: Dictionary = {}
var avisos: PackedStringArray = []


static func desde_json(texto: String) -> UbGameData:
	var datos = JSON.parse_string(texto)
	if datos == null or not datos is Dictionary:
		return null
	return desde_diccionario(datos)


static func desde_diccionario(datos: Dictionary) -> UbGameData:
	var d := UbGameData.new()
	d.doc = datos
	d._normalizar()
	return d


## Rellena valores por defecto y anota lo que el diseño no especificaba.
func _normalizar() -> void:
	var f = doc.get("ficha", {})
	if not f is Dictionary:
		f = {}
	doc["ficha"] = f
	_avisar_si_falta(f, "orientacion", "horizontal", ORIENTACIONES)
	_avisar_si_falta(f, "camara", "tercera_persona", CAMARAS)
	_avisar_si_falta(f, "calidad", "media", CALIDADES)
	if not f.get("idiomas") is Array or f["idiomas"].is_empty():
		f["idiomas"] = ["es"]
		avisos.append("ficha.idiomas no definido; se usa español")
	var m = doc.get("mundo", {})
	if not m is Dictionary:
		m = {}
	doc["mundo"] = m
	if not doc.get("plantilla") is String:
		doc["plantilla"] = PLANTILLA
		avisos.append("plantilla no definida; se usa " + PLANTILLA)
	_avisar_si_falta(m, "bioma", "selva", BIOMAS)
	var tam := float(m.get("tamano", 512))
	m["tamano"] = clampf(tam, 128.0, 2048.0)
	if not m.get("semilla") is float and not m.get("semilla") is int:
		m["semilla"] = _semilla_desde_nombre(nombre())
	if not doc.get("recursos") is Array or doc["recursos"].is_empty():
		doc["recursos"] = ["madera", "piedra"]
		avisos.append("recursos no definidos; se usan madera y piedra")
	var j = doc.get("jugador", {})
	if not j is Dictionary:
		j = {}
	doc["jugador"] = j
	for k in ["velocidad", "salud", "regeneracion", "alcance_recoleccion", "sensibilidad"]:
		if not j.has(k):
			j[k] = JUGADOR_BASE[k]
	if not doc.get("animales") is Array:
		doc["animales"] = []
	var c = doc.get("ciclo", {})
	if not c is Dictionary:
		c = {}
	doc["ciclo"] = c
	_avisar_si_falta(c, "duracion_min", 12.0, [])
	_avisar_si_falta(c, "inicio", 8.5, [])
	var o: Dictionary = doc.get("objetivo", {})
	if not o is Dictionary or not o.has("tipo"):
		doc["objetivo"] = {"tipo": "sobrevivir", "minutos": 10.0, "descripcion": "Sobrevive 10 minutos"}
		avisos.append("objetivo no definido; se usa sobrevivir 10 minutos")
	if not doc.get("scripts") is Array:
		doc["scripts"] = []
	if not doc.get("assets") is Array:
		doc["assets"] = []
	if not doc.get("entidades") is Array:
		doc["entidades"] = []


const JUGADOR_BASE := {"velocidad": 5.0, "salud": 100.0, "regeneracion": 0.5, "alcance_recoleccion": 3.2, "sensibilidad": 1.0}


func _avisar_si_falta(dic: Dictionary, clave: String, por_defecto, permitidos: Array) -> void:
	var v = dic.get(clave)
	var valido: bool = v != null and (permitidos.is_empty() or v in permitidos)
	if not valido:
		dic[clave] = por_defecto
		avisos.append("%s no válido o ausente; se usa %s" % [clave, str(por_defecto)])


static func _semilla_desde_nombre(texto: String) -> int:
	var h := 2166136261
	for c in texto.to_utf8_buffer():
		h = ((h ^ int(c)) * 16777619) & 0xFFFFFFFF
	return h


## Comprueba problemas que impiden montar el juego. El resto se resuelve con valores por defecto.
func errores() -> PackedStringArray:
	var e := PackedStringArray()
	var f = doc.get("ficha")
	if not f is Dictionary or not f.get("nombre") is String or String(f["nombre"]).strip_edges() == "":
		e.append("ficha.nombre es obligatorio")
	if doc.get("plantilla") != PLANTILLA:
		e.append("plantilla no soportada: %s (solo %s)" % [str(doc.get("plantilla")), PLANTILLA])
	for id in recetas():
		var r = doc["recetas"][id]
		if not r is Dictionary:
			e.append("recetas.%s debe ser un objeto" % id)
	for a in doc.get("animales", []):
		if not a is Dictionary or not a.get("especie") is String:
			e.append("cada animal necesita una especie")
			break
	return e


func nombre() -> String:
	return str(doc.get("ficha", {}).get("nombre", "Sin nombre"))


func ficha(clave: String, por_defecto = null):
	return doc.get("ficha", {}).get(clave, por_defecto)


func mundo(clave: String, por_defecto = null):
	return doc.get("mundo", {}).get(clave, por_defecto)


func jugador(clave: String):
	return float(doc.get("jugador", {}).get(clave, JUGADOR_BASE[clave]))


func ciclo(clave: String, por_defecto: float) -> float:
	return float(doc.get("ciclo", {}).get(clave, por_defecto))


func idiomas() -> PackedStringArray:
	var out := PackedStringArray()
	for i in doc.get("ficha", {}).get("idiomas", ["es"]):
		out.append(str(i))
	return out


## Recetas normalizadas: id -> {nombre, coste, tamano, vida, objeto}.
## Acepta la forma breve de la especificación (muro_madera = {madera: 5, piedra: 2})
## y la forma completa con nombre, coste, tamaño y vida.
func recetas() -> Dictionary:
	var out := {}
	var origen = doc.get("recetas", {})
	if not origen is Dictionary:
		return out
	for id in origen.keys():
		var r = origen[id]
		if not r is Dictionary:
			continue
		var receta := {"id": str(id), "nombre": str(id).capitalize(), "coste": {}, "tamano": [2.0, 3.0, 0.4],
			"vida": 200.0, "objeto": "muro"}
		var coste = r.get("coste", r)
		if coste is Dictionary:
			for recurso in coste.keys():
				var cantidad = coste[recurso]
				if (cantidad is float or cantidad is int) and float(cantidad) > 0.0:
					receta["coste"][str(recurso)] = int(cantidad)
		if r.has("nombre"):
			receta["nombre"] = str(r["nombre"])
		if r.has("objeto"):
			receta["objeto"] = str(r["objeto"])
		elif str(id).begins_with("refugio") or str(id).begins_with("casa"):
			receta["objeto"] = "refugio"
		if r.get("tamano") is Array and r["tamano"].size() == 3:
			receta["tamano"] = [float(r["tamano"][0]), float(r["tamano"][1]), float(r["tamano"][2])]
		if r.has("vida"):
			receta["vida"] = float(r["vida"])
		out[str(id)] = receta
	return out


## Parámetros finales de cada animal del diseño, mezclados con los de su especie.
func animales() -> Array:
	var out := []
	for a in doc.get("animales", []):
		if not a is Dictionary:
			continue
		var especie := str(a.get("especie", ""))
		var p := especie_parametros(especie)
		for k in a.keys():
			p[str(k)] = a[k]
		var cantidad := int(a.get("cantidad", 1))
		p["especie"] = especie
		p["cantidad"] = maxi(cantidad, 0)
		p["comportamiento"] = str(a.get("comportamiento", p.get("comportamiento", "acechador")))
		out.append(p)
	return out


func especie_parametros(especie: String) -> Dictionary:
	var definidas: Dictionary = doc.get("especies", {})
	var p := {}
	if ESPECIES_BASE.has(especie):
		p = ESPECIES_BASE[especie].duplicate(true)
	elif definidas.has(especie):
		p = ESPECIES_BASE["lobo"].duplicate(true)
		avisos.append("especie nueva %s: parte de los parámetros del lobo" % especie)
	else:
		p = ESPECIES_BASE["lobo"].duplicate(true)
		p["nombre"] = especie.capitalize()
		avisos.append("especie desconocida %s: parte de los parámetros del lobo" % especie)
	if definidas.has(especie) and definidas[especie] is Dictionary:
		for k in definidas[especie].keys():
			p[str(k)] = definidas[especie][k]
	return p


## Tipos de recurso recolectable (árbol, roca...) con sus parámetros.
func nodos() -> Dictionary:
	var out := NODOS_BASE.duplicate(true)
	var propios = doc.get("nodos", {})
	if propios is Dictionary:
		for id in propios.keys():
			if propios[id] is Dictionary:
				var base: Dictionary = out.get(str(id), {"nombre": str(id).capitalize(), "recurso": "madera",
					"vida": 3, "cantidad": [1, 2], "reaparicion": 60.0, "densidad": 0.3})
				out[str(id)] = base.merged(propios[id], true)
	return out


func objetivo() -> Dictionary:
	return doc.get("objetivo", {})


func scripts() -> PackedStringArray:
	var out := PackedStringArray()
	for s in doc.get("scripts", []):
		out.append(str(s))
	return out


func assets() -> Array:
	return doc.get("assets", [])


func a_json() -> String:
	return JSON.stringify(doc, "\t")
