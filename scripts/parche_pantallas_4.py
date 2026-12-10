#!/usr/bin/env python3
"""Cuarta tanda: el fondo del kit también en ranuras, confirmación, opciones, créditos y carga."""
import pathlib

p = pathlib.Path('/home/z/my-project/unbound-studio/runtime/runtime/ub_shell.gd')
s = p.read_text()
# Cada ancla es la línea que crea la pantalla y el comienzo de la siguiente.
anclas = [
    '\tvar p := UbUI.pantalla(_nombre_del_juego(), "", _acento)\n\t_etiqueta_de_carga = ',
    '\tvar p := UbUI.pantalla(_t("eleccion_ranura"), _nombre_del_juego(), _acento)\n\tvar ranuras: Array = ',
    '\tvar p := UbUI.pantalla(_t("confirmar"), "", _acento)\n\tvar texto := UbUI.etiqueta(_t("sobrescribir_ranura")',
    '\tvar p := UbUI.pantalla(_t("opciones"), "", _acento)\n\tvar caja := VBoxContainer.new()\n\tcaja.add_theme_constant_override("separation", 8)\n',
    '\tvar p := UbUI.pantalla(_t("creditos"), _nombre_del_juego(), _acento)\n\tvar texto := RichTextLabel.new()\n',
]
for a in anclas:
    lineas = a.split('\n')
    nueva = lineas[0] + '\n\t_portada(p.raiz)\n' + '\n'.join(lineas[1:])
    if nueva in s:
        continue  # ya aplicado
    assert s.count(a) == 1, (lineas[0], s.count(a))
    s = s.replace(a, nueva)
p.write_text(s)
print('ok', s.count('\t_portada(p.raiz)'), 'pantallas con fondo del kit o portada')
