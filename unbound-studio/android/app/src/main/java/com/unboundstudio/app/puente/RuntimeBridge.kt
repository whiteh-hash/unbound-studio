package com.unboundstudio.app.puente

/** Estado del puente con el runtime Godot (godot-lib.aar). */
enum class EstadoPuente { NO_INSTALADO, DISPONIBLE, ERROR }

/**
 * Fase 1 del módulo Android: el shell Compose compila sin la librería de Godot.
 * Cuando se suelte godot-lib.aar en app/libs/ y se añada la dependencia, la
 * detección por reflexión pasará a DISPONIBLE y el shell lanzará el runtime
 * embebido sin cambiar la UI.
 */
object RuntimeBridge {
    fun estadoActual(): EstadoPuente = try {
        Class.forName("org.godotengine.godot.Godot")
        EstadoPuente.DISPONIBLE
    } catch (_: ClassNotFoundException) {
        EstadoPuente.NO_INSTALADO
    } catch (_: Throwable) {
        EstadoPuente.ERROR
    }
}
