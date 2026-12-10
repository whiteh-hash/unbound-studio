package com.unboundstudio.app

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Card
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.unboundstudio.app.datos.DesignRepository
import com.unboundstudio.app.datos.Diseno
import com.unboundstudio.app.puente.EstadoPuente
import com.unboundstudio.app.puente.RuntimeBridge

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent { AppUnbound() }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AppUnbound() {
    val contexto = LocalContext.current
    val disenos = remember { DesignRepository(contexto.assets).cargarTodos() }
    val puente = remember { RuntimeBridge.estadoActual() }

    MaterialTheme {
        Scaffold(topBar = { TopAppBar(title = { Text("Unbound Studio") }) }) { padding ->
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(padding)
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Text(
                    "Runtime v0.2 · Godot 4.8 · ensambla juegos desde diseno.json",
                    style = MaterialTheme.typography.bodyMedium
                )
                Text(
                    "Puente Godot (godot-lib.aar): " + textoPuente(puente),
                    style = MaterialTheme.typography.bodyMedium
                )
                Text(
                    "Diseños incluidos: " + disenos.size,
                    style = MaterialTheme.typography.titleMedium
                )
                LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    items(disenos) { par -> TarjetaDiseno(par) }
                }
            }
        }
    }
}

private fun textoPuente(estado: EstadoPuente): String = when (estado) {
    EstadoPuente.DISPONIBLE -> "disponible"
    EstadoPuente.NO_INSTALADO -> "no instalado (fase 2: godot-lib.aar)"
    EstadoPuente.ERROR -> "error de detección"
}

@Composable
private fun TarjetaDiseno(par: DesignRepository.ParDiseno) {
    val d: Diseno = par.diseno
    Card(modifier = Modifier.fillMaxWidth()) {
        Column(
            modifier = Modifier.padding(12.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            Text(d.ficha.nombre, style = MaterialTheme.typography.titleMedium)
            Text(
                "Género: " + d.ficha.genero + " · Cámara: " + d.ficha.camara + " · Bioma: " + d.bioma,
                style = MaterialTheme.typography.bodySmall
            )
            Text(
                "Mundo: " + d.tamanoMundo + "x" + d.tamanoMundo +
                    " · Animales: " + d.animales.size +
                    " · Assets: " + d.assets.size +
                    " · Recetas: " + d.recetas.size,
                style = MaterialTheme.typography.bodySmall
            )
            val objetivo = d.objetivo
            if (objetivo != null) {
                Text("Objetivo: " + objetivo.descripcion, style = MaterialTheme.typography.bodySmall)
            }
        }
    }
}
