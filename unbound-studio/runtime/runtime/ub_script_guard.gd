class_name UbScriptGuard
extends RefCounted
## Análisis estático de los scripts que escribe el agente (sección 7.3 de la especificación).
##
## Godot no ofrece un entorno aislado real para scripts. Este analizador es una mitigación:
## rechaza, antes de compilar, cualquier uso de API que no esté en la lista permitida
## (archivos, red, procesos, rutas arbitrarias, Expression y singletons no autorizados).
## La lista es cerrada: una clase o función global desconocida se rechaza por defecto.
##
## No es una sandbox. Un script decidido a saltarse el análisis puede intentar ocultar
## nombres con cadenas construidas en tiempo de ejecución; por eso los scripts del agente
## solo llegan del propio agente y quedan registrados en el historial de versiones.


const TAMANO_MAX := 65536

## Clases del motor y módulos públicos de Unbound Studio que los scripts pueden usar.
const CLASES_PERMITIDAS := [
	"Node", "Node3D", "CharacterBody3D", "StaticBody3D", "RigidBody3D", "AnimatableBody3D", "Area3D",
	"CollisionShape3D", "CollisionPolygon3D", "RayCast3D", "ShapeCast3D", "MeshInstance3D", "MultiMeshInstance3D",
	"MultiMesh", "Camera3D", "DirectionalLight3D", "OmniLight3D", "SpotLight3D", "Light3D", "Timer",
	"AudioStreamPlayer", "AudioStreamPlayer3D", "Label", "Label3D", "Sprite3D", "Sprite2D", "AnimationPlayer",
	"AnimationTree", "Animation", "AnimationLibrary", "Path3D", "PathFollow3D", "Marker3D", "SpringArm3D",
	"GPUParticles3D", "CPUParticles3D", "WorldEnvironment", "CanvasLayer", "CanvasItem", "Control", "ColorRect",
	"TextureRect", "ProgressBar", "LabelSettings", "Panel", "PanelContainer", "VBoxContainer", "HBoxContainer",
	"GridContainer", "MarginContainer", "CenterContainer", "RichTextLabel", "Button", "TextureButton",
	"SubViewport", "SubViewportContainer", "VisibleOnScreenNotifier3D", "Skeleton3D", "BoneAttachment3D",
	"NavigationAgent3D", "NavigationRegion3D", "Decal", "ReflectionProbe",
	"Resource", "Material", "BaseMaterial3D", "StandardMaterial3D", "ShaderMaterial", "Shader", "Mesh",
	"PrimitiveMesh", "BoxMesh", "SphereMesh", "CapsuleMesh", "CylinderMesh", "PlaneMesh", "TorusMesh", "QuadMesh",
	"ArrayMesh", "SurfaceTool", "MeshDataTool", "ImmediateMesh", "Environment", "Sky", "SkyMaterial",
	"PanoramaSkyMaterial", "ProceduralSkyMaterial", "PhysicalSkyMaterial", "Texture2D", "ImageTexture",
	"CompressedTexture2D", "NoiseTexture2D", "GradientTexture1D", "GradientTexture2D", "CurveTexture",
	"PortableCompressedTexture2D", "Image", "FastNoiseLite", "Noise", "RandomNumberGenerator", "Curve",
	"Gradient", "AudioStream", "AudioStreamWAV", "AudioStreamMP3", "AudioStreamOggVorbis", "StyleBoxFlat",
	"StyleBoxTexture", "StyleBox", "Theme", "Font", "FontFile", "SystemFont", "PackedScene", "Shape3D",
	"BoxShape3D", "SphereShape3D", "CapsuleShape3D", "CylinderShape3D", "World3D", "ViewportTexture",
	"CameraAttributes", "CameraAttributesPractical", "PhysicsMaterial", "NavigationMesh",
	"Tween", "SceneTreeTimer", "JSON", "Time", "Geometry2D", "Geometry3D", "NodePath", "RID",
	"Vector2", "Vector2i", "Vector3", "Vector3i", "Vector4", "Vector4i", "Quaternion", "Basis", "Transform2D",
	"Transform3D", "AABB", "Plane", "Color", "Rect2", "Rect2i", "Projection", "Callable", "Signal",
	"StringName", "String", "Array", "Dictionary", "PackedByteArray", "PackedInt32Array", "PackedInt64Array",
	"PackedFloat32Array", "PackedFloat64Array", "PackedStringArray", "PackedVector2Array", "PackedVector3Array",
	"PackedColorArray",
	# API pública de los módulos de Unbound Studio
	"Ub", "UbInventory", "UbInputState", "UbGameData", "UbHealth", "UbAnimal", "UbTerrain", "UbResourceNode",
	"UbDayCycle", "UbGameRoot", "UbPlayer", "UbAnimalBody", "UbBuilding", "UbBuilder", "UbI18n",
]

## Funciones globales permitidas. Cualquier otra llamada global se rechaza
## (load, str_to_var, bytes_to_var, instance_from_id, char...).
const FUNCIONES_GLOBALES := [
	"randf", "randi", "randf_range", "randi_range", "randomize",
	"abs", "absf", "absi", "sign", "signf", "signi", "min", "max", "minf", "maxf", "mini", "maxi",
	"clamp", "clampf", "clampi", "lerp", "lerpf", "inverse_lerp", "remap", "smoothstep", "move_toward", "damp",
	"ease", "sin", "cos", "tan", "asin", "acos", "atan", "atan2", "sinh", "cosh", "tanh", "sqrt", "pow", "exp",
	"log", "floor", "floorf", "floori", "ceil", "ceilf", "ceili", "round", "roundf", "roundi", "snapped", "snappedf",
	"fmod", "fposmod", "posmod", "wrap", "wrapi", "wrapf", "pingpong", "deg_to_rad", "rad_to_deg",
	"angle_difference", "is_equal_approx", "is_zero_approx", "is_finite", "is_inf", "is_nan",
	"str", "int", "float", "bool", "len", "range", "print", "push_warning", "push_error", "typeof", "type_string",
	"type_convert", "nearest_po2", "error_string", "weakref", "hash", "Color8", "assert",
]

## Miembros prohibidos, con o sin punto delante. Impiden salir del propio nodo:
## cargar rutas, leer o escribir archivos, ejecutar procesos, usar reflexión por nombre,
## cambiar de script y alcanzar el árbol de escenas o sus singletons.
##
## «get» no está en la lista porque es también el método de lectura de Dictionary
## (diccionario.get(clave, por_defecto)), que los scripts usan constantemente; detrás de un
## punto solo permite leer propiedades de objetos ya accesibles. Sin punto (self.get) y
## «set» sí se rechazan: ver analizar().
const MIEMBROS_PROHIBIDOS := [
	"script", "source_code", "get_script", "set_script", "reload", "set_source_code", "get_source_code",
	"load", "load_threaded_request", "load_threaded_get", "load_threaded_get_status",
	"reload_current_scene", "change_scene_to_file", "change_scene_to_packed", "quit",
	"root", "current_scene", "get_root", "get_tree", "get_viewport", "get_window", "get_parent",
	"get_node", "get_node_or_null", "has_node", "find_child", "find_children", "get_path", "get_path_to",
	"owner", "get_owner", "set_owner",
	"execute", "shell_open", "create_process", "kill", "get_executable_path", "get_process_id",
	"open", "open_encrypted", "open_encrypted_with_pass", "get_file_as_string", "get_file_as_bytes",
	"get_as_text", "store_string", "store_line", "store_buffer", "get_buffer", "get_var", "store_var",
	"set", "call", "callv", "call_deferred", "set_deferred", "set_indexed", "get_indexed",
	"rpc", "rpc_id", "rset", "rpc_config",
	"get_singleton", "singleton", "get_main_loop",
	"instance_from_id", "from_id",
	"chr", "char", "var_to_str", "str_to_var", "var_to_bytes", "bytes_to_var", "var_to_bytes_with_objects",
	"bytes_to_var_with_objects",
	"load_from_file", "load_png_from_buffer", "load_jpg_from_buffer", "load_webp_from_buffer",
	"load_svg_from_buffer", "load_bmp_from_buffer", "load_ktx_from_buffer", "load_dds_from_buffer",
	"load_tga_from_buffer", "set_data", "take_over_path", "resource_path",
	"emit_signalp", "get_signal_connection_list", "get_incoming_connections", "get_nodes_in_group",
	"get_first_node_in_group", "call_group", "call_group_flags", "notify_group", "set_group_flags",
	"propagate_call", "bind_methods",
]

## Prefijos de miembros prohibidos (guardar archivos, serializar a bytes).
const PREFIJOS_PROHIBIDOS := ["save_", "store_", "load_", "to_utf8_buffer", "to_ascii_buffer"]

## Constantes globales del motor que un script puede usar.
const CONSTANTES_GLOBALES := ["OK", "PI", "TAU", "INF", "NAN"]
const PREFIJOS_CONSTANTES := ["ERR_", "KEY_", "KEY_MASK_", "BUTTON_", "MOUSE_BUTTON_", "MOUSE_MASK_",
	"JOY_BUTTON_", "JOY_AXIS_", "MIDI_MESSAGE_"]

## Palabras reservadas y nombres de tipos integrados en minúscula.
const PALABRAS := [
	"if", "else", "elif", "for", "in", "while", "return", "func", "var", "const", "class", "class_name",
	"extends", "is", "as", "not", "and", "or", "true", "false", "null", "self", "super", "static", "await",
	"match", "break", "continue", "pass", "breakpoint", "when", "signal", "enum", "void", "int", "float",
	"bool", "namespace", "trait", "yield",
]

const EXTENSIONES_PROHIBIDAS := ["gd", "gdc", "tscn", "scn", "tres", "res", "pck", "so", "dll", "dylib",
	"exe", "apk", "sh", "bat", "jar", "json", "cfg", "ini"]

static var _cache_metodos := {}


## Analiza el código y devuelve {ok, problemas, lineas, bytes}. Cada problema es {linea, codigo, mensaje}.
static func analizar(codigo: String) -> Dictionary:
	if codigo.length() > TAMANO_MAX:
		return {"ok": false, "lineas": 0, "bytes": codigo.to_utf8_buffer().size(), "problemas": [
			{"linea": 0, "codigo": "tamano", "mensaje": "El script supera el tamaño máximo de %d caracteres" % TAMANO_MAX}]}
	var toks := _tokenizar(codigo)
	var declaraciones := _recolectar_declaraciones(toks)
	var nombres: Dictionary = declaraciones["nombres"]
	var tipos: Dictionary = declaraciones["tipos"]
	var funciones: Dictionary = declaraciones["funciones"]
	var metodos := _metodos_clases()
	var autoloads := _nombres_autoload()
	var problemas := []

	for i in range(toks.size()):
		var t: Array = toks[i]
		var tipo: String = t[0]
		var texto: String = t[1]
		var linea: int = t[2]
		var prev_texto := _texto_previo(toks, i)
		var next_texto := _texto_siguiente(toks, i)

		if tipo == "op":
			if texto == "..":
				problemas.append(_p(linea, "ruta", "No se permiten rutas hacia arriba (..)"))
			continue

		if tipo == "str":
			var motivo := _problema_cadena(texto)
			if motivo != "":
				problemas.append(_p(linea, "cadena", motivo))
			continue

		if tipo != "id":
			continue

		# Anotaciones (@export, @onready...) y rutas de nodo ($Nodo, %Nodo)
		if prev_texto in ["@", "$", "%"]:
			continue

		if prev_texto == ".":
			if _miembro_prohibido(texto):
				problemas.append(_p(linea, "miembro", "Uso no permitido de «%s»" % texto))
			continue

		if texto in PALABRAS:
			continue
		if texto == "preload":
			problemas.append(_p(linea, "api", "preload no está permitido: usa Ub.asset(id)"))
			continue

		# Callable(objeto, "nombre_de_metodo") invoca métodos por su nombre: se rechaza
		# porque saltaría la lista de miembros prohibidos.
		if texto == "Callable" and next_texto == "(" and _argumento_texto(toks, i + 1):
			problemas.append(_p(linea, "reflexion", "Callable no puede construirse con un nombre de método"))
			continue

		if _empieza_por_mayuscula(texto):
			if _clase_permitida(texto, tipos):
				continue
			if autoloads.has(texto):
				problemas.append(_p(linea, "singleton", "«%s» es un singleton no autorizado; usa la API pública Ub" % texto))
			else:
				problemas.append(_p(linea, "clase", "«%s» no está en la lista de clases permitidas" % texto))
			continue

		# Sin punto: función del propio script, global permitida o método del propio nodo.
		# Los miembros prohibidos se rechazan también sin punto (get_tree(), get_parent()…),
		# salvo que el script declare ese nombre.
		var es_llamada := next_texto == "(" and prev_texto != "func"
		if not funciones.has(texto) and not nombres.has(texto) and _miembro_prohibido(texto):
			problemas.append(_p(linea, "miembro", "Uso no permitido de «%s»" % texto))
			continue
		# get(...) y set(...) sobre el propio nodo leen y escriben propiedades por su nombre.
		if es_llamada and texto in ["get", "set"] and not funciones.has(texto):
			problemas.append(_p(linea, "miembro", "Uso no permitido de «%s» sobre el propio nodo" % texto))
			continue
		if es_llamada:
			if funciones.has(texto) or FUNCIONES_GLOBALES.has(texto) or metodos.has(texto) or nombres.has(texto):
				continue
			problemas.append(_p(linea, "funcion", "Llamada a «%s» no permitida" % texto))

	# Un script que termina en salto de línea no tiene una línea vacía final.
	var lineas := codigo.count("\n")
	if not codigo.is_empty() and not codigo.ends_with("\n"):
		lineas += 1
	return {"ok": problemas.is_empty(), "problemas": problemas, "lineas": lineas,
		"bytes": codigo.to_utf8_buffer().size()}


## Indica si la llamada que empieza en el paréntesis de índice «abre» lleva un literal de texto
## entre sus argumentos.
static func _argumento_texto(toks: Array, abre: int) -> bool:
	var cierra := _indice_cierre(toks, abre)
	for j in range(abre + 1, cierra):
		if toks[j][0] == "str":
			return true
	return false


static func _p(linea: int, codigo: String, mensaje: String) -> Dictionary:
	return {"linea": linea, "codigo": codigo, "mensaje": mensaje}


static func _empieza_por_mayuscula(texto: String) -> bool:
	var c := texto[0]
	return (c >= "A" and c <= "Z") or (c.to_upper() == c and c.to_lower() != c)


static func _clase_permitida(texto: String, tipos: Dictionary) -> bool:
	if texto in CLASES_PERMITIDAS or tipos.has(texto) or texto in CONSTANTES_GLOBALES:
		return true
	for prefijo in PREFIJOS_CONSTANTES:
		if texto.begins_with(prefijo):
			return true
	return false


static func _miembro_prohibido(texto: String) -> bool:
	if texto in MIEMBROS_PROHIBIDOS:
		return true
	for prefijo in PREFIJOS_PROHIBIDOS:
		if texto.begins_with(prefijo):
			return true
	return false


static func _nombres_autoload() -> Dictionary:
	var out := {}
	for propiedad in ProjectSettings.get_property_list():
		var clave := str(propiedad["name"])
		if clave.begins_with("autoload/"):
			out[clave.get_slice("/", 1)] = true
	return out


## Métodos de todas las clases nativas permitidas (para validar llamadas sin punto).
static func _metodos_clases() -> Dictionary:
	if _cache_metodos.is_empty():
		for cls in CLASES_PERMITIDAS:
			if not ClassDB.class_exists(cls):
				continue
			for m in ClassDB.class_get_method_list(cls, false):
				_cache_metodos[str(m["name"])] = true
	return _cache_metodos


static func _problema_cadena(texto: String) -> String:
	var muestra := texto.left(40)
	if texto.contains("://"):
		return "Cadena con ruta o URL («%s»): los scripts no cargan rutas ni acceden a la red" % muestra
	if texto.begins_with("/") or texto.begins_with("\\") or texto.begins_with("~"):
		return "Cadena con ruta absoluta («%s»)" % muestra
	if texto.contains(".."):
		return "Cadena con ruta hacia arriba («%s»)" % muestra
	if texto.contains("\\u") or texto.contains("\\x"):
		return "Escapes de caracteres no permitidos en cadenas"
	var lower := texto.to_lower().strip_edges()
	for ext in EXTENSIONES_PROHIBIDAS:
		if lower.ends_with("." + ext):
			return "Cadena con nombre de archivo (.%s): usa la API Ub para obtener recursos" % ext
	return ""


## Convierte la ruta pedida por el agente en una ruta segura dentro de la carpeta scripts/.
## Devuelve {ok: true, ruta} o {ok: false, error}.
static func normalizar_ruta(ruta: String) -> Dictionary:
	var r := ruta.strip_edges().replace("\\", "/")
	if r.contains("://"):
		r = r.get_slice("://", 1)
	while r.begins_with("./") or r.begins_with("/"):
		r = r.substr(1 if r.begins_with("/") else 2)
	if r == "" or r.contains("..") or r.contains(":"):
		return {"ok": false, "error": "Ruta de script no válida"}
	if not r.begins_with("scripts/"):
		r = "scripts/" + r
	if not r.to_lower().ends_with(".gd"):
		r += ".gd"
	var partes := r.split("/")
	if partes.size() != 2:
		return {"ok": false, "error": "Los scripts van directamente en la carpeta scripts/"}
	var nombre := partes[1].substr(0, partes[1].length() - 3)
	if nombre == "" or nombre.begins_with("."):
		return {"ok": false, "error": "Nombre de script no válido"}
	for c in nombre:
		var u := c.unicode_at(0)
		var valido := (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9") or c == "_" or u >= 128
		if not valido:
			return {"ok": false, "error": "Nombre de script con caracteres no permitidos"}
	return {"ok": true, "ruta": r}


## Nombres declarados en el propio script (variables, constantes, funciones, parámetros, enums).
static func _recolectar_declaraciones(toks: Array) -> Dictionary:
	var nombres := {}
	var tipos := {}
	var funciones := {}
	var i := 0
	while i < toks.size():
		var t: Array = toks[i]
		if t[0] != "id":
			i += 1
			continue
		var prev_texto := _texto_previo(toks, i)
		var next_texto := _texto_siguiente(toks, i)
		if prev_texto in ["var", "const", "class", "class_name", "for", "signal", "enum"]:
			nombres[t[1]] = true
		if prev_texto in ["const", "class", "class_name", "enum"]:
			tipos[t[1]] = true
		if prev_texto == "func":
			funciones[t[1]] = true
		if (prev_texto == "func" or prev_texto == "signal" or t[1] == "func") and next_texto == "(":
			_parametros(toks, i + 1, nombres)
		if prev_texto == "enum" and next_texto == "{":
			_miembros_enum(toks, i + 1, nombres, tipos)
		if next_texto == "=" and prev_texto in ["{", ","]:
			nombres[t[1]] = true
		i += 1
	return {"nombres": nombres, "tipos": tipos, "funciones": funciones}


static func _texto_previo(toks: Array, i: int) -> String:
	if i == 0:
		return ""
	var prev: Array = toks[i - 1]
	return "" if prev[0] == "str" else str(prev[1])


static func _texto_siguiente(toks: Array, i: int) -> String:
	if i + 1 >= toks.size():
		return ""
	var next: Array = toks[i + 1]
	return "" if next[0] == "str" else str(next[1])


static func _parametros(toks: Array, abre: int, nombres: Dictionary) -> void:
	var cierra := _indice_cierre(toks, abre)
	var prof := 0
	for j in range(abre, cierra + 1):
		var tj: Array = toks[j]
		if tj[0] == "op":
			if tj[1] in ["(", "[", "{"]:
				prof += 1
			elif tj[1] in [")", "]", "}"]:
				prof -= 1
			continue
		if tj[0] != "id" or prof != 1 or j == abre:
			continue
		var prev: Array = toks[j - 1]
		if prev[0] == "op" and (prev[1] == "(" or prev[1] == ","):
			nombres[tj[1]] = true


static func _miembros_enum(toks: Array, abre: int, nombres: Dictionary, tipos: Dictionary) -> void:
	var cierra := _indice_cierre(toks, abre)
	var prev := "{"
	for j in range(abre + 1, cierra):
		var tj: Array = toks[j]
		if tj[0] == "id" and prev in ["{", ","]:
			nombres[tj[1]] = true
			tipos[tj[1]] = true
		prev = str(tj[1])


static func _indice_cierre(toks: Array, abre: int) -> int:
	var abre_char: String = toks[abre][1]
	var cierra_char := ")"
	if abre_char == "{":
		cierra_char = "}"
	elif abre_char == "[":
		cierra_char = "]"
	var prof := 0
	for i in range(abre, toks.size()):
		if toks[i][0] != "op":
			continue
		if toks[i][1] == abre_char:
			prof += 1
		elif toks[i][1] == cierra_char:
			prof -= 1
			if prof == 0:
				return i
	return toks.size() - 1


static func _es_inicio_ident(c: String) -> bool:
	return (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or c == "_" or c.unicode_at(0) >= 128


## Devuelve tokens [tipo, texto, línea]; tipo es "id", "str", "num" u "op".
## Los comentarios se descartan y las cadenas conservan solo su contenido.
static func _tokenizar(codigo: String) -> Array:
	var toks := []
	var i := 0
	var n := codigo.length()
	var linea := 1
	while i < n:
		var c := codigo[i]
		if c == "\n":
			linea += 1
			i += 1
		elif c == " " or c == "\t" or c == "\r":
			i += 1
		elif c == "#":
			while i < n and codigo[i] != "\n":
				i += 1
		elif c == "\"" or c == "'":
			var triple := i + 2 < n and codigo.substr(i, 3) == c.repeat(3)
			var inicio := i + (3 if triple else 1)
			var fin := n
			if triple:
				var pos := codigo.find(c.repeat(3), inicio)
				if pos != -1:
					fin = pos
			else:
				var j := inicio
				while j < n:
					if codigo[j] == "\\":
						j += 2
						continue
					if codigo[j] == c:
						break
					j += 1
				fin = mini(j, n)
			var contenido := codigo.substr(inicio, fin - inicio)
			toks.append(["str", contenido, linea])
			linea += contenido.count("\n")
			i = fin + (3 if triple else 1)
		elif _es_inicio_ident(c):
			var j := i + 1
			while j < n and (_es_inicio_ident(codigo[j]) or (codigo[j] >= "0" and codigo[j] <= "9")):
				j += 1
			toks.append(["id", codigo.substr(i, j - i), linea])
			i = j
		elif c >= "0" and c <= "9":
			var j := i + 1
			while j < n:
				var cj := codigo[j]
				var hex := (cj >= "a" and cj <= "f") or (cj >= "A" and cj <= "F") or cj == "x" or cj == "X"
				var decimal := cj == "." and j + 1 < n and codigo[j + 1] >= "0" and codigo[j + 1] <= "9"
				if (cj >= "0" and cj <= "9") or cj == "_" or hex or decimal:
					j += 1
				else:
					break
			toks.append(["num", codigo.substr(i, j - i), linea])
			i = j
		else:
			var largo := 1
			var primeros := "=!<>&|+-*/%<>:."
			if i + 1 < n and c in primeros and codigo[i + 1] in "=<>&|+-*/%:.":
				largo = 2
			toks.append(["op", codigo.substr(i, largo), linea])
			i += largo
	return toks
