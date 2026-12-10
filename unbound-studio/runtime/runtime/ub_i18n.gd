class_name UbI18n
extends RefCounted
## Textos de la interfaz obligatoria de los juegos y del runtime (español e inglés).


const IDIOMAS := ["es", "en"]

const TEXTOS := {
	"tocar_continuar": {"es": "Toca para continuar", "en": "Tap to continue"},
	"jugar": {"es": "Jugar", "en": "Play"},
	"continuar": {"es": "Continuar", "en": "Continue"},
	"opciones": {"es": "Opciones", "en": "Options"},
	"creditos": {"es": "Créditos", "en": "Credits"},
	"salir": {"es": "Salir", "en": "Quit"},
	"volver": {"es": "Volver", "en": "Back"},
	"volumen_musica": {"es": "Volumen de música", "en": "Music volume"},
	"volumen_efectos": {"es": "Volumen de efectos", "en": "Sound effects volume"},
	"calidad": {"es": "Calidad gráfica", "en": "Graphics quality"},
	"calidad_baja": {"es": "Baja", "en": "Low"},
	"calidad_media": {"es": "Media", "en": "Medium"},
	"calidad_alta": {"es": "Alta", "en": "High"},
	"sensibilidad": {"es": "Sensibilidad de controles", "en": "Control sensitivity"},
	"idioma": {"es": "Idioma", "en": "Language"},
	"pausa": {"es": "Pausa", "en": "Paused"},
	"reanudar": {"es": "Continuar", "en": "Resume"},
	"volver_estudio": {"es": "Volver a Unbound Studio", "en": "Back to Unbound Studio"},
	"reportar_problema": {"es": "Reportar un problema al agente", "en": "Report a problem to the agent"},
	"cargando": {"es": "Preparando el mundo…", "en": "Building the world…"},
	"derrota": {"es": "Has sido derrotado", "en": "You were defeated"},
	"victoria": {"es": "¡Has ganado!", "en": "You win!"},
	"reintentar": {"es": "Reintentar", "en": "Try again"},
	"menu_principal": {"es": "Menú principal", "en": "Main menu"},
	"nueva_partida": {"es": "Nueva partida", "en": "New game"},
	"ranura": {"es": "Ranura", "en": "Slot"},
	"ranura_vacia": {"es": "Vacía", "en": "Empty"},
	"guardado": {"es": "Partida guardada", "en": "Game saved"},
	"objetivo": {"es": "Objetivo", "en": "Goal"},
	"recolectar": {"es": "Recolectar", "en": "Gather"},
	"construir": {"es": "Construir", "en": "Build"},
	"rotar": {"es": "Rotar", "en": "Rotate"},
	"colocar": {"es": "Colocar", "en": "Place"},
	"cancelar": {"es": "Cancelar", "en": "Cancel"},
	"correr": {"es": "Correr", "en": "Run"},
	"madera": {"es": "Madera", "en": "Wood"},
	"piedra": {"es": "Piedra", "en": "Stone"},
	"salud": {"es": "Salud", "en": "Health"},
	"faltan_recursos": {"es": "Faltan recursos", "en": "Not enough resources"},
	"no_se_puede_colocar": {"es": "No se puede colocar aquí", "en": "Cannot place it here"},
	"dia": {"es": "Día", "en": "Day"},
	"amanecer": {"es": "Amanecer", "en": "Dawn"},
	"atardecer": {"es": "Atardecer", "en": "Dusk"},
	"noche": {"es": "Noche", "en": "Night"},
	"eleccion_ranura": {"es": "Elige una ranura", "en": "Choose a slot"},
	"hecho_con": {"es": "Hecho con Godot y Unbound Studio", "en": "Made with Godot and Unbound Studio"},
	"assets": {"es": "Assets y sus licencias", "en": "Assets and their licenses"},
	"sin_partida": {"es": "No hay ninguna partida guardada", "en": "There is no saved game"},
	"problema_enviado": {"es": "Enviado al agente para que lo revise", "en": "Sent to the agent for review"},
	"fps": {"es": "FPS", "en": "FPS"},
	"tiempo": {"es": "Tiempo", "en": "Time"},
	"de": {"es": "de", "en": "of"},
	"aviso_depredador": {"es": "Un depredador te acecha…", "en": "A predator is stalking you…"},
	"auto": {"es": "Guardado automático", "en": "Autosave"},
	"confirmar": {"es": "Confirmar", "en": "Confirm"},
	"sobrescribir_ranura": {"es": "La ranura %d ya tiene una partida y se sustituirá. ¿Empezar de nuevo?", "en": "Slot %d already has a game and it will be replaced. Start again?"},
	"describir_problema": {"es": "Cuéntale al agente qué ha pasado", "en": "Tell the agent what happened"},
	"enviar": {"es": "Enviar al agente", "en": "Send to the agent"},
	"sin_proyecto": {"es": "No hay ningún juego cargado en Unbound Studio", "en": "No game is loaded in Unbound Studio"},
	"estudio": {"es": "Unbound Studio", "en": "Unbound Studio"},
	"idioma_es": {"es": "Español", "en": "Spanish"},
	"idioma_en": {"es": "Inglés", "en": "English"},
	"motor": {"es": "Motor", "en": "Engine"},
	"licencia": {"es": "Licencia", "en": "License"},
	"autor": {"es": "Autor", "en": "Author"},
	"fuente": {"es": "Fuente", "en": "Source"},
	"nueva_partida_en": {"es": "Nueva partida en la ranura %d", "en": "New game in slot %d"},
	"cargando_partida": {"es": "Cargando la partida…", "en": "Loading the game…"},
	"verificacion": {"es": "Verificación automática", "en": "Automatic verification"},
	"sin_guardado": {"es": "Nada guardado todavía", "en": "Nothing saved yet"},
	"minutos_jugados": {"es": "%d min de juego", "en": "%d min played"},
}


static func texto(id: String, idioma: String = "es") -> String:
	var entrada: Dictionary = TEXTOS.get(id, {})
	if entrada.has(idioma):
		return entrada[idioma]
	return entrada.get("es", id)


static func nombre_recurso(recurso: String, idioma: String) -> String:
	return texto(recurso, idioma) if TEXTOS.has(recurso) else recurso.capitalize()


static func validar_idioma(idioma: String) -> String:
	return idioma if idioma in IDIOMAS else "es"
