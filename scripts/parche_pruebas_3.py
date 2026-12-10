#!/usr/bin/env python3
"""Tercera tanda de correcciones tras ejecutar las pruebas del runtime con Godot real."""
import pathlib

RAIZ = pathlib.Path('/home/z/my-project/unbound-studio/runtime')


def parchear(relativa, cambios):
    p = RAIZ / relativa
    s = p.read_text()
    for viejo, nuevo in cambios:
        if nuevo in s and viejo not in s:
            continue  # ya aplicado
        assert s.count(viejo) == 1, (relativa, viejo[:70], s.count(viejo))
        s = s.replace(viejo, nuevo)
    p.write_text(s)
    print('ok', relativa)


# Un documento de diseño único por proyecto: la partida abierta y el estudio comparten
# el mismo objeto, así lo que el agente crea con entity_* se guarda en el diseño.
parchear('runtime/ub_shell.gd', [
    ('''	proyecto = datos
	carpeta_proyecto = ruta_limpia
''',
     '''	proyecto = datos
	carpeta_proyecto = ruta_limpia
	# La partida abierta de este proyecto pasa a usar el mismo documento que el estudio;
	# sus cambios (entidades, terreno editado) se guardan así en el mismo diseño.
	if is_instance_valid(juego) and juego.montado and juego.carpeta == ruta_limpia:
		juego.datos = datos
'''),
])

# Al detectar un depredador, la música de tensión entra enseguida (no tras la rampa lenta).
parchear('game/ub_game_root.gd', [
    ('''func _en_deteccion(animal: UbAnimal) -> void:
	if animal.comportamiento != "presa":
		hud.avisar(UbI18n.texto("aviso_depredador", idioma()), UbUI.ALERTA)
''',
     '''func _en_deteccion(animal: UbAnimal) -> void:
	if animal.comportamiento != "presa":
		hud.avisar(UbI18n.texto("aviso_depredador", idioma()), UbUI.ALERTA)
		# La música de tensión entra en el mismo momento en que el depredador empieza a acechar.
		_tension = maxf(_tension, 0.65)
		UbAudio.fijar_tension(_tension)
'''),
])

parchear('runtime/ub_audio.gd', [
    ('''## Nivel de tensión de 0 (calma) a 1 (un depredador ataca). Mezcla las dos músicas.
''',
     '''## Nivel de tensión actual de la música: 0 (calma), 0.65 (un depredador acecha), 1 (ataca).
func tension() -> float:
	return _tension


## Nivel de tensión de 0 (calma) a 1 (un depredador ataca). Mezcla las dos músicas.
'''),
])

# Callable(objeto, "método") se comprueba antes de aceptar la clase.
parchear('runtime/ub_script_guard.gd', [
    ('''		if _empieza_por_mayuscula(texto):
			if _clase_permitida(texto, tipos):
				continue
''',
     '''		# Callable(objeto, "nombre_de_metodo") invoca métodos por su nombre: se rechaza
		# porque saltaría la lista de miembros prohibidos.
		if texto == "Callable" and next_texto == "(" and _argumento_texto(toks, i + 1):
			problemas.append(_p(linea, "reflexion", "Callable no puede construirse con un nombre de método"))
			continue

		if _empieza_por_mayuscula(texto):
			if _clase_permitida(texto, tipos):
				continue
'''),
    ('''		# Callable(objeto, "nombre_de_metodo") invoca métodos por su nombre: se rechaza
		# porque saltaría la lista de miembros prohibidos.
		if texto == "Callable" and next_texto == "(" and _argumento_texto(toks, i + 1):
			problemas.append(_p(linea, "reflexion", "Callable no puede construirse con un nombre de método"))
			continue

		# Sin punto: función del propio script, global permitida o método del propio nodo.
''',
     '''		# Sin punto: función del propio script, global permitida o método del propio nodo.
'''),
])

parchear('tests/run_tests.gd', [
    ('''		# Mientras acecha, el juego avisa al jugador y pone la música de tensión.
		if animal.estado_nombre() == "acechar" and juego.depredador_acechando() and UbAudio.modo_musica() == "tension":
			vistos["aviso_y_tension"] = true
''',
     '''		# Mientras acecha, el juego avisa al jugador y sube la música de tensión.
		if animal.estado_nombre() == "acechar" and juego.depredador_acechando() and UbAudio.tension() >= 0.5:
			vistos["aviso_y_tension"] = true
'''),
    ('''	var respuesta := ""
	var recibido := await _esperar(func() -> bool:
		respuesta = str(FileAccess.get_file_as_string(carpeta.path_join("respuestas").path_join("%s.json" % id)))
		return respuesta != "", 600)
''',
     '''	# Las lambdas copian las variables locales: el texto se guarda en un diccionario.
	var caja := {"texto": ""}
	var recibido := await _esperar(func() -> bool:
		caja["texto"] = str(FileAccess.get_file_as_string(carpeta.path_join("respuestas").path_join("%s.json" % id)))
		return str(caja["texto"]) != "", 600)
	var respuesta := str(caja["texto"])
'''),
])
print('todo aplicado')
