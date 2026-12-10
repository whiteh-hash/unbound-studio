extends Node
## Guardado de partidas: automático y al salir, tres ranuras por juego (sección 7.1).
## Archivos JSON con escritura atómica (Archivo temporal + cambio de nombre).

const RANURAS := 3
const CARPETA := "partidas"
const NOMBRE := "ranura_%d.json"


## Carpeta absoluta donde se guardan las partidas de un proyecto.
static func carpeta_partidas(carpeta_proyecto: String) -> String:
	return carpeta_proyecto.path_join(CARPETA)


static func ranura_ruta(carpeta_proyecto: String, ranura: int) -> String:
	return carpeta_partidas(carpeta_proyecto).path_join(NOMBRE % ranura)


## Escribe JSON sin dejar archivos a medias si Android detiene la app.
static func guardar_json(ruta: String, datos) -> Error:
	var dir := ruta.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		var err := DirAccess.make_dir_recursive_absolute(dir)
		if err != OK:
			return err
	var tmp := ruta + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(datos, "\t"))
	f.close()
	return DirAccess.rename_absolute(tmp, ruta)


static func cargar_json(ruta: String):
	if not FileAccess.file_exists(ruta):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(ruta))


## Información de las tres ranuras para la pantalla de selección.
static func info_ranuras(carpeta_proyecto: String) -> Array:
	var out := []
	for r in range(1, RANURAS + 1):
		var datos = cargar_json(ranura_ruta(carpeta_proyecto, r))
		if datos is Dictionary:
			out.append({"ranura": r, "vacia": false, "fecha": str(datos.get("fecha_guardado", "")),
				"minutos": float(datos.get("minutos_jugados", 0.0)), "hora": float(datos.get("hora", 8.0))})
		else:
			out.append({"ranura": r, "vacia": true, "fecha": "", "minutos": 0.0, "hora": 8.0})
	return out
