extends "res://scripts/world/vegetation_spawner.gd"

const CONFIGURACION_INTERFASE: Resource = preload("res://resources/sim/configuracion_interfase_urbana.tres")

@export_range(200, 1800, 50) var cantidad_arboles_ladera: int = 1050
@export_range(3000, 30000, 500) var cantidad_pasto_transicion: int = 14000
@export_range(0.0, 30.0, 0.5) var amplitud_terreno: float = 10.0

var _ruido_ladera: FastNoiseLite = FastNoiseLite.new()
var _ruido_suelo: FastNoiseLite = FastNoiseLite.new()
var _material_niebla: StandardMaterial3D

func _ready() -> void:
	configuracion_grilla_incendio = CONFIGURACION_INTERFASE
	if not _preparar_configuracion_lanzamiento():
		return
	GraphicsSettings.calidad_cambiada.connect(_aplicar_perfil_calidad)
	FireGridServer.viento_cambiado.connect(_al_cambiar_viento)
	FireGridServer.explosion_deposito.connect(_al_explotar_deposito)
	NetworkManager.objetivo_critico_recibido.connect(_al_objetivo_critico_recibido_por_red)
	_aplicar_perfil_calidad(GraphicsSettings.calidad_actual)
	FirePool.precalentar()
	rng.seed = semilla_mapa
	_ruido_ladera.seed = semilla_mapa
	_ruido_ladera.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_ruido_ladera.frequency = 0.009
	_ruido_ladera.fractal_octaves = 4
	_ruido_suelo.seed = semilla_mapa ^ 58103
	_ruido_suelo.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_ruido_suelo.frequency = 0.032
	hud = get_tree().root.find_child("TacticalHUD", true, false)
	terrain_generator = self
	_crear_terreno_urbano()
	_generar_bosque_ladera()
	_generar_arboles_en_llamas()
	_generar_pasto_transicion()
	_generar_detalles_quebrada()
	_crear_multimeshes()
	_crear_carreteras()
	_crear_objetivos_visuales()
	_crear_barrio_residencial()
	_crear_cisterna_recarga()
	_crear_niebla_ladera()
	_iniciar_simulacion_grilla()

func _exit_tree() -> void:
	if FireGridServer.explosion_deposito.is_connected(_al_explotar_deposito):
		FireGridServer.explosion_deposito.disconnect(_al_explotar_deposito)
	if NetworkManager.objetivo_critico_recibido.is_connected(_al_objetivo_critico_recibido_por_red):
		NetworkManager.objetivo_critico_recibido.disconnect(_al_objetivo_critico_recibido_por_red)
	super._exit_tree()

func get_exact_ground_y(px: float, pz: float) -> float:
	var altura_base: float = clampf((260.0 - pz) * 0.55, 0.0, 360.0)
	var influencia: float = 1.0 - smoothstep(185.0, 275.0, pz)
	var distancia_quebrada: float = absf(pz - _centro_quebrada_z(px))
	var profundidad_quebrada: float = 10.0 * (
		1.0 - smoothstep(20.0, 65.0, distancia_quebrada)
	)
	var elevacion_borde: float = 3.5 * (
		smoothstep(14.0, 32.0, distancia_quebrada)
		* (1.0 - smoothstep(40.0, 85.0, distancia_quebrada))
	)
	var relieve: float = _ruido_ladera.get_noise_2d(px, pz) * amplitud_terreno
	relieve += _ruido_suelo.get_noise_2d(px, pz) * amplitud_terreno * 0.22
	return maxf(
		altura_base + (relieve - profundidad_quebrada + elevacion_borde) * influencia,
		0.0
	)

func _centro_quebrada_z(px: float) -> float:
	return 220.0 + 17.0 * sin(px * 0.0065) + 6.0 * sin(px * 0.019)

func _crear_terreno_urbano() -> void:
	var plano := PlaneMesh.new()
	plano.size = Vector2(1000.0, 1000.0)
	plano.subdivide_width = 160
	plano.subdivide_depth = 160
	var superficie := SurfaceTool.new()
	superficie.create_from(plano, 0)
	var datos := superficie.commit_to_arrays()
	var vertices: PackedVector3Array = datos[Mesh.ARRAY_VERTEX]
	var colores := PackedColorArray()
	for indice in range(vertices.size()):
		var vertice := vertices[indice]
		vertice.y = get_exact_ground_y(vertice.x, vertice.z)
		vertices[indice] = vertice
		var variacion := clampf((_ruido_suelo.get_noise_2d(vertice.x, vertice.z) + 1.0) * 0.5, 0.0, 1.0)
		var terreno := Color("#526448").lerp(Color("#796d52"), clampf((vertice.z + 240.0) / 520.0, 0.0, 1.0))
		colores.append(terreno.lerp(Color("#837c6a"), variacion * 0.14))
	datos[Mesh.ARRAY_VERTEX] = vertices
	datos[Mesh.ARRAY_COLOR] = colores
	var malla_base := ArrayMesh.new()
	malla_base.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, datos)
	var superficie_final := SurfaceTool.new()
	superficie_final.create_from(malla_base, 0)
	superficie_final.deindex()
	superficie_final.generate_normals()
	var malla := superficie_final.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.albedo_color = Color.WHITE
	material.roughness = 1.0
	var terreno := StaticBody3D.new()
	terreno.name = "MountainTerrain"
	var instancia := MeshInstance3D.new()
	instancia.name = "TerrainMesh"
	instancia.mesh = malla
	instancia.material_override = material
	terreno.add_child(instancia)
	var colision := CollisionShape3D.new()
	colision.name = "TerrainCollision"
	colision.shape = malla.create_trimesh_shape()
	terreno.add_child(colision)
	add_child(terreno)

func _generar_bosque_ladera() -> void:
	var intentos: int = 0
	while tree_positions.size() < cantidad_arboles_ladera and intentos < cantidad_arboles_ladera * 5:
		intentos += 1
		var px: float = rng.randf_range(-475.0, 475.0)
		var pz: float
		if rng.randf() < 0.62:
			pz = _centro_quebrada_z(px) + rng.randf_range(-48.0, 48.0)
		else:
			pz = rng.randf_range(-465.0, 185.0)
		if not _posicion_ladera_apta(px, pz):
			continue
		var densidad: float = (_ruido_ladera.get_noise_2d(px, pz) + 1.0) * 0.5
		var distancia_quebrada: float = absf(pz - _centro_quebrada_z(px))
		var cercania_quebrada: float = 1.0 - smoothstep(
			20.0,
			100.0,
			distancia_quebrada
		)
		var umbral_ladera: float = (
			0.32
			if pz < -110.0
			else lerpf(0.32, 0.76, clampf((pz + 110.0) / 265.0, 0.0, 1.0))
		)
		var umbral: float = minf(
			umbral_ladera,
			lerpf(0.34, 0.12, cercania_quebrada)
		)
		if densidad < umbral or not _posicion_arbol_apta(px, pz):
			continue
		_agregar_arbol_multimesh(
			px,
			pz,
			get_exact_ground_y(px, pz),
			densidad
		)

func _generar_pasto_transicion() -> void:
	var transformaciones: Array[Transform3D] = []
	var intentos := 0
	while transformaciones.size() < cantidad_pasto_transicion and intentos < cantidad_pasto_transicion * 3:
		intentos += 1
		var px := rng.randf_range(-485.0, 485.0)
		var pz := rng.randf_range(105.0, 275.0)
		if _en_zona_urbana(px, pz) or absf(pz - 285.0) < 10.0:
			continue
		var escala := rng.randf_range(0.75, 1.3)
		var rotacion := rng.randf_range(0.0, TAU)
		transformaciones.append(Transform3D(
			Basis.from_euler(Vector3(0.0, rotacion, 0.0)).scaled(
				Vector3(escala, rng.randf_range(0.7, 1.25), escala)
			),
			Vector3(px, get_exact_ground_y(px, pz), pz)
		))
	grass_transforms.append_array(transformaciones)

func _generar_detalles_quebrada() -> void:
	for _indice: int in range(2200):
		var px: float = rng.randf_range(-475.0, 475.0)
		var pz: float = _centro_quebrada_z(px) + rng.randf_range(-46.0, 46.0)
		var altura: float = get_exact_ground_y(px, pz)
		var escala: float = rng.randf_range(0.75, 1.65)
		shrub_transforms.append(_instance_transform(
			Vector3(px, altura, pz),
			Vector3(escala, rng.randf_range(0.8, 1.35), escala),
			rng.randf_range(0.0, TAU)
		))
	for _indice: int in range(520):
		var px: float = rng.randf_range(-470.0, 470.0)
		var pz: float = _centro_quebrada_z(px) + rng.randf_range(-52.0, 52.0)
		var altura: float = get_exact_ground_y(px, pz)
		var escala: Vector3 = Vector3(
			rng.randf_range(0.65, 1.8),
			rng.randf_range(0.45, 1.3),
			rng.randf_range(0.65, 1.7)
		)
		small_rock_transforms.append(_instance_transform(
			Vector3(px, altura + escala.y * 0.42, pz),
			escala,
			rng.randf_range(0.0, TAU)
		))

func _posicion_ladera_apta(px: float, pz: float) -> bool:
	if pz > 271.0 or absf(pz - 285.0) < 14.0 or _en_zona_urbana(px, pz):
		return false
	return _pendiente_apta(px, pz)

func _en_zona_urbana(px: float, pz: float) -> bool:
	return pz > 310.0 and absf(px) < 455.0

func _crear_carreteras() -> void:
	var asfalto: StandardMaterial3D = _material(Color("#414447"))
	var concreto: StandardMaterial3D = _material(Color("#b8b8b0"))
	var pintura_amarilla: StandardMaterial3D = _material(Color("#f0ca55"))
	var pintura_blanca: StandardMaterial3D = _material(Color("#e9e9df"))
	var marcas_amarillas: Array[Transform3D] = []
	var marcas_blancas: Array[Transform3D] = []

	_crear_calle_horizontal(
		285.0, -490.0, 490.0, 10.0, asfalto, concreto,
		marcas_amarillas, true, false
	)
	_crear_calle_horizontal(
		315.0, -410.0, 440.0, 10.0, asfalto, concreto,
		marcas_amarillas, true, true
	)
	_crear_calle_horizontal(
		465.0, -360.0, 440.0, 10.0, asfalto, concreto,
		marcas_amarillas, true, true
	)
	for x: float in [-280.0, -110.0, 110.0, 330.0, 430.0]:
		_crear_calle_vertical(
			x, 315.0, 465.0, 8.0, asfalto, concreto,
			marcas_blancas, true
		)
	_crear_acceso_cisterna(asfalto)
	_add_multimesh(
		"LineasVialesAmarillas",
		_box_mesh(Vector3(3.4, 0.035, 0.2)),
		pintura_amarilla,
		marcas_amarillas
	)
	_add_multimesh(
		"LineasVialesBlancas",
		_box_mesh(Vector3(3.4, 0.035, 0.2)),
		pintura_blanca,
		marcas_blancas
	)

func _crear_acceso_cisterna(asfalto: StandardMaterial3D) -> void:
	var inicio_z: float = 315.0
	var fin_z: float = 385.0
	var centro_z: float = (inicio_z + fin_z) * 0.5
	var altura: float = get_exact_ground_y(-390.0, centro_z)
	var acceso: MeshInstance3D = _mesh_instance(
		"AccesoCisterna",
		_box_mesh(Vector3(6.0, 0.18, fin_z - inicio_z)),
		asfalto
	)
	acceso.position = Vector3(-390.0, altura + 0.09, centro_z)
	add_child(acceso)

func _crear_calle_horizontal(
	centro_z: float,
	inicio_x: float,
	fin_x: float,
	ancho: float,
	asfalto: StandardMaterial3D,
	concreto: StandardMaterial3D,
	marcas: Array[Transform3D],
	con_linea: bool,
	con_farolas: bool
) -> void:
	var largo: float = fin_x - inicio_x
	var centro_x: float = (inicio_x + fin_x) * 0.5
	var altura: float = get_exact_ground_y(centro_x, centro_z)
	var superficie_calle: MeshInstance3D = _mesh_instance(
		"CalleHorizontal",
		_box_mesh(Vector3(largo, 0.22, ancho)),
		asfalto
	)
	superficie_calle.position = Vector3(centro_x, altura + 0.11, centro_z)
	add_child(superficie_calle)
	for lado: float in [-1.0, 1.0]:
		var acera: MeshInstance3D = _mesh_instance(
			"AceraHorizontal",
			_box_mesh(Vector3(largo, 0.14, 1.8)),
			concreto
		)
		acera.position = Vector3(
			centro_x,
			altura + 0.07,
			centro_z + lado * (ancho * 0.5 + 0.9)
		)
		add_child(acera)
	if con_linea:
		var marca_x: float = inicio_x + 8.0
		while marca_x < fin_x - 5.0:
			marcas.append(_instance_transform(
				Vector3(marca_x, altura + 0.14, centro_z),
				Vector3.ONE,
				0.0
			))
			marca_x += 14.0
	if con_farolas:
		var farola_x: float = inicio_x + 34.0
		var indice_farola: int = 0
		while farola_x < fin_x - 24.0:
			var lado_farola: float = -1.0 if indice_farola % 2 == 0 else 1.0
			var farola_z: float = centro_z + lado_farola * (ancho * 0.5 + 1.8)
			_crear_farola(Vector3(
				farola_x,
				get_exact_ground_y(farola_x, farola_z),
				farola_z
			))
			farola_x += 64.0
			indice_farola += 1

func _crear_calle_vertical(
	centro_x: float,
	inicio_z: float,
	fin_z: float,
	ancho: float,
	asfalto: StandardMaterial3D,
	concreto: StandardMaterial3D,
	marcas: Array[Transform3D],
	con_farolas: bool
) -> void:
	var largo: float = fin_z - inicio_z
	var centro_z: float = (inicio_z + fin_z) * 0.5
	var altura: float = get_exact_ground_y(centro_x, centro_z)
	var superficie_calle: MeshInstance3D = _mesh_instance(
		"CalleVertical",
		_box_mesh(Vector3(ancho, 0.22, largo)),
		asfalto
	)
	superficie_calle.position = Vector3(centro_x, altura + 0.11, centro_z)
	add_child(superficie_calle)
	for lado: float in [-1.0, 1.0]:
		var acera: MeshInstance3D = _mesh_instance(
			"AceraVertical",
			_box_mesh(Vector3(1.8, 0.14, largo)),
			concreto
		)
		acera.position = Vector3(
			centro_x + lado * (ancho * 0.5 + 0.9),
			altura + 0.07,
			centro_z
		)
		add_child(acera)
	var marca_z: float = inicio_z + 8.0
	while marca_z < fin_z - 5.0:
		marcas.append(_instance_transform(
			Vector3(centro_x, altura + 0.14, marca_z),
			Vector3.ONE,
			PI * 0.5
		))
		marca_z += 14.0
	if con_farolas:
		var farola_z: float = inicio_z + 24.0
		var indice_farola: int = 0
		while farola_z < fin_z - 18.0:
			var lado_farola: float = -1.0 if indice_farola % 2 == 0 else 1.0
			var farola_x: float = centro_x + lado_farola * (ancho * 0.5 + 1.8)
			_crear_farola(Vector3(
				farola_x,
				get_exact_ground_y(farola_x, farola_z),
				farola_z
			))
			farola_z += 48.0
			indice_farola += 1

func _crear_farola(posicion: Vector3) -> void:
	var poste: Node3D = Node3D.new()
	poste.name = "FarolaBarrial"
	poste.position = posicion
	add_child(poste)
	if not is_instance_valid(poste):
		return
	var metal: StandardMaterial3D = _material(Color("#3c4548"), 0.72)
	metal.metallic = 0.72
	metal.roughness = 0.32
	_crear_cilindro(
		poste, "MastilFarola", 0.16, 7.4, Vector3(0.0, 3.7, 0.0), metal
	)
	var brazo: MeshInstance3D = _crear_cilindro(
		poste, "BrazoFarola", 0.09, 1.2, Vector3(0.0, 7.1, -0.5), metal
	)
	if is_instance_valid(brazo):
		brazo.rotation.z = PI * 0.5
	_crear_cilindro(
		poste, "CubiertaFarola", 0.42, 0.16, Vector3(0.0, 7.12, -1.0), metal
	)
	var material_luz: StandardMaterial3D = StandardMaterial3D.new()
	material_luz.albedo_color = Color("#ffc66b")
	material_luz.emission_enabled = true
	material_luz.emission = Color("#ffb84d")
	material_luz.emission_energy_multiplier = 1.5
	var bombilla_mesh: SphereMesh = SphereMesh.new()
	bombilla_mesh.radius = 0.28
	bombilla_mesh.height = 0.56
	bombilla_mesh.radial_segments = 10
	bombilla_mesh.rings = 6
	var bombilla: MeshInstance3D = _mesh_instance(
		"BombillaCalida",
		bombilla_mesh,
		material_luz
	)
	bombilla.position = Vector3(0.0, 6.85, -1.0)
	poste.add_child(bombilla)

func _crear_barrio_residencial() -> void:
	var posiciones_casas: Array[Vector2] = [
		Vector2(-220.0, 355.0),
		Vector2(-160.0, 355.0),
		Vector2(60.0, 355.0),
		Vector2(220.0, 355.0),
		Vector2(300.0, 355.0),
		Vector2(380.0, 355.0),
		Vector2(-220.0, 395.0),
		Vector2(-160.0, 395.0),
		Vector2(60.0, 395.0),
		Vector2(220.0, 395.0),
		Vector2(300.0, 395.0),
		Vector2(380.0, 395.0),
		Vector2(-220.0, 435.0),
		Vector2(-160.0, 435.0),
		Vector2(60.0, 435.0),
		Vector2(220.0, 435.0),
		Vector2(300.0, 435.0),
		Vector2(380.0, 435.0),
	]
	var colores_fachada: Array[Color] = [
		Color("#e8ddc8"),
		Color("#e7e8e4"),
		Color("#d99a7c"),
		Color("#a9cbd0"),
	]
	for indice: int in range(posiciones_casas.size()):
		_crear_casa_residencial(
			posiciones_casas[indice],
			indice,
			colores_fachada[indice % colores_fachada.size()]
		)
	_crear_plaza_central()

func _crear_casa_residencial(
	posicion: Vector2,
	indice: int,
	color_fachada: Color
) -> void:
	var casa: StaticBody3D = StaticBody3D.new()
	casa.name = "CasaResidencial_%02d" % indice
	casa.position = Vector3(
		posicion.x,
		get_exact_ground_y(posicion.x, posicion.y),
		posicion.y
	)
	add_child(casa)
	if not is_instance_valid(casa):
		return
	var color_techo: Color = (
		Color("#9b493c")
		if indice % 2 == 0
		else Color("#b65a46")
	)
	var material_techo: StandardMaterial3D = _material(color_techo)
	var material_ventana: StandardMaterial3D = _material(Color("#32454b"), 0.25)
	var material_vidrio: StandardMaterial3D = _material(Color("#7199a2"), 0.35)
	var material_madera: StandardMaterial3D = _material(Color("#76563c"))
	_add_solid_box(
		casa,
		"MurosResidenciales",
		Vector3(14.0, 4.8, 12.0),
		Vector3(0.0, 2.4, 0.0),
		_material(color_fachada),
		true
	)
	_add_box_visual(
		casa,
		"FaldonTechoIzquierdo",
		Vector3(8.4, 0.48, 13.8),
		Vector3(-3.55, 6.0, 0.0),
		material_techo,
		Vector3(0.0, 0.0, -0.46)
	)
	_add_box_visual(
		casa,
		"FaldonTechoDerecho",
		Vector3(8.4, 0.48, 13.8),
		Vector3(3.55, 6.0, 0.0),
		material_techo,
		Vector3(0.0, 0.0, 0.46)
	)
	_add_box_visual(
		casa,
		"CaballeteTecho",
		Vector3(0.5, 0.35, 14.0),
		Vector3(0.0, 7.8, 0.0),
		material_techo
	)
	_add_box_visual(
		casa,
		"PuertaPrincipal",
		Vector3(1.7, 3.0, 0.2),
		Vector3(0.0, 1.5, -6.12),
		material_madera
	)
	for lado: float in [-1.0, 1.0]:
		_add_box_visual(
			casa,
			"MarcoVentana",
			Vector3(2.4, 1.8, 0.22),
			Vector3(lado * 4.1, 2.7, -6.12),
			material_ventana
		)
		_add_box_visual(
			casa,
			"CristalVentana",
			Vector3(2.0, 1.4, 0.08),
			Vector3(lado * 4.1, 2.7, -6.25),
			material_vidrio
		)
	_add_box_visual(
		casa,
		"VentanaLateral",
		Vector3(0.18, 1.6, 2.2),
		Vector3(7.08, 2.7, 1.4),
		material_vidrio
	)
	_add_box_visual(
		casa,
		"PatioCercoTrasero",
		Vector3(24.0, 0.85, 0.2),
		Vector3(0.0, 0.42, 10.0),
		material_madera
	)
	for lado: float in [-1.0, 1.0]:
		_add_box_visual(
			casa,
			"PatioCercoLateral",
			Vector3(0.2, 0.85, 20.0),
			Vector3(lado * 12.0, 0.42, 0.0),
			material_madera
		)
		_add_box_visual(
			casa,
			"PatioCercoFrontal",
			Vector3(8.0, 0.85, 0.2),
			Vector3(lado * 7.0, 0.42, -10.0),
			material_madera
		)
		_crear_arbol_ornamental(
			casa,
			Vector3(lado * 9.0, 0.0, 7.0),
			0.72
		)

func _crear_plaza_central() -> void:
	var plaza: Node3D = Node3D.new()
	plaza.name = "PlazaPublica"
	plaza.position = Vector3(0.0, get_exact_ground_y(0.0, 390.0), 390.0)
	add_child(plaza)
	if not is_instance_valid(plaza):
		return
	var material_cesped: StandardMaterial3D = _material(Color(0.24, 0.48, 0.20))
	var material_sendero: StandardMaterial3D = _material(Color("#c7c3b4"))
	var material_metal: StandardMaterial3D = _material(Color("#4b5656"), 0.65)
	material_metal.metallic = 0.65
	material_metal.roughness = 0.34
	var prado: MeshInstance3D = _mesh_instance(
		"JardinCentral",
		_box_mesh(Vector3(82.0, 0.16, 72.0)),
		material_cesped
	)
	prado.position = Vector3(0.0, 0.08, 0.0)
	plaza.add_child(prado)
	var sendero_horizontal: MeshInstance3D = _mesh_instance(
		"SenderoEsteOeste",
		_box_mesh(Vector3(82.0, 0.1, 3.8)),
		material_sendero
	)
	sendero_horizontal.position = Vector3(0.0, 0.17, 0.0)
	plaza.add_child(sendero_horizontal)
	var sendero_vertical: MeshInstance3D = _mesh_instance(
		"SenderoNorteSur",
		_box_mesh(Vector3(3.8, 0.1, 72.0)),
		material_sendero
	)
	sendero_vertical.position = Vector3(0.0, 0.18, 0.0)
	plaza.add_child(sendero_vertical)
	var fuente: Node3D = Node3D.new()
	fuente.name = "FuenteCentral"
	plaza.add_child(fuente)
	var taza: MeshInstance3D = _mesh_instance(
		"BaseFuente",
		_cylinder_mesh(4.8, 0.75, 24),
		material_sendero
	)
	taza.position.y = 0.55
	fuente.add_child(taza)
	var agua: MeshInstance3D = _mesh_instance(
		"AguaFuente",
		_cylinder_mesh(4.0, 0.08, 24),
		_material(Color("#398ca0"))
	)
	agua.position.y = 0.98
	fuente.add_child(agua)
	var surtidor: MeshInstance3D = _mesh_instance(
		"SurtidorFuente",
		_cylinder_mesh(0.22, 1.6, 12),
		_material(Color("#78c5cb"))
	)
	surtidor.position.y = 1.78
	fuente.add_child(surtidor)

	var posiciones_arboles: Array[Vector3] = [
		Vector3(-31.0, 0.0, -25.0),
		Vector3(0.0, 0.0, -27.0),
		Vector3(31.0, 0.0, -25.0),
		Vector3(-32.0, 0.0, 0.0),
		Vector3(32.0, 0.0, 0.0),
		Vector3(-31.0, 0.0, 25.0),
		Vector3(0.0, 0.0, 27.0),
		Vector3(31.0, 0.0, 25.0),
	]
	for posicion_arbol: Vector3 in posiciones_arboles:
		_crear_arbol_ornamental(plaza, posicion_arbol, 1.2)
	for indice: int in range(4):
		var angulo: float = TAU * float(indice) / 4.0
		var posicion_banca: Vector3 = Vector3(
			cos(angulo) * 13.0,
			0.0,
			sin(angulo) * 13.0
		)
		_crear_banca_plaza(plaza, posicion_banca, angulo + PI * 0.5)
	for posicion_farola: Vector3 in [
		Vector3(-35.0, 0.0, -29.0),
		Vector3(35.0, 0.0, -29.0),
		Vector3(-35.0, 0.0, 29.0),
		Vector3(35.0, 0.0, 29.0),
	]:
		_crear_farola(plaza.global_position + posicion_farola)

func _crear_arbol_ornamental(
	padre: Node3D,
	posicion: Vector3,
	escala: float
) -> void:
	if not is_instance_valid(padre):
		return
	var tronco: MeshInstance3D = _mesh_instance(
		"TroncoOrnamental",
		_cylinder_mesh(0.24, 2.6, 10),
		_material(Color("#72543a"))
	)
	tronco.position = posicion + Vector3.UP * 1.3 * escala
	tronco.scale = Vector3.ONE * escala
	padre.add_child(tronco)
	var copa_mesh: SphereMesh = SphereMesh.new()
	copa_mesh.radius = 1.6
	copa_mesh.height = 3.2
	copa_mesh.radial_segments = 10
	copa_mesh.rings = 7
	var copa: MeshInstance3D = _mesh_instance(
		"CopaOrnamental",
		copa_mesh,
		_material(Color("#477248"))
	)
	copa.position = posicion + Vector3.UP * 3.3 * escala
	copa.scale = Vector3(1.0, 0.82, 1.0) * escala
	padre.add_child(copa)

func _crear_banca_plaza(
	padre: Node3D,
	posicion: Vector3,
	rotacion: float
) -> void:
	if not is_instance_valid(padre):
		return
	var banca: Node3D = Node3D.new()
	banca.name = "BancaPlaza"
	banca.position = posicion
	banca.rotation.y = rotacion
	padre.add_child(banca)
	var madera: StandardMaterial3D = _material(Color("#8c6847"))
	var metal: StandardMaterial3D = _material(Color("#475358"), 0.7)
	metal.metallic = 0.7
	metal.roughness = 0.3
	var asiento: MeshInstance3D = _mesh_instance(
		"AsientoBanca",
		_box_mesh(Vector3(3.2, 0.22, 0.72)),
		madera
	)
	asiento.position.y = 0.72
	banca.add_child(asiento)
	var respaldo: MeshInstance3D = _mesh_instance(
		"RespaldoBanca",
		_box_mesh(Vector3(3.2, 0.8, 0.18)),
		madera
	)
	respaldo.position = Vector3(0.0, 1.12, 0.28)
	banca.add_child(respaldo)
	for lado: float in [-1.0, 1.0]:
		var pata: MeshInstance3D = _mesh_instance(
			"PataBanca",
			_box_mesh(Vector3(0.16, 0.72, 0.16)),
			metal
		)
		pata.position = Vector3(lado * 1.18, 0.36, 0.0)
		banca.add_child(pata)

func _crear_cisterna_recarga() -> void:
	var fuente: Node3D = get_tree().root.find_child(
		"WaterRefillStation",
		true,
		false
	) as Node3D
	if not is_instance_valid(fuente):
		push_error("La Interfase Urbana requiere su WaterRefillStation.")
		return
	var cisterna: Node3D = Node3D.new()
	cisterna.name = "CisternaAbiertaDeRecarga"
	fuente.add_child(cisterna)
	if not is_instance_valid(cisterna):
		push_error("No se pudo crear la cisterna de recarga urbana.")
		return
	var material_hormigon: StandardMaterial3D = _material(Color("#737b78"))
	material_hormigon.roughness = 0.82
	var material_acero: StandardMaterial3D = _material(Color("#45575b"))
	material_acero.metallic = 0.58
	material_acero.roughness = 0.36
	var material_agua: StandardMaterial3D = StandardMaterial3D.new()
	material_agua.albedo_color = Color("#21829a")
	material_agua.metallic = 0.12
	material_agua.roughness = 0.2
	var base: MeshInstance3D = _mesh_instance(
		"BaseCisterna",
		_cylinder_mesh(4.95, 0.18, 36),
		material_hormigon
	)
	base.position.y = -0.75
	cisterna.add_child(base)
	var cuerpo: MeshInstance3D = _mesh_instance(
		"CuerpoCisterna",
		_cylinder_mesh(4.8, 1.35, 36),
		material_acero
	)
	cuerpo.position.y = -0.025
	cisterna.add_child(cuerpo)
	var agua_mesh: CylinderMesh = _cylinder_mesh(4.38, 0.06, 36)
	var agua: MeshInstance3D = _mesh_instance(
		"AguaCisterna",
		agua_mesh,
		material_agua
	)
	agua.position.y = 0.7
	cisterna.add_child(agua)
	for altura_anillo: float in [0.18, 0.62]:
		var anillo_mesh: TorusMesh = TorusMesh.new()
		anillo_mesh.inner_radius = 4.65
		anillo_mesh.outer_radius = 4.82
		anillo_mesh.rings = 10
		anillo_mesh.ring_segments = 36
		var anillo: MeshInstance3D = _mesh_instance(
			"RefuerzoCisterna",
			anillo_mesh,
			material_acero
		)
		anillo.position.y = altura_anillo
		cisterna.add_child(anillo)
	var tuberia: MeshInstance3D = _mesh_instance(
		"TuboExtraccionCisterna",
		_cylinder_mesh(0.16, 2.0, 12),
		material_acero
	)
	tuberia.position = Vector3(5.35, -0.18, 0.0)
	tuberia.rotation.z = PI * 0.5
	cisterna.add_child(tuberia)
	call_deferred("_retirar_isla_visual_recarga")

func _retirar_isla_visual_recarga() -> void:
	var fuente: Node3D = get_tree().root.find_child(
		"WaterRefillStation",
		true,
		false
	) as Node3D
	if not is_instance_valid(fuente) or fuente.is_queued_for_deletion():
		return
	for hijo: Node in fuente.get_children():
		if (
			hijo.name == "BaseTierra"
			or hijo.name == "Cesped"
			or hijo.name == "Laguna"
			or hijo.name.begins_with("Pino")
			or hijo.name.begins_with("Piedra")
		):
			hijo.queue_free()

func _crear_objetivos_visuales() -> void:
	var objetivos: Array = CONFIGURACION_INTERFASE.get("objetivos_criticos")
	var torres: Array[Vector3] = []
	for elemento: Variant in objetivos:
		if not elemento is Resource:
			continue
		var objetivo: Resource = elemento
		var posicion: Vector3 = objetivo.get("posicion")
		posicion.y = get_exact_ground_y(posicion.x, posicion.z)
		match int(objetivo.get("tipo")):
			0:
				_crear_vivienda(objetivo, posicion)
			1:
				_crear_torre_electrica(objetivo, posicion)
				torres.append(posicion)
			2:
				_crear_deposito(objetivo, posicion)
			3:
				_crear_ducto(objetivo, posicion)
	if torres.size() >= 2:
		_crear_cable_torre(torres[0] + Vector3.UP * 14.0, torres[1] + Vector3.UP * 14.0)

func _crear_vivienda(objetivo: Resource, posicion: Vector3) -> void:
	var casa := StaticBody3D.new()
	casa.name = "Objetivo_%s" % str(objetivo.get("identificador"))
	casa.position = posicion
	casa.set_meta("objetivo_critico_id", str(objetivo.get("identificador")))
	add_child(casa)
	var material_muros := _material(Color("#b8aa8a"))
	var material_techo := _material(Color("#7b4235"))
	_add_solid_box(casa, "Muros", Vector3(14.0, 6.0, 12.0), Vector3(0.0, 3.0, 0.0), material_muros, true)
	_add_box_visual(casa, "Techo", Vector3(16.0, 1.2, 14.0), Vector3(0.0, 6.6, 0.0), material_techo)
	_add_box_visual(casa, "Puerta", Vector3(1.7, 3.1, 0.18), Vector3(0.0, 1.55, -6.1), _material(Color("#5e4937")))

func _crear_torre_electrica(objetivo: Resource, posicion: Vector3) -> void:
	var torre := Node3D.new()
	torre.name = "Objetivo_%s" % str(objetivo.get("identificador"))
	torre.position = posicion
	torre.set_meta("objetivo_critico_id", str(objetivo.get("identificador")))
	add_child(torre)
	var metal := _material(Color("#53616a"), 0.7)
	for x in [-2.4, 2.4]:
		for z in [-2.4, 2.4]:
			_crear_cilindro(torre, "Pata", 0.28, 17.0, Vector3(x, 8.5, z), metal)
	_crear_cilindro(torre, "Mastil", 0.42, 19.0, Vector3(0.0, 9.5, 0.0), metal)
	_add_solid_box(torre, "TravesanoInferior", Vector3(8.0, 0.35, 0.35), Vector3(0.0, 11.0, 0.0), metal, false)
	_add_solid_box(torre, "TravesanoSuperior", Vector3(11.0, 0.35, 0.35), Vector3(0.0, 15.0, 0.0), metal, false)
	for x in [-4.6, 0.0, 4.6]:
		_crear_cilindro(torre, "Aislador", 0.24, 1.5, Vector3(x, 16.0, 0.0), _material(Color("#d1c9a8")))

func _crear_deposito(objetivo: Resource, posicion: Vector3) -> void:
	var deposito := StaticBody3D.new()
	deposito.name = "Objetivo_%s" % str(objetivo.get("identificador"))
	deposito.position = posicion
	deposito.set_meta("objetivo_critico_id", str(objetivo.get("identificador")))
	add_child(deposito)
	var radio := 8.0
	var altura := 13.0
	var cuerpo := _mesh_instance(
		"TanqueCombustible",
		_cylinder_mesh(radio, altura, 28),
		_material(Color("#9a5c43"), 0.35)
	)
	cuerpo.position.y = altura * 0.5
	deposito.add_child(cuerpo)
	_add_solid_box(deposito, "Bermas", Vector3(22.0, 0.5, 22.0), Vector3(0.0, 0.25, 0.0), _material(Color("#806947")), true)
	var colision := CollisionShape3D.new()
	var forma := CylinderShape3D.new()
	forma.radius = radio
	forma.height = altura
	colision.shape = forma
	colision.position.y = altura * 0.5
	deposito.add_child(colision)
	_add_box_visual(deposito, "RotuloInflamable", Vector3(4.0, 2.0, 0.25), Vector3(0.0, 5.0, -8.1), _material(Color("#d84c32")))

func _crear_ducto(objetivo: Resource, posicion: Vector3) -> void:
	var ducto := Node3D.new()
	ducto.name = "Objetivo_%s" % str(objetivo.get("identificador"))
	ducto.position = posicion
	ducto.set_meta("objetivo_critico_id", str(objetivo.get("identificador")))
	add_child(ducto)
	var direccion: Vector2 = objetivo.get("direccion_ducto")
	if direccion.length_squared() <= 0.001:
		direccion = Vector2.RIGHT
	direccion = direccion.normalized()
	var inicio := Vector3(-direccion.x, 0.0, -direccion.y) * float(objetivo.get("longitud")) * 0.5
	var fin := -inicio
	var altura := 2.2
	_crear_cilindro_entre(
		ducto,
		"TuberiaPrincipal",
		inicio + Vector3.UP * altura,
		fin + Vector3.UP * altura,
		0.65,
		_material(Color("#65727a"), 0.55)
	)
	for avance in range(0, ceili(float(objetivo.get("longitud")) / 70.0) + 1):
		var progreso := clampf(float(avance) * 70.0 / float(objetivo.get("longitud")), 0.0, 1.0)
		var punto := inicio.lerp(fin, progreso)
		_crear_cilindro(ducto, "SoporteDucto", 0.22, altura, punto + Vector3.UP * altura * 0.5, _material(Color("#4b5357"), 0.45))

func _crear_cilindro(
	padre: Node3D,
	nombre: String,
	radio: float,
	altura: float,
	posicion: Vector3,
	material: Material
) -> MeshInstance3D:
	var malla := CylinderMesh.new()
	malla.top_radius = radio
	malla.bottom_radius = radio
	malla.height = altura
	malla.radial_segments = 10
	var cilindro := _mesh_instance(nombre, malla, material)
	cilindro.position = posicion
	padre.add_child(cilindro)
	return cilindro

func _crear_cilindro_entre(
	padre: Node3D,
	nombre: String,
	inicio: Vector3,
	fin: Vector3,
	radio: float,
	material: Material
) -> void:
	var vector := fin - inicio
	var cilindro := _crear_cilindro(
		padre,
		nombre,
		radio,
		vector.length(),
		(inicio + fin) * 0.5,
		material
	)
	cilindro.quaternion = Quaternion(Vector3.UP, vector.normalized())

func _crear_cable_torre(inicio: Vector3, fin: Vector3) -> void:
	_crear_cilindro_entre(self, "LineaAltaTension", inicio, fin, 0.12, _material(Color("#282d30"), 0.25))

func _crear_niebla_ladera() -> void:
	if NetworkManager.es_servidor_headless():
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.68, 0.7, 0.73, 0.13)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.roughness = 1.0
	var nube := GPUParticles3D.new()
	nube.name = "BrumaAltaLadera"
	nube.amount = 36
	nube.lifetime = 22.0
	nube.preprocess = 8.0
	nube.position = Vector3(0.0, 305.0, -330.0)
	nube.visibility_aabb = AABB(Vector3(-520.0, -80.0, -520.0), Vector3(1040.0, 450.0, 1040.0))
	var proceso := ParticleProcessMaterial.new()
	proceso.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proceso.emission_box_extents = Vector3(480.0, 18.0, 72.0)
	proceso.direction = Vector3(0.0, 0.2, 0.0)
	proceso.spread = 85.0
	proceso.initial_velocity_min = 0.15
	proceso.initial_velocity_max = 0.7
	proceso.gravity = Vector3(0.0, 0.04, 0.0)
	proceso.scale_min = 7.0
	proceso.scale_max = 15.0
	proceso.color = Color(0.7, 0.72, 0.75, 0.14)
	nube.process_material = proceso
	var esfera := SphereMesh.new()
	esfera.radius = 1.0
	esfera.height = 2.0
	esfera.material = material
	nube.draw_pass_1 = esfera
	add_child(nube)

func _al_cambiar_viento(direccion: Vector2, velocidad: float) -> void:
	var direccion_normalizada := direccion.normalized() if direccion.length_squared() > 0.0 else Vector2.RIGHT
	var intensidad := clampf(velocidad / 8.3, 0.0, 2.0)
	for material in _materiales_vegetacion:
		material.set_shader_parameter("wind_direction", direccion_normalizada)
		material.set_shader_parameter("wind_strength", intensidad)

func _al_explotar_deposito(posicion: Vector3, _radio: float) -> void:
	_crear_efecto_explosion(posicion)

func _al_objetivo_critico_recibido_por_red(datos: Dictionary) -> void:
	if str(datos.get("estado", "")) != "PERDIDO" or int(datos.get("tipo", -1)) != 2:
		return
	var posicion: Variant = datos.get("posicion", Vector3.ZERO)
	if posicion is Vector3:
		_crear_efecto_explosion(posicion)

func _crear_efecto_explosion(posicion: Vector3) -> void:
	if NetworkManager.es_servidor_headless():
		return
	var explosion := GPUParticles3D.new()
	explosion.name = "ExplosionDeposito"
	explosion.one_shot = true
	explosion.explosiveness = 1.0
	explosion.amount = 72
	explosion.lifetime = 2.8
	explosion.position = Vector3(
		posicion.x,
		get_exact_ground_y(posicion.x, posicion.z) + 5.0,
		posicion.z
	)
	explosion.finished.connect(explosion.queue_free)
	var proceso := ParticleProcessMaterial.new()
	proceso.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	proceso.emission_sphere_radius = 2.0
	proceso.direction = Vector3.UP
	proceso.spread = 180.0
	proceso.initial_velocity_min = 12.0
	proceso.initial_velocity_max = 34.0
	proceso.gravity = Vector3(0.0, -16.0, 0.0)
	proceso.scale_min = 0.45
	proceso.scale_max = 1.8
	proceso.color = Color(1.0, 0.32, 0.04, 0.95)
	explosion.process_material = proceso
	var esfera := SphereMesh.new()
	esfera.radius = 0.65
	esfera.height = 1.3
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.38, 0.04, 0.9)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	esfera.material = material
	explosion.draw_pass_1 = esfera
	add_child(explosion)
