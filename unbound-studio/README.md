# Unbound Studio

Estudio de juegos por prompt para Android con Godot integrado. Este repositorio contiene
la **versión 0.2 del runtime** (el motor que monta y ejecuta los juegos a partir de un
documento de diseño) verificada con Godot 4.8 real. La app Android y el agente Kotlin
están especificados pero **todavía no implementados** (ver «Estado»).

Especificación de referencia: *Unbound Studio: especificación técnica v0.2* (diciembre de 2026).

## Estado

| Parte de la especificación | Estado | Dónde |
| --- | --- | --- |
| Runtime Godot, módulos de supervivencia (sec. 7.1) | hecho y verificado | `runtime/modules/` |
| Estructura obligatoria del juego (sec. 11) | hecho y verificado | `runtime/runtime/ub_shell.gd` |
| Herramientas del agente `template_apply`, `world_*`, `entity_*`, `data_*`, `script_*`, `game_*` (sec. 8.2) | hecho y verificado | `runtime/runtime/ub_tools.gd` |
| Análisis de scripts con lista de APIs permitidas (sec. 7.3) | hecho y verificado | `runtime/runtime/ub_script_guard.gd` |
| Puente con la app (peticiones/respuestas por archivos) | hecho y verificado | `runtime/runtime/ub_bridge.gd` |
| Verificación automática antes de entregar (sec. 8.3) | hecha y verificada | `runtime/runtime/ub_verifier.gd` |
| Juego de ejemplo «Selva Salvaje» | hecho | `ejemplos/selva-salvaje/` |
| Gestor de assets de la app, agente Kotlin, exportador ZIP (sec. 8, 9, 14) | **no implementado** | — |
| App Android: Compose, servicio en primer plano, Keystore (sec. 5, 15, 16) | **no implementada** | — |
| Kit de sonido propio (pasos, golpes, música) | **no generado** | `runtime/assets/audio/` está vacío |

## Verificación (evidencia en `docs/evidencias/`)

Todas las cifras siguientes salen de ejecuciones reales con Godot 4.8.stable.

* **Suite automática del runtime: 180 de 180 comprobaciones correctas, 2 247 ms**
  (`informe_pruebas_runtime.json`). Cubre documento de diseño, inventario, salud, análisis
  de scripts, assets, ciclo de día y calidad adaptable, mundo, recolección, construcción con
  coste exacto (`muro_madera = 5 madera + 2 piedra`), depredador que detecta, acecha y ataca,
  guardado en 3 ranuras, herramientas del agente, scripts del agente, puente por archivos y
  los menús obligatorios.
* **Verificación de la sección 8.3 desde el punto de entrada real: 10 de 10, 1 754 ms**
  (`verificacion_8_3_ejemplo.json`), sin errores del motor.
* **Capturas con renderizador real** (Compatibility / GLES3 sobre Mesa llvmpipe, 915×412
  horizontal y 412×915 vertical): 20 imágenes en `capturas_horizontal/` y `capturas_vertical/`
  con arranque, menú, opciones, créditos, partida, construcción, recolección, depredador,
  noche y pausa. El texto de los menús se comprobó con OCR y las imágenes con estadísticas
  de brillo y color; **no se han revisado a simple vista**, así que la valoración estética
  queda pendiente de una persona.

### Reproducir

```bash
# suite completa (importa el proyecto y ejecuta las pruebas sin ventana)
bash herramientas/pruebas_runtime.sh informe.json registro.log

# verificación 8.3 sobre un juego
godot --headless --path runtime --fixed-fps 60 -- --ub-pruebas ejemplos/selva-salvaje

# capturas con renderizador real (necesita Xvfb y Mesa)
bash herramientas/capturas_runtime.sh ejemplos/selva-salvaje /tmp/capturas horizontal
```

Los scripts esperan Godot en `/home/z/my-project/.toolchain/godot/godot`; cambia la ruta
`GODOT` si el tuyo está en otro sitio.

## Estructura

```
runtime/                 proyecto Godot del runtime
  game/                  punto de entrada, partida montada y capturas
  runtime/               autoloads: ajustes, assets, entorno, audio, calidad, guardado,
                         herramientas del agente, puente, menús, verificador, API Ub
  modules/               terreno, jugador, recolección, inventario, construcción, animales,
                         ciclo de día, salud e interfaz
  assets/                kit CC0: texturas PBR, HDRI y modelos glTF con su licencia en catalog.json
  tests/                 suite de 180 comprobaciones
ejemplos/selva-salvaje/  juego de ejemplo (diseno.json, logo y un script del agente)
docs/evidencias/         resultados de las ejecuciones y capturas
herramientas/            scripts de prueba y captura
```

## Cómo se relaciona la especificación con el código

| Especificación | Código |
| --- | --- |
| Recetas con coste y descuento exacto | `modules/inventory/ub_inventory.gd`, `modules/building/ub_builder.gd` |
| Depredador: patrullar, detectar, acechar, atacar, huir | `modules/animals/ub_animal.gd` |
| Ciclo de día y noche; de noche la misma luz hace de luna | `modules/daynight/ub_day_cycle.gd`, `runtime/ub_env.gd` |
| Calidad adaptable en 5 niveles | `runtime/ub_quality.gd` |
| Guardado automático y al salir, 3 ranuras por juego | `runtime/ub_save.gd` |
| Lista de APIs permitidas antes de compilar un script | `runtime/ub_script_guard.gd` |
| Música de tensión cuando un depredador acecha | `runtime/ub_audio.gd`, `game/ub_game_root.gd` |
| Menús con el estilo de la ficha y créditos con las licencias | `runtime/ub_shell.gd`, `runtime/ub_i18n.gd` |

## Decisiones tomadas sin consultar

* El cuerpo de los animales se genera en el runtime (volúmenes redondeados con pelaje
  procedural) porque el kit no incluye modelos animados de fauna.
* Los menús sin portada usan como fondo la textura del suelo del bioma del kit.
* El análisis de scripts es una mitigación, no un sandbox: reduce lo que un script puede
  tocar, pero no aísla la ejecución dentro del proceso de Godot.

## Pendiente

1. Contratos como archivos: esquema JSON del documento de diseño (sec. 12), registro de
   herramientas (sec. 8.2) y reglas `AGENTS.md` (sec. 8.5).
2. Kit de sonido propio (pasos, golpes, construcción, música de calma y de tensión).
3. Módulo Kotlin: modelo del diseño, gestor de assets (Poly Haven y ambientCG, caché,
   licencias), agente con bucle de herramientas compatible con la API de OpenAI, fases,
   puntos de control y diario.
4. Exportador ZIP con `project.godot`, `CREDITOS.md`, `LEEME.md` y `AGENTS.md` (sec. 14).
5. App Android completa (sec. 5, 15 y 16) y su compilación.

## Licencias

El runtime se publica bajo licencia MIT. Godot Engine es software libre bajo licencia MIT
(https://godotengine.org). Los assets del kit son CC0 y se listan, con su origen y autor,
en `runtime/assets/catalog.json`.
