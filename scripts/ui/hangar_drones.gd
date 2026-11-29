extends Control

const CATALOGO_DRONES = preload("res://scripts/data/catalogo_drones.gd")
const RUTA_MENU: String = "res://scenes/menus/main_menu.tscn"
const RADIO_PLATAFORMA: float = 2.8
const DISTANCIA_CAMARA_CERCA: float = 9.0
const ALTURA_CONECTOR_MANGUERA: float = 0.45
const ALTURA_BOQUILLA: float = 0.15
const MANGUERA_RETRAIDA: float = 2.0
const SEGMENTOS_CIRCULO: int = 48
const LADOS_MANGUERA: int = 8
const PASO_MANGUERA: float = 1.5

@onready var visor: SubViewportContainer = $Layout/Contenido/VisorPanel/MargenVisor/ColumnaVisor/ViewportContainer
@onready var subviewport: SubViewport = $Layout/Contenido/VisorPanel/MargenVisor/ColumnaVisor/ViewportContainer/SubViewport
@onready var etiqueta_titulo: Label = $Layout/Encabezado/Titulo
@onready var etiqueta_ayuda: Label = $Layout/Contenido/VisorPanel/MargenVisor/ColumnaVisor/AyudaVisor
@onready var etiqueta_puntos: Label = $Layout/Encabezado/Puntos
@onready var boton_volver: Button = $Layout/Encabezado/Volver
@onready var etiqueta_nombre: Label = $Layout/Contenido/FichaPanel/MargenFicha/ColumnaFicha/Nombre
@onready var etiqueta_indice: Label = $Layout/Contenido/FichaPanel/MargenFicha/ColumnaFicha/Indice
@onready var boton_anterior: Button = $Layout/Contenido/FichaPanel/MargenFicha/ColumnaFicha/Navegacion/Anterior
@onready var boton_siguiente: Button = $Layout/Contenido/FichaPanel/MargenFicha/ColumnaFicha/Navegacion/Siguiente
@onready var etiqueta_tanque: Label = $Layout/Contenido/FichaPanel/MargenFicha/ColumnaFicha/Tanque
@onready var barra_tanque: ProgressBar = $Layout/Contenido/FichaPanel/MargenFicha/ColumnaFicha/BarraTanque
@onready var etiqueta_velocidad: Label = $Layout/Contenido/FichaPanel/MargenFicha/ColumnaFicha/Velocidad
@onready var barra_velocidad: ProgressBar = $Layout/Contenido/FichaPanel/MargenFicha/ColumnaFicha/BarraVelocidad
@onready var etiqueta_manguera: Label = $Layout/Contenido/FichaPanel/MargenFicha/ColumnaFicha/Manguera
@onready var barra_manguera: ProgressBar = $Layout/Contenido/FichaPanel/MargenFicha/ColumnaFicha/BarraManguera
@onready var etiqueta_descripcion: Label = $Layout/Contenido/FichaPanel/MargenFicha/ColumnaFicha/Descripcion
@onready var boton_manguera: Button = $Layout/Contenido/FichaPanel/MargenFicha/ColumnaFicha/DesplegarManguera
@onready var etiqueta_desbloqueo: Label = $Layout/Contenido/FichaPanel/MargenFicha/ColumnaFicha/EstadoDesbloqueo
@onready var boton_equipo: Button = $Layout/Contenido/FichaPanel/MargenFicha/ColumnaFicha/Equipar

var _progreso_piloto: Node
var _modelos: Array[Dictionary] = []
var _indice_modelo: int = 0
var _puntos_totales: int = 0
var _modelo_actual: Dictionary = {}
var _arrastrando: bool = false
var _despliegue_objetivo: float = 0.0
var _despliegue_actual: float = 0.0
var _yaw: float = deg_to_rad(-24.0)
var _pitch: float = deg_to_rad(22.0)
var _distancia_objetivo: float = DISTANCIA_CAMARA_CERCA
var _tween_manguera: Tween
var _mundo: Node3D
var _raiz_plataforma: Node3D
var _raiz_dron: Node3D
var _raiz_boquilla: Node3D
var _malla_manguera: ImmediateMesh
var _nodo_manguera: MeshInstance3D
var _material_manguera: StandardMaterial3D
var _material_manguera_kevlar: StandardMaterial3D
var _material_bandas: StandardMaterial3D
var _material_metal: StandardMaterial3D
var _material_seguridad: StandardMaterial3D
var _material_led_azul: StandardMaterial3D
var _material_led_rojo: StandardMaterial3D
var _rotores: Array[Node3D] = []
var _velocidades_rotor: Array[float] = []
var _camera_rig: Node3D
var _camera: Camera3D


func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_progreso_piloto = get_node_or_null("/root/ProgresoPiloto")
	if not is_instance_valid(_progreso_piloto):
		push_error("El hangar requiere el autoload ProgresoPiloto.")
	else:
		_puntos_totales = int(_progreso_piloto.get("puntos_totales"))
	_modelos = CATALOGO_DRONES.obtener_modelos()
	if _modelos.is_empty():
		push_error("El catálogo de drones está vacío.")
		return
	_configurar_interfaz()
	_crear_escenario_3d()
	_seleccionar_modelo(0)


func _process(delta: float) -> void:
	if is_instance_valid(_raiz_plataforma):
		_raiz_plataforma.rotation.y += delta * 0.22
	for indice: int in range(_rotores.size()):
		var rotor: Node3D = _rotores[indice]
		if is_instance_valid(rotor):
			rotor.rotation.y += delta * _velocidades_rotor[indice]
	if is_instance_valid(_camera):
		_camera.position.z = lerpf(
			_camera.position.z,
			_distancia_objetivo,
			minf(delta * 5.0, 1.0)
		)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var boton_raton: InputEventMouseButton = event as InputEventMouseButton
		var sobre_visor: bool = visor.get_global_rect().has_point(boton_raton.position)
		if boton_raton.button_index == MOUSE_BUTTON_LEFT:
			if boton_raton.pressed and sobre_visor:
				_arrastrando = true
			elif not boton_raton.pressed:
				_arrastrando = false
		elif sobre_visor and boton_raton.pressed:
			if boton_raton.button_index == MOUSE_BUTTON_WHEEL_UP:
				_distancia_objetivo = maxf(_distancia_objetivo * 0.88, 3.5)
			elif boton_raton.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_distancia_objetivo = minf(_distancia_objetivo * 1.14, 150.0)
	elif event is InputEventMouseMotion and _arrastrando:
		var movimiento: InputEventMouseMotion = event as InputEventMouseMotion
		_yaw -= movimiento.relative.x * 0.006
		_pitch = clampf(
			_pitch + movimiento.relative.y * 0.005,
			deg_to_rad(-76.0),
			deg_to_rad(76.0)
		)
		if is_instance_valid(_camera_rig):
			_camera_rig.rotation = Vector3(-_pitch, _yaw, 0.0)


func _configurar_interfaz() -> void:
	etiqueta_titulo.text = tr("HANGAR360_TITLE")
	etiqueta_ayuda.text = tr("HANGAR360_DRAG_HINT")
	boton_volver.text = tr("HANGAR360_BACK")
	boton_anterior.text = tr("HANGAR360_PREVIOUS")
	boton_siguiente.text = tr("HANGAR360_NEXT")
	boton_volver.pressed.connect(_volver_al_menu)
	boton_anterior.pressed.connect(_seleccionar_anterior)
	boton_siguiente.pressed.connect(_seleccionar_siguiente)
	boton_manguera.toggled.connect(_alternar_manguera)
	boton_equipo.pressed.connect(_equipar_modelo)


func _seleccionar_anterior() -> void:
	_indice_modelo = posmod(_indice_modelo - 1, _modelos.size())
	_seleccionar_modelo(_indice_modelo)


func _seleccionar_siguiente() -> void:
	_indice_modelo = posmod(_indice_modelo + 1, _modelos.size())
	_seleccionar_modelo(_indice_modelo)


func _seleccionar_modelo(indice: int) -> void:
	if indice < 0 or indice >= _modelos.size():
		push_error("Índice de dron fuera del catálogo: %d." % indice)
		return
	_indice_modelo = indice
	_modelo_actual = _modelos[_indice_modelo]
	_construir_modelo_3d(str(_modelo_actual.get("id", "")))
	_actualizar_ficha()
	_actualizar_pose_manguera(_despliegue_actual)


func _actualizar_ficha() -> void:
	if _modelo_actual.is_empty():
		return
	var nombre_key: String = str(_modelo_actual.get("nombre_key", ""))
	var descripcion_key: String = str(_modelo_actual.get("descripcion_key", ""))
	var capacidad: float = float(_modelo_actual.get("capacidad_tanque", 0.0))
	var velocidad: float = float(_modelo_actual.get("velocidad_max", 0.0))
	var longitud: float = float(_modelo_actual.get("largo_manguera", 0.0))
	var puntos_requeridos: int = int(_modelo_actual.get("desbloqueo_puntos", 0))
	var id_modelo: String = str(_modelo_actual.get("id", ""))
	var id_equipado: String = ""
	if is_instance_valid(_progreso_piloto):
		id_equipado = str(_progreso_piloto.get("dron_equipado_id"))
		_puntos_totales = int(_progreso_piloto.get("puntos_totales"))

	etiqueta_nombre.text = tr(nombre_key)
	etiqueta_indice.text = tr("HANGAR360_INDEX") % [
		_indice_modelo + 1,
		_modelos.size(),
	]
	etiqueta_puntos.text = tr("HANGAR360_POINTS") % [
		_formatear_puntos(_puntos_totales),
	]
	etiqueta_tanque.text = tr("HANGAR360_TANK") % capacidad
	etiqueta_velocidad.text = tr("HANGAR360_SPEED") % velocidad
	etiqueta_manguera.text = tr("HANGAR360_HOSE") % longitud
	etiqueta_descripcion.text = tr(descripcion_key)
	barra_tanque.value = capacidad
	barra_velocidad.value = velocidad
	barra_manguera.value = longitud

	var equipado: bool = id_modelo == id_equipado
	var desbloqueado: bool = _puntos_totales >= puntos_requeridos
	if equipado:
		etiqueta_desbloqueo.text = tr("HANGAR360_CURRENTLY_EQUIPPED")
		boton_equipo.text = tr("HANGAR360_EQUIPPED")
		boton_equipo.disabled = true
	elif desbloqueado:
		etiqueta_desbloqueo.text = tr("HANGAR360_UNLOCKED")
		boton_equipo.text = tr("HANGAR360_EQUIP")
		boton_equipo.disabled = not is_instance_valid(_progreso_piloto)
	else:
		var faltan: int = maxi(puntos_requeridos - _puntos_totales, 0)
		etiqueta_desbloqueo.text = tr("HANGAR360_LOCKED") % [
			_formatear_puntos(puntos_requeridos),
			_formatear_puntos(faltan),
		]
		boton_equipo.text = tr("HANGAR360_LOCKED_BUTTON")
		boton_equipo.disabled = true
	_actualizar_texto_boton_manguera(longitud)


func _actualizar_texto_boton_manguera(longitud: float) -> void:
	if _despliegue_objetivo > 0.5:
		boton_manguera.text = tr("HANGAR360_RETRACT_HOSE")
	else:
		boton_manguera.text = tr("HANGAR360_DEPLOY_HOSE") % int(roundf(longitud))


func _alternar_manguera(activada: bool) -> void:
	_despliegue_objetivo = 1.0 if activada else 0.0
	_actualizar_texto_boton_manguera(
		float(_modelo_actual.get("largo_manguera", 0.0))
	)
	if is_instance_valid(_tween_manguera):
		_tween_manguera.kill()
	_tween_manguera = create_tween()
	_tween_manguera.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween_manguera.tween_method(
		Callable(self, "_actualizar_pose_manguera"),
		_despliegue_actual,
		_despliegue_objetivo,
		1.35
	)


func _actualizar_pose_manguera(progreso: float) -> void:
	_despliegue_actual = clampf(progreso, 0.0, 1.0)
	if not is_instance_valid(_raiz_dron):
		return
	var longitud: float = float(_modelo_actual.get("largo_manguera", 12.0))
	var longitud_visible: float = lerpf(MANGUERA_RETRAIDA, longitud, _despliegue_actual)
	_raiz_dron.position.y = longitud_visible + ALTURA_CONECTOR_MANGUERA
	_distancia_objetivo = lerpf(
		DISTANCIA_CAMARA_CERCA,
		maxf(12.0, longitud * 1.22),
		_despliegue_actual
	)
	if is_instance_valid(_camera_rig):
		_camera_rig.position.y = lerpf(1.2, longitud * 0.52, _despliegue_actual)
	_actualizar_manguera(longitud_visible)


func _equipar_modelo() -> void:
	if not is_instance_valid(_progreso_piloto):
		push_error("No se puede equipar el dron: falta el autoload ProgresoPiloto.")
		return
	var resultado: bool = bool(
		_progreso_piloto.call("equipar_dron", str(_modelo_actual.get("id", "")))
	)
	if not resultado:
		push_error("No se pudo equipar el modelo seleccionado.")
		return
	_actualizar_ficha()


func _formatear_puntos(valor: int) -> String:
	var restante: String = str(maxi(valor, 0))
	var grupos: Array[String] = []
	while restante.length() > 3:
		grupos.push_front(restante.substr(restante.length() - 3, 3))
		restante = restante.substr(0, restante.length() - 3)
	grupos.push_front(restante)
	return ",".join(grupos)


func _volver_al_menu() -> void:
	_arrastrando = false
	var error_cambio: Error = get_tree().change_scene_to_file(RUTA_MENU)
	if error_cambio != OK:
		push_error("No se pudo volver al menú principal (error %d)." % error_cambio)


func _crear_escenario_3d() -> void:
	if not is_instance_valid(subviewport):
		push_error("El hangar no tiene un SubViewport 3D válido.")
		return
	subviewport.world_3d = World3D.new()
	_mundo = $Layout/Contenido/VisorPanel/MargenVisor/ColumnaVisor/ViewportContainer/SubViewport/HangarWorld as Node3D
	_material_manguera = _crear_material(
		Color(0.96, 0.42, 0.07, 1.0),
		0.2,
		0.36
	)
	_material_manguera_kevlar = _crear_material(
		Color(0.12, 0.13, 0.15, 1.0),
		0.35,
		0.4
	)
	_material_bandas = _crear_material(
		Color(1.0, 0.85, 0.1, 1.0),
		0.38,
		0.24,
		0.32
	)
	_material_metal = _crear_material(
		Color(0.47, 0.57, 0.65, 1.0),
		0.78,
		0.26
	)
	_material_seguridad = _crear_material(
		Color(1.0, 0.28, 0.08, 1.0),
		0.24,
		0.28,
		1.35
	)
	_crear_iluminacion()
	_crear_piso_y_marcas()
	_crear_pared_metrica()
	_crear_plataforma()
	_crear_manguera()
	_crear_camara_orbital()


func _crear_iluminacion() -> void:
	var entorno: WorldEnvironment = WorldEnvironment.new()
	var configuracion: Environment = Environment.new()
	configuracion.background_mode = Environment.BG_COLOR
	configuracion.background_color = Color(0.025, 0.055, 0.085, 1.0)
	configuracion.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	configuracion.ambient_light_color = Color(0.43, 0.58, 0.72, 1.0)
	configuracion.ambient_light_energy = 0.82
	configuracion.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	configuracion.tonemap_exposure = 1.08
	configuracion.glow_enabled = true
	configuracion.glow_intensity = 0.72
	configuracion.glow_strength = 1.15
	configuracion.glow_bloom = 0.08
	configuracion.glow_hdr_threshold = 0.9
	configuracion.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	entorno.environment = configuracion
	_mundo.add_child(entorno)

	var luz_principal: DirectionalLight3D = DirectionalLight3D.new()
	luz_principal.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	luz_principal.light_color = Color(0.78, 0.88, 1.0, 1.0)
	luz_principal.light_energy = 1.35
	luz_principal.shadow_enabled = true
	_mundo.add_child(luz_principal)

	var luz_relleno: DirectionalLight3D = DirectionalLight3D.new()
	luz_relleno.rotation_degrees = Vector3(-28.0, 142.0, 0.0)
	luz_relleno.light_color = Color(0.22, 0.76, 0.94, 1.0)
	luz_relleno.light_energy = 0.48
	_mundo.add_child(luz_relleno)

	var luz_calida: OmniLight3D = OmniLight3D.new()
	luz_calida.position = Vector3(0.0, 8.0, 2.0)
	luz_calida.light_color = Color(1.0, 0.38, 0.14, 1.0)
	luz_calida.light_energy = 2.8
	luz_calida.omni_range = 34.0
	_mundo.add_child(luz_calida)

	var luz_cian: OmniLight3D = OmniLight3D.new()
	luz_cian.position = Vector3(-6.0, 5.0, -4.0)
	luz_cian.light_color = Color(0.16, 0.72, 1.0, 1.0)
	luz_cian.light_energy = 1.6
	luz_cian.omni_range = 22.0
	_mundo.add_child(luz_cian)

	var foco_superior: SpotLight3D = SpotLight3D.new()
	foco_superior.position = Vector3(0.0, 18.0, 8.0)
	foco_superior.light_color = Color(0.78, 0.9, 1.0, 1.0)
	foco_superior.light_energy = 4.5
	foco_superior.spot_range = 48.0
	foco_superior.spot_angle = 52.0
	_mundo.add_child(foco_superior)
	foco_superior.look_at(Vector3.ZERO, Vector3.UP)


func _crear_piso_y_marcas() -> void:
	var material_piso: StandardMaterial3D = _crear_material(
		Color(0.075, 0.105, 0.13, 1.0),
		0.42,
		0.38
	)
	var piso: BoxMesh = BoxMesh.new()
	piso.size = Vector3(124.0, 0.3, 124.0)
	_agregar_malla(
		_mundo,
		piso,
		material_piso,
		Vector3(0.0, -0.17, 0.0)
	)

	var material_rejilla: StandardMaterial3D = _crear_material(
		Color(0.12, 0.25, 0.3, 1.0),
		0.1,
		0.58,
		0.32
	)
	var material_rejilla_mayor: StandardMaterial3D = _crear_material(
		Color(0.24, 0.38, 0.4, 1.0),
		0.18,
		0.52,
		0.68
	)
	var malla_rejilla: ImmediateMesh = ImmediateMesh.new()
	malla_rejilla.surface_begin(Mesh.PRIMITIVE_LINES, material_rejilla)
	for indice: int in range(-12, 13):
		var coordenada: float = float(indice) * 5.0
		malla_rejilla.surface_add_vertex(Vector3(coordenada, 0.012, -60.0))
		malla_rejilla.surface_add_vertex(Vector3(coordenada, 0.012, 60.0))
		malla_rejilla.surface_add_vertex(Vector3(-60.0, 0.012, coordenada))
		malla_rejilla.surface_add_vertex(Vector3(60.0, 0.012, coordenada))
	malla_rejilla.surface_end()
	var nodo_rejilla: MeshInstance3D = MeshInstance3D.new()
	nodo_rejilla.mesh = malla_rejilla
	_mundo.add_child(nodo_rejilla)

	var malla_anillos: ImmediateMesh = ImmediateMesh.new()
	malla_anillos.surface_begin(Mesh.PRIMITIVE_LINES, material_rejilla_mayor)
	for anillo: int in range(1, 13):
		var radio: float = float(anillo) * 5.0
		for segmento: int in range(SEGMENTOS_CIRCULO):
			var angulo_a: float = TAU * float(segmento) / float(SEGMENTOS_CIRCULO)
			var angulo_b: float = TAU * float(segmento + 1) / float(SEGMENTOS_CIRCULO)
			malla_anillos.surface_add_vertex(Vector3(
				cos(angulo_a) * radio,
				0.02,
				sin(angulo_a) * radio
			))
			malla_anillos.surface_add_vertex(Vector3(
				cos(angulo_b) * radio,
				0.02,
				sin(angulo_b) * radio
			))
	malla_anillos.surface_end()
	var nodo_anillos: MeshInstance3D = MeshInstance3D.new()
	nodo_anillos.mesh = malla_anillos
	_mundo.add_child(nodo_anillos)


func _crear_pared_metrica() -> void:
	var material_pared: StandardMaterial3D = _crear_material(
		Color(0.035, 0.065, 0.085, 1.0),
		0.12,
		0.88
	)
	var pared: BoxMesh = BoxMesh.new()
	pared.size = Vector3(124.0, 5.0, 0.32)
	_agregar_malla(
		_mundo,
		pared,
		material_pared,
		Vector3(0.0, 2.5, -61.7)
	)

	var material_marcas: StandardMaterial3D = _crear_material(
		Color(0.18, 0.48, 0.52, 1.0),
		0.2,
		0.48,
		0.46
	)
	var malla_marcas: ImmediateMesh = ImmediateMesh.new()
	malla_marcas.surface_begin(Mesh.PRIMITIVE_LINES, material_marcas)
	for marca: int in range(-12, 13):
		var x: float = float(marca) * 5.0
		malla_marcas.surface_add_vertex(Vector3(x, 0.05, -61.51))
		malla_marcas.surface_add_vertex(Vector3(x, 4.9, -61.51))
	for altura_marca: int in range(1, 5):
		var y: float = float(altura_marca)
		malla_marcas.surface_add_vertex(Vector3(-60.0, y, -61.51))
		malla_marcas.surface_add_vertex(Vector3(60.0, y, -61.51))
	malla_marcas.surface_end()
	var nodo_marcas: MeshInstance3D = MeshInstance3D.new()
	nodo_marcas.mesh = malla_marcas
	_mundo.add_child(nodo_marcas)

	for distancia: int in range(5, 61, 5):
		var rotulo: Label3D = Label3D.new()
		rotulo.text = "%d m" % distancia
		rotulo.position = Vector3(float(distancia), 4.2, -61.45)
		rotulo.font_size = 24
		rotulo.pixel_size = 0.012
		rotulo.modulate = Color(0.42, 0.84, 0.88, 1.0)
		rotulo.outline_size = 4
		rotulo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_mundo.add_child(rotulo)


func _crear_plataforma() -> void:
	_raiz_plataforma = Node3D.new()
	_raiz_plataforma.position.y = 0.15
	_mundo.add_child(_raiz_plataforma)
	var material_plataforma: StandardMaterial3D = _crear_material(
		Color(0.12, 0.18, 0.22, 1.0),
		0.62,
		0.36
	)
	var disco: CylinderMesh = CylinderMesh.new()
	disco.top_radius = RADIO_PLATAFORMA
	disco.bottom_radius = RADIO_PLATAFORMA
	disco.height = 0.22
	disco.radial_segments = 48
	_agregar_malla(
		_raiz_plataforma,
		disco,
		material_plataforma,
		Vector3.ZERO
	)
	var borde: TorusMesh = TorusMesh.new()
	borde.inner_radius = RADIO_PLATAFORMA - 0.045
	borde.outer_radius = RADIO_PLATAFORMA
	borde.rings = 48
	borde.ring_segments = 8
	_agregar_malla(
		_raiz_plataforma,
		borde,
		_material_seguridad,
		Vector3(0.0, 0.12, 0.0)
	)
	var marca_giratoria: BoxMesh = BoxMesh.new()
	marca_giratoria.size = Vector3(1.25, 0.035, 0.13)
	_agregar_malla(
		_raiz_plataforma,
		marca_giratoria,
		_material_seguridad,
		Vector3(1.65, 0.135, 0.0)
	)


func _crear_manguera() -> void:
	_nodo_manguera = MeshInstance3D.new()
	_nodo_manguera.name = "MangueraDesplegable"
	_malla_manguera = ImmediateMesh.new()
	_nodo_manguera.mesh = _malla_manguera
	_mundo.add_child(_nodo_manguera)

	_raiz_boquilla = Node3D.new()
	_raiz_boquilla.name = "BoquillaDeSuccion"
	_mundo.add_child(_raiz_boquilla)
	var cuerpo_boquilla: CylinderMesh = CylinderMesh.new()
	cuerpo_boquilla.top_radius = 0.095
	cuerpo_boquilla.bottom_radius = 0.075
	cuerpo_boquilla.height = 0.34
	cuerpo_boquilla.radial_segments = 12
	_agregar_malla(
		_raiz_boquilla,
		cuerpo_boquilla,
		_material_metal,
		Vector3(0.0, 0.19, 0.0)
	)
	var anillo_boquilla: CylinderMesh = CylinderMesh.new()
	anillo_boquilla.top_radius = 0.12
	anillo_boquilla.bottom_radius = 0.12
	anillo_boquilla.height = 0.055
	anillo_boquilla.radial_segments = 12
	_agregar_malla(
		_raiz_boquilla,
		anillo_boquilla,
		_material_seguridad,
		Vector3(0.0, 0.32, 0.0)
	)
	var cuello_boquilla: CylinderMesh = CylinderMesh.new()
	cuello_boquilla.top_radius = 0.075
	cuello_boquilla.bottom_radius = 0.055
	cuello_boquilla.height = 0.14
	cuello_boquilla.radial_segments = 16
	_agregar_malla(
		_raiz_boquilla,
		cuello_boquilla,
		_material_metal,
		Vector3(0.0, -0.10, 0.0)
	)
	var punta_oscura: CylinderMesh = CylinderMesh.new()
	punta_oscura.top_radius = 0.055
	punta_oscura.bottom_radius = 0.052
	punta_oscura.height = 0.04
	punta_oscura.radial_segments = 16
	_agregar_malla(
		_raiz_boquilla,
		punta_oscura,
		_material_manguera_kevlar,
		Vector3(0.0, -0.19, 0.0)
	)
	var barras_filtro: CylinderMesh = CylinderMesh.new()
	barras_filtro.top_radius = 0.006
	barras_filtro.bottom_radius = 0.006
	barras_filtro.height = 0.12
	barras_filtro.radial_segments = 6
	for indice: int in range(8):
		var angulo: float = TAU * float(indice) / 8.0
		_agregar_malla(
			_raiz_boquilla,
			barras_filtro,
			_material_metal,
			Vector3(cos(angulo) * 0.065, -0.08, sin(angulo) * 0.065)
		)


func _crear_camara_orbital() -> void:
	_camera_rig = Node3D.new()
	_camera_rig.position = Vector3(0.0, 1.2, 0.0)
	_camera_rig.rotation = Vector3(-_pitch, _yaw, 0.0)
	_mundo.add_child(_camera_rig)
	_camera = Camera3D.new()
	_camera.current = true
	_camera.fov = 52.0
	_camera.near = 0.08
	_camera.far = 220.0
	_camera.position = Vector3(0.0, 0.0, DISTANCIA_CAMARA_CERCA)
	_camera_rig.add_child(_camera)


func _construir_modelo_3d(id_modelo: String) -> void:
	if not is_instance_valid(_raiz_plataforma):
		return
	if is_instance_valid(_raiz_dron):
		_raiz_dron.queue_free()
	_raiz_dron = Node3D.new()
	_raiz_dron.name = "Dron_" + id_modelo
	_raiz_plataforma.add_child(_raiz_dron)
	var mat_carbono: StandardMaterial3D = _crear_material(
		Color(0.11, 0.13, 0.16), 0.65, 0.35
	)
	var mat_naranja: StandardMaterial3D = _crear_material(
		Color(0.96, 0.42, 0.07), 0.25, 0.30
	)
	var mat_metal: StandardMaterial3D = _crear_material(
		Color(0.55, 0.60, 0.66), 0.85, 0.25
	)
	var mat_cristal: StandardMaterial3D = _crear_material(
		Color(0.05, 0.12, 0.18), 0.9, 0.1
	)
	var mat_helice_disco: StandardMaterial3D = _crear_material(
		Color(0.75, 0.90, 1.0, 0.30), 0.05, 0.3
	)
	mat_helice_disco.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_helice_disco.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rotores.clear()
	_velocidades_rotor.clear()
	_material_led_azul = _crear_material(
		Color(0.18, 0.82, 1.0, 1.0),
		0.08,
		0.16,
		2.8
	)
	_material_led_rojo = _crear_material(
		Color(1.0, 0.12, 0.035, 1.0),
		0.04,
		0.18,
		2.2
	)
	var largo_tren: float = 1.8
	match id_modelo:
		"dji_agras_t40f":
			_crear_dji_agras(
				mat_carbono, mat_naranja, mat_metal, mat_helice_disco
			)
		"ehang_216f":
			largo_tren = 2.5
			_crear_ehang_216f(
				mat_carbono, mat_naranja, mat_metal, mat_cristal, mat_helice_disco
			)
		"walkera_v1100":
			largo_tren = 2.8
			_crear_walkera_v1100(
				mat_carbono, mat_naranja, mat_metal, mat_helice_disco
			)
		"guofei_x1200":
			largo_tren = 3.2
			_crear_guofei_x1200(
				mat_carbono, mat_naranja, mat_metal, mat_helice_disco
			)
		_:
			push_error("Modelo 3D de dron desconocido: %s." % id_modelo)
	_crear_tren_aterrizaje(mat_metal, largo_tren)
	_crear_acople_superior()
	_crear_balizas(mat_cristal)


func _crear_dji_agras(
	mat_carbono: StandardMaterial3D,
	mat_naranja: StandardMaterial3D,
	mat_metal: StandardMaterial3D,
	mat_helice_disco: StandardMaterial3D
) -> void:
	_agregar_caja(
		_raiz_dron,
		Vector3(1.25, 0.34, 0.82),
		mat_carbono,
		Vector3.ZERO
	)
	_agregar_esfera(
		_raiz_dron,
		Vector3(0.50, 0.16, 0.36),
		mat_naranja,
		Vector3(0.0, 0.25, 0.02),
		Vector3(-0.08, 0.0, 0.0)
	)
	_agregar_cilindro(
		_raiz_dron,
		0.30,
		1.0,
		mat_naranja,
		Vector3(0.0, -0.48, 0.0),
		Vector3(0.0, 0.0, PI * 0.5)
	)
	var posiciones_rotor: Array[Vector3] = [
		Vector3(-1.55, 0.08, -1.18),
		Vector3(1.55, 0.08, -1.18),
		Vector3(-1.55, 0.08, 1.18),
		Vector3(1.55, 0.08, 1.18),
	]
	for posicion_rotor: Vector3 in posiciones_rotor:
		_agregar_brazo(Vector3.ZERO, posicion_rotor, 0.16, mat_carbono)
		_crear_rotor(posicion_rotor, mat_metal, mat_helice_disco, false)


func _crear_ehang_216f(
	mat_carbono: StandardMaterial3D,
	mat_naranja: StandardMaterial3D,
	mat_metal: StandardMaterial3D,
	mat_cristal: StandardMaterial3D,
	mat_helice_disco: StandardMaterial3D
) -> void:
	_agregar_capsula(
		_raiz_dron,
		0.52,
		2.1,
		mat_naranja,
		Vector3(0.0, 0.08, 0.0),
		Vector3(1.0, 1.0, 1.0),
		Vector3(PI * 0.5, 0.0, 0.0)
	)
	_agregar_esfera(
		_raiz_dron,
		Vector3(0.45, 0.26, 0.11),
		mat_cristal,
		Vector3(0.0, 0.08, -0.90)
	)
	_agregar_caja(
		_raiz_dron,
		Vector3(0.70, 0.16, 1.35),
		mat_carbono,
		Vector3(0.0, -0.48, 0.0)
	)
	_agregar_cilindro(
		_raiz_dron,
		0.28,
		0.85,
		mat_naranja,
		Vector3(0.0, -0.66, 0.0),
		Vector3(0.0, 0.0, PI * 0.5)
	)
	var posiciones: Array[Vector3] = [
		Vector3(-1.42, 0.02, -0.92),
		Vector3(1.42, 0.02, -0.92),
		Vector3(-1.42, 0.02, 0.92),
		Vector3(1.42, 0.02, 0.92),
	]
	for posicion: Vector3 in posiciones:
		var inicio_brazo: Vector3 = Vector3(
			signf(posicion.x) * 0.42, posicion.y, posicion.z * 0.32
		)
		_agregar_brazo(inicio_brazo, posicion, 0.19, mat_carbono)
		_crear_rotor(posicion, mat_metal, mat_helice_disco, true)
	_crear_boquilla_frontal(mat_metal, mat_naranja, 1.55)


func _crear_walkera_v1100(
	mat_carbono: StandardMaterial3D,
	mat_naranja: StandardMaterial3D,
	mat_metal: StandardMaterial3D,
	mat_helice_disco: StandardMaterial3D
) -> void:
	_agregar_caja(
		_raiz_dron,
		Vector3(0.92, 0.48, 1.85),
		mat_carbono,
		Vector3.ZERO
	)
	_agregar_capsula(
		_raiz_dron,
		0.20,
		1.65,
		mat_naranja,
		Vector3(0.0, 0.27, 0.0),
		Vector3(0.55, 1.0, 0.7)
	)
	for indice_tanque: int in range(2):
		var lado: float = -1.0 if indice_tanque == 0 else 1.0
		_agregar_cilindro(
			_raiz_dron,
			0.27,
			0.76,
			mat_naranja,
			Vector3(lado * 0.63, -0.54, 0.0)
		)
	_agregar_caja(
		_raiz_dron,
		Vector3(0.16, 0.08, 1.45),
		mat_metal,
		Vector3(0.0, -0.36, 0.0)
	)
	for indice: int in range(6):
		var angulo: float = TAU * float(indice) / 6.0
		var posicion: Vector3 = Vector3(
			cos(angulo) * 2.45, 0.08, sin(angulo) * 2.45
		)
		var inicio: Vector3 = Vector3(
			cos(angulo) * 0.56, 0.0, sin(angulo) * 0.56
		)
		_agregar_brazo(inicio, posicion, 0.20, mat_carbono)
		_crear_rotor(posicion, mat_metal, mat_helice_disco, false)


func _crear_guofei_x1200(
	mat_carbono: StandardMaterial3D,
	mat_naranja: StandardMaterial3D,
	mat_metal: StandardMaterial3D,
	mat_helice_disco: StandardMaterial3D
) -> void:
	var chasis_octal: CylinderMesh = CylinderMesh.new()
	chasis_octal.top_radius = 1.0
	chasis_octal.bottom_radius = 1.0
	chasis_octal.height = 0.52
	chasis_octal.radial_segments = 8
	_agregar_malla(
		_raiz_dron,
		chasis_octal,
		mat_carbono,
		Vector3.ZERO
	)
	_agregar_esfera(
		_raiz_dron,
		Vector3(0.78, 0.27, 0.78),
		mat_naranja,
		Vector3(0.0, 0.35, 0.0)
	)
	for indice_tanque: int in range(2):
		var lado: float = -1.0 if indice_tanque == 0 else 1.0
		_agregar_cilindro(
			_raiz_dron,
			0.40,
			0.92,
			mat_naranja,
			Vector3(lado * 0.58, -0.72, 0.0)
		)
		_agregar_cilindro(
			_raiz_dron,
			0.13,
			0.22,
			mat_metal,
			Vector3(lado * 0.58, -1.28, -0.10)
		)
	for indice: int in range(8):
		var angulo: float = TAU * float(indice) / 8.0
		var posicion: Vector3 = Vector3(
			cos(angulo) * 3.05, 0.08, sin(angulo) * 3.05
		)
		var inicio: Vector3 = Vector3(
			cos(angulo) * 0.84, 0.0, sin(angulo) * 0.84
		)
		_agregar_brazo(
			inicio, posicion, 0.24,
			mat_naranja if indice % 2 == 0 else mat_carbono
		)
		_crear_rotor(posicion, mat_metal, mat_helice_disco, false)


func _crear_rotor(
	posicion: Vector3,
	mat_metal: StandardMaterial3D,
	mat_helice_disco: StandardMaterial3D,
	coaxial: bool
) -> void:
	_agregar_cilindro(
		_raiz_dron,
		0.13,
		0.20,
		mat_metal,
		posicion + Vector3(0.0, 0.05, 0.0)
	)
	_crear_disco_rotor(
		posicion + Vector3(0.0, 0.18, 0.0),
		mat_metal,
		mat_helice_disco
	)
	if coaxial:
		_agregar_cilindro(
			_raiz_dron,
			0.11,
			0.16,
			mat_metal,
			posicion + Vector3(0.0, 0.39, 0.0)
		)
		_crear_disco_rotor(
			posicion + Vector3(0.0, 0.52, 0.0),
			mat_metal,
			mat_helice_disco
		)


func _crear_disco_rotor(
	posicion: Vector3,
	mat_metal: StandardMaterial3D,
	mat_helice_disco: StandardMaterial3D
) -> void:
	var rotor: Node3D = Node3D.new()
	rotor.position = posicion
	_raiz_dron.add_child(rotor)
	_rotores.append(rotor)
	_velocidades_rotor.append(2.4 if _rotores.size() % 2 == 0 else -2.4)

	var disco: CylinderMesh = CylinderMesh.new()
	disco.height = 0.012
	disco.top_radius = 0.55
	disco.bottom_radius = 0.55
	disco.radial_segments = 32
	_agregar_malla(
		rotor, disco, mat_helice_disco, Vector3(0.0, 0.025, 0.0)
	)

	var aspa: CapsuleMesh = CapsuleMesh.new()
	aspa.radius = 0.025
	aspa.height = 0.92
	aspa.radial_segments = 8
	aspa.rings = 4
	_agregar_malla(
		rotor,
		aspa,
		mat_helice_disco,
		Vector3(0.0, 0.036, 0.0),
		Vector3(0.0, 0.0, PI * 0.5)
	)

	var aro: TorusMesh = TorusMesh.new()
	aro.inner_radius = 0.55
	aro.outer_radius = 0.59
	aro.rings = 24
	aro.ring_segments = 8
	_agregar_malla(
		rotor, aro, mat_metal, Vector3(0.0, 0.025, 0.0)
	)


func _crear_tren_aterrizaje(
	mat_metal: StandardMaterial3D,
	ancho_tren: float
) -> void:
	for indice: int in range(2):
		var lado: float = -1.0 if indice == 0 else 1.0
		var z: float = lado * 0.42
		_agregar_cilindro(
			_raiz_dron,
			0.04,
			ancho_tren,
			mat_metal,
			Vector3(0.0, -0.88, z),
			Vector3(0.0, 0.0, PI * 0.5)
		)
		for x_sign: float in [-1.0, 1.0]:
			var inicio: Vector3 = Vector3(x_sign * 0.28, -0.36, z * 0.72)
			var fin: Vector3 = Vector3(x_sign * 0.42, -0.84, z)
			_agregar_tubo_entre(_raiz_dron, inicio, fin, 0.035, mat_metal)


func _crear_boquilla_frontal(
	mat_metal: StandardMaterial3D,
	mat_naranja: StandardMaterial3D,
	longitud: float
) -> void:
	var inicio: Vector3 = Vector3(0.0, -0.35, -0.45)
	var fin: Vector3 = Vector3(0.0, -0.35, -longitud)
	_agregar_tubo_entre(_raiz_dron, inicio, fin, 0.055, mat_metal)
	_agregar_cilindro(
		_raiz_dron,
		0.09,
		0.14,
		mat_naranja,
		fin,
		Vector3(PI * 0.5, 0.0, 0.0)
	)


func _crear_balizas(mat_cristal: StandardMaterial3D) -> void:
	_agregar_esfera(
		_raiz_dron,
		Vector3(0.18, 0.14, 0.12),
		mat_cristal,
		Vector3(0.0, -0.10, -0.52)
	)
	_agregar_esfera(
		_raiz_dron,
		Vector3(0.065, 0.065, 0.04),
		_material_led_azul,
		Vector3(0.0, -0.10, -0.64)
	)
	var mat_led_verde: StandardMaterial3D = _crear_material(
		Color(0.12, 1.0, 0.35), 0.0, 0.2, 2.2
	)
	var mat_led_blanco: StandardMaterial3D = _crear_material(
		Color(0.92, 0.98, 1.0), 0.0, 0.2, 1.8
	)
	_agregar_esfera(
		_raiz_dron,
		Vector3(0.065, 0.065, 0.04),
		_material_led_rojo,
		Vector3(-0.48, 0.12, 0.0)
	)
	_agregar_esfera(
		_raiz_dron,
		Vector3(0.065, 0.065, 0.04),
		mat_led_verde,
		Vector3(0.48, 0.12, 0.0)
	)
	_agregar_esfera(
		_raiz_dron,
		Vector3(0.065, 0.065, 0.04),
		mat_led_blanco,
		Vector3(0.0, 0.12, 0.62)
	)
	var luz_posicion: OmniLight3D = OmniLight3D.new()
	luz_posicion.position = Vector3(0.0, -0.08, -0.48)
	luz_posicion.light_color = Color(0.22, 0.72, 1.0, 1.0)
	luz_posicion.light_energy = 0.42
	luz_posicion.omni_range = 1.6
	_raiz_dron.add_child(luz_posicion)


func _crear_acople_superior() -> void:
	_agregar_cilindro(
		_raiz_dron,
		0.13,
		0.22,
		_material_metal,
		Vector3(0.0, -0.34, 0.0)
	)
	_agregar_cilindro(
		_raiz_dron,
		0.18,
		0.045,
		_material_metal,
		Vector3(0.0, -0.47, 0.0)
	)
	var anillo_seguridad: TorusMesh = TorusMesh.new()
	anillo_seguridad.inner_radius = 0.135
	anillo_seguridad.outer_radius = 0.175
	anillo_seguridad.rings = 24
	anillo_seguridad.ring_segments = 8
	_agregar_malla(
		_raiz_dron,
		anillo_seguridad,
		_material_seguridad,
		Vector3(0.0, -0.50, 0.0)
	)
	_agregar_cilindro(
		_raiz_dron,
		0.075,
		0.16,
		_material_metal,
		Vector3(0.0, -0.59, 0.0)
	)


func _agregar_brazo(
	inicio: Vector3,
	fin: Vector3,
	ancho: float,
	material: StandardMaterial3D
) -> void:
	_agregar_tubo_entre(_raiz_dron, inicio, fin, ancho * 0.5, material)


func _agregar_tubo_entre(
	padre: Node3D,
	inicio: Vector3,
	fin: Vector3,
	radio: float,
	material: StandardMaterial3D
) -> MeshInstance3D:
	var diferencia: Vector3 = fin - inicio
	var tubo: MeshInstance3D = _agregar_cilindro(
		padre,
		radio,
		diferencia.length(),
		material,
		(inicio + fin) * 0.5
	)
	tubo.quaternion = Quaternion(Vector3.UP, diferencia.normalized())
	return tubo


func _agregar_caja(
	padre: Node3D,
	tamano: Vector3,
	material: StandardMaterial3D,
	posicion: Vector3,
	rotacion: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var malla: BoxMesh = BoxMesh.new()
	malla.size = tamano
	return _agregar_malla(padre, malla, material, posicion, rotacion)


func _agregar_cilindro(
	padre: Node3D,
	radio: float,
	altura: float,
	material: StandardMaterial3D,
	posicion: Vector3,
	rotacion: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var malla: CylinderMesh = CylinderMesh.new()
	malla.top_radius = radio
	malla.bottom_radius = radio
	malla.height = altura
	malla.radial_segments = 24
	return _agregar_malla(padre, malla, material, posicion, rotacion)


func _agregar_esfera(
	padre: Node3D,
	escala: Vector3,
	material: StandardMaterial3D,
	posicion: Vector3,
	rotacion: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var malla: SphereMesh = SphereMesh.new()
	malla.radius = 1.0
	malla.height = 2.0
	malla.radial_segments = 24
	malla.rings = 12
	var instancia: MeshInstance3D = _agregar_malla(
		padre, malla, material, posicion, rotacion
	)
	instancia.scale = escala
	return instancia


func _agregar_capsula(
	padre: Node3D,
	radio: float,
	altura: float,
	material: StandardMaterial3D,
	posicion: Vector3,
	escala: Vector3 = Vector3.ONE,
	rotacion: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var malla: CapsuleMesh = CapsuleMesh.new()
	malla.radius = radio
	malla.height = altura
	malla.radial_segments = 20
	malla.rings = 8
	var instancia: MeshInstance3D = _agregar_malla(
		padre, malla, material, posicion, rotacion
	)
	instancia.scale = escala
	return instancia


func _agregar_malla(
	padre: Node3D,
	malla: Mesh,
	material: StandardMaterial3D,
	posicion: Vector3,
	rotacion: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var instancia: MeshInstance3D = MeshInstance3D.new()
	instancia.mesh = malla
	instancia.material_override = material
	instancia.position = posicion
	instancia.rotation = rotacion
	instancia.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	padre.add_child(instancia)
	return instancia


func _crear_material(
	color: Color,
	metalico: float,
	rugosidad: float,
	emision: float = 0.0
) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metalico
	material.roughness = rugosidad
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emision > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = emision
	return material


func _actualizar_manguera(longitud: float) -> void:
	if (
		not is_instance_valid(_malla_manguera)
		or not is_instance_valid(_raiz_dron)
		or not is_instance_valid(_raiz_boquilla)
	):
		return
	var inicio: Vector3 = _raiz_dron.to_global(
		Vector3(0.0, -ALTURA_CONECTOR_MANGUERA, 0.0)
	)
	var fin: Vector3 = Vector3(0.0, ALTURA_BOQUILLA, 0.0)
	var segmentos: int = clampi(
		ceili(longitud / PASO_MANGUERA),
		8,
		48
	)
	var puntos: Array[Vector3] = []
	var amplitud: float = 0.30 * _despliegue_actual
	for indice: int in range(segmentos + 1):
		var t: float = float(indice) / float(segmentos)
		var punto: Vector3 = _punto_manguera(inicio, fin, t, amplitud)
		puntos.append(punto)

	_malla_manguera.clear_surfaces()
	_dibujar_tubo(puntos, 0.065, segmentos)
	_dibujar_bandas_tubo(puntos, segmentos)
	_raiz_boquilla.position = fin


func _punto_manguera(
	inicio: Vector3,
	fin: Vector3,
	progreso: float,
	amplitud: float
) -> Vector3:
	var x: float = sin(progreso * PI) * amplitud
	var z: float = sin(progreso * TAU) * amplitud * 0.32
	return Vector3(
		lerpf(inicio.x, fin.x, progreso) + x,
		lerpf(inicio.y, fin.y, progreso),
		lerpf(inicio.z, fin.z, progreso) + z
	)


func _dibujar_tubo(
	puntos: Array[Vector3],
	radio: float,
	segmentos: int
) -> void:
	if (
		not is_instance_valid(_malla_manguera)
		or not is_instance_valid(_material_manguera)
		or not is_instance_valid(_material_manguera_kevlar)
	):
		return
	var materiales: Array[StandardMaterial3D] = [
		_material_manguera,
		_material_manguera_kevlar,
	]
	for acabado: int in range(materiales.size()):
		_malla_manguera.surface_begin(
			Mesh.PRIMITIVE_TRIANGLES,
			materiales[acabado]
		)
		for segmento: int in range(acabado, segmentos, 2):
			var tangente: Vector3 = (
				puntos[segmento + 1] - puntos[segmento]
			).normalized()
			var eje_u: Vector3 = tangente.cross(Vector3.FORWARD).normalized()
			if eje_u.length_squared() < 0.01:
				eje_u = tangente.cross(Vector3.RIGHT).normalized()
			var eje_v: Vector3 = tangente.cross(eje_u).normalized()
			for lado: int in range(LADOS_MANGUERA):
				var angulo_a: float = TAU * float(lado) / float(LADOS_MANGUERA)
				var angulo_b: float = (
					TAU * float(lado + 1) / float(LADOS_MANGUERA)
				)
				var radial_a: Vector3 = eje_u * cos(angulo_a) + eje_v * sin(angulo_a)
				var radial_b: Vector3 = eje_u * cos(angulo_b) + eje_v * sin(angulo_b)
				var punto_a: Vector3 = puntos[segmento] + radial_a * radio
				var punto_b: Vector3 = puntos[segmento] + radial_b * radio
				var punto_c: Vector3 = puntos[segmento + 1] + radial_b * radio
				var punto_d: Vector3 = puntos[segmento + 1] + radial_a * radio
				var normal: Vector3 = (radial_a + radial_b).normalized()
				_agregar_cuadrilatero(
					_malla_manguera,
					punto_a,
					punto_b,
					punto_c,
					punto_d,
					normal
				)
		_malla_manguera.surface_end()


func _dibujar_bandas_tubo(puntos: Array[Vector3], segmentos: int) -> void:
	if not is_instance_valid(_material_bandas):
		return
	_malla_manguera.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material_bandas)
	for segmento: int in range(5, segmentos, 5):
		var centro: Vector3 = puntos[segmento]
		var tangente: Vector3 = (
			puntos[mini(segmento + 1, puntos.size() - 1)]
			- puntos[maxi(segmento - 1, 0)]
		).normalized()
		var eje_u: Vector3 = tangente.cross(Vector3.FORWARD).normalized()
		if eje_u.length_squared() < 0.01:
			eje_u = tangente.cross(Vector3.RIGHT).normalized()
		var eje_v: Vector3 = tangente.cross(eje_u).normalized()
		var borde_a: Vector3 = centro - tangente * 0.035
		var borde_b: Vector3 = centro + tangente * 0.035
		for lado: int in range(LADOS_MANGUERA):
			var angulo_a: float = TAU * float(lado) / float(LADOS_MANGUERA)
			var angulo_b: float = TAU * float(lado + 1) / float(LADOS_MANGUERA)
			var radial_a: Vector3 = eje_u * cos(angulo_a) + eje_v * sin(angulo_a)
			var radial_b: Vector3 = eje_u * cos(angulo_b) + eje_v * sin(angulo_b)
			var punto_a: Vector3 = borde_a + radial_a * 0.078
			var punto_b: Vector3 = borde_a + radial_b * 0.078
			var punto_c: Vector3 = borde_b + radial_b * 0.078
			var punto_d: Vector3 = borde_b + radial_a * 0.078
			var normal: Vector3 = (radial_a + radial_b).normalized()
			_agregar_cuadrilatero(
				_malla_manguera,
				punto_a,
				punto_b,
				punto_c,
				punto_d,
				normal
			)
	_malla_manguera.surface_end()


func _agregar_cuadrilatero(
	malla: ImmediateMesh,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	normal: Vector3
) -> void:
	var normal_normalizada: Vector3 = normal.normalized()
	malla.surface_set_normal(normal_normalizada)
	malla.surface_add_vertex(a)
	malla.surface_set_normal(normal_normalizada)
	malla.surface_add_vertex(b)
	malla.surface_set_normal(normal_normalizada)
	malla.surface_add_vertex(c)
	malla.surface_set_normal(normal_normalizada)
	malla.surface_add_vertex(a)
	malla.surface_set_normal(normal_normalizada)
	malla.surface_add_vertex(c)
	malla.surface_set_normal(normal_normalizada)
	malla.surface_add_vertex(d)
