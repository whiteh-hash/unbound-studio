extends Node
## API pública de Unbound Studio para los scripts que escribe el agente (autoload "Ub").
##
## Los scripts del agente no pueden usar los autoloads del runtime ni las API de archivos,
## red o procesos (ver UbScriptGuard). Todo lo que necesitan del juego les llega por aquí,
## así que la superficie expuesta es pequeña, legible y revisable.
##
## Convención de los scripts del agente (nodos añadidos a la raíz de la partida):
##   func _al_iniciar(juego)                     una vez, al montarse el juego
##   func _procesar(delta)                        cada paso de física
##   func _al_golpear_recurso(recurso, cantidad)  el jugador obtiene un recurso
##   func _al_construir(receta_id)                el jugador coloca una construcción
##   func _al_detectar(animal)                    un animal detecta al jugador
##   func _al_atacado(cantidad, animal)           un animal hiere al jugador
##   func _al_guardar() -> Dictionary             estado propio para la partida guardada
##   func _al_cargar(datos)                       se restaura el estado guardado


## Partida montada en este momento (null si no hay).
func juego() -> UbGameRoot:
	return UbShell.juego if UbShell != null else null


func jugador() -> UbPlayer:
	var j := juego()
	return j.jugador if j != null and j.montado else null


func terreno() -> UbTerrain:
	var j := juego()
	return j.terreno if j != null and j.montado else null


func ciclo() -> UbDayCycle:
	var j := juego()
	return j.ciclo if j != null and j.montado else null


func inventario() -> UbInventory:
	var p := jugador()
	return p.inventario if p != null else null


## Altura del terreno en un punto del mundo.
func altura(x: float, z: float) -> float:
	var t := terreno()
	return t.get_altura(x, z) if t != null else 0.0


## Añade recursos al inventario del jugador.
func agregar_recurso(id: String, cantidad: int) -> void:
	var inv := inventario()
	if inv != null and cantidad > 0:
		inv.agregar(id, cantidad)


## Aviso grande en el centro de la pantalla.
func avisar(texto: String) -> void:
	var j := juego()
	if j != null and j.hud != null:
		j.hud.avisar(texto)


## Consejo breve sobre los controles, encima de los botones.
func consejo(texto: String) -> void:
	var j := juego()
	if j != null and j.hud != null:
		j.hud.consejo(texto)


## Texto traducido de la interfaz (español o inglés según el juego).
func texto(id: String) -> String:
	var j := juego()
	return UbI18n.texto(id, j.idioma() if j != null else str(UbSettings.obtener("idioma")))


## Valor de solo lectura de los ajustes del runtime (volumen_musica, calidad, objetivo_fps…).
func ajuste(clave: String) -> Variant:
	return UbSettings.obtener(clave)


# --- Assets del catálogo (solo lectura) -------------------------------------

func asset_tiene(id: String) -> bool:
	return UbAssets.tiene(id)


## Ficha de un asset: fuente, autor, licencia, tamaño, triángulos.
func asset_datos(id: String) -> Dictionary:
	return UbAssets.datos(id)


## Textura PBR del catálogo por identificador.
func asset_textura(id: String) -> Texture2D:
	return UbAssets.textura(id)


## Material PBR a partir de una textura del catálogo. opciones: tinte, escala_uv, rugosidad.
func asset_material(id: String, opciones: Dictionary = {}) -> StandardMaterial3D:
	return UbAssets.material_texturado(id, opciones)


## Modelo glTF del catálogo, ya con sus materiales.
func asset_modelo(id: String) -> Node3D:
	return UbAssets.modelo(id)


# --- Audio -------------------------------------------------------------------

## Reproduce un sonido del catálogo por identificador.
func sonido(id: String, volumen_db: float = 0.0) -> void:
	UbAudio.reproducir(id, "Efectos", volumen_db, 0.04)


## Música: "calma", "tension" o "ninguna".
func musica(modo: String) -> void:
	UbAudio.musica(modo)


# --- Entidades ---------------------------------------------------------------

## Crea una entidad: tipo "arbol", "roca" (u otro nodo del diseño), "animal" (parametros
## especie y comportamiento) o "modelo" (parametros asset y escala). Devuelve {ok, id}.
func crear_entidad(tipo: String, posicion: Vector3, parametros: Dictionary = {}) -> Dictionary:
	var j := juego()
	return j.crear_entidad(tipo, posicion, parametros) if j != null and j.montado else {"ok": false, "motivo": "sin_juego"}


func mover_entidad(id: String, posicion: Vector3) -> Dictionary:
	var j := juego()
	return j.mover_entidad(id, posicion) if j != null and j.montado else {"ok": false, "motivo": "sin_juego"}


func configurar_entidad(id: String, parametros: Dictionary) -> Dictionary:
	var j := juego()
	return j.configurar_entidad(id, parametros) if j != null and j.montado else {"ok": false, "motivo": "sin_juego"}


func borrar_entidad(id: String) -> Dictionary:
	var j := juego()
	return j.borrar_entidad(id) if j != null and j.montado else {"ok": false, "motivo": "sin_juego"}


func listar_entidades(tipo: String = "") -> Array:
	var j := juego()
	return j.listar_entidades(tipo) if j != null and j.montado else []


# --- Utilidades --------------------------------------------------------------

## Guarda la partida en su ranura actual.
func guardar() -> Dictionary:
	var j := juego()
	return j.guardar() if j != null and j.montado else {"ok": false, "motivo": "sin_juego"}


## Temporizador que llama a una función cada cierto número de segundos.
## Ejemplo: Ub.cada_segundos(5.0, _refrescar)
func cada_segundos(segundos: float, accion: Callable) -> Timer:
	var t := Timer.new()
	t.wait_time = maxf(segundos, 0.05)
	t.autostart = true
	t.timeout.connect(accion)
	var j := juego()
	if j != null:
		j.add_child(t)
	else:
		add_child(t)
	return t


## Espera unos segundos de juego (también se detiene mientras el juego está en pausa).
func esperar(segundos: float) -> void:
	await get_tree().create_timer(maxf(segundos, 0.0), false).timeout


## Nombre de un recurso traducido (madera, piedra…).
func nombre_recurso(recurso: String) -> String:
	var j := juego()
	return UbI18n.nombre_recurso(recurso, j.idioma() if j != null else "es")
