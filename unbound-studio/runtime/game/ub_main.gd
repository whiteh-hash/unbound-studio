extends Node
## Punto de entrada del runtime. En el escritorio acepta argumentos de prueba; en la app lo maneja UbShell.
##
##	--ub-proyecto <carpeta>      carga el documento de diseño de esa carpeta y entra en la partida
##	--ub-puente <carpeta>        carpeta del puente por archivos (peticiones y respuestas)
##	--ub-pruebas <carpeta>        ejecuta la verificación automática y sale con el código de resultado
##	--ub-capturas <carpeta>       guarda capturas PNG de las pantallas del juego (necesita ventana)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var modo_pruebas := false
	var carpeta := ""
	var carpeta_capturas := ""
	for i in range(args.size()):
		if args[i] == "--ub-pruebas":
			modo_pruebas = true
			# La carpeta del juego puede ir a continuación o con --ub-proyecto.
			if i + 1 < args.size() and not args[i + 1].begins_with("--"):
				carpeta = args[i + 1]
		elif args[i] == "--ub-capturas" and i + 1 < args.size():
			carpeta_capturas = args[i + 1]
		elif args[i] == "--ub-proyecto" and i + 1 < args.size():
			carpeta = args[i + 1]
		elif args[i] == "--ub-puente" and i + 1 < args.size():
			UbBridge.usar_carpeta(args[i + 1])
	if modo_pruebas:
		UbShell.ejecutar_verificacion(carpeta)
	elif carpeta_capturas != "":
		_capturas(carpeta, carpeta_capturas)
	else:
		if carpeta != "":
			UbShell.cargar_proyecto(carpeta)
		UbShell.mostrar_arranque()


## Capturas con renderizador real; el proceso termina con el código de resultado.
func _capturas(carpeta: String, salida: String) -> void:
	if carpeta != "":
		UbShell.cargar_proyecto(carpeta)
	var informe: Dictionary = await UbCapture.new().ejecutar(salida)
	var f := FileAccess.open(salida.path_join("capturas.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(informe, "\t"))
		f.close()
	print("UB_CAPTURAS " + JSON.stringify(informe))
	get_tree().quit(0 if bool(informe.get("ok", false)) else 1)
