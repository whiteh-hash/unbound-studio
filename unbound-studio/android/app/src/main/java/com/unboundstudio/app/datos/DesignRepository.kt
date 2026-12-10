package com.unboundstudio.app.datos

import android.content.res.AssetManager

/** Lee los diseno.json incluidos como assets de la app (ejemplos/*/diseno.json). */
class DesignRepository(private val assets: AssetManager) {

    data class ParDiseno(val carpeta: String, val diseno: Diseno)

    fun cargarTodos(): List<ParDiseno> {
        val out = mutableListOf<ParDiseno>()
        val carpetas = assets.list("ejemplos") ?: emptyArray()
        for (carpeta in carpetas) {
            val texto = try {
                assets.open("ejemplos/$carpeta/diseno.json").bufferedReader().use { it.readText() }
            } catch (_: Exception) {
                continue
            }
            val diseno = Diseno.desdeJson(texto)
            if (diseno != null) out += ParDiseno(carpeta, diseno)
        }
        return out.sortedBy { it.carpeta }
    }
}
