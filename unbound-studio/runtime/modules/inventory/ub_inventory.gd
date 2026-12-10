class_name UbInventory
extends RefCounted
## Inventario de objetos y cantidades (módulo de la sección 7.1).


signal cambiado(inventario: UbInventory)

var _cantidades: Dictionary = {}


func cantidad(id: String) -> int:
	return int(_cantidades.get(id, 0))


func ids() -> PackedStringArray:
	var out := PackedStringArray()
	for k in _cantidades.keys():
		if int(_cantidades[k]) > 0:
			out.append(str(k))
	out.sort()
	return out


func total() -> int:
	var n := 0
	for k in _cantidades.keys():
		n += int(_cantidades[k])
	return n


func agregar(id: String, cantidad_nueva: int) -> void:
	if cantidad_nueva <= 0:
		return
	_cantidades[id] = cantidad(id) + cantidad_nueva
	cambiado.emit(self)


## Quita una cantidad solo si hay suficiente. Devuelve false (sin cambios) si no alcanza.
func quitar(id: String, cantidad_a_quitar: int) -> bool:
	if cantidad_a_quitar < 0 or cantidad(id) < cantidad_a_quitar:
		return false
	_cantidades[id] = cantidad(id) - cantidad_a_quitar
	cambiado.emit(self)
	return true


## Un coste es válido si tiene al menos un recurso y todos sus valores son enteros positivos.
static func coste_valido(coste: Dictionary) -> bool:
	if coste.is_empty():
		return false
	for k in coste.keys():
		var v = coste[k]
		if not (v is int or v is float) or float(v) <= 0.0 or float(v) != floorf(float(v)):
			return false
	return true


func puede_pagar(coste: Dictionary) -> bool:
	if not coste_valido(coste):
		return false
	for recurso in coste.keys():
		if cantidad(str(recurso)) < int(coste[recurso]):
			return false
	return true


## Descuenta el coste exacto. Devuelve false y no modifica nada si no alcanza.
func pagar(coste: Dictionary) -> bool:
	if not puede_pagar(coste):
		return false
	for recurso in coste.keys():
		_cantidades[str(recurso)] = cantidad(str(recurso)) - int(coste[recurso])
	cambiado.emit(self)
	return true


func vaciar() -> void:
	_cantidades.clear()
	cambiado.emit(self)


func a_dicc() -> Dictionary:
	var out := {}
	for k in _cantidades.keys():
		if int(_cantidades[k]) > 0:
			out[str(k)] = int(_cantidades[k])
	return out


func cargar(datos: Dictionary) -> void:
	_cantidades.clear()
	for k in datos.keys():
		if (datos[k] is int or datos[k] is float) and int(datos[k]) > 0:
			_cantidades[str(k)] = int(datos[k])
	cambiado.emit(self)
