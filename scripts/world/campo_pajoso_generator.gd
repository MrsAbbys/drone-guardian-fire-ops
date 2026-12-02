extends "res://scripts/world/vegetation_spawner.gd"

const CONFIGURACION_CAMPO: Resource = preload("res://resources/sim/configuracion_campo_pajoso.tres")

@export_range(10000, 80000, 1000) var cantidad_matitas: int = 36000
@export_range(80, 600, 1) var cantidad_arboles_chaco: int = 320
@export_range(0.1, 6.0, 0.1) var amplitud_ondulacion: float = 5.0

var _ruido_terreno: FastNoiseLite = FastNoiseLite.new()
var _ruido_detalle: FastNoiseLite = FastNoiseLite.new()
var _transformaciones_rocas_grandes: Array[Transform3D] = []

func _ready() -> void:
	configuracion_grilla_incendio = CONFIGURACION_CAMPO
	if not _preparar_configuracion_lanzamiento():
		return
	GraphicsSettings.calidad_cambiada.connect(_aplicar_perfil_calidad)
	FireGridServer.viento_cambiado.connect(_al_cambiar_viento)
	_aplicar_perfil_calidad(GraphicsSettings.calidad_actual)
	FirePool.precalentar()
	rng.seed = semilla_mapa
	_ruido_terreno.seed = semilla_mapa
	_ruido_terreno.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_ruido_terreno.frequency = 0.004
	_ruido_terreno.fractal_octaves = 3
	_ruido_detalle.seed = semilla_mapa ^ 76157
	_ruido_detalle.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_ruido_detalle.frequency = 0.013
	pendiente_maxima_arboles = 44.0
	hud = get_tree().root.find_child("TacticalHUD", true, false)
	terrain_generator = self
	_crear_terreno()
	_generar_arboles_chaco()
	_generar_arboles_en_llamas()
	_generar_rocas_campo()
	_crear_multimeshes()
	_generar_pastizal()
	_generar_arbustos_riberenos()
	_crear_escenografia_campo()
	_iniciar_simulacion_grilla()

func _distancia_maxima_vegetacion() -> float:
	var perfil: Dictionary = GraphicsSettings.obtener_perfil(GraphicsSettings.calidad_actual)
	if perfil.is_empty():
		return 560.0
	return maxf(float(perfil["visibility_range_end"]), 560.0)

func get_exact_ground_y(px: float, pz: float) -> float:
	var centro_valle_z: float = _centro_valle_z(px)
	var distancia_valle: float = absf(pz - centro_valle_z)
	var factor_ladera: float = smoothstep(10.0, 175.0, distancia_valle)
	var ruido_macro: float = _ruido_terreno.get_noise_2d(px, pz)
	var ruido_detalle: float = _ruido_detalle.get_noise_2d(px, pz)
	var altura: float = factor_ladera * (
		24.0 + absf(ruido_macro) * 22.0 + ruido_macro * 5.0
	)
	altura += ruido_detalle * amplitud_ondulacion * 0.42
	var altura_escalonada: float = floor(maxf(altura, 0.0) / 5.0) * 5.0
	var fuerza_escalon: float = smoothstep(48.0, 160.0, distancia_valle) * 0.48
	altura = lerpf(altura, altura_escalonada, fuerza_escalon)

	var distancia_rio: float = absf(pz - centro_valle_z)
	var distancia_estacion: float = Vector2(px + 260.0, pz + 30.0).length()
	var factor_cauce: float = (
		1.0 - smoothstep(4.0, 12.0, distancia_rio)
	) * smoothstep(4.0, 24.0, distancia_estacion)
	var factor_orilla: float = (
		smoothstep(4.0, 10.0, distancia_rio)
		* (1.0 - smoothstep(18.0, 34.0, distancia_rio))
		* smoothstep(24.0, 48.0, distancia_estacion)
	)

	var punto: Vector2 = Vector2(px, pz)
	var factor_aplanado: float = 1.0
	var distancia_pista: float = Vector2(
		maxf(absf(px + 380.0) - 92.0, 0.0),
		maxf(absf(pz + 230.0) - 16.0, 0.0)
	).length()
	factor_aplanado *= smoothstep(4.0, 38.0, distancia_pista)
	factor_aplanado *= smoothstep(
		28.0, 58.0, punto.distance_to(Vector2(-120.0, -120.0))
	)
	factor_aplanado *= smoothstep(
		30.0, 72.0, punto.distance_to(Vector2(-260.0, -30.0))
	)
	factor_aplanado *= smoothstep(
		48.0, 100.0, punto.distance_to(Vector2(370.0, -125.0))
	)
	for centro_casa: Vector2 in [
		Vector2(365.0, -120.0),
		Vector2(390.0, -144.0),
		Vector2(347.0, -157.0),
		Vector2(397.0, -97.0),
	]:
		factor_aplanado *= smoothstep(
			18.0, 52.0, punto.distance_to(centro_casa)
		)
	factor_aplanado *= smoothstep(7.0, 24.0, absf(pz + 300.0))
	factor_aplanado *= smoothstep(
		7.0,
		24.0,
		_distancia_a_segmento_campo(
			punto,
			Vector2(480.0, -300.0),
			Vector2(350.0, -160.0)
		)
	)
	factor_aplanado *= smoothstep(
		5.0, 20.0, absf(pz - centro_valle_z - 11.0)
	)
	for centro_parcela: Vector2 in [
		Vector2(315.0, -35.0),
		Vector2(430.0, -28.0),
		Vector2(310.0, -215.0),
	]:
		factor_aplanado *= smoothstep(
			50.0, 90.0, punto.distance_to(centro_parcela)
		)
	return (
		altura * factor_aplanado
		- factor_cauce * 2.6
		+ factor_orilla * factor_aplanado * 1.6
	)


func _centro_valle_z(px: float) -> float:
	var desplazamiento_x: float = px + 260.0
	var distancia_foco: float = (px - 55.0) / 120.0
	var desvio_incendio: float = 125.0 * exp(-distancia_foco * distancia_foco)
	return (
		-30.0
		- 0.42 * desplazamiento_x
		+ 0.0005 * desplazamiento_x * desplazamiento_x
		+ 10.0 * sin(desplazamiento_x * 0.01)
		+ desvio_incendio
	)

func _crear_terreno() -> void:
	var plano: PlaneMesh = PlaneMesh.new()
	plano.size = Vector2(1000.0, 1000.0)
	plano.subdivide_width = 220
	plano.subdivide_depth = 220
	var superficie: SurfaceTool = SurfaceTool.new()
	superficie.create_from(plano, 0)
	var datos: Array = superficie.commit_to_arrays()
	var vertices: PackedVector3Array = datos[Mesh.ARRAY_VERTEX]
	var colores: PackedColorArray = PackedColorArray()
	for indice: int in range(vertices.size()):
		var vertice: Vector3 = vertices[indice]
		vertice.y = get_exact_ground_y(vertice.x, vertice.z)
		vertices[indice] = vertice
		var variacion: float = clampf(
			(_ruido_detalle.get_noise_2d(vertice.x, vertice.z) + 1.0) * 0.5,
			0.0,
			1.0
		)
		var pendiente_x: float = (
			get_exact_ground_y(vertice.x + 2.0, vertice.z)
			- get_exact_ground_y(vertice.x - 2.0, vertice.z)
		) * 0.25
		var pendiente_z: float = (
			get_exact_ground_y(vertice.x, vertice.z + 2.0)
			- get_exact_ground_y(vertice.x, vertice.z - 2.0)
		) * 0.25
		var inclinacion: float = Vector2(pendiente_x, pendiente_z).length()
		var roca: float = maxf(
			smoothstep(18.0, 35.0, vertice.y),
			smoothstep(0.52, 1.15, inclinacion)
		)
		var color_tierra: Color = Color("#887b55").lerp(
			Color("#9c875b"), variacion * 0.35
		)
		var color_piedra: Color = Color("#696961").lerp(
			Color("#806e59"), variacion * 0.6
		)
		colores.append(color_tierra.lerp(color_piedra, clampf(roca, 0.0, 1.0)))
	datos[Mesh.ARRAY_VERTEX] = vertices
	datos[Mesh.ARRAY_COLOR] = colores
	var malla_base: ArrayMesh = ArrayMesh.new()
	malla_base.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, datos)
	var superficie_final: SurfaceTool = SurfaceTool.new()
	superficie_final.create_from(malla_base, 0)
	superficie_final.deindex()
	superficie_final.generate_normals()
	var malla: ArrayMesh = superficie_final.commit()
	if not is_instance_valid(malla):
		push_error("No se pudo crear la malla de terreno del Campo Pajoso.")
		return
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.albedo_color = Color.WHITE
	material.roughness = 1.0
	var cuerpo: StaticBody3D = StaticBody3D.new()
	cuerpo.name = "MountainTerrain"
	cuerpo.collision_layer = 1
	var instancia: MeshInstance3D = MeshInstance3D.new()
	instancia.name = "TerrainMesh"
	instancia.mesh = malla
	instancia.material_override = material
	cuerpo.add_child(instancia)
	var colision: CollisionShape3D = CollisionShape3D.new()
	colision.name = "TerrainCollision"
	var forma_terreno: ConcavePolygonShape3D = malla.create_trimesh_shape()
	colision.shape = forma_terreno
	cuerpo.add_child(colision)
	add_child(cuerpo)

func _generar_arboles_chaco() -> void:
	var centros_rodales: Array[Vector2] = []
	for centro: Vector2 in [
		Vector2(-500.0, -230.0),
		Vector2(-260.0, -230.0),
		Vector2(-380.0, -190.0),
		Vector2(-380.0, -270.0),
	]:
		if _zona_protegida_campo(centro):
			continue
		if get_exact_ground_y(centro.x, centro.y) < 12.0:
			continue
		if _posicion_arbol_apta(centro.x, centro.y):
			centros_rodales.append(centro)
	var intentos_centros: int = 0
	while centros_rodales.size() < 14 and intentos_centros < 4000:
		intentos_centros += 1
		var px_centro: float = rng.randf_range(-450.0, 450.0)
		var pz_centro: float = rng.randf_range(-450.0, 450.0)
		var centro: Vector2 = Vector2(px_centro, pz_centro)
		if _zona_protegida_campo(centro):
			continue
		if get_exact_ground_y(px_centro, pz_centro) < 12.0:
			continue
		if not _posicion_arbol_apta(px_centro, pz_centro):
			continue
		centros_rodales.append(centro)

	var intentos: int = 0
	while (
		tree_positions.size() < cantidad_arboles_chaco
		and intentos < cantidad_arboles_chaco * 160
	):
		intentos += 1
		var px: float
		var pz: float
		if not centros_rodales.is_empty() and rng.randf() < 0.88:
			var centro_rodal: Vector2 = centros_rodales[
				rng.randi_range(0, centros_rodales.size() - 1)
			]
			var angulo_rodal: float = rng.randf_range(0.0, TAU)
			var radio_rodal: float = rng.randf_range(5.0, 34.0)
			px = centro_rodal.x + cos(angulo_rodal) * radio_rodal
			pz = centro_rodal.y + sin(angulo_rodal) * radio_rodal
		else:
			px = rng.randf_range(-460.0, 460.0)
			pz = rng.randf_range(-460.0, 460.0)
		var posicion: Vector2 = Vector2(px, pz)
		if _zona_protegida_campo(posicion) or not _posicion_arbol_apta(px, pz):
			continue
		var altura: float = get_exact_ground_y(px, pz)
		if altura < 8.0:
			continue
		var separado: bool = true
		for existente: Vector2 in tree_positions:
			if existente.distance_to(posicion) < 7.5:
				separado = false
				break
		if not separado:
			continue
		var ruido_rodal: float = (
			(_ruido_terreno.get_noise_2d(px, pz) + 1.0) * 0.5
		)
		_agregar_arbol_multimesh(px, pz, altura, ruido_rodal)
	if tree_positions.size() < cantidad_arboles_chaco:
		push_warning(
			"Campo Pajoso generó %d de %d árboles decorativos aptos."
			% [tree_positions.size(), cantidad_arboles_chaco]
		)

func _generar_pastizal() -> void:
	var transformaciones: Array[Transform3D] = []
	var intentos: int = 0
	while transformaciones.size() < cantidad_matitas and intentos < cantidad_matitas * 3:
		intentos += 1
		var px: float = rng.randf_range(-490.0, 490.0)
		var pz: float
		var modo_distribucion: float = rng.randf()
		if modo_distribucion < 0.68:
			pz = _centro_valle_z(px) + rng.randf_range(-78.0, 78.0)
		elif modo_distribucion < 0.82:
			pz = -300.0 + rng.randf_range(-26.0, 26.0)
		else:
			pz = rng.randf_range(-490.0, 490.0)
		if _zona_protegida_campo(Vector2(px, pz)):
			continue
		var escala: float = rng.randf_range(0.7, 1.35)
		var rotacion: float = rng.randf_range(0.0, TAU)
		var altura: float = get_exact_ground_y(px, pz)
		var escala_transformacion: Vector3 = Vector3(
			escala, rng.randf_range(0.75, 1.25), escala
		)
		var base: Vector3 = Vector3(px, altura, pz)
		var transformacion: Transform3D = Transform3D(
			Basis.from_euler(Vector3(0.0, rotacion, 0.0)).scaled(
				escala_transformacion
			),
			base
		)
		transformaciones.append(transformacion)
	var malla_pasto: Mesh = _crear_malla_matita()
	var material_pasto: Material = _material_vegetacion(Color("#b9954d"))
	_add_multimesh(
		"PastizalSeco",
		malla_pasto,
		material_pasto,
		transformaciones,
		true
	)

func _crear_malla_matita() -> Mesh:
	var superficie: SurfaceTool = SurfaceTool.new()
	superficie.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tonos: Array[Color] = [
		Color("#c7a252"),
		Color("#ac8742"),
		Color("#d0ad60"),
		Color("#9c7d40"),
	]
	for brizna: int in range(9):
		var angulo: float = TAU * float(brizna) / 9.0
		var direccion: Vector3 = Vector3(cos(angulo), 0.0, sin(angulo))
		var base: Vector3 = direccion * (0.04 + float(brizna % 3) * 0.035)
		var altura: float = 0.85 + float((brizna * 7) % 5) * 0.13
		var inclinacion: Vector3 = direccion * (0.12 + float(brizna % 2) * 0.07)
		var ancho: float = 0.045 + float(brizna % 3) * 0.008
		var color: Color = tonos[brizna % tonos.size()]
		_agregar_brizna(superficie, base, inclinacion, altura, ancho, color)
	superficie.generate_normals()
	return superficie.commit()

func _agregar_brizna(
	superficie: SurfaceTool,
	base: Vector3,
	inclinacion: Vector3,
	altura: float,
	ancho: float,
	color: Color
) -> void:
	var direccion_lateral: Vector3 = Vector3(
		-inclinacion.z, 0.0, inclinacion.x
	).normalized()
	if direccion_lateral.length_squared() < 0.001:
		direccion_lateral = Vector3.RIGHT
	var mitad_ancho: Vector3 = direccion_lateral * ancho * 0.5
	var izquierda: Vector3 = base - mitad_ancho
	var derecha: Vector3 = base + mitad_ancho
	var punta: Vector3 = base + inclinacion + Vector3.UP * altura
	superficie.set_color(color)
	superficie.add_vertex(izquierda)
	superficie.add_vertex(derecha)
	superficie.add_vertex(punta)
	superficie.set_color(color)
	superficie.add_vertex(derecha)
	superficie.add_vertex(izquierda)
	superficie.add_vertex(punta)

func _crear_escenografia_campo() -> void:
	_crear_rio_visual()
	var puntos_camino: Array[Vector2] = []
	for x_entero: int in range(-480, 481, 80):
		var x: float = float(x_entero)
		puntos_camino.append(Vector2(x, _centro_valle_z(x) + 11.0))
	_crear_sendero_tierra(puntos_camino)
	var acceso_pueblo: Array[Vector2] = [
		Vector2(330.0, _centro_valle_z(330.0) + 11.0),
		Vector2(350.0, -100.0),
		Vector2(370.0, -120.0),
		Vector2(390.0, -142.0),
	]
	_crear_sendero_tierra(acceso_pueblo)
	var acceso_estacion: Array[Vector2] = [
		Vector2(-280.0, _centro_valle_z(-280.0) + 11.0),
		Vector2(-260.0, -15.0),
		Vector2(-245.0, -15.0),
		Vector2(-236.0, -18.0),
	]
	_crear_sendero_tierra(acceso_estacion)
	_crear_franga_despejada("BordeCortafuegoNorte", -180.0, 340.0, -135.0)
	_crear_franga_despejada("BordeCortafuegoSur", -180.0, 340.0, -105.0)
	_crear_represa()
	_crear_casas_rurales()
	_crear_parcelas_cultivo()
	_crear_estacion_cisterna()

func _crear_rio_visual() -> void:
	var superficie: SurfaceTool = SurfaceTool.new()
	superficie.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segmentos: int = 160
	var ancho_medio: float = 4.2
	for indice: int in range(segmentos):
		var x0: float = -480.0 + float(indice) * 6.0
		var x1: float = x0 + 6.0
		var z0: float = _centro_valle_z(x0)
		var z1: float = _centro_valle_z(x1)
		var y0: float = get_exact_ground_y(x0, z0) + 0.78
		var y1: float = get_exact_ground_y(x1, z1) + 0.78
		var izquierda0: Vector3 = Vector3(x0, y0, z0 + ancho_medio)
		var derecha0: Vector3 = Vector3(x0, y0, z0 - ancho_medio)
		var izquierda1: Vector3 = Vector3(x1, y1, z1 + ancho_medio)
		var derecha1: Vector3 = Vector3(x1, y1, z1 - ancho_medio)
		superficie.set_color(Color(0.82, 0.94, 1.0, 0.88))
		superficie.add_vertex(izquierda0)
		superficie.add_vertex(izquierda1)
		superficie.add_vertex(derecha0)
		superficie.add_vertex(izquierda1)
		superficie.add_vertex(derecha1)
		superficie.add_vertex(derecha0)
	superficie.generate_normals()
	var malla: ArrayMesh = superficie.commit()
	if not is_instance_valid(malla):
		push_error("No se pudo crear el cauce visual del Campo Pajoso.")
		return
	var material_agua: StandardMaterial3D = StandardMaterial3D.new()
	material_agua.albedo_color = Color(0.12, 0.39, 0.48, 0.88)
	material_agua.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material_agua.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_agua.metallic = 0.16
	material_agua.roughness = 0.2
	var rio: MeshInstance3D = MeshInstance3D.new()
	rio.name = "RioSinuosoDelValle"
	rio.mesh = malla
	rio.material_override = material_agua
	add_child(rio)

func _generar_rocas_campo() -> void:
	small_rock_transforms.clear()
	_transformaciones_rocas_grandes.clear()
	for indice: int in range(24):
		var px: float = -470.0 + float(indice) * 8.0
		for lado: int in [-1, 1]:
			var pz: float = -230.0 + float(lado) * rng.randf_range(15.0, 23.0)
			var altura: float = get_exact_ground_y(px, pz)
			var escala_roca: Vector3 = Vector3(
				rng.randf_range(0.65, 1.15),
				rng.randf_range(0.4, 0.8),
				rng.randf_range(0.55, 1.1)
			)
			small_rock_transforms.append(_instance_transform(
				Vector3(px, altura + escala_roca.y * 0.58, pz),
				escala_roca,
				rng.randf_range(0.0, TAU)
			))
	var intentos: int = 0
	while small_rock_transforms.size() < 460 and intentos < 1800:
		intentos += 1
		var px: float = rng.randf_range(-475.0, 475.0)
		var z_rio: float = _centro_valle_z(px)
		var z_camino: float = z_rio + 11.0
		var eleccion: float = rng.randf()
		var pz: float
		if eleccion < 0.64:
			pz = z_rio + rng.randf_range(-25.0, 25.0)
		elif eleccion < 0.87:
			pz = z_camino + rng.randf_range(-18.0, 18.0)
		else:
			pz = rng.randf_range(-475.0, 475.0)
		var punto: Vector2 = Vector2(px, pz)
		if _zona_protegida_campo(punto):
			continue
		if absf(pz - z_rio) < 5.2:
			continue
		var altura: float = get_exact_ground_y(px, pz)
		var escala_roca: Vector3 = Vector3(
			rng.randf_range(0.5, 1.35),
			rng.randf_range(0.35, 0.9),
			rng.randf_range(0.5, 1.25)
		)
		var transformacion: Transform3D = _instance_transform(
			Vector3(px, altura + escala_roca.y * 0.58, pz),
			escala_roca,
			rng.randf_range(0.0, TAU)
		)
		small_rock_transforms.append(transformacion)

	intentos = 0
	while _transformaciones_rocas_grandes.size() < 110 and intentos < 700:
		intentos += 1
		var px: float = rng.randf_range(-465.0, 465.0)
		var centro_rio: float = _centro_valle_z(px)
		var pz: float = centro_rio + rng.randf_range(-42.0, 42.0)
		var punto: Vector2 = Vector2(px, pz)
		if _zona_protegida_campo(punto) or absf(pz - centro_rio) < 8.0:
			continue
		var altura: float = get_exact_ground_y(px, pz)
		var escala_roca: Vector3 = Vector3(
			rng.randf_range(1.3, 2.8),
			rng.randf_range(0.9, 1.9),
			rng.randf_range(1.2, 2.6)
		)
		_transformaciones_rocas_grandes.append(_instance_transform(
			Vector3(px, altura + escala_roca.y * 0.58, pz),
			escala_roca,
			rng.randf_range(0.0, TAU)
		))
	var malla_roca: Mesh = FOREST_MESHES.crear_roca(semilla_mapa ^ 4451, Vector3.ONE)
	var material_roca: Material = FOREST_MESHES.material_vertex_color()
	_add_multimesh(
		"AfloramientosRocosos",
		malla_roca,
		material_roca,
		_transformaciones_rocas_grandes
	)

func _generar_arbustos_riberenos() -> void:
	var transformaciones: Array[Transform3D] = []
	var intentos: int = 0
	while transformaciones.size() < 150 and intentos < 900:
		intentos += 1
		var px: float = rng.randf_range(-460.0, 460.0)
		var lado: float = -1.0 if rng.randf() < 0.5 else 1.0
		var pz: float = _centro_valle_z(px) + lado * rng.randf_range(7.0, 15.0)
		if _zona_protegida_campo(Vector2(px, pz)):
			continue
		var escala: float = rng.randf_range(0.7, 1.35)
		var altura: float = get_exact_ground_y(px, pz)
		transformaciones.append(_instance_transform(
			Vector3(px, altura, pz),
			Vector3(escala, escala, escala),
			rng.randf_range(0.0, TAU)
		))
	var malla_arbusto: Mesh = FOREST_MESHES.crear_arbusto(
		semilla_mapa ^ 31337, 1.25, Color("#6c773b")
	)
	var material_arbusto: Material = FOREST_MESHES.material_vertex_color()
	_add_multimesh(
		"ArbustosRiberenos",
		malla_arbusto,
		material_arbusto,
		transformaciones,
		true
	)

func _crear_casas_rurales() -> void:
	var posiciones: Array[Vector2] = [
		Vector2(365.0, -120.0),
		Vector2(390.0, -144.0),
		Vector2(347.0, -157.0),
		Vector2(397.0, -97.0),
	]
	var material_pared: StandardMaterial3D = _material(Color("#d8c99e"))
	var material_techo: StandardMaterial3D = _material(Color("#8d382b"))
	var material_madera: StandardMaterial3D = _material(Color("#62452d"))
	for indice: int in range(posiciones.size()):
		_crear_casa_rural(
			posiciones[indice],
			float(indice) * 0.43,
			indice + 1,
			material_pared,
			material_techo,
			material_madera
		)

func _crear_casa_rural(
	posicion: Vector2,
	orientacion: float,
	indice: int,
	material_pared: StandardMaterial3D,
	material_techo: StandardMaterial3D,
	material_madera: StandardMaterial3D
) -> void:
	var casa: Node3D = Node3D.new()
	casa.name = "CasaRural%02d" % indice
	casa.position = Vector3(
		posicion.x,
		get_exact_ground_y(posicion.x, posicion.y),
		posicion.y
	)
	casa.rotation.y = orientacion
	add_child(casa)
	if not is_instance_valid(casa):
		return
	_add_box_visual(
		casa,
		"Cimiento",
		Vector3(5.5, 0.25, 6.5),
		Vector3(0.0, 0.13, 0.0),
		_material(Color("#78674c"))
	)
	_add_box_visual(
		casa,
		"ParedesClaras",
		Vector3(5.0, 3.0, 6.0),
		Vector3(0.0, 1.65, 0.0),
		material_pared
	)
	_add_box_visual(
		casa,
		"TechoAguasIzquierdo",
		Vector3(3.55, 0.24, 6.55),
		Vector3(-1.2, 3.55, 0.0),
		material_techo,
		Vector3(0.0, 0.0, 0.55)
	)
	_add_box_visual(
		casa,
		"TechoAguasDerecho",
		Vector3(3.55, 0.24, 6.55),
		Vector3(1.2, 3.55, 0.0),
		material_techo,
		Vector3(0.0, 0.0, -0.55)
	)
	_add_box_visual(
		casa,
		"PuertaMadera",
		Vector3(1.0, 2.0, 0.12),
		Vector3(0.0, 1.12, -3.08),
		material_madera
	)
	var material_ventana: StandardMaterial3D = _material(Color("#456875"), 0.2)
	_add_box_visual(
		casa,
		"VentanaFrontalIzquierda",
		Vector3(1.05, 0.85, 0.12),
		Vector3(-1.55, 2.0, -3.08),
		material_ventana
	)
	_add_box_visual(
		casa,
		"VentanaFrontalDerecha",
		Vector3(1.05, 0.85, 0.12),
		Vector3(1.55, 2.0, -3.08),
		material_ventana
	)
	_crear_cerco_rural(casa, material_madera)

func _crear_cerco_rural(casa: Node3D, material_madera: StandardMaterial3D) -> void:
	for lado: int in range(2):
		var z: float = 4.2 if lado == 0 else -4.2
		for poste: int in range(6):
			var x: float = -4.5 + float(poste) * 1.8
			_add_box_visual(
				casa,
				"PosteCerco_%d_%d" % [lado, poste],
				Vector3(0.14, 1.0, 0.14),
				Vector3(x, 0.5, z),
				material_madera
			)
		for altura: int in range(2):
			_add_box_visual(
				casa,
				"TravesanoCerco_%d_%d" % [lado, altura],
				Vector3(9.0, 0.12, 0.1),
				Vector3(0.0, 0.35 + float(altura) * 0.38, z),
				material_madera
			)
	for lado: int in range(2):
		var x: float = -4.5 if lado == 0 else 4.5
		for poste: int in range(5):
			var z: float = -2.0 + float(poste) * 1.6
			_add_box_visual(
				casa,
				"PosteLateral_%d_%d" % [lado, poste],
				Vector3(0.14, 1.0, 0.14),
				Vector3(x, 0.5, z),
				material_madera
			)
		for altura: int in range(2):
			_add_box_visual(
				casa,
				"TravesanoLateral_%d_%d" % [lado, altura],
				Vector3(0.1, 0.12, 6.5),
				Vector3(x, 0.35 + float(altura) * 0.38, 0.0),
				material_madera
			)

func _crear_parcelas_cultivo() -> void:
	var malla_maiz: Mesh = _crear_malla_cultivo(false)
	var malla_secano: Mesh = _crear_malla_cultivo(true)
	var material_cultivo: StandardMaterial3D = StandardMaterial3D.new()
	material_cultivo.vertex_color_use_as_albedo = true
	material_cultivo.roughness = 0.92
	_crear_parcela_cultivo(
		"MaizRibereno",
		Vector2(315.0, -35.0),
		Vector2(68.0, 42.0),
		12,
		18,
		malla_maiz,
		material_cultivo
	)
	_crear_parcela_cultivo(
		"MaizDeLadera",
		Vector2(430.0, -28.0),
		Vector2(70.0, 42.0),
		12,
		18,
		malla_maiz,
		material_cultivo
	)
	_crear_parcela_cultivo(
		"SecanoDorado",
		Vector2(310.0, -215.0),
		Vector2(72.0, 44.0),
		13,
		18,
		malla_secano,
		material_cultivo
	)

func _crear_parcela_cultivo(
	nombre: String,
	centro: Vector2,
	tamano: Vector2,
	filas: int,
	columnas: int,
	malla: Mesh,
	material: StandardMaterial3D
) -> void:
	var transformaciones: Array[Transform3D] = []
	for fila: int in range(filas):
		var z_base: float = centro.y - tamano.y * 0.5
		var pz_fila: float = z_base + tamano.y * (
			float(fila) + 0.5
		) / float(filas)
		for columna: int in range(columnas):
			var x_base: float = centro.x - tamano.x * 0.5
			var px: float = x_base + tamano.x * (
				float(columna) + 0.5
			) / float(columnas)
			px += rng.randf_range(-0.45, 0.45)
			var pz: float = pz_fila + rng.randf_range(-0.25, 0.25)
			var altura: float = get_exact_ground_y(px, pz)
			var escala: float = rng.randf_range(0.88, 1.12)
			transformaciones.append(_instance_transform(
				Vector3(px, altura, pz),
				Vector3(escala, escala, escala),
				rng.randf_range(0.0, TAU)
			))
	_add_multimesh(nombre, malla, material, transformaciones, true)

func _crear_malla_cultivo(es_seco: bool) -> Mesh:
	var superficie: SurfaceTool = SurfaceTool.new()
	superficie.begin(Mesh.PRIMITIVE_TRIANGLES)
	var altura: float = 1.45 if not es_seco else 1.22
	var color_tallo: Color = Color("#47763b") if not es_seco else Color("#a98743")
	var color_hojas: Color = Color("#668b3b") if not es_seco else Color("#c4a24e")
	var color_grano: Color = Color("#e5c747") if not es_seco else Color("#d4ad4b")
	_agregar_caja_a_superficie(
		superficie,
		Vector3(0.0, altura * 0.5, 0.0),
		Vector3(0.065, altura, 0.065),
		Basis.IDENTITY,
		color_tallo
	)
	for hoja: int in range(4):
		var angulo: float = float(hoja) * PI * 0.5 + 0.35
		var base_hoja: Vector3 = Vector3(
			0.0,
			0.38 + float(hoja % 2) * 0.27,
			0.0
		)
		var base_orientada: Basis = Basis(Vector3.UP, angulo)
		var centro_hoja: Vector3 = base_hoja + base_orientada * Vector3(0.22, 0.0, 0.0)
		_agregar_caja_a_superficie(
			superficie,
			centro_hoja,
			Vector3(0.48, 0.035, 0.075),
			base_orientada,
			color_hojas
		)
	if not es_seco:
		for mazorca: int in range(2):
			var lado: float = -0.105 if mazorca == 0 else 0.105
			_agregar_caja_a_superficie(
				superficie,
				Vector3(lado, 0.76 + float(mazorca) * 0.18, 0.0),
				Vector3(0.11, 0.24, 0.12),
				Basis(Vector3.UP, float(mazorca) * 0.7),
				color_grano
			)
	else:
		_agregar_caja_a_superficie(
			superficie,
			Vector3(0.0, altura - 0.07, 0.0),
			Vector3(0.24, 0.2, 0.24),
			Basis.IDENTITY,
			color_grano
		)
	superficie.generate_normals()
	return superficie.commit()

func _agregar_caja_a_superficie(
	superficie: SurfaceTool,
	centro: Vector3,
	dimensiones: Vector3,
	base: Basis,
	color: Color
) -> void:
	var mitad: Vector3 = dimensiones * 0.5
	var esquinas: Array[Vector3] = [
		Vector3(-mitad.x, -mitad.y, -mitad.z),
		Vector3(mitad.x, -mitad.y, -mitad.z),
		Vector3(mitad.x, mitad.y, -mitad.z),
		Vector3(-mitad.x, mitad.y, -mitad.z),
		Vector3(-mitad.x, -mitad.y, mitad.z),
		Vector3(mitad.x, -mitad.y, mitad.z),
		Vector3(mitad.x, mitad.y, mitad.z),
		Vector3(-mitad.x, mitad.y, mitad.z),
	]
	var triangulos: Array[int] = [
		0, 3, 2, 0, 2, 1,
		4, 5, 6, 4, 6, 7,
		0, 4, 7, 0, 7, 3,
		1, 2, 6, 1, 6, 5,
		3, 7, 6, 3, 6, 2,
		0, 1, 5, 0, 5, 4,
	]
	for indice: int in range(0, triangulos.size(), 3):
		for desplazamiento: int in range(3):
			var vertice: Vector3 = centro + base * esquinas[
				triangulos[indice + desplazamiento]
			]
			superficie.set_color(color)
			superficie.add_vertex(vertice)

func _crear_estacion_cisterna() -> void:
	var centro_pileta: Vector3 = Vector3(
		-260.0,
		get_exact_ground_y(-260.0, -30.0) + 0.62,
		-30.0
	)
	_crear_pileta_lona(centro_pileta)
	var posicion_camion: Vector3 = Vector3(
		-236.0,
		get_exact_ground_y(-236.0, -18.0),
		-18.0
	)
	var camion: Node3D = Node3D.new()
	camion.name = "CamionCisterna"
	camion.position = posicion_camion
	add_child(camion)
	if not is_instance_valid(camion):
		return
	var material_chasis: StandardMaterial3D = _material(Color("#4b5148"), 0.35)
	var material_cabina: StandardMaterial3D = _material(Color("#c58c38"), 0.15)
	var material_tanque: StandardMaterial3D = _material(Color("#899596"), 0.75)
	var material_llanta: StandardMaterial3D = _material(Color("#202326"))
	var material_banda: StandardMaterial3D = _material(Color("#d36e22"), 0.25)
	_add_box_visual(
		camion,
		"Chasis",
		Vector3(5.0, 0.85, 2.1),
		Vector3(0.0, 0.95, 0.0),
		material_chasis
	)
	_add_cylinder_visual(
		camion,
		"TanqueCisterna",
		0.88,
		3.25,
		Vector3(-0.65, 1.95, 0.0),
		material_tanque,
		Vector3(0.0, 0.0, PI * 0.5)
	)
	for banda: int in range(3):
		_add_cylinder_visual(
			camion,
			"BandaSeguridad_%d" % banda,
			0.9,
			0.14,
			Vector3(-1.6 + float(banda) * 0.95, 1.95, 0.0),
			material_banda,
			Vector3(0.0, 0.0, PI * 0.5)
		)
	_add_box_visual(
		camion,
		"Cabina",
		Vector3(1.75, 1.55, 1.95),
		Vector3(1.85, 1.8, 0.0),
		material_cabina
	)
	var material_cristal: StandardMaterial3D = _material(Color("#263d45"), 0.55)
	_add_box_visual(
		camion,
		"Parabrisas",
		Vector3(0.08, 0.82, 1.56),
		Vector3(2.74, 2.0, 0.0),
		material_cristal
	)
	_add_box_visual(
		camion,
		"Parachoques",
		Vector3(0.25, 0.28, 2.2),
		Vector3(2.78, 0.72, 0.0),
		material_chasis
	)
	for eje: int in range(2):
		var x: float = -1.7 + float(eje) * 3.25
		for lado: int in range(2):
			var z: float = -1.08 if lado == 0 else 1.08
			_add_cylinder_visual(
				camion,
				"Rueda_%d_%d" % [eje, lado],
				0.43,
				0.3,
				Vector3(x, 0.48, z),
				material_llanta,
				Vector3(PI * 0.5, 0.0, 0.0)
			)
	var inicio_manguera: Vector3 = posicion_camion + Vector3(-2.2, 1.75, -0.55)
	var fin_manguera: Vector3 = centro_pileta + Vector3(0.0, 0.04, 0.0)
	_crear_manguera_cisterna(inicio_manguera, fin_manguera)

func _crear_pileta_lona(centro: Vector3) -> void:
	var material_agua: StandardMaterial3D = StandardMaterial3D.new()
	material_agua.albedo_color = Color("#1683a5")
	material_agua.metallic = 0.12
	material_agua.roughness = 0.2
	var agua: CylinderMesh = CylinderMesh.new()
	agua.top_radius = 1.43
	agua.bottom_radius = 1.43
	agua.height = 0.045
	var superficie: MeshInstance3D = _mesh_instance(
		"AguaPiletaLona",
		agua,
		material_agua
	)
	superficie.position = centro
	add_child(superficie)
	var material_lona: StandardMaterial3D = _material(Color("#12617d"), 0.08)
	var borde: TorusMesh = TorusMesh.new()
	borde.inner_radius = 1.38
	borde.outer_radius = 1.56
	borde.rings = 12
	borde.ring_segments = 24
	var aro: MeshInstance3D = _mesh_instance("BordeLona", borde, material_lona)
	aro.position = centro - Vector3(0.0, 0.08, 0.0)
	add_child(aro)
	for esquina: int in range(4):
		var x_signo: float = -1.0 if esquina < 2 else 1.0
		var z_signo: float = -1.0 if esquina % 2 == 0 else 1.0
		var soporte: MeshInstance3D = _add_box_visual(
			self,
			"AnclajeLona_%d" % esquina,
			Vector3(0.1, 0.35, 0.1),
			centro + Vector3(x_signo * 1.45, -0.03, z_signo * 1.45),
			material_lona
		)
		if not is_instance_valid(soporte):
			push_error("No se pudo crear un anclaje de la pileta de recarga.")

func _crear_manguera_cisterna(inicio: Vector3, fin: Vector3) -> void:
	var material_manguera: StandardMaterial3D = _material(Color("#252b2c"), 0.22)
	var segmentos: int = 14
	for indice: int in range(segmentos):
		var t0: float = float(indice) / float(segmentos)
		var t1: float = float(indice + 1) / float(segmentos)
		var punto0: Vector3 = inicio.lerp(fin, t0)
		var punto1: Vector3 = inicio.lerp(fin, t1)
		punto0.y += sin(PI * t0) * 0.42
		punto1.y += sin(PI * t1) * 0.42
		var direccion: Vector3 = punto1 - punto0
		var tramo: CylinderMesh = CylinderMesh.new()
		tramo.top_radius = 0.065
		tramo.bottom_radius = 0.065
		tramo.height = direccion.length() + 0.04
		tramo.radial_segments = 8
		var pieza: MeshInstance3D = _mesh_instance(
			"MangueraCisterna_%02d" % indice,
			tramo,
			material_manguera
		)
		var rotacion_tramo: Quaternion = Quaternion(
			Vector3.UP,
			direccion.normalized()
		)
		pieza.transform = Transform3D(
			Basis(rotacion_tramo),
			(punto0 + punto1) * 0.5
		)
		add_child(pieza)

func _crear_franga_despejada(nombre: String, inicio_x: float, fin_x: float, z: float) -> void:
	var plano := PlaneMesh.new()
	plano.size = Vector2(fin_x - inicio_x, 10.0)
	var franja := _mesh_instance(nombre, plano, _material(Color("#8d7b58")))
	franja.position = Vector3(
		(inicio_x + fin_x) * 0.5,
		get_exact_ground_y((inicio_x + fin_x) * 0.5, z) + 0.035,
		z
	)
	add_child(franja)

func _crear_represa() -> void:
	var centro_agua := Vector2(-260.0, -30.0)
	var represa := StaticBody3D.new()
	represa.name = "RepresaCampo"
	add_child(represa)
	var superficie: SurfaceTool = SurfaceTool.new()
	superficie.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segmentos: int = 32
	var altura_agua: float = get_exact_ground_y(
		centro_agua.x,
		centro_agua.y
	) + 0.35
	var centro_superficie: Vector3 = Vector3(
		centro_agua.x,
		altura_agua,
		centro_agua.y
	)
	for indice: int in range(segmentos):
		var angulo0: float = TAU * float(indice) / float(segmentos)
		var angulo1: float = TAU * float(indice + 1) / float(segmentos)
		var radio0: float = (
			1.0 + 0.1 * sin(angulo0 * 3.0 + 0.4)
			+ 0.05 * cos(angulo0 * 5.0 - 0.7)
		)
		var radio1: float = (
			1.0 + 0.1 * sin(angulo1 * 3.0 + 0.4)
			+ 0.05 * cos(angulo1 * 5.0 - 0.7)
		)
		var borde0: Vector3 = Vector3(
			centro_agua.x + cos(angulo0) * 18.0 * radio0,
			altura_agua,
			centro_agua.y + sin(angulo0) * 12.0 * radio0
		)
		var borde1: Vector3 = Vector3(
			centro_agua.x + cos(angulo1) * 18.0 * radio1,
			altura_agua,
			centro_agua.y + sin(angulo1) * 12.0 * radio1
		)
		superficie.add_vertex(centro_superficie)
		superficie.add_vertex(borde1)
		superficie.add_vertex(borde0)
	superficie.generate_normals()
	var malla_agua: ArrayMesh = superficie.commit()
	if not is_instance_valid(malla_agua):
		push_error("No se pudo crear el espejo de agua del Campo Pajoso.")
		return
	var material_agua: StandardMaterial3D = StandardMaterial3D.new()
	material_agua.albedo_color = Color("#2f6570")
	material_agua.roughness = 0.32
	material_agua.metallic = 0.08
	material_agua.cull_mode = BaseMaterial3D.CULL_DISABLED
	var superficie_agua := _mesh_instance(
		"EspejoDeAgua",
		malla_agua,
		material_agua
	)
	represa.add_child(superficie_agua)
	_add_solid_box(
		represa,
		"DiqueDeTierra",
		Vector3(76.0, 4.5, 7.0),
		Vector3(centro_agua.x, get_exact_ground_y(centro_agua.x, 0.0) + 2.0, 0.0),
		_material(Color("#927b53")),
		true
	)
	_add_box_visual(
		represa,
		"TaludNorte",
		Vector3(76.0, 2.0, 5.0),
		Vector3(centro_agua.x, get_exact_ground_y(centro_agua.x, -5.0) + 0.9, -5.0),
		_material(Color("#9e875b"))
	)

func _crear_silo(posicion: Vector2, nombre: String) -> void:
	var silo := StaticBody3D.new()
	silo.name = nombre
	silo.position = Vector3(posicion.x, get_exact_ground_y(posicion.x, posicion.y), posicion.y)
	add_child(silo)
	var radio := 4.0
	var altura := 12.0
	var chapa := _material(Color("#aeb6ad"))
	var cuerpo := _mesh_instance("Deposito", _cylinder_mesh(radio, altura, 20), chapa)
	cuerpo.position.y = altura * 0.5
	silo.add_child(cuerpo)
	var tapa := _mesh_instance("TechoConico", _cone_mesh(radio * 1.08, 2.4, 20), _material(Color("#7b8580")))
	tapa.position.y = altura + 1.2
	silo.add_child(tapa)
	var colision := CollisionShape3D.new()
	var cilindro := CylinderShape3D.new()
	cilindro.radius = radio
	cilindro.height = altura
	colision.shape = cilindro
	colision.position.y = altura * 0.5
	silo.add_child(colision)

func _crear_galpon(posicion: Vector2) -> void:
	var galpon := StaticBody3D.new()
	galpon.name = "GalponDeEstancia"
	galpon.position = Vector3(posicion.x, get_exact_ground_y(posicion.x, posicion.y), posicion.y)
	add_child(galpon)
	_add_solid_box(
		galpon,
		"Edificio",
		Vector3(22.0, 7.0, 14.0),
		Vector3(0.0, 3.5, 0.0),
		_material(Color("#8c6844")),
		true
	)
	_add_box_visual(
		galpon,
		"Techo",
		Vector3(24.0, 1.4, 16.0),
		Vector3(0.0, 7.2, 0.0),
		_material(Color("#615448"))
	)

func _zona_protegida_campo(posicion: Vector2) -> bool:
	return (
		(absf(posicion.x + 380.0) < 98.0 and absf(posicion.y + 230.0) < 15.0)
		or posicion.distance_to(Vector2(-260.0, -30.0)) < 46.0
		or posicion.distance_to(Vector2(370.0, -125.0)) < 88.0
		or absf(posicion.y + 300.0) < 9.0
		or absf(posicion.y - _centro_valle_z(posicion.x) - 11.0) < 9.0
		or (
			absf(posicion.x - 315.0) < 40.0
			and absf(posicion.y + 35.0) < 27.0
		)
		or (
			absf(posicion.x - 430.0) < 42.0
			and absf(posicion.y + 28.0) < 27.0
		)
		or (
			absf(posicion.x - 310.0) < 43.0
			and absf(posicion.y + 215.0) < 29.0
		)
		or (
			posicion.x > -190.0
			and posicion.x < 350.0
			and (absf(posicion.y + 135.0) < 6.0 or absf(posicion.y + 105.0) < 6.0)
		)
		or _distancia_a_segmento_campo(posicion, Vector2(480.0, -300.0), Vector2(350.0, -160.0)) < 9.0
		or _distancia_a_segmento_campo(posicion, Vector2(330.0, -93.0), Vector2(350.0, -100.0)) < 8.0
		or _distancia_a_segmento_campo(posicion, Vector2(350.0, -100.0), Vector2(370.0, -120.0)) < 8.0
		or _distancia_a_segmento_campo(posicion, Vector2(370.0, -120.0), Vector2(390.0, -142.0)) < 8.0
		or _distancia_a_segmento_campo(posicion, Vector2(-280.0, -15.0), Vector2(-260.0, -15.0)) < 8.0
		or _distancia_a_segmento_campo(posicion, Vector2(-260.0, -15.0), Vector2(-245.0, -15.0)) < 8.0
		or _distancia_a_segmento_campo(posicion, Vector2(-245.0, -15.0), Vector2(-236.0, -18.0)) < 8.0
	)

func _distancia_a_segmento_campo(
	punto: Vector2,
	inicio: Vector2,
	fin: Vector2
) -> float:
	var segmento: Vector2 = fin - inicio
	if segmento.length_squared() <= 0.000001:
		return punto.distance_to(inicio)
	var avance: float = clampf(
		(punto - inicio).dot(segmento) / segmento.length_squared(),
		0.0,
		1.0
	)
	return punto.distance_to(inicio + segmento * avance)
