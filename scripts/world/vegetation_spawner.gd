extends Node3D

const BURNING_TREE_SCRIPT := preload("res://scripts/world/burning_tree.gd")
const FIRE_GRID_VIEW_SCRIPT: Script = preload("res://scripts/sim/fire_grid_view.gd")
const CONFIGURACION_GRILLA: Resource = preload("res://resources/sim/configuracion_aguarague.tres")
const PALETA := preload("res://scripts/world/paleta.gd")
const FOREST_MESHES := preload("res://scripts/world/procedural_forest_meshes.gd")
const POISSON_SAMPLER: Script = preload("res://scripts/world/poisson_disk_sampler.gd")
const DIRECCIONES_DRENAJE := [
	Vector2.RIGHT,
	Vector2.LEFT,
	Vector2.UP,
	Vector2.DOWN,
]
const PESOS_CHACO := [0.34, 0.24, 0.03, 0.24, 0.02, 0.13]
const PESOS_MIXTO := [0.20, 0.15, 0.19, 0.14, 0.14, 0.18]
const PESOS_ALTURA := [0.04, 0.04, 0.42, 0.10, 0.35, 0.05]
const RUTA_SENDEROS := [
	Vector2(230.0, -235.0),
	Vector2(320.0, -80.0),
	Vector2(300.0, 60.0),
	Vector2(170.0, 90.0),
	Vector2(20.0, 65.0),
	Vector2(-120.0, 40.0),
]

@export_group("Bosque")
@export_range(4, 40, 1) var separacion_arboles: int = 12
@export_range(0.0, 1.0, 0.01) var densidad_bosque: float = 0.88
@export_range(1, 60, 1) var cantidad_arboles_en_llamas: int = 30
@export var semilla_mapa: int = 12345
@export_enum("Baja:0", "Media:1", "Alta:2") var calidad_vegetacion: int = 1
@export var configuracion_grilla_incendio: Resource = CONFIGURACION_GRILLA
@export_range(1.0, 4.0, 0.1) var escala_humo_incendio: float = 1.0
@export_group("Muestreo Poisson-disk")
@export_range(6.0, 24.0, 0.5) var distancia_poisson_minima: float = 6.0
@export_range(12.0, 48.0, 0.5) var distancia_poisson_maxima: float = 18.0
@export_range(8, 48, 1) var intentos_poisson_por_punto: int = 24
@export_group("Ecología Serranía")
@export_range(60.0, 220.0, 1.0) var altura_maxima_ecologica: float = 140.0
@export_range(0.0, 1.0, 0.01) var altura_limite_chaco: float = 0.30
@export_range(0.1, 1.0, 0.01) var altura_limite_mixto: float = 0.68
@export_range(15.0, 100.0, 1.0) var radio_muestreo_quebrada: float = 42.0
@export_range(0.0, 3.0, 0.05) var influencia_relieve: float = 1.7
@export_range(0.0, 1.0, 0.01) var intensidad_rodales: float = 0.9
@export_range(0.0005, 0.02, 0.0001) var frecuencia_rodales: float = 0.0025
@export_range(0.0, 0.8, 0.01) var aumento_densidad_cerca_agua: float = 0.35
@export_range(20.0, 160.0, 1.0) var radio_influencia_agua: float = 110.0
@export_range(10.0, 50.0, 1.0) var pendiente_maxima_arboles: float = 35.0
@export_range(0.0, 0.3, 0.01) var variacion_escala_arbol: float = 0.12
@export_range(0.0, 0.2, 0.01) var inclinacion_aleatoria_maxima: float = 0.07
@export_group("Claros y servicios")
@export_range(10.0, 120.0, 1.0) var radio_claro_isla_agua: float = 72.0
@export_range(10.0, 100.0, 1.0) var radio_claro_helipad: float = 52.0
@export_range(0.0, 200.0, 1.0) var radio_claro_incendio: float = 88.0
@export_range(5.0, 60.0, 1.0) var radio_claro_ruta_dron: float = 24.0
@export_range(5.0, 30.0, 1.0) var ancho_claro_caminos: float = 10.0
@export_range(10.0, 80.0, 1.0) var radio_claro_vivienda: float = 46.0

const FIRE_CENTER := Vector2(55.0, -120.0)
const FIRE_RADIUS := 65.0
const REFILL_CENTER := Vector2(-178.0, 40.0)
const HELIPAD_CENTER := Vector2(-120.0, 40.0)
const LIMITE_BOSQUE_MIN_X: float = -540.0
const LIMITE_BOSQUE_MAX_X: float = 520.0
const LIMITE_BOSQUE_MIN_Z: float = -540.0
const LIMITE_BOSQUE_MAX_Z: float = 540.0
const PUEBLO_FONDO_CENTER: Vector2 = Vector2(-610.0, 300.0)

var rng := RandomNumberGenerator.new()
var detalle_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var pastizal_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var forest_noise := FastNoiseLite.new()
var foliage_shader: Shader
var hud: Node
var terrain_generator: Node
var green_tree_transforms: Array[Transform3D] = []
var pine_tree_transforms: Array[Transform3D] = []
var slender_pine_transforms: Array[Transform3D] = []
var autumn_tree_transforms: Array[Transform3D] = []
var grass_transforms: Array[Transform3D] = []
var grass_light_transforms: Array[Transform3D] = []
var grass_dark_transforms: Array[Transform3D] = []
var flower_transforms: Array[Transform3D] = []
var mushroom_stem_transforms: Array[Transform3D] = []
var mushroom_cap_transforms: Array[Transform3D] = []
var orange_mushroom_cap_transforms: Array[Transform3D] = []
var crystal_transforms: Array[Transform3D] = []
var small_rock_transforms: Array[Transform3D] = []
var shrub_transforms: Array[Transform3D] = []
var tree_positions: Array[Vector2] = []
var arboles_en_llamas: Array[Node3D] = []
var _multimeshes_vegetacion: Array[MultiMeshInstance3D] = []
var _materiales_vegetacion: Array[ShaderMaterial] = []

func _ready() -> void:
	if not _preparar_configuracion_lanzamiento():
		return
	GraphicsSettings.calidad_cambiada.connect(_aplicar_perfil_calidad)
	FireGridServer.viento_cambiado.connect(_al_cambiar_viento)
	_aplicar_perfil_calidad(GraphicsSettings.calidad_actual)
	FirePool.precalentar()
	rng.seed = semilla_mapa
	detalle_rng.seed = semilla_mapa ^ 22991
	pastizal_rng.seed = semilla_mapa ^ 61357
	forest_noise.seed = semilla_mapa
	forest_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	forest_noise.frequency = frecuencia_rodales
	forest_noise.fractal_octaves = 3
	hud = get_tree().root.find_child("TacticalHUD", true, false)
	terrain_generator = get_tree().root.find_child("MountainTerrain", true, false)
	_generar_bosque_y_detalles()
	_generar_cobertura_suelo()
	_crear_multimeshes()
	_generar_arboles_en_llamas()
	_crear_escenografia()
	_iniciar_simulacion_grilla()

func _preparar_configuracion_lanzamiento() -> bool:
	var opciones_lanzamiento: Node = get_node_or_null("/root/MissionLaunchOptions")
	if (
		not is_instance_valid(opciones_lanzamiento)
		or not opciones_lanzamiento.has_method("apply_to_configuration")
		or not is_instance_valid(configuracion_grilla_incendio)
	):
		push_error("VegetationSpawner no puede preparar la configuración de misión.")
		return false
	var configuracion_efectiva: Variant = opciones_lanzamiento.call(
		"apply_to_configuration",
		configuracion_grilla_incendio
	)
	if (
		not is_instance_valid(configuracion_efectiva)
		or not configuracion_efectiva is ConfiguracionGrillaIncendio
	):
		push_error("VegetationSpawner recibió una configuración de misión inválida.")
		return false
	configuracion_grilla_incendio = configuracion_efectiva as Resource
	return true

func _exit_tree() -> void:
	if GraphicsSettings.calidad_cambiada.is_connected(_aplicar_perfil_calidad):
		GraphicsSettings.calidad_cambiada.disconnect(_aplicar_perfil_calidad)
	if FireGridServer.viento_cambiado.is_connected(_al_cambiar_viento):
		FireGridServer.viento_cambiado.disconnect(_al_cambiar_viento)
	FireGridServer.detener()
	_multimeshes_vegetacion.clear()
	_materiales_vegetacion.clear()
	arboles_en_llamas.clear()
	hud = null
	terrain_generator = null

func _al_cambiar_viento(direccion: Vector2, velocidad: float) -> void:
	var direccion_normalizada := direccion.normalized() if direccion.length_squared() > 0.0 else Vector2.RIGHT
	var intensidad := clampf(velocidad / 8.3, 0.0, 2.0)
	for material in _materiales_vegetacion:
		if not is_instance_valid(material):
			continue
		material.set_shader_parameter("wind_direction", direccion_normalizada)
		material.set_shader_parameter("wind_strength", intensidad)

func _aplicar_perfil_calidad(calidad: int) -> void:
	calidad_vegetacion = calidad
	var distancia := _distancia_maxima_vegetacion()
	for instancia in _multimeshes_vegetacion:
		if not is_instance_valid(instancia) or instancia.is_queued_for_deletion():
			continue
		instancia.visibility_range_end = distancia
		instancia.visibility_range_end_margin = distancia * 0.1

func _generar_bosque_y_detalles() -> void:
	var distancia_minima := maxf(distancia_poisson_minima, 1.0)
	var distancia_maxima := maxf(distancia_poisson_maxima, distancia_minima)
	var sampler: RefCounted = POISSON_SAMPLER.new()
	var muestras: Array = sampler.call(
		"generar_muestras",
		Rect2(
			Vector2(LIMITE_BOSQUE_MIN_X, LIMITE_BOSQUE_MIN_Z),
			Vector2(
				LIMITE_BOSQUE_MAX_X - LIMITE_BOSQUE_MIN_X,
				LIMITE_BOSQUE_MAX_Z - LIMITE_BOSQUE_MIN_Z
			)
		),
		distancia_minima,
		distancia_maxima,
		intentos_poisson_por_punto,
		Callable(self, "_datos_muestra_bosque"),
		rng
	)
	if muestras.is_empty():
		push_warning("No se encontró una ubicación válida para iniciar el muestreo del bosque.")
		return

	for muestra_variant in muestras:
		if not muestra_variant is Dictionary:
			push_error("El muestreador del bosque devolvió una muestra inválida.")
			return
		var muestra: Dictionary = muestra_variant
		var punto: Vector2 = muestra["posicion"]
		var datos: Dictionary = muestra["datos"]
		var altura := float(datos["altura"])
		var ruido := float(datos["ruido"])
		_agregar_arbol_multimesh(punto.x, punto.y, altura, ruido)
		var probabilidad_detalle := clampf(0.62 + ruido * 0.12, 0.4, 0.78)
		if rng.randf() < probabilidad_detalle:
			var detalle := punto + Vector2(
				rng.randf_range(-5.0, 5.0),
				rng.randf_range(-5.0, 5.0)
			)
			if not _zona_protegida(detalle):
				_agregar_detalle_suelo(detalle.x, detalle.y)

func _generar_cobertura_suelo() -> void:
	var rng_cobertura: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_cobertura.seed = semilla_mapa ^ 89431
	var separacion: float = 32.0
	var limite_min_x: float = LIMITE_BOSQUE_MIN_X
	var limite_max_x: float = LIMITE_BOSQUE_MAX_X
	var limite_min_z: float = LIMITE_BOSQUE_MIN_Z
	var limite_max_z: float = LIMITE_BOSQUE_MAX_Z
	if is_instance_valid(terrain_generator):
		for propiedad: Dictionary in terrain_generator.get_property_list():
			if str(propiedad.get("name", "")) != "terrain_size":
				continue
			var tamano_terreno: Variant = terrain_generator.get("terrain_size")
			if tamano_terreno is Vector2:
				limite_min_x = -tamano_terreno.x * 0.5 + 16.0
				limite_max_x = tamano_terreno.x * 0.5 - 16.0
				limite_min_z = -tamano_terreno.y * 0.5 + 16.0
				limite_max_z = tamano_terreno.y * 0.5 - 16.0
			break
	var filas: int = ceili(
		(limite_max_z - limite_min_z) / separacion
	)
	var columnas: int = ceili(
		(limite_max_x - limite_min_x) / separacion
	)
	for fila: int in range(filas + 1):
		var pz: float = limite_min_z + float(fila) * separacion
		pz += rng_cobertura.randf_range(-5.0, 5.0)
		for columna: int in range(columnas + 1):
			var px: float = limite_min_x + float(columna) * separacion
			px += rng_cobertura.randf_range(-5.0, 5.0)
			var punto: Vector2 = Vector2(px, pz)
			if _zona_protegida(punto):
				continue
			var altura_suelo: float = get_exact_ground_y(px, pz)
			if _angulo_pendiente(px, pz) > 58.0:
				continue
			var intensidad: float = forest_noise.get_noise_2d(px, pz)
			if intensidad < -0.72:
				continue
			var cantidad_briznas: int = rng_cobertura.randi_range(5, 9)
			for _brizna: int in range(cantidad_briznas):
				var gx: float = px + rng_cobertura.randf_range(-6.0, 6.0)
				var gz: float = pz + rng_cobertura.randf_range(-6.0, 6.0)
				if _zona_protegida(Vector2(gx, gz)):
					continue
				var altura_pasto: float = rng_cobertura.randf_range(0.85, 1.6)
				var ancho_pasto: float = rng_cobertura.randf_range(0.08, 0.15)
				var inclinacion: Vector3 = Vector3(
					rng_cobertura.randf_range(-0.2, 0.2),
					rng_cobertura.randf_range(0.0, TAU),
					rng_cobertura.randf_range(-0.2, 0.2)
				)
				var transform_pasto: Transform3D = Transform3D(
					Basis.from_euler(inclinacion).scaled(
						Vector3(ancho_pasto, altura_pasto, ancho_pasto)
					),
					Vector3(
						gx,
						get_exact_ground_y(gx, gz) + altura_pasto * 0.5,
						gz
					)
				)
				match rng_cobertura.randi_range(0, 2):
					0:
						grass_transforms.append(transform_pasto)
					1:
						grass_light_transforms.append(transform_pasto)
					_:
						grass_dark_transforms.append(transform_pasto)
			if rng_cobertura.randf() < 0.22:
				var roca: Vector3 = Vector3(
					rng_cobertura.randf_range(0.28, 0.72),
					rng_cobertura.randf_range(0.24, 0.55),
					rng_cobertura.randf_range(0.3, 0.8)
				)
				small_rock_transforms.append(_instance_transform(
					Vector3(px, altura_suelo + roca.y * 0.58, pz),
					roca,
					rng_cobertura.randf_range(0.0, TAU)
				))

func _agregar_arbol_multimesh(px: float, pz: float, ground_y: float, ruido_rodal: float) -> void:
	var escala_rodal := 1.0 + ruido_rodal * variacion_escala_arbol
	var tree_scale := rng.randf_range(1.8, 2.8) * escala_rodal
	var yaw := rng.randf_range(0.0, TAU)
	var kind := _seleccionar_kind_por_altura(ground_y, ruido_rodal)
	var size_factor := 1.0 if kind == 0 or kind == 2 or kind == 3 else 0.82
	var rise_x := (get_exact_ground_y(px + 1.0, pz) - get_exact_ground_y(px - 1.0, pz)) * 0.5
	var rise_z := (get_exact_ground_y(px, pz + 1.0) - get_exact_ground_y(px, pz - 1.0)) * 0.5
	var variacion_inclinacion_x := rng.randf_range(
		-inclinacion_aleatoria_maxima,
		inclinacion_aleatoria_maxima
	)
	var variacion_inclinacion_z := rng.randf_range(
		-inclinacion_aleatoria_maxima,
		inclinacion_aleatoria_maxima
	)
	var tilt_x := clampf(
		atan(rise_z) * 0.22 + variacion_inclinacion_x,
		-0.25,
		0.25
	)
	var tilt_z := clampf(
		-atan(rise_x) * 0.22 + variacion_inclinacion_z,
		-0.25,
		0.25
	)
	var tree_rotation := Basis.from_euler(Vector3(tilt_x, yaw, tilt_z))
	var transform: Transform3D = Transform3D(
		tree_rotation.scaled(Vector3.ONE * tree_scale * size_factor),
		Vector3(px, ground_y, pz)
	)
	match kind:
		2:
			pine_tree_transforms.append(transform)
		3:
			autumn_tree_transforms.append(transform)
		4:
			slender_pine_transforms.append(transform)
		_:
			green_tree_transforms.append(transform)
	tree_positions.append(Vector2(px, pz))
	if tree_scale * size_factor > 2.4:
		_add_tree_collision(px, pz, ground_y, tree_scale * size_factor)

func _agregar_detalle_suelo(px: float, pz: float) -> void:
	var ground_y := get_exact_ground_y(px, pz)
	if pastizal_rng.randf() < 0.9:
		for _blade_index: int in range(pastizal_rng.randi_range(7, 11)):
			var gx: float = px + pastizal_rng.randf_range(-2.2, 2.2)
			var gz: float = pz + pastizal_rng.randf_range(-2.2, 2.2)
			var grass_height: float = pastizal_rng.randf_range(0.9, 1.7)
			var grass_width: float = pastizal_rng.randf_range(0.08, 0.16)
			var lean: Vector3 = Vector3(
				pastizal_rng.randf_range(-0.2, 0.2),
				pastizal_rng.randf_range(0.0, TAU),
				pastizal_rng.randf_range(-0.2, 0.2)
			)
			var grass_transform: Transform3D = Transform3D(
				Basis.from_euler(lean).scaled(Vector3(grass_width, grass_height, grass_width)),
				Vector3(gx, get_exact_ground_y(gx, gz) + grass_height * 0.5, gz)
			)
			match pastizal_rng.randi_range(0, 2):
				0:
					grass_transforms.append(grass_transform)
				1:
					grass_light_transforms.append(grass_transform)
				_:
					grass_dark_transforms.append(grass_transform)
	if rng.randf() < 0.10:
		var flower_size := rng.randf_range(0.12, 0.22)
		flower_transforms.append(_instance_transform(
			Vector3(px, ground_y + flower_size, pz), Vector3.ONE * flower_size,
			rng.randf_range(0.0, TAU)
		))
	if rng.randf() < 0.035:
		var mushroom_size := rng.randf_range(0.55, 1.0)
		mushroom_stem_transforms.append(_instance_transform(
			Vector3(px, ground_y + 0.25 * mushroom_size, pz),
			Vector3(0.12, 0.5 * mushroom_size, 0.12), rng.randf_range(0.0, TAU)
		))
		var cap_transform := _instance_transform(
			Vector3(px, ground_y + 0.42 * mushroom_size, pz),
			Vector3(0.38, 0.18, 0.38) * mushroom_size, rng.randf_range(0.0, TAU)
		)
		if rng.randf() < 0.5:
			mushroom_cap_transforms.append(cap_transform)
		else:
			orange_mushroom_cap_transforms.append(cap_transform)
	if rng.randf() < 0.018:
		var crystal_height := rng.randf_range(0.7, 1.4)
		crystal_transforms.append(_instance_transform(
			Vector3(px, ground_y + crystal_height * 0.5, pz),
			Vector3(0.34, crystal_height, 0.34), rng.randf_range(0.0, TAU)
		))
	if rng.randf() < 0.08:
		var rock_scale := Vector3(rng.randf_range(0.5, 1.0), rng.randf_range(0.4, 0.7), rng.randf_range(0.5, 1.0))
		small_rock_transforms.append(_instance_transform(
			Vector3(px, ground_y + rock_scale.y * 0.58, pz),
			rock_scale,
			rng.randf_range(0.0, TAU)
		))
	if detalle_rng.randf() < 0.24:
		for _arbusto_index: int in range(detalle_rng.randi_range(3, 5)):
			var arbusto_x: float = px + detalle_rng.randf_range(-3.2, 3.2)
			var arbusto_z: float = pz + detalle_rng.randf_range(-3.2, 3.2)
			if _zona_protegida(Vector2(arbusto_x, arbusto_z)):
				continue
			var escala_arbusto: float = detalle_rng.randf_range(0.55, 0.9)
			shrub_transforms.append(_instance_transform(
				Vector3(arbusto_x, get_exact_ground_y(arbusto_x, arbusto_z), arbusto_z),
				Vector3.ONE * escala_arbusto,
				detalle_rng.randf_range(0.0, TAU)
			))

func _crear_multimeshes() -> void:
	var variant_rng := RandomNumberGenerator.new()
	variant_rng.seed = semilla_mapa ^ 76157
	var green_meshes: Array[Mesh] = []
	var autumn_meshes: Array[Mesh] = []
	var pine_meshes: Array[Mesh] = []
	var slender_pine_meshes: Array[Mesh] = []
	var shrub_meshes: Array[Mesh] = []
	var green_colors: Array[Color] = [
		PALETA.COPA_VERDE,
		PALETA.COPA_VERDE_CLARA,
		PALETA.COPA_VERDE_OSCURA,
		PALETA.PINO_CLARO,
	]
	var pine_colors: Array[Color] = [
		PALETA.PINO_OSCURO,
		PALETA.PINO,
		Color("#3b625e"),
		Color("#4d7157"),
	]
	var autumn_colors: Array[Color] = [
		PALETA.OTONO,
		Color("#b86145"),
		Color("#d18a4d"),
		Color("#a94e3d"),
	]
	for variant in range(4):
		green_meshes.append(FOREST_MESHES.crear_arbol_hoja_ancha(
			variant_rng.randi(), variant_rng.randf_range(3.2, 4.0), green_colors[variant]
		))
		autumn_meshes.append(FOREST_MESHES.crear_arbol_hoja_ancha(
			variant_rng.randi(), variant_rng.randf_range(3.2, 4.0), autumn_colors[variant]
		))
		pine_meshes.append(FOREST_MESHES.crear_pino(
			variant_rng.randi(), variant_rng.randf_range(3.2, 4.0), false, pine_colors[variant]
		))
		slender_pine_meshes.append(FOREST_MESHES.crear_pino(
			variant_rng.randi(), variant_rng.randf_range(3.2, 4.0), true, pine_colors[(variant + 1) % pine_colors.size()]
		))
	for variant in range(3):
		var color_arbusto: Color = [
			PALETA.COPA_VERDE_OSCURA,
			PALETA.COPA_VERDE,
			PALETA.COPA_VERDE_CLARA,
		][variant]
		shrub_meshes.append(FOREST_MESHES.crear_arbusto(
			variant_rng.randi(), variant_rng.randf_range(1.0, 1.5), color_arbusto
		))
	var vertex_color_material := FOREST_MESHES.material_vertex_color()
	_add_multimesh_variants("ArbolesFrondosos", green_meshes, vertex_color_material, green_tree_transforms, true)
	_add_multimesh_variants("Pinos", pine_meshes, vertex_color_material, pine_tree_transforms, true)
	_add_multimesh_variants("PinosEstilizados", slender_pine_meshes, vertex_color_material, slender_pine_transforms, true)
	_add_multimesh_variants("ArbolesOtonales", autumn_meshes, vertex_color_material, autumn_tree_transforms, true)
	_add_multimesh_variants("ArbustosDeSotobosque", shrub_meshes, vertex_color_material, shrub_transforms, true)
	var grass_mesh := FOREST_MESHES.crear_pasto()
	_add_multimesh("Pasto", grass_mesh, _material_vegetacion(PALETA.PASTO), grass_transforms, true)
	_add_multimesh("PastoClaro", grass_mesh, _material_vegetacion(PALETA.PASTO_CLARO), grass_light_transforms, true)
	_add_multimesh("PastoOscuro", grass_mesh, _material_vegetacion(PALETA.PASTO_OSCURO), grass_dark_transforms, true)
	_add_multimesh("Flores", _sphere_mesh(6, 4), _material(PALETA.FLOR), flower_transforms, true)
	_add_multimesh("TallosHongos", _cylinder_mesh(0.5, 1.0, 7), _material(PALETA.HORIZONTE), mushroom_stem_transforms, true)
	_add_multimesh("HongosRojosYNaranjas", _sphere_mesh(6, 4), _material(PALETA.HONGO_ROJO), mushroom_cap_transforms, true)
	_add_multimesh("HongosNaranjas", _sphere_mesh(6, 4), _material(PALETA.HONGO_NARANJA), orange_mushroom_cap_transforms, true)
	_add_multimesh("CristalesAzules", _cone_mesh(0.55, 1.0, 6), _material(PALETA.CRISTAL), crystal_transforms)
	_add_multimesh("RocasPequenas", FOREST_MESHES.crear_roca(semilla_mapa + 991, Vector3.ONE), FOREST_MESHES.material_vertex_color(), small_rock_transforms)

func _generar_arboles_en_llamas() -> void:
	var configuracion_tipada := configuracion_grilla_incendio as ConfiguracionGrillaIncendio
	if not is_instance_valid(configuracion_tipada):
		push_error("VegetationSpawner requiere una configuración de fuego válida.")
		return
	var centros: Array[Vector3] = (
		configuracion_tipada.obtener_centros_foco_iniciales()
	)
	if (
		centros.size() == 1
		and Vector2(centros[0].x, centros[0].z) == FIRE_CENTER
		and is_zero_approx(centros[0].y)
	):
		_generar_arboles_en_llamas_parque()
		return
	_generar_arboles_en_llamas_por_centros(centros)

func _generar_arboles_en_llamas_parque() -> void:
	var clusters: Array[Vector2] = []
	var attempts := 0
	while clusters.size() < cantidad_arboles_en_llamas and attempts < cantidad_arboles_en_llamas * 50:
		attempts += 1
		var anchor_angle := rng.randf_range(0.0, TAU)
		var anchor_distance := rng.randf_range(16.0, FIRE_RADIUS - 16.0)
		var anchor := FIRE_CENTER + Vector2(cos(anchor_angle), sin(anchor_angle)) * anchor_distance
		var cluster_size := mini(rng.randi_range(3, 6), cantidad_arboles_en_llamas - clusters.size())
		var candidates: Array[Vector2] = []
		for _tree_index in range(cluster_size):
			var angle := rng.randf_range(0.0, TAU)
			var radius := rng.randf_range(3.5, 9.0)
			var point := anchor + Vector2(cos(angle), sin(angle)) * radius
			if point.distance_to(FIRE_CENTER) > FIRE_RADIUS - 3.0:
				continue
			var separated := true
			for existing in clusters + candidates:
				if point.distance_to(existing) < 7.0:
					separated = false
					break
			if separated:
				candidates.append(point)
		clusters.append_array(candidates)
		if candidates.is_empty() and attempts % 5 == 0:
			var fallback_angle := rng.randf_range(0.0, TAU)
			var fallback_radius := rng.randf_range(12.0, FIRE_RADIUS - 6.0)
			clusters.append(FIRE_CENTER + Vector2(cos(fallback_angle), sin(fallback_angle)) * fallback_radius)
	for index in range(clusters.size()):
		var point := clusters[index]
		var tree := Node3D.new()
		tree.name = "ArbolSecoEnLlamas_%02d" % (index + 1)
		tree.set_script(BURNING_TREE_SCRIPT)
		tree.call("configurar", hud, rng.randi_range(0, 3), rng.randi())
		tree.call("configurar_escala_humo_visual", escala_humo_incendio)
		tree.position = Vector3(point.x, get_exact_ground_y(point.x, point.y), point.y)
		tree.rotation.y = rng.randf_range(0.0, TAU)
		tree.scale = Vector3.ONE * rng.randf_range(1.25, 1.75)
		add_child(tree)
		tree_positions.append(point)
		arboles_en_llamas.append(tree)

func _generar_arboles_en_llamas_por_centros(
	centros: Array[Vector3]
) -> void:
	if centros.is_empty():
		push_error("El mapa requiere al menos un centro de fuego inicial.")
		return
	var cantidad_base: int = cantidad_arboles_en_llamas / centros.size()
	var sobrantes: int = cantidad_arboles_en_llamas % centros.size()
	var indice_arbol: int = 0
	for indice_centro in range(centros.size()):
		var centro: Vector3 = centros[indice_centro]
		var punto_central := Vector2(centro.x, centro.z)
		var cantidad_centro: int = cantidad_base + (1 if indice_centro < sobrantes else 0)
		var puntos: Array[Vector2] = [punto_central]
		var intentos: int = 0
		while (
			puntos.size() < cantidad_centro
			and intentos < cantidad_centro * 100
		):
			intentos += 1
			var angulo := rng.randf_range(0.0, TAU)
			var radio := rng.randf_range(14.0, FIRE_RADIUS - 8.0)
			var punto := punto_central + Vector2(cos(angulo), sin(angulo)) * radio
			var separado := true
			for existente in puntos:
				if punto.distance_to(existente) < 7.0:
					separado = false
					break
			if separado:
				puntos.append(punto)
		if puntos.size() < cantidad_centro:
			push_error(
				"No se pudieron ubicar todos los focos de fuego en el centro %d."
				% indice_centro
			)
			return
		for indice_punto in range(puntos.size()):
			var punto: Vector2 = puntos[indice_punto]
			var arbol := Node3D.new()
			arbol.name = "ArbolSimuladoEnLlamas_%02d" % (indice_arbol + 1)
			arbol.set_script(BURNING_TREE_SCRIPT)
			arbol.call("configurar", hud, rng.randi_range(0, 3), rng.randi())
			arbol.call("configurar_escala_humo_visual", escala_humo_incendio)
			var altura := get_exact_ground_y(punto.x, punto.y)
			if indice_punto == 0:
				altura += centro.y
			arbol.position = Vector3(punto.x, altura, punto.y)
			arbol.rotation.y = rng.randf_range(0.0, TAU)
			arbol.scale = Vector3.ONE * rng.randf_range(1.25, 1.75)
			add_child(arbol)
			if indice_punto == 0 and centro.y > 0.0:
				arbol.visible = false
			tree_positions.append(punto)
			arboles_en_llamas.append(arbol)
			indice_arbol += 1

func _iniciar_simulacion_grilla() -> void:
	if DisplayServer.get_name() != "headless":
		var vista := Node.new()
		vista.name = "FireGridView"
		vista.set_script(FIRE_GRID_VIEW_SCRIPT)
		vista.call("configurar", arboles_en_llamas)
		add_child(vista)
	FireGridServer.configurar_escenario(
		self,
		configuracion_grilla_incendio,
		arboles_en_llamas,
		semilla_mapa
	)

func _crear_escenografia() -> void:
	_crear_casa(Vector3(230.0, get_exact_ground_y(230.0, -235.0), -235.0))
	_crear_pozo(Vector3(244.0, get_exact_ground_y(244.0, -224.0), -224.0))
	_crear_puente(Vector3(185.0, get_exact_ground_y(185.0, 245.0), 245.0))
	_crear_ruinas(Vector3(275.0, get_exact_ground_y(275.0, 175.0), 175.0))
	_crear_farol_y_letrero(Vector3(252.0, get_exact_ground_y(252.0, -218.0), -218.0))
	_crear_troncos_y_tocones()
	_crear_grandes_rocas()
	_crear_rocas_ladera()
	_crear_decoracion_rio()
	_crear_camino(Vector2(230.0, -235.0), Vector2(320.0, -80.0))
	_crear_sendero_tierra([
		Vector2(230.0, -235.0),
		Vector2(320.0, -80.0),
		Vector2(300.0, 60.0),
		Vector2(170.0, 90.0),
		Vector2(20.0, 65.0),
		HELIPAD_CENTER,
	])
	_crear_poblado_distante()

func _crear_poblado_distante() -> void:
	var poblado: Node3D = Node3D.new()
	poblado.name = "PobladoDistante"
	add_child(poblado)
	var rng_poblado: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_poblado.seed = semilla_mapa ^ 37841
	var material_muros: StandardMaterial3D = _material(Color(0.38, 0.34, 0.27, 1.0))
	var material_techos: StandardMaterial3D = _material(Color(0.28, 0.20, 0.14, 1.0))
	var material_ventanas: StandardMaterial3D = _material(Color(1.0, 0.72, 0.35, 1.0), 0.1)
	material_ventanas.emission_enabled = true
	material_ventanas.emission = Color(1.0, 0.55, 0.18, 1.0)
	material_ventanas.emission_energy_multiplier = 1.6
	for indice: int in range(12):
		var columna: int = indice % 4
		var fila: int = floori(float(indice) / 4.0)
		var planta: Vector2 = PUEBLO_FONDO_CENTER + Vector2(
			(float(columna) - 1.5) * 18.0 + rng_poblado.randf_range(-4.0, 4.0),
			(float(fila) - 1.0) * 19.0 + rng_poblado.randf_range(-4.0, 4.0)
		)
		var ancho: float = rng_poblado.randf_range(7.0, 10.0)
		var alto: float = rng_poblado.randf_range(3.2, 5.0)
		var fondo: float = rng_poblado.randf_range(6.0, 8.0)
		var altura_suelo: float = get_exact_ground_y(planta.x, planta.y)
		var casa: MeshInstance3D = MeshInstance3D.new()
		casa.name = "CasaFondo_%02d" % (indice + 1)
		var cuerpo: BoxMesh = BoxMesh.new()
		cuerpo.size = Vector3(ancho, alto, fondo)
		casa.mesh = cuerpo
		casa.material_override = material_muros
		casa.position = Vector3(planta.x, altura_suelo + alto * 0.5, planta.y)
		poblado.add_child(casa)
		var techo: MeshInstance3D = MeshInstance3D.new()
		techo.name = "TechoFondo_%02d" % (indice + 1)
		var techo_mesh: BoxMesh = BoxMesh.new()
		techo_mesh.size = Vector3(ancho + 1.0, 0.45, fondo + 1.0)
		techo.mesh = techo_mesh
		techo.material_override = material_techos
		techo.position = Vector3(planta.x, altura_suelo + alto + 0.2, planta.y)
		poblado.add_child(techo)
		var ventana: MeshInstance3D = MeshInstance3D.new()
		ventana.name = "VentanaFondo_%02d" % (indice + 1)
		var ventana_mesh: BoxMesh = BoxMesh.new()
		ventana_mesh.size = Vector3(1.0, 0.75, 0.12)
		ventana.mesh = ventana_mesh
		ventana.material_override = material_ventanas
		ventana.position = Vector3(
			planta.x,
			altura_suelo + alto * 0.58,
			planta.y - fondo * 0.51
		)
		poblado.add_child(ventana)

func _crear_casa(at: Vector3) -> void:
	var house := StaticBody3D.new()
	house.name = "CasaDeCampo"
	house.position = at
	add_child(house)
	_add_solid_box(house, "Muros", Vector3(12.0, 6.0, 9.0), Vector3(0.0, 3.0, 0.0), _material(Color("#9c8060")), true)
	var roof_material := _material(Color("#925447"))
	_add_box_visual(house, "TechoRojoIzquierdo", Vector3(8.0, 0.65, 11.0), Vector3(-2.2, 7.0, 0.0), roof_material, Vector3(0.0, 0.0, deg_to_rad(18.0)))
	_add_box_visual(house, "TechoRojoDerecho", Vector3(8.0, 0.65, 11.0), Vector3(2.2, 7.0, 0.0), roof_material, Vector3(0.0, 0.0, deg_to_rad(-18.0)))
	_add_cylinder_visual(house, "Chimenea", 0.55, 3.5, Vector3(4.0, 8.0, -2.0), _material(Color("#665448")))
	_add_box_visual(house, "Puerta", Vector3(1.6, 3.2, 0.16), Vector3(0.0, 1.6, -4.58), _material(Color("#684b35")))
	for side in [-1.0, 1.0]:
		for front in [-1.0, 1.0]:
			_add_box_visual(house, "TravesanoDeMadera", Vector3(0.28, 6.2, 0.28), Vector3(side * 5.78, 3.0, front * 4.38), _material(Color("#705339")))
	_add_box_visual(house, "VigaFrontal", Vector3(11.8, 0.28, 0.28), Vector3(0.0, 5.75, -4.45), _material(Color("#705339")))
	for window_x in [-3.6, 3.6]:
		_add_box_visual(house, "Ventana", Vector3(1.8, 1.5, 0.15), Vector3(window_x, 3.6, -4.62), _material(Color("#839da0")))
		for shutter_side in [-1.0, 1.0]:
			_add_box_visual(house, "Postigo", Vector3(0.36, 1.7, 0.2), Vector3(window_x + shutter_side * 1.05, 3.6, -4.64), _material(Color("#76583b")))
	_crear_cerca(house, Vector3(0.0, 0.0, 0.0))

func _crear_pozo(at: Vector3) -> void:
	var well := Node3D.new()
	well.name = "PozoDePiedra"
	well.position = at
	add_child(well)
	var stone := _material(PALETA.ROCA_CALIDA)
	var wood := _material(Color("#715338"))
	for index in range(8):
		var angle := TAU * float(index) / 8.0
		_add_cylinder_visual(
			well,
			"PiedraDelBrocal",
			0.33,
			0.8,
			Vector3(cos(angle) * 0.86, 0.4, sin(angle) * 0.86),
			stone
		)
	_add_cylinder_visual(well, "AguaDelPozo", 0.62, 0.12, Vector3(0.0, 0.52, 0.0), _material(Color("#526e70")))
	for side in [-1.0, 1.0]:
		_add_cylinder_visual(well, "PosteDelPozo", 0.12, 3.2, Vector3(side * 1.12, 1.6, 0.0), wood)
	_add_cylinder_visual(well, "EjeDelPozo", 0.1, 2.4, Vector3(0.0, 2.8, 0.0), wood, Vector3(0.0, 0.0, PI * 0.5))
	_add_box_visual(well, "TechoDelPozoIzquierdo", Vector3(1.7, 0.18, 2.8), Vector3(-0.45, 3.45, 0.0), wood, Vector3(0.0, 0.0, deg_to_rad(20.0)))
	_add_box_visual(well, "TechoDelPozoDerecho", Vector3(1.7, 0.18, 2.8), Vector3(0.45, 3.45, 0.0), wood, Vector3(0.0, 0.0, deg_to_rad(-20.0)))
	_add_cylinder_visual(well, "CuerdaYManivela", 0.045, 1.6, Vector3(0.0, 1.7, -0.12), wood)

func _crear_cerca(parent: Node3D, _origin: Vector3) -> void:
	var wood := _material(Color8(138, 98, 61))
	for side in [-1.0, 1.0]:
		for index in range(9):
			var x := -10.0 + float(index) * 2.5
			_add_cylinder_visual(parent, "PosteCerca", 0.12, 1.5, Vector3(x, 0.75, side * 8.5), wood)
		_add_box_visual(parent, "BarandaCerca", Vector3(20.0, 0.18, 0.18), Vector3(0.0, 0.75, side * 8.5), wood)
		_add_box_visual(parent, "BarandaCerca", Vector3(20.0, 0.18, 0.18), Vector3(0.0, 1.25, side * 8.5), wood)
	for side in [-1.0, 1.0]:
		for index in range(7):
			var z := -7.0 + float(index) * 2.3
			_add_cylinder_visual(parent, "PosteCerca", 0.12, 1.5, Vector3(side * 10.0, 0.75, z), wood)
		_add_box_visual(parent, "BarandaCerca", Vector3(0.18, 0.18, 16.0), Vector3(side * 10.0, 0.75, 0.0), wood)

func _crear_puente(at: Vector3) -> void:
	var bridge := StaticBody3D.new()
	bridge.name = "PuenteMadera"
	bridge.position = at
	add_child(bridge)
	var wood := _material(Color8(143, 101, 63))
	for index in range(10):
		var z := -5.0 + float(index)
		_add_solid_box(bridge, "Tablon", Vector3(5.5, 0.22, 0.9), Vector3(0.0, 1.2, z), wood, true)
	for side in [-1.0, 1.0]:
		_add_cylinder_visual(bridge, "CablePuente", 0.08, 11.0, Vector3(side * 2.45, 2.4, 0.0), wood, Vector3(PI * 0.5, 0.0, 0.0))
		for z in range(-5, 6, 2):
			_add_cylinder_visual(bridge, "PostePuente", 0.1, 1.3, Vector3(side * 2.4, 1.9, float(z)), wood)

func _crear_ruinas(at: Vector3) -> void:
	var ruins := StaticBody3D.new()
	ruins.name = "ArcoDePiedraEnRuinas"
	ruins.position = at
	add_child(ruins)
	var stone := _material(Color8(157, 151, 129))
	_add_solid_box(ruins, "PilarIzquierdo", Vector3(1.8, 5.5, 1.8), Vector3(-3.2, 2.75, 0.0), stone, true)
	_add_solid_box(ruins, "PilarDerecho", Vector3(1.8, 4.4, 1.8), Vector3(3.2, 2.2, 0.0), stone, true)
	_add_solid_box(ruins, "DintelRoto", Vector3(8.0, 1.4, 2.0), Vector3(0.0, 5.4, 0.0), stone, true, Vector3(0.0, 0.0, deg_to_rad(-8.0)))

func _crear_farol_y_letrero(at: Vector3) -> void:
	var props := Node3D.new()
	props.name = "FarolYLetrero"
	props.position = at
	add_child(props)
	var wood := _material(Color8(111, 77, 48))
	var metal := _material(Color8(66, 77, 81), 0.35)
	_add_cylinder_visual(props, "PosteFarol", 0.12, 4.2, Vector3(0.0, 2.1, 0.0), metal)
	_add_box_visual(props, "LuzFarol", Vector3(0.7, 0.65, 0.7), Vector3(0.0, 4.25, 0.0), _material(Color8(255, 224, 153), 0.1))
	var lantern_light := OmniLight3D.new()
	lantern_light.name = "LuzCalidaFarol"
	lantern_light.light_color = Color(1.0, 0.72, 0.35, 1.0)
	lantern_light.light_energy = 1.2
	lantern_light.omni_range = 9.0
	lantern_light.position.y = 4.2
	props.add_child(lantern_light)
	_add_cylinder_visual(props, "PosteLetrero", 0.13, 2.4, Vector3(2.4, 1.2, 0.0), wood)
	_add_box_visual(props, "LetreroMadera", Vector3(2.2, 0.9, 0.18), Vector3(2.4, 2.0, -0.05), wood)

func _crear_troncos_y_tocones() -> void:
	var wood := _material(Color8(107, 76, 52))
	for _index in range(12):
		var px := rng.randf_range(-480.0, 480.0)
		var pz := rng.randf_range(-480.0, 480.0)
		if _zona_protegida(Vector2(px, pz)) or Vector2(px, pz).distance_to(FIRE_CENTER) < 92.0:
			continue
		var ground_y := get_exact_ground_y(px, pz)
		var log := _mesh_instance("TroncoCaido", _cylinder_mesh(0.4, 4.0, 7), wood)
		log.position = Vector3(px, ground_y + 0.42, pz)
		log.rotation.z = PI * 0.5
		log.rotation.y = rng.randf_range(0.0, TAU)
		add_child(log)
	for _index in range(16):
		var px := rng.randf_range(-500.0, 500.0)
		var pz := rng.randf_range(-500.0, 500.0)
		if _zona_protegida(Vector2(px, pz)) or Vector2(px, pz).distance_to(FIRE_CENTER) < 92.0:
			continue
		_add_cylinder_visual(self, "Tocon", rng.randf_range(0.28, 0.5), 0.7, Vector3(px, get_exact_ground_y(px, pz) + 0.35, pz), wood)

func _add_tree_collision(px: float, pz: float, ground_y: float, tree_scale: float) -> void:
	var body := StaticBody3D.new()
	body.name = "ColisionArbolGrande"
	body.position = Vector3(px, ground_y, pz)
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4 * tree_scale
	capsule.height = 4.0 * tree_scale
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = 2.0 * tree_scale
	body.add_child(shape)
	add_child(body)

func _crear_grandes_rocas() -> void:
	var rock_material := FOREST_MESHES.material_vertex_color()
	var rock_meshes: Array[Mesh] = []
	var rock_rng := RandomNumberGenerator.new()
	rock_rng.seed = semilla_mapa ^ 38471
	for variant in range(5):
		rock_meshes.append(FOREST_MESHES.crear_roca(rock_rng.randi(), Vector3.ONE))
	for index in range(30):
		var point: Vector2
		if index < 12:
			var angle := rng.randf_range(0.0, TAU)
			var radius := rng.randf_range(88.0, 118.0)
			point = FIRE_CENTER + Vector2(cos(angle), sin(angle)) * radius
		else:
			point = Vector2(rng.randf_range(-500.0, 500.0), rng.randf_range(-500.0, 500.0))
		var px := point.x
		var pz := point.y
		if _zona_protegida(Vector2(px, pz)):
			continue
		if index >= 12 and Vector2(px, pz).distance_to(FIRE_CENTER) < 90.0:
			continue
		var ground_y := get_exact_ground_y(px, pz)
		var scale_x := rng.randf_range(1.3, 3.2)
		var rock_height := scale_x * rng.randf_range(0.55, 0.95)
		var rock_depth := scale_x * 0.85
		var rock := StaticBody3D.new()
		rock.name = "RocaGrande"
		rock.position = Vector3(px, ground_y + rock_height * 0.58, pz)
		rock.rotation.y = rng.randf_range(0.0, TAU)
		add_child(rock)
		var mesh_instance := _mesh_instance("Malla", rock_meshes[index % rock_meshes.size()], rock_material)
		mesh_instance.scale = Vector3(scale_x, rock_height, rock_depth)
		rock.add_child(mesh_instance)
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(scale_x * 1.5, rock_height * 1.5, rock_depth * 1.5)
		collision.shape = shape
		rock.add_child(collision)

func _crear_rocas_ladera() -> void:
	var roca_material: Material = FOREST_MESHES.material_vertex_color()
	var roca_mallas: Array[Mesh] = []
	var roca_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	roca_rng.seed = semilla_mapa ^ 38471
	for variante: int in range(5):
		roca_mallas.append(FOREST_MESHES.crear_roca(roca_rng.randi(), Vector3.ONE))
	var transforms_roca: Array[Transform3D] = []
	var intentos: int = 0
	while transforms_roca.size() < 90 and intentos < 260:
		intentos += 1
		var centro_cresta: float = -360.0 if roca_rng.randf() < 0.5 else 245.0
		var px: float = centro_cresta + roca_rng.randf_range(-100.0, 100.0)
		var pz: float = roca_rng.randf_range(-510.0, 510.0)
		var punto: Vector2 = Vector2(px, pz)
		if _zona_protegida(punto):
			continue
		var altura_suelo: float = get_exact_ground_y(px, pz)
		if altura_suelo < 55.0:
			continue
		var escala_roca: float = roca_rng.randf_range(1.3, 3.6)
		var altura_roca: float = escala_roca * roca_rng.randf_range(0.55, 0.95)
		var profundidad_roca: float = escala_roca * roca_rng.randf_range(0.7, 1.0)
		transforms_roca.append(_instance_transform(
			Vector3(px, altura_suelo + altura_roca * 0.58, pz),
			Vector3(escala_roca, altura_roca, profundidad_roca),
			roca_rng.randf_range(0.0, TAU)
		))
	_add_multimesh_variants(
		"AfloramientosDeMontana",
		roca_mallas,
		roca_material,
		transforms_roca
	)

func _crear_decoracion_rio() -> void:
	if (
		not is_instance_valid(terrain_generator)
		or not terrain_generator.has_method("get_river_center_x")
		or not terrain_generator.has_method("get_river_width")
	):
		return
	var rng_rio: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_rio.seed = semilla_mapa ^ 71893
	var mallas_roca: Array[Mesh] = []
	var mallas_arbusto: Array[Mesh] = []
	for variante: int in range(4):
		mallas_roca.append(FOREST_MESHES.crear_roca(
			rng_rio.randi(),
			Vector3.ONE
		))
		mallas_arbusto.append(FOREST_MESHES.crear_arbusto(
			rng_rio.randi(),
			rng_rio.randf_range(0.9, 1.35),
			[
				PALETA.COPA_VERDE_OSCURA,
				PALETA.COPA_VERDE,
				PALETA.COPA_VERDE_CLARA,
				PALETA.PINO,
			][variante]
		))
	var ancho_rio: float = float(terrain_generator.call("get_river_width"))
	var rocas_ribera: Array[Transform3D] = []
	var piedras_en_cauce: Array[Transform3D] = []
	var arbustos_ribera: Array[Transform3D] = []
	for indice: int in range(76):
		var pz: float = -675.0 + float(indice) * 18.0
		var centro_x: float = float(terrain_generator.call("get_river_center_x", pz))
		for lado: int in [-1, 1]:
			var distancia_ribera: float = ancho_rio * 0.5 + rng_rio.randf_range(1.5, 8.0)
			var px: float = centro_x + float(lado) * distancia_ribera
			var punto_ribera: Vector2 = Vector2(px, pz)
			if not _zona_protegida(punto_ribera):
				var altura_roca: float = rng_rio.randf_range(0.45, 1.15)
				var escala_roca: Vector3 = Vector3(
					rng_rio.randf_range(0.7, 1.8),
					altura_roca,
					rng_rio.randf_range(0.8, 1.9)
				)
				rocas_ribera.append(_instance_transform(
					Vector3(
						px,
						get_exact_ground_y(px, pz) + altura_roca * 0.58,
						pz
					),
					escala_roca,
					rng_rio.randf_range(0.0, TAU)
				))
				if indice % 2 == 0:
					var arbusto_x: float = px + float(lado) * rng_rio.randf_range(3.0, 8.0)
					var arbusto_z: float = pz + rng_rio.randf_range(-4.5, 4.5)
					var escala_arbusto: Vector3 = Vector3(
						rng_rio.randf_range(0.75, 1.35),
						rng_rio.randf_range(0.8, 1.15),
						rng_rio.randf_range(0.75, 1.25)
					)
					arbustos_ribera.append(_instance_transform(
						Vector3(
							arbusto_x,
							get_exact_ground_y(arbusto_x, arbusto_z),
							arbusto_z
						),
						escala_arbusto,
						rng_rio.randf_range(0.0, TAU)
					))
		if indice % 2 == 0:
			for variacion: int in range(3):
				var desvio_x: float = rng_rio.randf_range(
					-ancho_rio * 0.2,
					ancho_rio * 0.2
				)
				var desvio_z: float = rng_rio.randf_range(-6.0, 6.0)
				var piedra_x: float = centro_x + desvio_x
				var piedra_z: float = pz + desvio_z
				var altura_piedra: float = rng_rio.randf_range(0.65, 1.35)
				var escala_piedra: Vector3 = Vector3(
					rng_rio.randf_range(0.65, 1.55),
					altura_piedra,
					rng_rio.randf_range(0.7, 1.65)
				)
				piedras_en_cauce.append(_instance_transform(
					Vector3(
						piedra_x,
						get_exact_ground_y(piedra_x, piedra_z) + altura_piedra * 0.58,
						piedra_z
					),
					escala_piedra,
					rng_rio.randf_range(0.0, TAU)
				))
	_add_multimesh_variants(
		"PiedrasParcialmenteSumergidas",
		mallas_roca,
		FOREST_MESHES.material_vertex_color(),
		piedras_en_cauce
	)
	_add_multimesh_variants(
		"RocasRiberenas",
		mallas_roca,
		FOREST_MESHES.material_vertex_color(),
		rocas_ribera
	)
	_add_multimesh_variants(
		"ArbustosRiberenos",
		mallas_arbusto,
		FOREST_MESHES.material_vertex_color(),
		arbustos_ribera,
		true
	)

func _crear_camino(start: Vector2, finish: Vector2) -> void:
	var transforms: Array[Transform3D] = []
	var stone_material := FOREST_MESHES.material_vertex_color()
	var stone_mesh := FOREST_MESHES.crear_roca(semilla_mapa ^ 8821, Vector3.ONE)
	for index in range(50):
		var t := float(index) / 49.0
		var point := start.lerp(finish, t)
		point.x += sin(t * PI * 3.2) * 7.0 + rng.randf_range(-1.3, 1.3)
		point.y += cos(t * PI * 2.5) * 3.5 + rng.randf_range(-1.2, 1.2)
		var stone_count := rng.randi_range(2, 4)
		for _stone_index in range(stone_count):
			var stone_x := point.x + rng.randf_range(-1.8, 1.8)
			var stone_z := point.y + rng.randf_range(-1.6, 1.6)
			if _zona_protegida(Vector2(stone_x, stone_z)):
				continue
			var stone_size := Vector3(
				rng.randf_range(0.38, 0.72),
				rng.randf_range(0.11, 0.19),
				rng.randf_range(0.32, 0.62)
			)
			var y := get_exact_ground_y(stone_x, stone_z)
			transforms.append(_instance_transform(
				Vector3(stone_x, y + stone_size.y * 0.58, stone_z),
				stone_size, rng.randf_range(0.0, TAU)
			))
	_add_multimesh("SenderoPiedrasIrregulares", stone_mesh, stone_material, transforms)

func _crear_sendero_tierra(waypoints: Array[Vector2]) -> void:
	if waypoints.size() < 2:
		return
	var samples: Array[Vector2] = []
	var distance_along := 0.0
	for segment in range(waypoints.size() - 1):
		var start := waypoints[segment]
		var finish := waypoints[segment + 1]
		var steps := maxi(4, ceili(start.distance_to(finish) / 4.0))
		for step in range(steps):
			var t := float(step) / float(steps)
			samples.append(start.lerp(finish, t))
	samples.append(waypoints[waypoints.size() - 1])
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(samples.size() - 1):
		var previous := samples[maxi(index - 1, 0)]
		var next := samples[mini(index + 1, samples.size() - 1)]
		var tangent := (next - previous).normalized()
		var side := Vector2(-tangent.y, tangent.x)
		var center := samples[index] + side * sin(distance_along * 0.018) * 3.2
		var width := 5.2 + sin(distance_along * 0.037) * 0.75
		var left := center + side * width * 0.5
		var right := center - side * width * 0.5
		var following := samples[index + 1] + side * sin((distance_along + 4.0) * 0.018) * 3.2
		var left_next := following + side * width * 0.5
		var right_next := following - side * width * 0.5
		var left_vertex := Vector3(left.x, get_exact_ground_y(left.x, left.y) + 0.07, left.y)
		var right_vertex := Vector3(right.x, get_exact_ground_y(right.x, right.y) + 0.07, right.y)
		var left_next_vertex := Vector3(left_next.x, get_exact_ground_y(left_next.x, left_next.y) + 0.07, left_next.y)
		var right_next_vertex := Vector3(right_next.x, get_exact_ground_y(right_next.x, right_next.y) + 0.07, right_next.y)
		surface.add_vertex(left_vertex)
		surface.add_vertex(left_next_vertex)
		surface.add_vertex(right_vertex)
		surface.add_vertex(right_vertex)
		surface.add_vertex(left_next_vertex)
		surface.add_vertex(right_next_vertex)
		distance_along += samples[index].distance_to(samples[index + 1])
	surface.generate_normals()
	var path := MeshInstance3D.new()
	path.name = "SenderoTierra"
	path.mesh = surface.commit()
	path.material_override = _material(Color("#75684e"))
	add_child(path)

func _zona_protegida(point: Vector2) -> bool:
	return (
		point.distance_to(REFILL_CENTER) < radio_claro_isla_agua
		or point.distance_to(HELIPAD_CENTER) < radio_claro_helipad
		or point.distance_to(FIRE_CENTER) < radio_claro_incendio
		or point.distance_to(PUEBLO_FONDO_CENTER) < 70.0
		or _en_ruta_dron(point)
		or point.distance_to(Vector2(230.0, -235.0)) < radio_claro_vivienda
		or point.distance_to(Vector2(244.0, -224.0)) < 10.0
		or point.distance_to(Vector2(185.0, 245.0)) < 16.0
		or point.distance_to(Vector2(275.0, 175.0)) < 17.0
		or _en_sendero_visual(point)
	)

func _en_sendero_visual(point: Vector2) -> bool:
	for index in range(RUTA_SENDEROS.size() - 1):
		var start: Vector2 = RUTA_SENDEROS[index]
		var segment: Vector2 = RUTA_SENDEROS[index + 1] - start
		var progress := clampf((point - start).dot(segment) / segment.length_squared(), 0.0, 1.0)
		if point.distance_to(start + segment * progress) < ancho_claro_caminos:
			return true
	return false

func _en_ruta_dron(point: Vector2) -> bool:
	var segmento := FIRE_CENTER - HELIPAD_CENTER
	var progreso := clampf(
		(point - HELIPAD_CENTER).dot(segmento) / segmento.length_squared(),
		0.0,
		1.0
	)
	return point.distance_to(HELIPAD_CENTER + segmento * progreso) < radio_claro_ruta_dron

func _datos_muestra_bosque(
	point: Vector2,
	distancia_minima: float,
	distancia_maxima: float
) -> Dictionary:
	if (
		point.x < LIMITE_BOSQUE_MIN_X
		or point.x > LIMITE_BOSQUE_MAX_X
		or point.y < LIMITE_BOSQUE_MIN_Z
		or point.y > LIMITE_BOSQUE_MAX_Z
		or _zona_protegida(point)
	):
		return {}
	var ground_y := get_exact_ground_y(point.x, point.y)
	var pendiente := _angulo_pendiente(point.x, point.y)
	if pendiente > pendiente_maxima_arboles:
		return {}
	var ruido := forest_noise.get_noise_2d(point.x, point.y)
	return {
		"altura": ground_y,
		"pendiente": pendiente,
		"ruido": ruido,
		"radio": _radio_poisson_local(
			point, ground_y, pendiente, ruido, distancia_minima, distancia_maxima
		),
	}

func _radio_poisson_local(
	point: Vector2,
	ground_y: float,
	pendiente: float,
	ruido: float,
	distancia_minima: float,
	distancia_maxima: float
) -> float:
	var altura_normalizada := clampf(
		ground_y / maxf(altura_maxima_ecologica, 1.0),
		0.0,
		1.0
	)
	var factor_altura := lerpf(0.9, 1.2, altura_normalizada)
	var pendiente_normalizada := clampf(
		pendiente / maxf(pendiente_maxima_arboles, 1.0),
		0.0,
		1.0
	)
	var factor_pendiente := 1.0 - 0.75 * pow(pendiente_normalizada, 1.3)
	var factor_rodal := lerpf(
		1.0,
		lerpf(0.4, 1.6, (ruido + 1.0) * 0.5),
		clampf(intensidad_rodales, 0.0, 1.0)
	)
	var factor_densidad := maxf(densidad_bosque, 0.05) / 0.58
	var densidad_local := (
		factor_densidad
		* factor_altura
		* factor_pendiente
		* _factor_quebrada(point, ground_y)
		* _factor_cercania_agua(point)
		* factor_rodal
	)
	var distancia := float(separacion_arboles) / sqrt(maxf(densidad_local, 0.1))
	return clampf(distancia, distancia_minima, distancia_maxima)

func _factor_quebrada(point: Vector2, ground_y: float) -> float:
	var promedio_altura := 0.0
	for direccion in DIRECCIONES_DRENAJE:
		var posicion_muestra: Vector2 = point + direccion * radio_muestreo_quebrada
		promedio_altura += get_exact_ground_y(posicion_muestra.x, posicion_muestra.y)
	promedio_altura /= float(DIRECCIONES_DRENAJE.size())
	var relieve_normalizado := (
		(promedio_altura - ground_y) / maxf(altura_maxima_ecologica, 1.0)
	)
	return clampf(1.0 + relieve_normalizado * influencia_relieve * 4.0, 0.6, 1.4)

func _factor_cercania_agua(point: Vector2) -> float:
	var distancia_agua := point.distance_to(REFILL_CENTER)
	var proximidad := 1.0 - clampf(
		(distancia_agua - radio_claro_isla_agua) / maxf(radio_influencia_agua, 1.0),
		0.0,
		1.0
	)
	return 1.0 + aumento_densidad_cerca_agua * proximidad

func _angulo_pendiente(px: float, pz: float) -> float:
	var rise_x := get_exact_ground_y(px + 1.0, pz) - get_exact_ground_y(px - 1.0, pz)
	var rise_z := get_exact_ground_y(px, pz + 1.0) - get_exact_ground_y(px, pz - 1.0)
	return rad_to_deg(atan(sqrt(rise_x * rise_x + rise_z * rise_z) * 0.5))

func _pendiente_apta(px: float, pz: float) -> bool:
	return _angulo_pendiente(px, pz) <= pendiente_maxima_arboles

func _posicion_arbol_apta(px: float, pz: float) -> bool:
	return _pendiente_apta(px, pz)

func _seleccionar_kind_por_altura(ground_y: float, ruido_rodal: float = 0.0) -> int:
	var altura_normalizada := clampf(
		ground_y / maxf(altura_maxima_ecologica, 1.0),
		0.0,
		1.0
	)
	var limite_chaco := clampf(altura_limite_chaco, 0.0, 1.0)
	var limite_mixto := clampf(maxf(altura_limite_mixto, limite_chaco), 0.1, 1.0)
	if altura_normalizada >= limite_mixto and ruido_rodal > 0.18:
		return 2 if rng.randf() < 0.65 else 4
	var pesos: Array
	if altura_normalizada < limite_chaco:
		pesos = PESOS_CHACO
	elif altura_normalizada < limite_mixto:
		pesos = PESOS_MIXTO
	else:
		pesos = PESOS_ALTURA
	var sorteo := rng.randf()
	var acumulado := 0.0
	for kind in range(pesos.size()):
		acumulado += float(pesos[kind])
		if sorteo <= acumulado:
			return kind
	return 5

func get_exact_ground_y(px: float, pz: float) -> float:
	if is_instance_valid(terrain_generator) and terrain_generator.has_method("get_ground_height_at"):
		return float(terrain_generator.call("get_ground_height_at", px, pz))
	var ridge_profile := clampf(1.0 - absf(px - 70.0) / 220.0, 0.0, 1.0)
	var base_distance := Vector2(px + 120.0, pz - 40.0).length()
	var base_flatten := clampf((base_distance - 28.0) / 22.0, 0.0, 1.0)
	var raw_elevation := pow(ridge_profile, 1.8) * 140.0
	raw_elevation += sin(pz * 0.024) * 18.0 * ridge_profile
	raw_elevation += cos(px * 0.038 + pz * 0.03) * 10.0 * ridge_profile
	return floor(raw_elevation / 3.0) * 3.0 * base_flatten

func _instance_transform(origin: Vector3, scale_value: Vector3, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled(scale_value), origin)

func _add_multimesh(node_name: String, mesh: Mesh, material: Material, transforms: Array[Transform3D], es_vegetacion: bool = false) -> void:
	if transforms.is_empty():
		return
	var cells: Dictionary = {}
	var cell_origins: Dictionary = {}
	for transform in transforms:
		var cell_x := floori(transform.origin.x / 240.0)
		var cell_z := floori(transform.origin.z / 240.0)
		var cell_key := "%d_%d" % [
			cell_x,
			cell_z
		]
		if not cells.has(cell_key):
			var new_cell_transforms: Array[Transform3D] = []
			cells[cell_key] = new_cell_transforms
			cell_origins[cell_key] = Vector3(float(cell_x) * 240.0, 0.0, float(cell_z) * 240.0)
		var cell_origin: Vector3 = cell_origins[cell_key]
		var bucket_transforms: Array[Transform3D] = cells[cell_key]
		var local_transform := transform
		local_transform.origin -= cell_origin
		bucket_transforms.append(local_transform)
	for cell_key in cells:
		var key := str(cell_key)
		var cell_instances: Array[Transform3D] = cells[cell_key]
		var cell_origin: Vector3 = cell_origins[cell_key]
		_add_multimesh_cell(node_name, key, mesh, material, cell_instances, cell_origin, es_vegetacion)

func _add_multimesh_cell(node_name: String, cell_key: String, mesh: Mesh, material: Material, transforms: Array[Transform3D], cell_origin: Vector3, es_vegetacion: bool = false) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for index in range(transforms.size()):
		multi.set_instance_transform(index, transforms[index])
	var instance := MultiMeshInstance3D.new()
	instance.name = "%s_%s" % [node_name, cell_key]
	instance.position = cell_origin
	instance.multimesh = multi
	instance.material_override = material
	instance.visibility_range_end = 820.0
	instance.visibility_range_end_margin = 60.0
	instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if es_vegetacion:
		instance.visibility_range_end = _distancia_maxima_vegetacion()
		instance.visibility_range_end_margin = instance.visibility_range_end * 0.1
	add_child(instance)
	if es_vegetacion:
		_multimeshes_vegetacion.append(instance)

func _distancia_maxima_vegetacion() -> float:
	var perfil := GraphicsSettings.obtener_perfil(calidad_vegetacion)
	return float(perfil["visibility_range_end"])

func _sphere_mesh(segments: int, rings: int) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radial_segments = segments
	mesh.rings = rings
	return mesh

func _cylinder_mesh(radius: float, height: float, segments: int) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	return mesh

func _cone_mesh(bottom_radius: float, height: float, segments: int) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.05
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = segments
	return mesh

func _box_mesh(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh

func _material(color: Color, _metallic: float = 0.0) -> StandardMaterial3D:
	return PALETA.material(color)

func _material_vegetacion(color: Color) -> ShaderMaterial:
	if not foliage_shader:
		foliage_shader = Shader.new()
		foliage_shader.code = """shader_type spatial;
uniform vec4 tint : source_color = vec4(0.4, 0.55, 0.3, 1.0);
uniform vec2 wind_direction = vec2(1.0, 0.0);
uniform float wind_strength = 0.0;
void vertex() {
	float weight = clamp(VERTEX.y + 0.35, 0.0, 1.0);
	float sway = sin(TIME * 1.3 + VERTEX.y * 2.0) * 0.025 * weight * wind_strength;
	float cross_sway = cos(TIME * 1.1 + VERTEX.y * 1.5) * 0.012 * weight * wind_strength;
	VERTEX.x += wind_direction.x * sway + wind_direction.y * cross_sway;
	VERTEX.z += wind_direction.y * sway - wind_direction.x * cross_sway;
}
void fragment() {
	ALBEDO = COLOR.rgb * tint.rgb;
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
}
"""
	var material := ShaderMaterial.new()
	material.shader = foliage_shader
	material.set_shader_parameter("tint", color)
	_materiales_vegetacion.append(material)
	return material

func _add_multimesh_variants(node_name: String, meshes: Array[Mesh], material: Material, transforms: Array[Transform3D], es_vegetacion: bool = false) -> void:
	if meshes.is_empty() or transforms.is_empty():
		return
	for variant in range(meshes.size()):
		var subset: Array[Transform3D] = []
		for index in range(variant, transforms.size(), meshes.size()):
			subset.append(transforms[index])
		_add_multimesh("%s_Variante_%02d" % [node_name, variant + 1], meshes[variant], material, subset, es_vegetacion)

func _mesh_instance(node_name: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	return instance

func _add_box_visual(parent: Node3D, node_name: String, size: Vector3, at: Vector3, material: Material, rotation: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var instance := _mesh_instance(node_name, _box_mesh(size), material)
	instance.position = at
	instance.rotation = rotation
	parent.add_child(instance)
	return instance

func _add_solid_box(parent: Node3D, node_name: String, size: Vector3, at: Vector3, material: Material, collision: bool, rotation: Vector3 = Vector3.ZERO) -> void:
	_add_box_visual(parent, node_name, size, at, material, rotation)
	if not collision:
		return
	if not parent is StaticBody3D:
		push_error("La colisión de %s requiere un StaticBody3D." % node_name)
		return
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	shape.rotation = rotation
	parent.add_child(shape)

func _add_cylinder_visual(parent: Node3D, node_name: String, radius: float, height: float, at: Vector3, material: Material, rotation: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var instance := _mesh_instance(node_name, _cylinder_mesh(radius, height, 8), material)
	instance.position = at
	instance.rotation = rotation
	parent.add_child(instance)
	return instance
