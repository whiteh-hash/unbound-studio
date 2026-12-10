package com.unboundstudio.app.datos

import org.json.JSONObject

/** Ficha del juego (bloque "ficha" del diseno.json). */
data class Ficha(
    val nombre: String,
    val orientacion: String,
    val genero: String,
    val camara: String,
    val colorMenu: String
)

/** Animal del ecosistema (bloque "animales"). */
data class Animal(val especie: String, val comportamiento: String, val cantidad: Int)

/** Asset declarado (bloque "assets"). */
data class AssetDiseno(val id: String, val tipo: String)

/** Objetivo de juego (bloque "objetivo"). */
data class Objetivo(
    val tipo: String,
    val descripcion: String,
    val receta: String?,
    val cantidad: Int
)

/** Modelo de un documento de diseño (diseno.json) que el runtime ensambla en vivo. */
data class Diseno(
    val version: Int,
    val ficha: Ficha,
    val bioma: String,
    val tamanoMundo: Int,
    val recursos: List<String>,
    val recetas: Map<String, Map<String, Int>>,
    val saludJugador: Int,
    val animales: List<Animal>,
    val objetivo: Objetivo?,
    val assets: List<AssetDiseno>,
    val scripts: Int
) {
    companion object {
        /** Parsea un diseno.json; devuelve null si el documento es inválido. */
        fun desdeJson(texto: String): Diseno? = try {
            val r = JSONObject(texto)
            val ficha = r.optJSONObject("ficha") ?: JSONObject()
            val mundo = r.optJSONObject("mundo") ?: JSONObject()
            val jugador = r.optJSONObject("jugador") ?: JSONObject()
            val obj = r.optJSONObject("objetivo")

            val animales = mutableListOf<Animal>()
            r.optJSONArray("animales")?.let { arr ->
                for (i in 0 until arr.length()) {
                    val a = arr.getJSONObject(i)
                    animales += Animal(
                        especie = a.optString("especie", "?"),
                        comportamiento = a.optString("comportamiento", "?"),
                        cantidad = a.optInt("cantidad", 0)
                    )
                }
            }

            val assets = mutableListOf<AssetDiseno>()
            r.optJSONArray("assets")?.let { arr ->
                for (i in 0 until arr.length()) {
                    val a = arr.getJSONObject(i)
                    assets += AssetDiseno(
                        id = a.optString("id", "?"),
                        tipo = a.optString("tipo", "?")
                    )
                }
            }

            val recetas = mutableMapOf<String, Map<String, Int>>()
            r.optJSONObject("recetas")?.let { oRecetas ->
                for (clave in oRecetas.keys()) {
                    val ingredientes = oRecetas.getJSONObject(clave)
                    val mapa = mutableMapOf<String, Int>()
                    for (k in ingredientes.keys()) {
                        mapa[k] = ingredientes.optInt(k, 0)
                    }
                    recetas[clave] = mapa
                }
            }

            val recursos = mutableListOf<String>()
            r.optJSONArray("recursos")?.let { arr ->
                for (i in 0 until arr.length()) recursos += arr.optString(i)
            }

            Diseno(
                version = r.optInt("version", 1),
                ficha = Ficha(
                    nombre = ficha.optString("nombre", "Sin nombre"),
                    orientacion = ficha.optString("orientacion", "horizontal"),
                    genero = ficha.optString("genero", "?"),
                    camara = ficha.optString("camara", "?"),
                    colorMenu = ficha.optJSONObject("menu")?.optString("color") ?: "#888888"
                ),
                bioma = mundo.optString("bioma", "?"),
                tamanoMundo = mundo.optInt("tamano", 0),
                recursos = recursos,
                recetas = recetas,
                saludJugador = jugador.optInt("salud", 100),
                animales = animales,
                objetivo = obj?.let {
                    Objetivo(
                        tipo = it.optString("tipo", "?"),
                        descripcion = it.optString("descripcion", ""),
                        receta = if (it.has("receta")) it.getString("receta") else null,
                        cantidad = it.optInt("cantidad", 0)
                    )
                },
                assets = assets,
                scripts = r.optJSONArray("scripts")?.length() ?: 0
            )
        } catch (_: Exception) {
            null
        }
    }
}
