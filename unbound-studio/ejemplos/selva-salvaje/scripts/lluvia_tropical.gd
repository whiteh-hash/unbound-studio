extends Node
# Lluvia tropical: un frente de lluvia sigue al jugador. Es un script de ejemplo del
# agente: solo usa la API pública de Unbound Studio (Ub) y nodos permitidos del motor.
# El análisis de la sección 7.3 lo acepta porque no abre archivos, no usa la red y no
# sale de su propio nodo.

var _lluvia: CPUParticles3D
var _juego: UbGameRoot
var _activo: bool = false


func _al_iniciar(juego: UbGameRoot) -> void:
	_juego = juego
	_lluvia = CPUParticles3D.new()
	_lluvia.amount = 360
	_lluvia.lifetime = 1.3
	_lluvia.emitting = true
	_lluvia.direction = Vector3(0, -1, 0)
	_lluvia.spread = 2.5
	_lluvia.gravity = Vector3(0, -9.8, 0)
	_lluvia.initial_velocity_min = 9.0
	_lluvia.initial_velocity_max = 12.0
	_lluvia.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_lluvia.emission_box_extents = Vector3(14, 0.5, 14)
	var gota := QuadMesh.new()
	gota.size = Vector2(0.02, 0.34)
	_lluvia.mesh = gota
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.72, 0.82, 0.95, 0.45)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_lluvia.material_override = material
	add_child(_lluvia)
	_activo = true
	Ub.consejo(Ub.texto("correr"))


func _procesar(_delta: float) -> void:
	if not _activo or _lluvia == null:
		return
	var jugador := Ub.jugador()
	if jugador != null:
		_lluvia.position = jugador.global_position + Vector3(0, 12, 0)


func _al_atacado(cantidad: float, _animal: UbAnimal) -> void:
	Ub.avisar("-%d" % int(cantidad))


func _al_guardar() -> Dictionary:
	return {"activo": _activo}


func _al_cargar(datos: Dictionary) -> void:
	_activo = bool(datos.get("activo", true))
