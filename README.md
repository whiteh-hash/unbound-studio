# Unbound Studio

Runtime Godot 4.8 que monta juegos completos desde un documento de diseño (`diseno.json`) en tiempo de ejecución, sin editor. Incluye módulos de terreno con LOD, jugador con recolección/construcción/inventario, animales, ciclo día-noche, UI, guardado de 3 ranuras, calidad adaptable y puente de control por archivos JSON para la app acompañante.

## Estado (v0.2)

| Verificación | Resultado |
| --- | --- |
| Suite de pruebas del runtime (`res://tests/pruebas.tscn`) | 180/180 en 2 247 ms |
| Verificación de arranque en frío sección 8.3 | 10/10, código de salida 0 |
| Kit de assets CC0 (Poly Haven) | 12 assets, 22,9 MB, con autor y licencia en `catalog.json` |
| Capturas con el renderizador real | horizontal + vertical (20 PNG, regenerables en CI) |

## Estructura

- `unbound-studio/runtime/` — proyecto Godot completo (autoloads `Ub*`, módulos, tests).
- `unbound-studio/ejemplos/selva-salvaje/` — juego de ejemplo (documento de diseño + script del agente).
- `unbound-studio/docs/` — README por sección de la especificación, decisiones y evidencias.
- `scripts/` — montaje del toolchain, pruebas, capturas y descarga del kit.

## Los binarios pesados no están en el repo (se regeneran)

El kit de assets (texturas, HDRIs, modelos, ~31 MB) y las capturas se reconstruyen de forma reproducible:

```bash
python3 scripts/fetch_polyhaven_kit.py --outdir unbound-studio/runtime/assets
bash scripts/pruebas_runtime.sh          # suite 180 pruebas
bash scripts/capturas_runtime.sh         # capturas con renderizador real (requiere Xvfb)
```

Todo activo descargado es CC0 y se registra con autor, licencia y URL en `unbound-studio/runtime/assets/catalog.json`.

## CI (GitHub Actions)

- **CI Runtime Godot** — descarga Godot 4.8-stable, instala el kit CC0, importa el proyecto y ejecuta la suite de 180 pruebas; publica las evidencias como artefacto.
- **Importar snapshot** — reconstruye el árbol fuente desde `backup/chunk_*.b64`.
- **App Android** — compilará el APK cuando exista el módulo `unbound-studio/android` (hito siguiente).

## Pendiente conocido

- Revisión visual exigida: estructura humana del personaje y densidad/escala de detalle del mundo.
- Módulo Android (Compose + puente) y su compilación.
- Kit de audio propio CC0 (`runtime/assets/audio/` está vacío).

## App Android (Kotlin + Jetpack Compose)

La carpeta [unbound-studio/android/](unbound-studio/android/) contiene la aplicación Android nativa (Kotlin 2.0 + Compose Material 3): un shell que lee los mismos `diseno.json` que ensambla el runtime (incluye el ejemplo Selva Salvaje como asset), muestra su ficha, animales, recetas y objetivo, y detecta el puente con el runtime Godot (`godot-lib.aar`). El workflow `build-android.yml` compila el APK debug en CI y lo publica como artefacto. Detalles de las dos fases en [unbound-studio/android/README.md](unbound-studio/android/README.md).
