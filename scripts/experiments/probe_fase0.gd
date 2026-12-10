extends SceneTree
# Sonda de la Fase 0: comprueba en Godot real qué funciona en tiempo de ejecución sin editor.

var _ok := 0
var _fail := 0


func check(nombre: String, condicion: bool, detalle: String = "") -> void:
	if condicion:
		_ok += 1
		print("OK    ", nombre, "  ", detalle)
	else:
		_fail += 1
		print("FALLO ", nombre, "  ", detalle)


func _initialize() -> void:
	if not DirAccess.dir_exists_absolute("user://sonda"):
		DirAccess.make_dir_absolute("user://sonda")

	# 1. Script generado en tiempo de ejecución
	var src := "extends Node\nvar valor := 21\nfunc doble() -> int:\n\treturn valor * 2\n"
	var s := GDScript.new()
	s.source_code = src
	var err := s.reload()
	check("GDScript.new()+reload()", err == OK, "err=%d" % err)
	if err == OK:
		var n: Node = s.new()
		n.name = "Generado"
		get_root().add_child(n)
		check("script generado se ejecuta", int(n.call("doble")) == 42, "doble()=%s" % str(n.call("doble")))
		n.queue_free()

	# 2. Script con error de sintaxis debe fallar sin romper la app
	var mal := GDScript.new()
	mal.source_code = "extends Node\nfunc x(:\n"
	check("script con error de sintaxis se rechaza", mal.reload() != OK, "err=%d" % mal.reload())

	# 3. Carga de imagen JPG y HDR en tiempo de ejecución
	var raiz := ProjectSettings.globalize_path("res://")
	var img := Image.load_from_file(raiz + "datos/textura.jpg")
	check("Image.load_from_file(jpg)", img != null and not img.is_empty(), "size=%s" % (str(img.get_size()) if img else "null"))
	if img:
		var tex := ImageTexture.create_from_image(img)
		check("ImageTexture.create_from_image", tex != null and tex.get_width() > 0)
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = tex
		check("StandardMaterial3D con textura", mat.albedo_texture != null)

	var hdr := Image.load_from_file(raiz + "datos/cielo.hdr")
	check("Image.load_from_file(hdr)", hdr != null and not hdr.is_empty(), "formato=%s size=%s" % ([str(hdr.get_format()), str(hdr.get_size())] if hdr else ["-", "-"]))
	if hdr:
		var ptex := ImageTexture.create_from_image(hdr)
		var cielo := PanoramaSkyMaterial.new()
		cielo.panorama = ptex
		var env := Environment.new()
		env.background_mode = Environment.BG_SKY
		env.sky = Sky.new()
		env.sky.sky_material = cielo
		check("PanoramaSkyMaterial con HDR", env.sky.sky_material.panorama != null)

	# 4. WebP y PNG
	for ext in ["png", "webp"]:
		var im2 := Image.load_from_file(raiz + "datos/textura." + ext)
		check("Image.load_from_file(%s)" % ext, im2 != null and not im2.is_empty())

	# 5. GLTFDocument en tiempo de ejecución desde una ruta fuera de res://
	var doc := GLTFDocument.new()
	var estado := GLTFState.new()
	var ruta_glb := raiz + "datos/modelo.glb"
	var e2 := doc.append_from_file(ruta_glb, estado)
	check("GLTFDocument.append_from_file", e2 == OK, "err=%d" % e2)
	if e2 == OK:
		var escena := doc.generate_scene(estado)
		check("GLTFDocument.generate_scene", escena != null)
		if escena:
			get_root().add_child(escena)
			var mallas := escena.find_children("*", "MeshInstance3D", true, false)
			var sin_mat := 0
			for m in mallas:
				for i in range(m.mesh.get_surface_count()):
					if m.get_active_material(i) == null:
						sin_mat += 1
			check("mallas glTF con material", sin_mat == 0, "mallas=%d sin_material=%d" % [mallas.size(), sin_mat])

	# 6. KTX2 en runtime (ASTC y Basis Universal ETC1S), con y sin ResourceLoader
	for nombre in ["muestra.ktx2", "muestra_basis.ktx2"]:
		var ruta: String = raiz + "datos/" + nombre
		if not FileAccess.file_exists(ruta):
			print("SKIP  KTX2: falta ", nombre)
			continue
		var ik := Image.load_from_file(ruta)
		check("Image.load_from_file(%s)" % nombre, ik != null and not ik.is_empty(), "formato=%s size=%s" % ([str(ik.get_format()), str(ik.get_size())] if ik else ["-", "-"]))
		var rk = load(ruta)
		check("ResourceLoader load(%s)" % nombre, rk != null and rk is Texture2D, "tipo=%s" % type_string(typeof(rk)))
		if rk is Texture2D:
			var mk := StandardMaterial3D.new()
			mk.albedo_texture = rk
			var mi_k := MeshInstance3D.new()
			var caja_k := BoxMesh.new()
			caja_k.material = mk
			mi_k.mesh = caja_k
			check("material PBR con KTX2 (%s)" % nombre, mi_k.mesh.material != null and mk.albedo_texture != null)

	# 6b. Formatos de textura que el runtime reconoce sin importador
	print("INFO  ResourceLoader texturas: ", ResourceLoader.get_recognized_extensions_for_type("Texture2D"))
	print("INFO  ResourceLoader imágenes: ", ResourceLoader.get_recognized_extensions_for_type("Image"))

	# 6c. Textura comprimida portable (Basis Universal) creada y recargada en runtime
	if ClassDB.class_exists("PortableCompressedTexture2D"):
		var pct = ClassDB.instantiate("PortableCompressedTexture2D")
		if img:
			var mods = pct.call("create_from_image", img, 2)  # 2 = BASIS_UNIVERSAL si existe
			var g = pct.get_image()
			check("PortableCompressedTexture2D.create_from_image", g != null and not g.is_empty(), "formato=%s" % (str(g.get_format()) if g else "null"))
			var ep := ResourceSaver.save(pct, "user://sonda/portable.res")
			check("ResourceSaver portable", ep == OK, "err=%d" % ep)
			var rec = load("user://sonda/portable.res")
			check("load(portable.res)", rec != null and rec is Texture2D, "tipo=%s" % type_string(typeof(rec)))
			print("INFO  métodos PortableCompressedTexture2D: ", ClassDB.class_get_method_list("PortableCompressedTexture2D", true).map(func(m): return m["name"]).slice(0, 40))
	else:
		print("INFO  PortableCompressedTexture2D no existe")

	# 7. Física headless: rayo contra un cuerpo estático
	var cuerpo := StaticBody3D.new()
	var forma := CollisionShape3D.new()
	var caja := BoxShape3D.new()
	caja.size = Vector3(2, 2, 2)
	forma.shape = caja
	cuerpo.add_child(forma)
	get_root().add_child(cuerpo)
	await process_frame
	await physics_frame
	var espacio := get_root().get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(0, 10, 0), Vector3(0, -10, 0))
	var hit := espacio.intersect_ray(q)
	check("rayo de física headless", not hit.is_empty(), str(hit))
	cuerpo.queue_free()

	# 8. Ruido y malla procedural
	var ruido := FastNoiseLite.new()
	ruido.seed = 7
	var h := ruido.get_noise_2d(1.5, 2.5)
	check("FastNoiseLite", absf(h) <= 1.0, "h=%f" % h)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(6):
		st.add_vertex(Vector3(0, 0, 0) if i % 3 == 0 else Vector3(1, 0, 0) if i % 3 == 1 else Vector3(0, 0, 1))
	var malla := st.commit()
	check("SurfaceTool.commit", malla != null and malla.get_surface_count() == 1)
	var mi := MeshInstance3D.new()
	mi.mesh = malla
	check("malla sin material detectable", mi.get_active_material(0) == null)

	# 9. Guardado JSON atómico en user://
	var f := FileAccess.open("user://sonda/datos.json.tmp", FileAccess.WRITE)
	f.store_string(JSON.stringify({"a": 1, "b": [1, 2, 3]}))
	f.close()
	check("rename atómico", DirAccess.rename_absolute("user://sonda/datos.json.tmp", "user://sonda/datos.json") == OK)
	var txt := FileAccess.get_file_as_string("user://sonda/datos.json")
	var datos = JSON.parse_string(txt)
	check("JSON ida y vuelta", datos is Dictionary and datos.get("b", []).size() == 3)

	# 10. Escritura y carga de un script .gd en user://
	var sf := FileAccess.open("user://sonda/dinamico.gd", FileAccess.WRITE)
	sf.store_string("extends Node3D\nfunc hola() -> String:\n\treturn \"hola\"\n")
	sf.close()
	var cargado = load("user://sonda/dinamico.gd")
	check("load(user://*.gd)", cargado != null and cargado is Script, "tipo=%s" % type_string(typeof(cargado)))

	print("RESULTADO ok=%d fallos=%d" % [_ok, _fail])
	quit(1 if _fail > 0 else 0)
