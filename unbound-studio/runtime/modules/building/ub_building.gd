class_name UbBuilding
extends StaticBody3D
## Construcción terminada (sección 7.1): bloque con material del kit, vida, coste
## registrado y colisión que detiene a jugadores y animales.


var receta_id := ""
var coste := {}
var salud: UbHealth
var tamano := Vector3(2.0, 3.0, 0.4)


func configurar(receta: Dictionary, assets) -> void:
	receta_id = str(receta.get("id", ""))
	coste = (receta.get("coste", {}) as Dictionary).duplicate(true)
	var t: Array = receta.get("tamano", [2.0, 3.0, 0.4])
	tamano = Vector3(float(t[0]), float(t[1]), float(t[2]))
	name = "Construccion_%s" % receta_id
	collision_layer = 2
	collision_mask = 0
	add_to_group("construccion")
	if assets != null:
		add_child(assets.crear_bloque(receta))
	if str(receta.get("objeto", "muro")) == "refugio":
		# El refugio tiene paredes, para que el jugador pueda entrar.
		for i in range(4):
			var angulo := float(i) * PI / 2.0
			var muro := CollisionShape3D.new()
			var caja := BoxShape3D.new()
			caja.size = Vector3(tamano.x, tamano.y, 0.25)
			muro.shape = caja
			muro.position = Vector3(sin(angulo), 0, cos(angulo)) * (tamano.x * 0.5 - 0.125) + Vector3(0, tamano.y * 0.5, 0)
			muro.rotation.y = angulo
			add_child(muro)
	else:
		var forma := CollisionShape3D.new()
		var caja := BoxShape3D.new()
		caja.size = tamano
		forma.shape = caja
		forma.position = Vector3(0, tamano.y * 0.5, 0)
		add_child(forma)
	salud = UbHealth.new()
	salud.maxima = float(receta.get("vida", 200.0))
	salud.actual = salud.maxima
	salud.name = "Salud"
	add_child(salud)


## Radio aproximado en planta, para comprobar solapes entre construcciones.
func _radio() -> float:
	return Vector2(tamano.x, tamano.z).length() * 0.5


func a_dicc() -> Dictionary:
	return {"receta": receta_id, "posicion": [position.x, position.y, position.z],
		"rotacion": int(roundf(rotation.y / (PI * 0.5))), "salud": salud.actual if salud != null else 0.0}
