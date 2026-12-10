# App Android de Unbound Studio (Kotlin + Jetpack Compose)

Aplicación Android nativa que acompaña al runtime Godot del proyecto.

## Fase 1 (actual): shell compilable sin dependencias externas

- **Kotlin + Jetpack Compose** (Material 3): pantalla principal con la lista de
  diseños incluidos, su ficha (género, cámara, bioma), animales, assets, recetas
  y objetivo.
- **Parser de `diseno.json`** (`datos/Diseno.kt`) con `org.json`: el mismo
  formato que ensambla el runtime Godot en tiempo de ejecución. El ejemplo
  `selva-salvaje` va incluido como asset de la app.
- **Puente Godot** (`puente/RuntimeBridge.kt`): detecta por reflexión si la
  librería `godot-lib.aar` está presente y reporta el estado en la UI.

Compila con: `gradle -p unbound-studio/android assembleDebug --no-daemon`
(JDK 17, Gradle 8.14+). El workflow `build-android.yml` lo hace en CI y publica
el APK como artefacto.

## Fase 2: runtime Godot embebido

Descargar `godot-lib.4.8.stable.android_release.aar` de la release oficial de
Godot, copiarlo a `app/libs/` y añadir `implementation(files("libs/godot-lib.aar"))`.
El puente pasará a `DISPONIBLE` y el shell podrá lanzar el runtime dentro de la
app; `build.gradle.kts` ya no requiere cambios.
