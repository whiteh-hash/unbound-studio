extends Node
## Entorno común (Autoload UbEnv): cielo HDRI, luz direccional con sombras, tonemapping,
## exposición y niebla compartidos por todos los juegos (sección 7.1, coherencia visual).
##
## Todos los juegos usan el mismo tratamiento de color y la misma luz, de modo que los
## assets de distintas fuentes se ven como parte de un mismo mundo. El cielo sale del kit
## (Poly Haven); si no hay HDRI disponible se usa un cielo procedural, más barato.

signal entorno_listo

## Ajustes de color y atmósfera por bioma.
const PERFILES := {
	"selva": {"niebla": Color(0.5, 0.64, 0.5), "densidad": 0.0085, "ambiente": Color(0.46, 0.55, 0.45),
		"saturacion": 1.08, "exposicion": 0.95, "arriba": Color(0.33, 0.5, 0.74), "horizonte": Color(0.72, 0.78, 0.7)},
	"bosque": {"niebla": Color(0.62, 0.7, 0.62), "densidad": 0.0065, "ambiente": Color(0.5, 0.56, 0.5),
		"saturacion": 1.04, "exposicion": 1.0, "arriba": Color(0.38, 0.55, 0.8), "horizonte": Color(0.78, 0.82, 0.8)},
	"pradera": {"niebla": Color(0.74, 0.8, 0.74), "densidad": 0.0045, "ambiente": Color(0.56, 0.58, 0.52),
		"saturacion": 1.02, "exposicion": 1.05, "arriba": Color(0.36, 0.56, 0.86), "horizonte": Color(0.84, 0.88, 0.86)},
	"desierto": {"niebla": Color(0.88, 0.76, 0.58), "densidad": 0.004, "ambiente": Color(0.66, 0.56, 0.44),
		"saturacion": 1.05, "exposicion": 1.1, "arriba": Color(0.4, 0.6, 0.88), "horizonte": Color(0.92, 0.8, 0.64)},
	"montana": {"niebla": Color(0.7, 0.76, 0.84), "densidad": 0.0055, "ambiente": Color(0.54, 0.58, 0.64),
		"saturacion": 1.0, "exposicion": 1.0, "arriba": Color(0.3, 0.46, 0.78), "horizonte": Color(0.8, 0.84, 0.9)},
	"tundra": {"niebla": Color(0.78, 0.84, 0.9), "densidad": 0.006, "ambiente": Color(0.58, 0.62, 0.68),
		"saturacion": 0.96, "exposicion": 1.0, "arriba": Color(0.4, 0.52, 0.76), "horizonte": Color(0.84, 0.86, 0.9)},
}

## Distancia de las sombras por nivel de calidad.
const DISTANCIA_SOMBRA := [40.0, 50.0, 70.0, 90.0, 110.0]

var mundo: WorldEnvironment
var sol: DirectionalLight3D
var entorno: Environment
var bioma := "selva"
var perfil: Dictionary = PERFILES["selva"]
var nivel := 2


func _ready() -> void:
	UbQuality.cambio_nivel.connect(func(n: int) -> void:
		aplicar_nivel(n))


## Crea (o reemplaza) el entorno para un bioma. id_cielo es el HDRI del catálogo.
func crear(bioma_nuevo: String, id_cielo: String = "") -> void:
	bioma = bioma_nuevo if PERFILES.has(bioma_nuevo) else "selva"
	perfil = PERFILES[bioma]
	if mundo == null:
		mundo = WorldEnvironment.new()
		mundo.name = "Entorno"
		add_child(mundo)
		sol = DirectionalLight3D.new()
		sol.name = "Sol"
		sol.rotation_degrees = Vector3(-48.0, -35.0, 0.0)
		add_child(sol)
	entorno = Environment.new()
	var hdri := UbAssets.cielo(id_cielo)
	var cielo := Sky.new()
	if hdri != null:
		var panoramico := PanoramaSkyMaterial.new()
		panoramico.panorama = hdri
		cielo.sky_material = panoramico
	else:
		# Respaldo barato: mismo horizonte que el perfil, sin gastar textura.
		var procedural := ProceduralSkyMaterial.new()
		procedural.sky_top_color = perfil["arriba"]
		procedural.sky_horizon_color = perfil["horizonte"]
		procedural.ground_horizon_color = perfil["horizonte"]
		procedural.ground_bottom_color = perfil["horizonte"].darkened(0.35)
		cielo.sky_material = procedural
	entorno.background_mode = Environment.BG_SKY
	entorno.sky = cielo
	entorno.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	entorno.ambient_light_color = perfil["ambiente"]
	entorno.ambient_light_energy = 1.0
	# Mismo tonemapping y exposición para todo: los materiales de fuentes distintas coinciden.
	entorno.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	entorno.tonemap_exposure = float(perfil["exposicion"])
	entorno.fog_enabled = true
	entorno.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	entorno.fog_light_color = perfil["niebla"]
	entorno.fog_light_energy = 1.0
	entorno.fog_density = float(perfil["densidad"])
	entorno.fog_sky_affect = 0.2
	entorno.glow_enabled = false
	entorno.ssao_enabled = false
	entorno.adjustment_enabled = true
	entorno.adjustment_saturation = float(perfil["saturacion"])
	mundo.environment = entorno
	sol.light_energy = 1.25
	sol.light_color = Color(1.0, 0.97, 0.9)
	aplicar_nivel(nivel)


## Aplica el nivel de calidad adaptable (sombras y alcance).
func aplicar_nivel(nuevo_nivel: int) -> void:
	nivel = clampi(nuevo_nivel, 0, DISTANCIA_SOMBRA.size() - 1)
	var ajustes: Dictionary = UbQuality.NIVELES[nivel]
	if sol != null:
		sol.shadow_enabled = bool(ajustes["sombras"])
		sol.directional_shadow_max_distance = DISTANCIA_SOMBRA[nivel]
		sol.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if nivel >= 3 else DirectionalLight3D.SHADOW_ORTHOGONAL
		sol.directional_shadow_blend_splits = nivel >= 3
	if entorno != null:
		entorno.fog_density = float(perfil["densidad"]) * float(ajustes["niebla"])


## Ajusta el sol y la atmósfera según la altura del sol (1 mediodía, -1 medianoche).
## Lo llama UbDayCycle; aquí solo hay color y energía, no reglas de juego.
func fijar_sol(altura: float) -> void:
	if sol == null:
		return
	altura = clampf(altura, -1.0, 1.0)
	var dia := smoothstep(-0.12, 0.22, altura)
	var crepusculo := exp(-pow((altura - 0.08) / 0.16, 2.0))
	# De noche la misma luz hace de luna: luz fría y tenue que viene de arriba (la posición
	# la pone UbDayCycle), para que el jugador vea el terreno y a los animales. Una noche
	# totalmente negra no se puede jugar en un teléfono de gama baja.
	sol.light_energy = lerpf(0.2, 1.25, dia)
	sol.light_color = Color(1.0, 0.97, 0.9).lerp(Color(1.0, 0.58, 0.32), crepusculo * 0.85)
	sol.light_color = sol.light_color.lerp(Color(0.62, 0.72, 1.0), (1.0 - dia) * 0.9)
	sol.light_indirect_energy = lerpf(0.35, 1.0, dia)
	if entorno != null:
		entorno.ambient_light_energy = lerpf(0.34, 1.0, dia)
		entorno.ambient_light_color = perfil["ambiente"].lerp(Color(0.3, 0.38, 0.6), 1.0 - dia)
		entorno.background_energy_multiplier = lerpf(0.06, 1.0, dia)
		entorno.fog_light_color = perfil["niebla"].lerp(Color(0.08, 0.1, 0.17), 1.0 - dia)
