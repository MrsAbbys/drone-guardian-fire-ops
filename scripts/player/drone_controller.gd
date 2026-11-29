extends CharacterBody3D

signal agua_cambiada(cantidad: float)

const INTERVALO_CACHE_PUNTERIA_MS: int = 100
const INTERVALO_GUIA_PUNTERIA: float = 0.5
const RETRASO_INTERPOLACION_MS: int = 100
const UMBRAL_CORRECCION_METROS: float = 3.0
const INTERVALO_INTENCION_AGUA: float = 0.1
const FACTOR_INTENSIDAD_AGUA: float = 0.6
const INTENSIDAD_MAXIMA_HABILIDAD_AGUA: float = 30.0
const DANO_EXTINCION_POR_SEGUNDO: float = 55.0
const ALTURA_MAXIMA_DETECCION_LLUVIAS: float = 120.0
const MANGUERA_SCRIPT: Script = preload("res://scripts/player/drone_hose.gd")
const RADIO_ATERRIZAJE_BASE: float = 4.5
const ALTURA_MAXIMA_ATERRIZAJE: float = 1.8
const VELOCIDAD_MAXIMA_ATERRIZAJE: float = 1.25
const RUTAS_ROLES: Dictionary = {
	"cisterna": "res://data/roles/cisterna.tres",
	"explorador": "res://data/roles/explorador.tres",
	"tactico": "res://data/roles/tactico.tres",
}

@export_group("Vuelo")
@export var rol_predeterminado: DroneRole = preload("res://data/roles/explorador.tres")
@export var escala_dron: float = 1.0
@export var velocidad_base: float = 16.0
@export var bonificacion_sin_carga: float = 3.0
@export var incremento_velocidad_por_arbol: float = 0.6
@export var velocidad_maxima: float = 32.0
@export var velocidad_vertical: float = 9.0
@export var aceleracion: float = 10.0
@export var mouse_sensitivity: float = 0.0022

@export_group("Agua y sistemas")
@export var agua_maxima: float = 50.0:
	set(value):
		agua_maxima = maxf(value, 0.0)
		agua_actual = clampf(agua_actual, 0.0, agua_maxima)
@export var agua_actual: float = 0.0:
	set(value):
		agua_actual = clampf(value, 0.0, agua_maxima)
@export var gasto_por_segundo: float = 5.0
@export var recarga_por_segundo: float = 25.0
@export var potencia_chorro: float = 10.0
@export var alcance_chorro: float = 25.0:
	set(value):
		alcance_chorro = maxf(value, 0.1)
		_actualizar_visual_chorro()
@export var radio_chorro_base: float = 1.6
@export var ensanche_chorro: float = 0.06
@export var max_health: float = 100.0
@export_range(2.0, 60.0, 0.5) var longitud_manguera_maxima: float = 12.0

const ALTURA_MINIMA_LLUVIAS: float = 5.0
const ALTURA_OPTIMA_LLUVIAS: float = 16.0
const ALTURA_MAXIMA_LLUVIAS: float = 48.0
const RADIO_MINIMO_LLUVIAS: float = 5.0

@export_group("Efectos de recarga")
@export_range(128, 1200, 32) var cantidad_gotas_sifon: int = 480
@export_range(0.4, 2.5, 0.1) var vida_gotas_sifon: float = 1.2
@export_range(0.04, 0.2, 0.01) var radio_gotas_sifon: float = 0.09
@export_range(2.0, 20.0, 0.5) var velocidad_gotas_sifon: float = 8.5
@export_range(64, 800, 16) var cantidad_spray_superficie: int = 240
@export_range(0.3, 1.5, 0.1) var vida_spray_superficie: float = 0.8
@export_range(0.03, 0.16, 0.01) var radio_spray_superficie: float = 0.07
@export_range(1.0, 12.0, 0.5) var velocidad_spray_superficie: float = 4.0
@export_range(5.0, 50.0, 1.0) var velocidad_emision_referencia: float = 25.0
@export_range(0.1, 1.0, 0.05) var emision_minima_recarga: float = 0.3
@export_flags_3d_physics var mascara_raycast_agua: int = 1
@export_range(0.1, 3.0, 0.1) var duracion_onda_recarga: float = 1.2
@export_range(0.2, 3.0, 0.1) var escala_maxima_onda_recarga: float = 1.6
@export var color_onda_recarga: Color = Color(0.28, 0.76, 1.0, 0.7)
@export_range(1.0, 12.0, 0.5) var frecuencia_parpadeo_led_recarga: float = 4.0
@export_range(0.5, 8.0, 0.1) var energia_led_recarga: float = 4.5
@export_range(0.0, 2.0, 0.1) var energia_led_reposo: float = 0.2

var current_water: float:
	get:
		return agua_actual
	set(value):
		agua_actual = value

var water_tank_capacity: float:
	get:
		return agua_maxima

var current_health: float = 100.0
var is_near_water_source: bool = false
var is_near_refill_station: bool = false
var is_near_river_water: bool = false
var is_refilling: bool = false
var is_discharging: bool = false
var is_mouse_captured: bool = true
var _menu_pausa_abierto: bool = false
var mouse_input: Vector2 = Vector2.ZERO
var idle_timer: float = 0.0
var collision_cooldown: float = 0.0
var wasted_water_time: float = 0.0
var flight_time: float = 0.0
var arboles_apagados: int = 0
var rol_actual: DroneRole
var terrain_generator: Node3D

var velocidad: float:
	get:
		return minf(velocidad_base + arboles_apagados * incremento_velocidad_por_arbol, velocidad_maxima)

var velocidad_sin_carga: float:
	get:
		return minf(velocidad_base + bonificacion_sin_carga + arboles_apagados * incremento_velocidad_por_arbol, velocidad_maxima)

@onready var model: Node3D = $Modelo
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var pivot: Node3D = $CameraPivot
@onready var cam: Camera3D = $CameraPivot/SpringArm3D/Camera3D

var _raiz_modelo_visual: Node3D
var hud_node: CanvasLayer
var wildfire_node: Node3D
var helipad_node: Node3D
var fire_manager: Node
var rotors: Array[Node3D] = []
var tank_fills: Array[MeshInstance3D] = []
var refill_particles: GPUParticles3D
var surface_spray_particles: GPUParticles3D
var refill_waves: Array[MeshInstance3D] = []
var refill_wave_materials: Array[StandardMaterial3D] = []
var water_stream: GPUParticles3D
var water_jet_core: MeshInstance3D
var manguera_succion: Node3D
var _manguera_toca_agua: bool = false
var bombeo_continuo_activo: bool = false
var manguera_fuera_alcance: bool = false
var _objetivo_bombeo_actual: Node3D
var _posicion_objetivo_bombeo: Vector3 = Vector3.ZERO
var _hay_objetivo_bombeo: bool = false
var _cache_objetivo_bombeo: Dictionary = {}
var _proxima_busqueda_bombeo_ms: int = 0
var apuntando_fuego_fuera_de_alcance: bool = false
var cache_info_punteria: Dictionary = {}
var objetivo_alcanzable_cache: Node3D
var ultima_actualizacion_punteria_ms: int = -100
var tiempo_guia_punteria: float = 0.0
var nozzle: Node3D
var blue_led: OmniLight3D
var red_led: OmniLight3D
var blue_led_lens: MeshInstance3D
var red_led_lens: MeshInstance3D
var empty_water_warning_sent: bool = false
var fov_tween: Tween
var fov_is_fast: bool = false
var base_camera_fov: float = 72.0
var speed_flash_timer: float = 0.0
var recarga_solicitada: bool = false
var apuntamiento_vertical: float = 0.0
var _entrada_red: Vector2 = Vector2.ZERO
var _entrada_vertical_red: float = 0.0
var _mouse_red: Vector2 = Vector2.ZERO
var _rociado_solicitado: bool = false
var _direccion_rociado: Vector3 = Vector3.FORWARD
var _recarga_solicitada_anterior: bool = false
var _rociado_solicitado_anterior: bool = false
var _tiempo_intencion_agua: float = 0.0
var _posicion_predicha: Vector3 = Vector3.ZERO
var _rotacion_predicha: Vector3 = Vector3.ZERO
var _apuntamiento_predicho: float = 0.0
var _historial_posiciones: Array[Vector3] = []
var _historial_rotaciones: Array[Vector3] = []
var _historial_tiempos_ms: PackedInt64Array = PackedInt64Array()
var _historial_apuntamientos: PackedFloat32Array = PackedFloat32Array()
var _tiempo_aplicar_agua: float = 0.0
var _agua_pendiente_rociado: float = 0.0
var _proxima_habilidad_ms: int = 0
var _proximo_retardante_ms: int = 0
var _tiempo_desperdicio_continuo: float = 0.0

func _ready() -> void:
	add_to_group("jugador")
	var es_autoridad_local := is_multiplayer_authority()
	if es_autoridad_local:
		mouse_sensitivity = GraphicsSettings.sensibilidad_mouse
		GraphicsSettings.sensibilidad_mouse_cambiada.connect(_al_cambiar_sensibilidad_mouse)
	current_health = max_health
	crear_modelo()
	_crear_manguera_succion()
	crear_efectos()
	_cargar_rol_inicial()
	model.scale = Vector3.ONE * maxf(escala_dron, 0.1)
	_configurar_colision()
	_actualizar_visual_chorro()
	if es_autoridad_local:
		base_camera_fov = cam.fov
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		cam.current = true
		_posicion_predicha = global_position
		_rotacion_predicha = global_rotation
		_apuntamiento_predicho = pivot.rotation.x
	else:
		cam.current = false
		if is_instance_valid(cam) and is_instance_valid(cam.get_parent()):
			cam.get_parent().queue_free()
		var crosshair := get_node_or_null("TacticalCrosshair")
		if is_instance_valid(crosshair):
			crosshair.queue_free()
	wildfire_node = get_tree().get_first_node_in_group("wildfire_zone") as Node3D
	helipad_node = get_tree().get_first_node_in_group("base_helipad") as Node3D
	terrain_generator = get_tree().root.find_child("MountainTerrain", true, false) as Node3D
	fire_manager = get_tree().get_first_node_in_group("fire_manager")
	if es_autoridad_local:
		hud_node = get_tree().get_first_node_in_group("tactical_hud") as CanvasLayer
		if is_instance_valid(fire_manager) and fire_manager.has_signal("arbol_apagado"):
			fire_manager.connect("arbol_apagado", _on_tree_extinguished)
		if _hud_vigente() and hud_node.has_method("registrar_dron_local"):
			hud_node.call_deferred("registrar_dron_local", self)
		if (
			_hud_vigente()
			and hud_node.has_method("configurar_rol_dron")
			and is_instance_valid(rol_actual)
		):
			hud_node.call_deferred("configurar_rol_dron", rol_actual.identificador)
	_actualizar_nivel_tanques()


func _exit_tree() -> void:
	if GraphicsSettings.sensibilidad_mouse_cambiada.is_connected(_al_cambiar_sensibilidad_mouse):
		GraphicsSettings.sensibilidad_mouse_cambiada.disconnect(_al_cambiar_sensibilidad_mouse)
	if (
		is_instance_valid(fire_manager)
		and fire_manager.has_signal("arbol_apagado")
		and fire_manager.is_connected("arbol_apagado", _on_tree_extinguished)
	):
		fire_manager.disconnect("arbol_apagado", _on_tree_extinguished)
	if is_instance_valid(fov_tween) and fov_tween.is_running():
		fov_tween.kill()
	if _hud_vigente() and hud_node.has_method("desregistrar_dron_local"):
		hud_node.call("desregistrar_dron_local", self)
	hud_node = null
	if is_instance_valid(manguera_succion):
		manguera_succion.queue_free()
	manguera_succion = null
	_manguera_toca_agua = false
	fire_manager = null
	wildfire_node = null
	helipad_node = null
	objetivo_alcanzable_cache = null
	cache_info_punteria.clear()
	rotors.clear()
	tank_fills.clear()
	refill_waves.clear()
	refill_wave_materials.clear()


func _hud_vigente() -> bool:
	if not is_instance_valid(hud_node) or hud_node.is_queued_for_deletion():
		hud_node = null
		return false
	return true


func _notification(what: int) -> void:
	if (
		what == NOTIFICATION_APPLICATION_FOCUS_IN
		and is_multiplayer_authority()
		and not _menu_pausa_abierto
	):
		is_mouse_captured = true
		mouse_input = Vector2.ZERO
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _cargar_rol_inicial() -> void:
	var rol_id := str(get_meta("rol_dron", "explorador"))
	var datos_jugador: Dictionary = NetworkManager.jugadores.get(get_multiplayer_authority(), {})
	if not datos_jugador.is_empty():
		rol_id = str(datos_jugador.get("rol_dron", rol_id))
	var ruta: String = str(RUTAS_ROLES.get(rol_id, ""))
	var recurso: Resource = ResourceLoader.load(ruta) if not ruta.is_empty() else null
	var rol := recurso as DroneRole
	if not is_instance_valid(rol):
		rol = rol_predeterminado
	if not is_instance_valid(rol):
		push_error("No se pudo cargar un recurso DroneRole para el dron.")
		return
	aplicar_rol(rol)

func aplicar_rol(rol: DroneRole) -> void:
	if not is_instance_valid(rol):
		push_error("No se puede aplicar un rol de dron nulo.")
		return
	rol_actual = rol
	agua_maxima = maxf(rol.agua_maxima, 0.0)
	gasto_por_segundo = maxf(rol.gasto_por_segundo, 0.0)
	recarga_por_segundo = maxf(rol.recarga_por_segundo, 0.0)
	velocidad_base = maxf(rol.velocidad_base, 0.0)
	velocidad_maxima = maxf(rol.velocidad_maxima, velocidad_base)
	alcance_chorro = maxf(rol.alcance_chorro, 0.1)
	radio_chorro_base = maxf(rol.ancho_chorro * 0.5, 0.1)
	potencia_chorro = maxf(rol.potencia_chorro, 0.0)
	escala_dron = maxf(rol.escala_modelo, 0.1)
	if is_instance_valid(model):
		model.scale = Vector3.ONE * escala_dron
		_aplicar_color_equipo(rol.color_equipo)
		_configurar_colision()
	_actualizar_visual_chorro()

func aplicar_modelo_catalogo(datos: Dictionary) -> bool:
	var id_variant: Variant = datos.get("id")
	var capacidad_variant: Variant = datos.get("capacidad_tanque")
	var velocidad_variant: Variant = datos.get("velocidad_max")
	var manguera_variant: Variant = datos.get("largo_manguera")
	if (
		typeof(id_variant) != TYPE_STRING
		or (typeof(capacidad_variant) != TYPE_FLOAT and typeof(capacidad_variant) != TYPE_INT)
		or (typeof(velocidad_variant) != TYPE_FLOAT and typeof(velocidad_variant) != TYPE_INT)
		or (typeof(manguera_variant) != TYPE_FLOAT and typeof(manguera_variant) != TYPE_INT)
	):
		push_error("El catálogo contiene datos inválidos para el dron equipado.")
		return false
	var id_modelo: String = str(id_variant)
	if not [
		"dji_agras_t40f",
		"ehang_216f",
		"walkera_v1100",
		"guofei_x1200",
	].has(id_modelo):
		push_error("El catálogo contiene un modelo visual desconocido: %s." % id_modelo)
		return false
	var capacidad: float = float(capacidad_variant)
	var velocidad_kmh: float = float(velocidad_variant)
	var largo_manguera: float = float(manguera_variant)
	if (
		not is_finite(capacidad)
		or not is_finite(velocidad_kmh)
		or not is_finite(largo_manguera)
		or capacidad <= 0.0
		or velocidad_kmh <= 0.0
		or largo_manguera < 2.0
		or largo_manguera > 60.0
	):
		push_error("Las estadísticas del dron equipado están fuera de rango.")
		return false
	if (
		not is_instance_valid(manguera_succion)
		or manguera_succion.is_queued_for_deletion()
		or not manguera_succion.has_method("configurar")
	):
		push_error("No se pudo aplicar el dron equipado: falta el componente de manguera.")
		return false

	agua_maxima = capacidad
	agua_actual = 0.0
	velocidad_base = velocidad_kmh / 3.6
	velocidad_maxima = velocidad_base
	longitud_manguera_maxima = largo_manguera
	manguera_succion.call(
		"configurar",
		longitud_manguera_maxima,
		not NetworkManager.es_servidor_headless()
	)
	crear_modelo(id_modelo)
	if is_instance_valid(rol_actual):
		_aplicar_color_equipo(rol_actual.color_equipo)
	_actualizar_nivel_tanques()
	agua_cambiada.emit(agua_actual)
	return true

func _aplicar_color_equipo(color: Color) -> void:
	for nodo in model.find_children("*", "MeshInstance3D", true, false):
		var malla := nodo as MeshInstance3D
		if not is_instance_valid(malla) or not malla.material_override is StandardMaterial3D:
			continue
		var material := (malla.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		material.albedo_color = material.albedo_color.lerp(color, 0.24)
		malla.material_override = material
	if is_instance_valid(blue_led):
		blue_led.light_color = color
	if is_instance_valid(blue_led_lens) and blue_led_lens.material_override is StandardMaterial3D:
		var material_lente := (blue_led_lens.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		material_lente.albedo_color = color
		blue_led_lens.material_override = material_lente

func _al_cambiar_sensibilidad_mouse(valor: float) -> void:
	mouse_sensitivity = valor

func configurar_menu_pausa_abierto(abierto: bool) -> void:
	if not is_multiplayer_authority():
		return
	_menu_pausa_abierto = abierto
	is_mouse_captured = not abierto
	mouse_input = Vector2.ZERO
	Input.set_mouse_mode(
		Input.MOUSE_MODE_VISIBLE if abierto else Input.MOUSE_MODE_CAPTURED
	)

func _process(_delta: float) -> void:
	if not multiplayer.has_multiplayer_peer() or is_multiplayer_authority():
		return
	if multiplayer.is_server():
		return
	_interpolar_snapshot_remoto()
	_actualizar_animaciones(get_process_delta_time(), _entrada_red, _entrada_vertical_red)

func _al_sincronizar_dron() -> void:
	_actualizar_nivel_tanques()
	if not is_multiplayer_authority():
		return
	if multiplayer.is_server():
		pivot.rotation.x = apuntamiento_vertical
		return
	pivot.rotation.x = lerpf(_apuntamiento_predicho, apuntamiento_vertical, 0.1)
	_apuntamiento_predicho = pivot.rotation.x
	recibir_snapshot_autoritativo(
		global_position,
		global_rotation,
		velocity,
		Time.get_ticks_msec()
	)

func _configurar_colision() -> void:
	var body_shape := BoxShape3D.new()
	body_shape.size = Vector3(0.8, 0.3, 0.8) * maxf(escala_dron, 0.1)
	collision_shape.shape = body_shape

func _input(event: InputEvent) -> void:
	if not is_multiplayer_authority() or not is_mouse_captured or _menu_pausa_abierto:
		return
	if event is InputEventMouseMotion:
		mouse_input += event.relative

func _physics_process(delta: float) -> void:
	var hay_red := multiplayer.has_multiplayer_peer()
	var es_servidor := hay_red and multiplayer.is_server()
	var autoridad_local := is_multiplayer_authority()
	if hay_red and not es_servidor and not autoridad_local:
		_actualizar_manguera_fisica(delta)
		return

	var movimiento := Vector2.ZERO
	var vertical := 0.0
	var movimiento_mouse := Vector2.ZERO
	if autoridad_local and not _menu_pausa_abierto:
		movimiento = Input.get_vector(
			"drone_left", "drone_right", "drone_forward", "drone_backward"
		)
		vertical = Input.get_axis("drone_descend", "drone_ascend")
		if is_mouse_captured:
			movimiento_mouse = mouse_input
	if autoridad_local:
		mouse_input = Vector2.ZERO
	elif es_servidor:
		movimiento = _entrada_red
		vertical = _entrada_vertical_red
		movimiento_mouse = _mouse_red
		_mouse_red = Vector2.ZERO
	if autoridad_local and hay_red and not es_servidor:
		rpc_id(
			1,
			"_rpc_actualizar_entrada",
			movimiento,
			vertical,
			movimiento_mouse,
			mouse_sensitivity
		)

	_simular_vuelo(delta, movimiento, vertical, movimiento_mouse)
	if es_servidor and not autoridad_local:
		_actualizar_manguera_fisica(delta)
	if autoridad_local:
		_actualizar_fov_velocidad()
		_actualizar_recarga(delta, hay_red, es_servidor)
		if (
			not _menu_pausa_abierto
			and Input.is_action_just_pressed("drone_special")
		):
			_solicitar_habilidad_especial(hay_red, es_servidor)
		if (
			not _menu_pausa_abierto
			and Input.is_action_just_pressed("drone_retardant")
		):
			_solicitar_retardante(hay_red, es_servidor)
		if hay_red:
			_actualizar_disparo_multijugador(delta, es_servidor)
		else:
			_actualizar_disparo_solitario(delta)
		_actualizar_hud_local(delta)
	if es_servidor:
		_procesar_recarga_servidor(delta)
		if not autoridad_local:
			_actualizar_disparo_multijugador(delta, true)
	if es_servidor or not hay_red:
		_aplicar_dano_termico(delta)
		_comprobar_aterrizaje()
	if hay_red and autoridad_local:
		_posicion_predicha = global_position
		_rotacion_predicha = global_rotation

func _simular_vuelo(
	delta: float,
	input_vector: Vector2,
	vertical_input: float,
	entrada_mouse: Vector2
) -> void:
	flight_time += delta
	if entrada_mouse != Vector2.ZERO:
		rotate_y(-entrada_mouse.x * mouse_sensitivity)
		pivot.rotate_x(-entrada_mouse.y * mouse_sensitivity)
		pivot.rotation.x = clampf(pivot.rotation.x, deg_to_rad(-45.0), deg_to_rad(30.0))
	apuntamiento_vertical = pivot.rotation.x
	if is_multiplayer_authority():
		_apuntamiento_predicho = pivot.rotation.x
	var local_motion := Vector3(input_vector.x, 0.0, input_vector.y)
	var world_motion := (transform.basis * local_motion).normalized()
	var carga := agua_actual / agua_maxima if agua_maxima > 0.0 else 0.0
	var velocidad_actual := lerpf(velocidad_sin_carga, velocidad, carga)
	var target_horizontal := world_motion * velocidad_actual
	var empuje_viento: Vector2 = Vector2.ZERO
	if is_instance_valid(FireGridServer) and FireGridServer.activa:
		var viento_actual: Vector2 = FireGridServer.obtener_viento()
		var factor_deriva: float = FireGridServer.obtener_factor_deriva_dron()
		empuje_viento = viento_actual * factor_deriva
	target_horizontal.x += empuje_viento.x
	target_horizontal.z += empuje_viento.y

	velocity.x = move_toward(velocity.x, target_horizontal.x, aceleracion * delta)
	velocity.z = move_toward(velocity.z, target_horizontal.z, aceleracion * delta)
	velocity.y = move_toward(velocity.y, vertical_input * velocidad_vertical, aceleracion * delta)
	move_and_slide()
	_actualizar_animaciones(delta, input_vector, vertical_input)
	if is_multiplayer_authority() or not multiplayer.has_multiplayer_peer():
		obtener_info_puntería()
		if input_vector == Vector2.ZERO and vertical_input == 0.0:
			idle_timer += delta
			if idle_timer > 10.0 and idle_timer < 10.2 and _hud_vigente():
				hud_node.trigger_hartman_warning("idle")
		else:
			idle_timer = 0.0
	if multiplayer.is_server() or not multiplayer.has_multiplayer_peer():
		collision_cooldown = maxf(0.0, collision_cooldown - delta)
		if get_slide_collision_count() > 0 and collision_cooldown <= 0.0 and velocity.length() > 6.0:
			current_health = maxf(0.0, current_health - clampf(velocity.length() * 1.5, 5.0, 30.0))
			collision_cooldown = 1.0
			if _hud_vigente():
				hud_node.trigger_hartman_warning("collision_damage")

func _actualizar_animaciones(delta: float, movement: Vector2, vertical_input: float) -> void:
	var moving := movement.length_squared() > 0.01 or absf(vertical_input) > 0.01
	var rotor_speed := 32.0 if moving else 14.0
	for index in range(rotors.size()):
		var direction := 1.0 if index % 2 == 0 else -1.0
		rotors[index].rotate_y(rotor_speed * direction * delta)

	var bobbing := sin(flight_time * 2.4) * 0.05 if vertical_input == 0.0 else 0.0
	model.position.y = move_toward(model.position.y, bobbing, delta * 0.25)
	var target_pitch := clampf(-movement.y * deg_to_rad(20.0), -deg_to_rad(20.0), deg_to_rad(20.0))
	var target_roll := clampf(-movement.x * deg_to_rad(20.0), -deg_to_rad(20.0), deg_to_rad(20.0))
	model.rotation.x = lerp_angle(model.rotation.x, target_pitch, clampf(delta * 1.8, 0.0, 1.0))
	model.rotation.z = lerp_angle(model.rotation.z, target_roll, clampf(delta * 1.8, 0.0, 1.0))

	var recoil_target := 0.06 if is_discharging else 0.0
	model.position.z = move_toward(model.position.z, recoil_target, delta * 0.6)
	if is_instance_valid(nozzle):
		var aim_direction := model.global_basis.inverse() * -pivot.global_basis.z
		var recoil_vibration := sin(flight_time * 38.0) * 0.025 if is_discharging else 0.0
		nozzle.rotation.x = atan2(aim_direction.y, Vector2(aim_direction.x, aim_direction.z).length()) + recoil_vibration
		nozzle.rotation.y = atan2(-aim_direction.x, -aim_direction.z)
	if is_instance_valid(water_stream):
		if is_instance_valid(nozzle):
			water_stream.global_transform = nozzle.global_transform * Transform3D(
				Basis.IDENTITY,
				Vector3(0.0, 0.0, -0.2)
			)
		water_stream.emitting = is_discharging
	if is_instance_valid(water_jet_core):
		water_jet_core.visible = is_discharging
		var pulse := 1.0 + sin(flight_time * 24.0) * 0.12
		water_jet_core.scale.x = pulse
		water_jet_core.scale.z = pulse

	if blue_led:
		var tiempo_led := float(Time.get_ticks_msec()) / 1000.0
		var blue_blink := is_refilling and int(
			tiempo_led * frecuencia_parpadeo_led_recarga * 2.0
		) % 2 == 0
		if speed_flash_timer > 0.0:
			speed_flash_timer = maxf(0.0, speed_flash_timer - delta)
			blue_led.light_energy = 4.0 if int(flight_time * 18.0) % 2 == 0 else 0.6
			blue_led_lens.visible = int(flight_time * 18.0) % 2 == 0
		else:
			blue_led.light_energy = (
				energia_led_recarga if blue_blink else energia_led_reposo
			) if is_refilling else 0.8
			blue_led_lens.visible = not is_refilling or blue_blink
	if red_led:
		var red_blink := is_discharging and agua_actual <= 0.0
		red_led.light_energy = (
			3.0 if red_blink and int(flight_time * 8.0) % 2 == 0 else 0.0
		)
		red_led_lens.visible = not red_blink or int(flight_time * 8.0) % 2 == 0
	_actualizar_efecto_recarga()

func _actualizar_fov_velocidad() -> void:
	var fast_now := Vector2(velocity.x, velocity.z).length() > velocidad_sin_carga * 0.65
	if fast_now == fov_is_fast:
		return
	fov_is_fast = fast_now
	if fov_tween and fov_tween.is_running():
		fov_tween.kill()
	var target_fov := base_camera_fov + 5.0 if fov_is_fast else base_camera_fov
	fov_tween = create_tween()
	fov_tween.tween_property(cam, "fov", target_fov, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _actualizar_recarga(delta: float, hay_red: bool, es_servidor: bool) -> void:
	var accion_recarga_presionada: bool = (
		(InputMap.has_action("drone_refill") and Input.is_action_pressed("drone_refill"))
		or Input.is_key_pressed(KEY_E)
	)
	recarga_solicitada = (
		not _menu_pausa_abierto and accion_recarga_presionada
	)
	_actualizar_manguera_fisica(delta)
	if hay_red:
		if not es_servidor and recarga_solicitada != _recarga_solicitada_anterior:
			rpc_id(1, "_rpc_solicitar_recarga", recarga_solicitada)
		_recarga_solicitada_anterior = recarga_solicitada
		return
	if bombeo_continuo_activo:
		_procesar_bombeo_continuo(delta)
		return
	if is_refilling and agua_actual < agua_maxima:
		agua_actual = clampf(agua_actual + recarga_por_segundo * delta, 0.0, agua_maxima)
		agua_cambiada.emit(agua_actual)
		_actualizar_nivel_tanques()
		if _hud_vigente() and hud_node.has_method("notify_refilling"):
			hud_node.notify_refilling(agua_actual, agua_maxima)

func _actualizar_disparo_solitario(delta: float) -> void:
	if bombeo_continuo_activo:
		is_discharging = true
		return
	var rociado_solicitado := (
		not _menu_pausa_abierto and Input.is_action_pressed("drone_spray")
	)
	is_discharging = rociado_solicitado and agua_actual > 0.0
	if rociado_solicitado and agua_actual <= 0.0:
		is_discharging = false
		_notificar_alcance_chorro(false)
		if not empty_water_warning_sent and _hud_vigente():
			hud_node.trigger_hartman_warning("empty_tank")
			empty_water_warning_sent = true
		return
	if not is_discharging:
		empty_water_warning_sent = false
		_tiempo_desperdicio_continuo = 0.0
		_notificar_alcance_chorro(false)
		return
	if (
		rociado_solicitado
		and Input.is_action_just_pressed("drone_spray")
		and apuntando_fuego_fuera_de_alcance
	):
		if AjustesAyuda.nivel_ayuda == AjustesAyuda.AYUDA_ALTA and _hud_vigente():
			hud_node.trigger_hartman_warning("spray_out_of_range")

	var used_water := minf(agua_actual, gasto_por_segundo * delta)
	agua_actual = clampf(agua_actual - used_water, 0.0, agua_maxima)
	agua_cambiada.emit(agua_actual)
	NetworkManager.registrar_agua_usada(get_multiplayer_authority(), used_water)
	_actualizar_nivel_tanques()
	_notificar_alcance_chorro(apuntando_fuego_fuera_de_alcance)
	if _aplicar_agua_bajo_dron(used_water):
		_tiempo_desperdicio_continuo = 0.0
	else:
		wasted_water_time += delta
		_tiempo_desperdicio_continuo += delta
		if _tiempo_desperdicio_continuo >= 0.35:
			_tiempo_desperdicio_continuo = 0.0
			if _hud_vigente():
				var info := obtener_info_puntería()
				var causa := str(info.get("causa_desperdicio", "pasto_limpio"))
				if AjustesAyuda.nivel_ayuda == AjustesAyuda.AYUDA_NINGUNA:
					hud_node.trigger_hartman_warning("wasted_water")
				else:
					hud_node.call("trigger_hartman_warning", "wasted_water", causa)

func _actualizar_disparo_multijugador(delta: float, es_servidor: bool) -> void:
	if bombeo_continuo_activo:
		if not es_servidor and _rociado_solicitado_anterior:
			rpc_id(
				1,
				"solicitar_rociar",
				false,
				(-nozzle.global_basis.z).normalized()
			)
		_rociado_solicitado = false
		_rociado_solicitado_anterior = false
		_agua_pendiente_rociado = 0.0
		_tiempo_aplicar_agua = 0.0
		is_discharging = true
		return
	var activo := (
		is_multiplayer_authority()
		and not _menu_pausa_abierto
		and Input.is_action_pressed("drone_spray")
	)
	if es_servidor:
		if is_multiplayer_authority():
			_actualizar_intencion_rociado_local(
				activo,
				(-nozzle.global_basis.z).normalized()
			)
		_procesar_rociado_servidor(delta)
		return

	is_discharging = activo and agua_actual > 0.0
	_tiempo_intencion_agua += delta
	var direccion := (-nozzle.global_basis.z).normalized()
	if activo != _rociado_solicitado_anterior:
		_rociado_solicitado = activo
		_direccion_rociado = direccion
		rpc_id(1, "solicitar_rociar", activo, direccion)
		_tiempo_intencion_agua = 0.0
	elif activo and _tiempo_intencion_agua >= INTERVALO_INTENCION_AGUA:
		_direccion_rociado = direccion
		rpc_id(1, "solicitar_rociar", true, direccion)
		_tiempo_intencion_agua = 0.0
	_rociado_solicitado_anterior = activo
	if activo:
		obtener_info_puntería()
		_notificar_alcance_chorro(apuntando_fuego_fuera_de_alcance)
	else:
		_notificar_alcance_chorro(false)

func _actualizar_intencion_rociado_local(activo: bool, direccion: Vector3) -> void:
	_rociado_solicitado = activo
	_direccion_rociado = direccion.normalized()
	_rociado_solicitado_anterior = activo
	is_discharging = activo and agua_actual > 0.0

@rpc("any_peer", "call_remote", "reliable")
func solicitar_rociar(activo: bool, direccion: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not _validar_solicitud_remota(peer_id):
		return
	_actualizar_solicitud_rociado_servidor(activo, direccion, peer_id)

func _actualizar_solicitud_rociado_servidor(
	activo: bool,
	direccion: Vector3,
	peer_id: int
) -> void:
	if not _validar_solicitud_remota(peer_id):
		return
	if activo:
		if agua_actual <= 0.0:
			return
		var direccion_actual := (-nozzle.global_basis.z).normalized()
		if direccion.length_squared() < 0.5 or direccion.normalized().dot(direccion_actual) < 0.65:
			return
	_rociado_solicitado = activo
	is_discharging = activo and agua_actual > 0.0

func _validar_solicitud_remota(peer_id: int) -> bool:
	var datos: Dictionary = NetworkManager.jugadores.get(peer_id, {})
	return (
		peer_id == get_multiplayer_authority()
		and not datos.is_empty()
		and str(datos.get("rol_dron", "")) == str(rol_actual.identificador)
	)

func _procesar_rociado_servidor(delta: float) -> void:
	if not _rociado_solicitado or agua_actual <= 0.0:
		is_discharging = false
		_agua_pendiente_rociado = 0.0
		_tiempo_aplicar_agua = 0.0
		_tiempo_desperdicio_continuo = 0.0
		return
	is_discharging = true
	var usado := minf(agua_actual, gasto_por_segundo * delta)
	agua_actual = maxf(agua_actual - usado, 0.0)
	agua_cambiada.emit(agua_actual)
	NetworkManager.registrar_agua_usada(get_multiplayer_authority(), usado)
	_actualizar_nivel_tanques()
	if usado <= 0.0:
		is_discharging = false
		_rociado_solicitado = false
		return

	_agua_pendiente_rociado += usado
	_tiempo_aplicar_agua += delta
	if _tiempo_aplicar_agua < INTERVALO_INTENCION_AGUA:
		return
	if _aplicar_agua_bajo_dron(_agua_pendiente_rociado):
		_tiempo_desperdicio_continuo = 0.0
	else:
		wasted_water_time += _tiempo_aplicar_agua
		_tiempo_desperdicio_continuo += _tiempo_aplicar_agua
		if _tiempo_desperdicio_continuo >= 0.35:
			_tiempo_desperdicio_continuo = 0.0
			if _hud_vigente():
				hud_node.trigger_hartman_warning("wasted_water")
	_agua_pendiente_rociado = 0.0
	_tiempo_aplicar_agua = 0.0

func _calcular_dano_extincion(cantidad_agua: float) -> float:
	if cantidad_agua <= 0.0 or gasto_por_segundo <= 0.0:
		return 0.0
	return cantidad_agua * DANO_EXTINCION_POR_SEGUNDO / gasto_por_segundo

func _aplicar_agua_bajo_dron(cantidad_agua: float) -> bool:
	if cantidad_agua <= 0.0:
		return false
	var cantidad_extincion: float = _calcular_dano_extincion(cantidad_agua)
	if is_instance_valid(FireGridServer) and FireGridServer.activa:
		var celdas_en_chorro: Array[Vector3] = _obtener_celdas_en_chorro()
		if celdas_en_chorro.is_empty():
			return false
		var apagadas: int = _aplicar_agua_a_celdas_en_chorro(
			celdas_en_chorro,
			cantidad_extincion
		)
		if _hud_vigente() and hud_node.has_method("register_fire_stream_hit"):
			hud_node.call("register_fire_stream_hit", cantidad_agua, apagadas > 0)
		return true

	var focos: Array[Node3D] = _obtener_focos_en_chorro()
	if focos.is_empty():
		return false
	var fuego_extinguido: bool = false
	for foco: Node3D in focos:
		if not is_instance_valid(foco) or foco.is_queued_for_deletion():
			continue
		if not foco.has_method("recibir_agua"):
			continue
		var resultado: Variant = foco.call("recibir_agua", cantidad_extincion)
		if resultado is bool and resultado:
			fuego_extinguido = true
	if _hud_vigente() and hud_node.has_method("register_fire_stream_hit"):
		hud_node.call("register_fire_stream_hit", cantidad_agua, fuego_extinguido)
	return true

func _obtener_focos_en_chorro() -> Array[Node3D]:
	var focos: Array[Node3D] = []
	var info_punteria: Dictionary = _calcular_info_punteria()
	var objetivo: Variant = info_punteria.get("objetivo_alcanzable")
	if (
		is_instance_valid(objetivo)
		and objetivo is Node3D
		and not objetivo.is_queued_for_deletion()
		and objetivo.is_in_group("arbol_simulado")
		and objetivo.has_method("recibir_agua")
	):
		focos.append(objetivo as Node3D)
	return focos

func _obtener_celdas_en_chorro() -> Array[Vector3]:
	var posiciones: Array[Vector3] = []
	if not is_instance_valid(FireGridServer) or not FireGridServer.activa:
		return posiciones
	var celdas: PackedInt32Array = FireGridServer.obtener_celdas_ardiendo()
	var alturas: PackedFloat32Array = FireGridServer.obtener_alturas()
	var origen: Vector2 = FireGridServer.obtener_origen()
	var tamano: Vector2i = FireGridServer.obtener_tamano_celdas()
	if tamano.x <= 0 or not is_instance_valid(nozzle):
		return posiciones
	var origen_chorro: Vector3 = nozzle.global_position
	var direccion_chorro: Vector3 = -nozzle.global_basis.z.normalized()
	if direccion_chorro.length_squared() <= 0.000001:
		return posiciones
	for indice: int in celdas:
		if indice < 0 or indice >= alturas.size():
			continue
		var celda_x: int = indice % tamano.x
		var celda_y: int = floori(float(indice) / float(tamano.x))
		var posicion: Vector3 = Vector3(
			origen.x + (float(celda_x) + 0.5) * 2.0,
			alturas[indice],
			origen.y + (float(celda_y) + 0.5) * 2.0
		)
		var altura_caida: float = global_position.y - posicion.y
		if altura_caida < 0.0 or altura_caida > minf(ALTURA_MAXIMA_LLUVIAS, alcance_chorro):
			continue
		var vector_objetivo: Vector3 = posicion - origen_chorro
		var distancia_proyectada: float = vector_objetivo.dot(direccion_chorro)
		if distancia_proyectada < 0.0 or distancia_proyectada > alcance_chorro:
			continue
		var centro_chorro: Vector3 = origen_chorro + direccion_chorro * distancia_proyectada
		var radio: float = maxf(
			radio_chorro_base + distancia_proyectada * ensanche_chorro,
			RADIO_MINIMO_LLUVIAS
		)
		if posicion.distance_to(centro_chorro) <= radio:
			posiciones.append(posicion)
	if posiciones.is_empty():
		var celda_vertical: Variant = _buscar_celda_en_chorro(Vector3.DOWN)
		if celda_vertical is Vector3:
			posiciones.append(celda_vertical)
	return posiciones

func _aplicar_agua_a_celdas_en_chorro(
	celdas: Array[Vector3],
	cantidad: float
) -> int:
	if cantidad <= 0.0 or not is_instance_valid(FireGridServer):
		return 0
	var apagadas: int = 0
	for posicion: Vector3 in celdas:
		if not is_instance_valid(FireGridServer) or not FireGridServer.activa:
			break
		apagadas += FireGridServer.aplicar_agua_atribuida(
			get_multiplayer_authority(),
			posicion,
			1.25,
			cantidad
		)
	return apagadas

func _buscar_celda_en_chorro(_direccion: Vector3) -> Variant:
	var celdas := FireGridServer.obtener_celdas_ardiendo()
	var alturas := FireGridServer.obtener_alturas()
	var origen := FireGridServer.obtener_origen()
	var tamano := FireGridServer.obtener_tamano_celdas()
	var mejor_distancia := INF
	var mejor_posicion: Variant = null
	for indice in celdas:
		if indice < 0 or indice >= alturas.size() or tamano.x <= 0:
			continue
		var celda_x := indice % tamano.x
		var celda_y := floori(float(indice) / float(tamano.x))
		var posicion := Vector3(
			origen.x + (float(celda_x) + 0.5) * 2.0,
			alturas[indice],
			origen.y + (float(celda_y) + 0.5) * 2.0
		)
		var altura_caida := global_position.y - posicion.y
		if altura_caida < 0.0 or altura_caida > alcance_chorro:
			continue
		var distancia_horizontal := Vector2(
			posicion.x - global_position.x,
			posicion.z - global_position.z
		).length()
		var radio := maxf(
			radio_chorro_base + altura_caida * ensanche_chorro,
			RADIO_MINIMO_LLUVIAS
		)
		if distancia_horizontal <= radio and altura_caida < mejor_distancia:
			mejor_distancia = altura_caida
			mejor_posicion = posicion
	if mejor_posicion is Vector3:
		return mejor_posicion
	return null

func _obtener_punto_impacto_chorro(direccion: Vector3) -> Variant:
	var direccion_normalizada := direccion.normalized()
	if direccion_normalizada.length_squared() <= 0.000001:
		return null
	var origen_rayo := nozzle.global_position
	if direccion_normalizada.dot(Vector3.DOWN) > 0.95:
		origen_rayo = global_position + Vector3.DOWN * 0.25
	var consulta := PhysicsRayQueryParameters3D.create(
		origen_rayo,
		origen_rayo + direccion_normalizada * alcance_chorro
	)
	consulta.exclude = [get_rid()]
	consulta.collision_mask = mascara_raycast_agua
	var impacto := get_world_3d().direct_space_state.intersect_ray(consulta)
	if impacto.is_empty():
		return null
	return impacto.get("position")

func _solicitar_habilidad_especial(hay_red: bool, es_servidor: bool) -> void:
	if not is_instance_valid(rol_actual):
		return
	var informacion := obtener_info_puntería()
	var posicion := Vector3.ZERO
	var posicion_variant: Variant = informacion.get("posicion_objetivo", Vector3.ZERO)
	if posicion_variant is Vector3:
		posicion = posicion_variant
	if posicion == Vector3.ZERO:
		posicion = nozzle.global_position + (-nozzle.global_basis.z).normalized() * rol_actual.alcance_termico
	if not hay_red:
		_ejecutar_habilidad_especial(multiplayer.get_unique_id(), posicion)
	elif es_servidor:
		_ejecutar_habilidad_especial(multiplayer.get_unique_id(), posicion)
	else:
		rpc_id(1, "solicitar_habilidad_especial", posicion)

@rpc("any_peer", "call_remote", "reliable", 0)
func solicitar_habilidad_especial(posicion: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not _validar_solicitud_remota(peer_id):
		return
	_ejecutar_habilidad_especial(peer_id, posicion)

func _ejecutar_habilidad_especial(peer_id: int, posicion: Vector3) -> void:
	if not is_instance_valid(rol_actual):
		return
	var ahora_ms := Time.get_ticks_msec()
	if ahora_ms < _proxima_habilidad_ms:
		return
	var rol_id := str(rol_actual.identificador)
	var exito := false
	match rol_id:
		"cisterna":
			if agua_actual < rol_actual.costo_especial_agua or not FireGridServer.activa:
				return
			var impacto: Variant = _buscar_celda_en_chorro((-nozzle.global_basis.z).normalized())
			if not impacto is Vector3:
				return
			agua_actual = maxf(agua_actual - rol_actual.costo_especial_agua, 0.0)
			agua_cambiada.emit(agua_actual)
			NetworkManager.registrar_agua_usada(peer_id, rol_actual.costo_especial_agua)
			_actualizar_nivel_tanques()
			FireGridServer.aplicar_agua_atribuida(
				peer_id,
				impacto,
				rol_actual.radio_especial,
				minf(
					rol_actual.costo_especial_agua
					* rol_actual.potencia_especial
					* FACTOR_INTENSIDAD_AGUA,
					INTENSIDAD_MAXIMA_HABILIDAD_AGUA
				)
			)
			exito = true
		"explorador":
			if peer_id == multiplayer.get_unique_id() and not multiplayer.has_multiplayer_peer():
				activar_vision_termica_local(rol_actual.alcance_termico, rol_actual.duracion_especial)
			else:
				NetworkManager.notificar_pulso_termico(
					peer_id,
					rol_actual.alcance_termico,
					rol_actual.duracion_especial
				)
			exito = true
		"tactico":
			var desde_dron := posicion - global_position
			var distancia_horizontal := Vector2(desde_dron.x, desde_dron.z).length()
			if (
				distancia_horizontal <= 0.1
				or distancia_horizontal > rol_actual.alcance_termico
				or desde_dron.normalized().dot(-global_basis.z) < 0.0
			):
				return
			var nombre_piloto := str(get_meta("nombre_jugador", NetworkManager.nombre_local))
			if multiplayer.has_multiplayer_peer():
				NetworkManager.difundir_marca_objetivo(
					posicion,
					nombre_piloto,
					rol_actual.duracion_marca_objetivo
				)
			elif _hud_vigente() and hud_node.has_method("mostrar_marca_objetivo"):
				hud_node.call(
					"mostrar_marca_objetivo",
					posicion,
					nombre_piloto,
					rol_actual.duracion_marca_objetivo
				)
			exito = true
	if exito:
		_proxima_habilidad_ms = ahora_ms + int(rol_actual.enfriamiento_especial * 1000.0)

func activar_vision_termica_local(alcance: float, duracion: float) -> void:
	if (
		is_multiplayer_authority()
		and _hud_vigente()
		and hud_node.has_method("activar_vision_termica")
	):
		hud_node.call("activar_vision_termica", alcance, duracion)

func mostrar_marca_objetivo_local(posicion: Vector3, nombre_piloto: String, duracion: float) -> void:
	if (
		is_multiplayer_authority()
		and _hud_vigente()
		and hud_node.has_method("mostrar_marca_objetivo")
	):
		hud_node.call("mostrar_marca_objetivo", posicion, nombre_piloto, duracion)

func _solicitar_retardante(hay_red: bool, es_servidor: bool) -> void:
	if not is_instance_valid(rol_actual) or str(rol_actual.identificador) != "explorador":
		return
	if not hay_red:
		_ejecutar_retardante_autoritativo()
	elif es_servidor:
		_ejecutar_retardante_autoritativo()
	else:
		rpc_id(1, "solicitar_retardante")

@rpc("any_peer", "call_remote", "reliable", 0)
func solicitar_retardante() -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not _validar_solicitud_remota(peer_id):
		return
	_ejecutar_retardante_autoritativo()

func _ejecutar_retardante_autoritativo() -> void:
	if (
		not is_instance_valid(rol_actual)
		or str(rol_actual.identificador) != "explorador"
		or agua_actual < rol_actual.costo_retardante
		or Time.get_ticks_msec() < _proximo_retardante_ms
		or not FireGridServer.activa
	):
		return
	var direccion := (-nozzle.global_basis.z).normalized()
	var consulta := PhysicsRayQueryParameters3D.create(
		nozzle.global_position,
		nozzle.global_position + direccion * rol_actual.alcance_retardante
	)
	consulta.exclude = [get_rid()]
	var impacto := get_world_3d().direct_space_state.intersect_ray(consulta)
	if impacto.is_empty():
		return
	var posicion: Vector3 = impacto["position"]
	if not FireGridServer.aplicar_retardante(posicion, rol_actual.radio_retardante):
		return
	agua_actual = maxf(agua_actual - rol_actual.costo_retardante, 0.0)
	agua_cambiada.emit(agua_actual)
	_actualizar_nivel_tanques()
	_proximo_retardante_ms = Time.get_ticks_msec() + int(rol_actual.enfriamiento_retardante * 1000.0)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_solicitar_recarga(activo: bool) -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if peer_id != get_multiplayer_authority() or not NetworkManager.jugadores.has(peer_id):
		return
	recarga_solicitada = activo
	is_refilling = activo and is_near_water_source and not tanque_lleno()

func _procesar_recarga_servidor(delta: float) -> void:
	if bombeo_continuo_activo:
		is_refilling = false
		is_discharging = true
		_procesar_bombeo_continuo(delta)
		return
	is_refilling = (
		recarga_solicitada
		and is_near_water_source
		and not tanque_lleno()
		and _manguera_toca_agua
	)
	if is_near_river_water and is_refilling:
		recibir_agua(recarga_por_segundo * delta)

func _procesar_bombeo_continuo(delta: float) -> void:
	if not bombeo_continuo_activo or delta <= 0.0:
		return
	_orientar_chorro_bombeo()
	var cantidad_agua: float = gasto_por_segundo * delta
	if cantidad_agua <= 0.0:
		return
	NetworkManager.registrar_agua_usada(get_multiplayer_authority(), cantidad_agua)
	_aplicar_agua_bajo_dron(cantidad_agua)

func _esta_sobre_rio_reabastecible() -> bool:
	if (
		not is_instance_valid(terrain_generator)
		or terrain_generator.is_queued_for_deletion()
		or not terrain_generator.has_method("get_river_center_x")
		or not terrain_generator.has_method("get_river_width")
		or not terrain_generator.has_method("get_river_surface_y")
	):
		return false
	var centro_rio_x: float = float(
		terrain_generator.call("get_river_center_x", global_position.z)
	)
	var ancho_rio: float = float(terrain_generator.call("get_river_width"))
	var altura_superficie: float = float(
		terrain_generator.call("get_river_surface_y", global_position.z)
	)
	var diferencia_altura: float = global_position.y - altura_superficie
	return (
		absf(global_position.x - centro_rio_x) <= ancho_rio * 0.5
		and diferencia_altura <= 15.0
		and diferencia_altura >= -1.0
	)

@rpc("any_peer", "call_remote", "unreliable_ordered", 2)
func _rpc_actualizar_entrada(
	movimiento: Vector2,
	vertical: float,
	movimiento_mouse: Vector2,
	sensibilidad: float
) -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if peer_id != get_multiplayer_authority() or not NetworkManager.jugadores.has(peer_id):
		return
	_entrada_red = movimiento.limit_length(1.0)
	_entrada_vertical_red = clampf(vertical, -1.0, 1.0)
	mouse_sensitivity = clampf(sensibilidad, 0.0005, 0.01)
	_mouse_red += movimiento_mouse.limit_length(150.0)

func recibir_snapshot_autoritativo(
	posicion: Vector3,
	rotacion: Vector3,
	velocidad_recibida: Vector3,
	tiempo_ms: int
) -> void:
	if is_multiplayer_authority():
		var diferencia := _posicion_predicha.distance_to(posicion)
		if diferencia > UMBRAL_CORRECCION_METROS:
			_posicion_predicha = _posicion_predicha.lerp(posicion, 0.2)
		else:
			_posicion_predicha = _posicion_predicha.lerp(posicion, 0.05)
		global_position = _posicion_predicha
		_rotacion_predicha = _interpolar_rotacion(_rotacion_predicha, rotacion, 0.1)
		global_rotation = _rotacion_predicha
		pivot.rotation.x = lerpf(_apuntamiento_predicho, apuntamiento_vertical, 0.1)
		_apuntamiento_predicho = pivot.rotation.x
		velocity = velocidad_recibida
		return
	_historial_posiciones.append(posicion)
	_historial_rotaciones.append(rotacion)
	_historial_tiempos_ms.append(tiempo_ms)
	_historial_apuntamientos.append(apuntamiento_vertical)
	while _historial_tiempos_ms.size() > 8:
		_historial_posiciones.remove_at(0)
		_historial_rotaciones.remove_at(0)
		_historial_tiempos_ms.remove_at(0)
		_historial_apuntamientos.remove_at(0)

func _interpolar_rotacion(origen: Vector3, destino: Vector3, peso: float) -> Vector3:
	return Vector3(
		lerp_angle(origen.x, destino.x, peso),
		lerp_angle(origen.y, destino.y, peso),
		lerp_angle(origen.z, destino.z, peso)
	)

func _interpolar_snapshot_remoto() -> void:
	if _historial_tiempos_ms.size() < 2:
		return
	var tiempo_render := Time.get_ticks_msec() - RETRASO_INTERPOLACION_MS
	var indice_actual := _historial_tiempos_ms.size() - 1
	for indice in range(1, _historial_tiempos_ms.size()):
		if _historial_tiempos_ms[indice] >= tiempo_render:
			indice_actual = indice
			break
	var indice_anterior := maxi(indice_actual - 1, 0)
	var tiempo_anterior := _historial_tiempos_ms[indice_anterior]
	var tiempo_actual := _historial_tiempos_ms[indice_actual]
	var duracion := maxi(tiempo_actual - tiempo_anterior, 1)
	var factor := clampf(float(tiempo_render - tiempo_anterior) / float(duracion), 0.0, 1.0)
	global_position = _historial_posiciones[indice_anterior].lerp(
		_historial_posiciones[indice_actual],
		factor
	)
	global_rotation = _interpolar_rotacion(
		_historial_rotaciones[indice_anterior],
		_historial_rotaciones[indice_actual],
		factor
	)
	pivot.rotation.x = lerpf(
		_historial_apuntamientos[indice_anterior],
		_historial_apuntamientos[indice_actual],
		factor
	)

func _actualizar_hud_local(delta: float) -> void:
	if not is_multiplayer_authority():
		return
	if _hud_vigente() and hud_node.has_method("actualizar_estado_recarga"):
		hud_node.call("actualizar_estado_recarga", is_refilling)
	if _hud_vigente() and hud_node.has_method("actualizar_estado_bombeo"):
		hud_node.call(
			"actualizar_estado_bombeo",
			bombeo_continuo_activo,
			manguera_fuera_alcance
		)
	_actualizar_hud()
	_actualizar_guia_punteria(delta)

func _detectar_fuego() -> Node:
	obtener_info_puntería()
	return objetivo_alcanzable_cache

func obtener_info_puntería() -> Dictionary:
	var ahora_ms := Time.get_ticks_msec()
	if ahora_ms - ultima_actualizacion_punteria_ms >= INTERVALO_CACHE_PUNTERIA_MS:
		ultima_actualizacion_punteria_ms = ahora_ms
		cache_info_punteria = _calcular_info_punteria()
		objetivo_alcanzable_cache = cache_info_punteria.get("objetivo_alcanzable") as Node3D
		apuntando_fuego_fuera_de_alcance = cache_info_punteria.get("estado") == "FUERA_DE_ALCANCE"
		if _hud_vigente() and hud_node.has_method("actualizar_punteria"):
			hud_node.call("actualizar_punteria", cache_info_punteria, cam, AjustesAyuda.nivel_ayuda)
		if _hud_vigente() and hud_node.has_method("notificar_buena_posicion_tiro"):
			hud_node.call("notificar_buena_posicion_tiro", cache_info_punteria)
		_notificar_alcance_chorro(apuntando_fuego_fuera_de_alcance)
	_limpiar_objetivo_cache()
	return cache_info_punteria


func _limpiar_objetivo_cache() -> void:
	if bool(cache_info_punteria.get("usa_grilla", false)):
		return
	var objetivo: Variant = cache_info_punteria.get("objetivo")
	if not is_instance_valid(objetivo):
		cache_info_punteria["objetivo"] = null
		cache_info_punteria["objetivo_alcanzable"] = null
		cache_info_punteria["estado"] = "SIN_OBJETIVO"
		objetivo_alcanzable_cache = null
		return
	if not is_instance_valid(objetivo_alcanzable_cache):
		cache_info_punteria["objetivo_alcanzable"] = null

func _calcular_info_punteria() -> Dictionary:
	if is_instance_valid(FireGridServer) and FireGridServer.activa:
		return _calcular_info_punteria_lluvia()
	var origen := nozzle.global_position
	var direccion := (-nozzle.global_basis.z).normalized()
	var info: Dictionary = {
		"estado": "SIN_OBJETIVO",
		"distancia": 0.0,
		"alcance_chorro": alcance_chorro,
		"error_horizontal": 0.0,
		"error_vertical": 0.0,
		"objetivo": null,
		"objetivo_alcanzable": null,
		"posicion_objetivo": Vector3.ZERO,
		"punto_impacto": origen + direccion * alcance_chorro,
		"dentro_del_chorro": false,
		"disparando": (
			not _menu_pausa_abierto
			and Input.is_action_pressed("drone_spray")
			and agua_actual > 0.0
		),
		"agua_actual": agua_actual,
		"causa_desperdicio": "pasto_limpio",
	}
	var mejor_error_al_eje := INF
	var mejor_error_alcanzable := INF
	var mejor_distancia := 0.0
	var mejor_avance := 0.0
	var mejor_error_horizontal := 0.0
	var mejor_error_vertical := 0.0
	var mejor_dentro_del_chorro := false
	var mejor_en_linea := false
	var mejor_posicion := Vector3.ZERO
	var mejor_causa := "pasto_limpio"

	objetivo_alcanzable_cache = null
	for fuego in get_tree().get_nodes_in_group("fuego"):
		if (
			not is_instance_valid(fuego)
			or not fuego is Node3D
			or not fuego.is_inside_tree()
			or not fuego.is_visible_in_tree()
		):
			continue
		if not fuego.is_in_group("arbol_simulado"):
			continue
		if not fuego.has_method("apply_water_damage") and not fuego.has_method("apagar"):
			continue
		var nodo_fuego := fuego as Node3D
		var posicion_fuego := nodo_fuego.global_position
		if nodo_fuego.has_method("get_fire_target_position"):
			var posicion_objetivo: Variant = nodo_fuego.call("get_fire_target_position")
			if posicion_objetivo is Vector3:
				posicion_fuego = posicion_objetivo

		var hacia_fuego := posicion_fuego - origen
		var distancia := hacia_fuego.length()
		var local_fuego := nozzle.global_basis.inverse() * hacia_fuego
		var error_horizontal := rad_to_deg(atan2(local_fuego.x, -local_fuego.z))
		var error_vertical := rad_to_deg(atan2(
			local_fuego.y,
			Vector2(local_fuego.x, local_fuego.z).length()
		))
		var avance := hacia_fuego.dot(direccion)
		var punto_eje := origen + direccion * maxf(avance, 0.0)
		var error_eje := posicion_fuego.distance_to(punto_eje)
		var radio := radio_chorro_base + maxf(avance, 0.0) * ensanche_chorro
		var dentro_del_chorro := (
			avance >= 0.0
			and avance <= alcance_chorro
			and error_eje <= radio
		)
		var en_linea := avance >= 0.0 and error_eje <= radio

		if dentro_del_chorro and error_eje < mejor_error_alcanzable:
			objetivo_alcanzable_cache = nodo_fuego
			mejor_error_alcanzable = error_eje

		if error_eje >= mejor_error_al_eje:
			continue
		mejor_error_al_eje = error_eje
		mejor_distancia = distancia
		mejor_avance = avance
		mejor_error_horizontal = error_horizontal
		mejor_error_vertical = error_vertical
		mejor_dentro_del_chorro = dentro_del_chorro
		mejor_en_linea = en_linea
		mejor_posicion = posicion_fuego
		info["objetivo"] = nodo_fuego

	if not is_instance_valid(info["objetivo"]):
		return info

	info["distancia"] = mejor_distancia
	info["objetivo_alcanzable"] = objetivo_alcanzable_cache
	info["error_horizontal"] = mejor_error_horizontal
	info["error_vertical"] = mejor_error_vertical
	info["posicion_objetivo"] = mejor_posicion
	info["dentro_del_chorro"] = mejor_dentro_del_chorro
	if mejor_avance > alcance_chorro:
		info["estado"] = "FUERA_DE_ALCANCE"
	elif (
		mejor_dentro_del_chorro
		and absf(mejor_error_horizontal) <= 2.0
		and absf(mejor_error_vertical) <= 2.0
	):
		info["estado"] = "EN_BLANCO"
	else:
		info["estado"] = "CERCA"

	if mejor_avance > alcance_chorro and mejor_en_linea:
		mejor_causa = "fuera_de_alcance"
	elif absf(mejor_error_vertical) > 8.0:
		mejor_causa = "punto_muy_bajo" if mejor_error_vertical > 0.0 else "punto_muy_alto"
	elif absf(mejor_error_horizontal) > 8.0:
		mejor_causa = "desviado_lateral"
	info["causa_desperdicio"] = mejor_causa
	return info

func _calcular_info_punteria_lluvia() -> Dictionary:
	var info: Dictionary = {
		"estado": "SIN_OBJETIVO",
		"distancia": 0.0,
		"alcance_chorro": alcance_chorro,
		"error_horizontal": 0.0,
		"error_vertical": 0.0,
		"objetivo": null,
		"objetivo_alcanzable": null,
		"posicion_objetivo": Vector3.ZERO,
		"punto_impacto": global_position + Vector3.DOWN * alcance_chorro,
		"dentro_del_chorro": false,
		"disparando": (
			not _menu_pausa_abierto
			and Input.is_action_pressed("drone_spray")
			and agua_actual > 0.0
		),
		"agua_actual": agua_actual,
		"causa_desperdicio": "pasto_limpio",
		"usa_grilla": true,
	}
	var celdas: PackedInt32Array = FireGridServer.obtener_celdas_ardiendo()
	var alturas: PackedFloat32Array = FireGridServer.obtener_alturas()
	var origen: Vector2 = FireGridServer.obtener_origen()
	var tamano: Vector2i = FireGridServer.obtener_tamano_celdas()
	var mejor_distancia: float = INF
	var mejor_altura: float = 0.0
	var mejor_distancia_horizontal: float = 0.0
	var mejor_posicion: Vector3 = Vector3.ZERO
	var mejor_distancia_en_blanco: float = INF
	var altura_en_blanco: float = 0.0
	var distancia_horizontal_en_blanco: float = 0.0
	var posicion_en_blanco: Vector3 = Vector3.ZERO
	if tamano.x <= 0 or not is_instance_valid(nozzle):
		return info
	var origen_chorro: Vector3 = nozzle.global_position
	var direccion_chorro: Vector3 = -nozzle.global_basis.z.normalized()
	if direccion_chorro.length_squared() <= 0.000001:
		return info
	for indice: int in celdas:
		if indice < 0 or indice >= alturas.size():
			continue
		var celda_x: int = indice % tamano.x
		var celda_y: int = floori(float(indice) / float(tamano.x))
		var posicion: Vector3 = Vector3(
			origen.x + (float(celda_x) + 0.5) * 2.0,
			alturas[indice],
			origen.y + (float(celda_y) + 0.5) * 2.0
		)
		var diferencia: Vector3 = posicion - origen_chorro
		var distancia: float = diferencia.length()
		if distancia > ALTURA_MAXIMA_DETECCION_LLUVIAS:
			continue
		var distancia_proyectada: float = diferencia.dot(direccion_chorro)
		if distancia_proyectada < 0.0 or distancia_proyectada > alcance_chorro:
			continue
		var altura_caida: float = global_position.y - posicion.y
		var distancia_horizontal: float = (
			diferencia - direccion_chorro * distancia_proyectada
		).length()
		var radio: float = maxf(
			radio_chorro_base + distancia_proyectada * ensanche_chorro,
			RADIO_MINIMO_LLUVIAS
		)
		var dentro_de_altura: bool = (
			altura_caida >= 0.0
			and altura_caida <= minf(ALTURA_MAXIMA_LLUVIAS, alcance_chorro)
		)
		var dentro_del_chorro: bool = (
			dentro_de_altura
			and distancia_proyectada <= alcance_chorro
			and distancia_horizontal <= radio
		)
		if distancia < mejor_distancia:
			mejor_distancia = distancia
			mejor_altura = altura_caida
			mejor_distancia_horizontal = distancia_horizontal
			mejor_posicion = posicion
		if dentro_del_chorro and distancia < mejor_distancia_en_blanco:
			mejor_distancia_en_blanco = distancia
			altura_en_blanco = altura_caida
			distancia_horizontal_en_blanco = distancia_horizontal
			posicion_en_blanco = posicion
	if not is_finite(mejor_distancia):
		return info

	var buena_posicion: bool = is_finite(mejor_distancia_en_blanco)
	if buena_posicion:
		mejor_distancia = mejor_distancia_en_blanco
		mejor_altura = altura_en_blanco
		mejor_distancia_horizontal = distancia_horizontal_en_blanco
		mejor_posicion = posicion_en_blanco
	var error_relativo: Vector3 = global_basis.inverse() * Vector3(
		mejor_posicion.x - global_position.x,
		0.0,
		mejor_posicion.z - global_position.z
	)
	info["distancia"] = mejor_distancia
	info["error_horizontal"] = rad_to_deg(atan2(error_relativo.x, -error_relativo.z))
	info["error_vertical"] = ALTURA_OPTIMA_LLUVIAS - mejor_altura
	info["posicion_objetivo"] = mejor_posicion
	info["punto_impacto"] = Vector3(global_position.x, mejor_posicion.y, global_position.z)
	info["dentro_del_chorro"] = buena_posicion
	if mejor_distancia > alcance_chorro or mejor_altura < 0.0:
		info["estado"] = "FUERA_DE_ALCANCE"
		info["causa_desperdicio"] = "fuera_de_alcance"
	elif (
		buena_posicion
		and agua_actual > 0.0
	):
		info["estado"] = "EN_BLANCO"
	elif mejor_distancia_horizontal > RADIO_MINIMO_LLUVIAS:
		info["estado"] = "CERCA"
		info["causa_desperdicio"] = "desviado_lateral"
	elif mejor_altura < ALTURA_MINIMA_LLUVIAS:
		info["estado"] = "CERCA"
		info["causa_desperdicio"] = "punto_muy_bajo"
	elif mejor_altura > minf(ALTURA_MAXIMA_LLUVIAS, alcance_chorro):
		info["estado"] = "CERCA"
		info["causa_desperdicio"] = "punto_muy_alto"
	else:
		info["estado"] = "CERCA"
	return info

func _actualizar_guia_punteria(delta: float) -> void:
	if AjustesAyuda.nivel_ayuda != AjustesAyuda.AYUDA_ALTA:
		tiempo_guia_punteria = 0.0
		return
	tiempo_guia_punteria += delta
	if tiempo_guia_punteria < INTERVALO_GUIA_PUNTERIA:
		return
	tiempo_guia_punteria = 0.0
	if _hud_vigente() and hud_node.has_method("guia_puntería"):
		hud_node.call("guia_puntería", obtener_info_puntería())

func _notificar_alcance_chorro(fuera_de_alcance: bool) -> void:
	if _hud_vigente() and hud_node.has_method("notificar_alcance_chorro"):
		hud_node.call("notificar_alcance_chorro", fuera_de_alcance)

func _aplicar_dano_termico(delta: float) -> void:
	if not is_instance_valid(wildfire_node):
		return
	if wildfire_node and wildfire_node.visible:
		if global_position.distance_to(wildfire_node.global_position) < 20.0:
			current_health = maxf(0.0, current_health - 18.0 * delta)
			if _hud_vigente():
				hud_node.trigger_hartman_warning("fire_damage")

func _comprobar_aterrizaje() -> void:
	if not is_instance_valid(helipad_node):
		helipad_node = get_tree().get_first_node_in_group("base_helipad") as Node3D
		if not is_instance_valid(helipad_node):
			return
	if not _incendio_controlado():
		return
	var distancia_horizontal: float = Vector2(
		global_position.x - helipad_node.global_position.x,
		global_position.z - helipad_node.global_position.z
	).length()
	var altura_sobre_helipuerto: float = (
		global_position.y - helipad_node.global_position.y
	)
	var velocidad_actual: float = velocity.length()
	if (
		distancia_horizontal > RADIO_ATERRIZAJE_BASE
		or altura_sobre_helipuerto < -0.25
		or altura_sobre_helipuerto > ALTURA_MAXIMA_ATERRIZAJE
		or velocidad_actual > VELOCIDAD_MAXIMA_ATERRIZAJE
	):
		return
	if _hud_vigente() and hud_node.has_method("notify_successful_landing"):
		hud_node.call("notify_successful_landing")
	else:
		MissionResults.finalizar_mision(true, "aterrizaje_exitoso")

func _incendio_controlado() -> bool:
	if is_instance_valid(fire_manager):
		var fuegos_totales: int = int(fire_manager.get("fuegos_totales"))
		var fuegos_restantes: int = int(fire_manager.get("fuegos_restantes"))
		return fuegos_totales > 0 and fuegos_restantes == 0
	if _hud_vigente():
		return bool(hud_node.get("is_fire_defeated"))
	return false

func _actualizar_hud() -> void:
	if _hud_vigente() and hud_node.has_method("update_telemetry"):
		var altitude := 75.0 + global_position.y
		var speed := Vector2(velocity.x, velocity.z).length()
		var distance := global_position.distance_to(Vector3.ZERO) + 420.0
		hud_node.update_telemetry(
			altitude, speed, distance, agua_actual, agua_maxima, is_near_water_source, current_health
		)
		if hud_node.has_method("update_water_level"):
			hud_node.update_water_level(agua_actual, agua_maxima)

func _on_tree_extinguished(total_apagados: int) -> void:
	arboles_apagados = total_apagados
	speed_flash_timer = 0.9
	if _hud_vigente() and hud_node.has_method("notify_speed_boost"):
		hud_node.call("notify_speed_boost", velocidad)

func recibir_agua(cantidad: float) -> void:
	if cantidad <= 0.0:
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	agua_actual = clampf(agua_actual + cantidad, 0.0, agua_maxima)
	agua_cambiada.emit(agua_actual)
	_actualizar_nivel_tanques()
	if _hud_vigente() and hud_node.has_method("notify_refilling"):
		hud_node.notify_refilling(agua_actual, agua_maxima)

func tanque_lleno() -> bool:
	return agua_actual >= agua_maxima

func set_fuente_agua_cercana(esta_cerca: bool, presionando_recarga: bool = false) -> void:
	is_near_refill_station = esta_cerca
	is_near_water_source = is_near_refill_station or is_near_river_water
	if (
		not multiplayer.has_multiplayer_peer()
		or multiplayer.is_server()
		or is_multiplayer_authority()
	):
		is_refilling = (
			is_near_water_source
			and presionando_recarga
			and not tanque_lleno()
			and _manguera_toca_agua
		)

func puede_recargar_en_superficie(posicion_agua: Vector3) -> bool:
	if (
		not recarga_solicitada
		or not is_instance_valid(manguera_succion)
		or manguera_succion.is_queued_for_deletion()
		or not manguera_succion.has_method("puede_tocar")
	):
		return false
	return bool(manguera_succion.call("puede_tocar", posicion_agua))

func crear_modelo(id_modelo: String = "dji_agras_t40f") -> void:
	if not is_instance_valid(model):
		push_error("No se pudo construir el modelo: falta el nodo visual del dron.")
		return
	if is_instance_valid(_raiz_modelo_visual):
		_raiz_modelo_visual.queue_free()
	rotors.clear()
	tank_fills.clear()
	nozzle = null

	_raiz_modelo_visual = Node3D.new()
	_raiz_modelo_visual.name = "ModeloVisualCatalogo"
	model.add_child(_raiz_modelo_visual)

	var mat_carbono: StandardMaterial3D = _material(Color(0.11, 0.13, 0.16), 0.65, 0.35)
	var mat_naranja: StandardMaterial3D = _material(Color(0.96, 0.42, 0.07), 0.25, 0.30)
	var mat_metal: StandardMaterial3D = _material(Color(0.55, 0.60, 0.66), 0.85, 0.25)
	var mat_cristal: StandardMaterial3D = _material(Color(0.05, 0.12, 0.18), 0.9, 0.1)
	var mat_helice_disco: StandardMaterial3D = _material(Color(0.75, 0.90, 1.0, 0.30), 0.05, 0.3)
	mat_helice_disco.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_helice_disco.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mat_agua: StandardMaterial3D = _material(Color(0.12, 0.64, 0.92), 0.25, 0.35)
	var mat_led_cian: StandardMaterial3D = _material(Color(0.12, 0.82, 1.0), 0.05, 0.18)
	mat_led_cian.emission_enabled = true
	mat_led_cian.emission = mat_led_cian.albedo_color
	mat_led_cian.emission_energy_multiplier = 2.8
	var mat_led_verde: StandardMaterial3D = _material(Color(0.12, 1.0, 0.35), 0.0, 0.2)
	mat_led_verde.emission_enabled = true
	mat_led_verde.emission = mat_led_verde.albedo_color
	mat_led_verde.emission_energy_multiplier = 2.2
	var mat_led_blanco: StandardMaterial3D = _material(Color(0.92, 0.98, 1.0), 0.0, 0.2)
	mat_led_blanco.emission_enabled = true
	mat_led_blanco.emission = mat_led_blanco.albedo_color
	mat_led_blanco.emission_energy_multiplier = 1.8

	var largo_tren: float = 1.8
	match id_modelo:
		"dji_agras_t40f":
			_crear_visual_dji(
				mat_carbono, mat_naranja, mat_metal, mat_helice_disco, mat_agua
			)
		"ehang_216f":
			largo_tren = 2.5
			_crear_visual_ehang(
				mat_carbono,
				mat_naranja,
				mat_metal,
				mat_helice_disco,
				mat_agua,
				mat_cristal
			)
		"walkera_v1100":
			largo_tren = 2.8
			_crear_visual_walkera(
				mat_carbono, mat_naranja, mat_metal, mat_helice_disco, mat_agua
			)
		"guofei_x1200":
			largo_tren = 3.2
			_crear_visual_guofei(
				mat_carbono, mat_naranja, mat_metal, mat_helice_disco, mat_agua
			)
		_:
			push_error("Modelo visual de dron desconocido: %s." % id_modelo)
			return

	_crear_tren_aterrizaje_visual(mat_metal, largo_tren)
	_crear_boquilla_visual(mat_metal, mat_naranja)
	_crear_detalles_visuales(
		mat_cristal, mat_led_cian, mat_led_verde, mat_led_blanco
	)


func _crear_visual_dji(
	mat_carbono: StandardMaterial3D,
	mat_naranja: StandardMaterial3D,
	mat_metal: StandardMaterial3D,
	mat_helice_disco: StandardMaterial3D,
	mat_agua: StandardMaterial3D
) -> void:
	_add_box(
		_raiz_modelo_visual,
		"CuerpoCarbono",
		Vector3(1.25, 0.34, 0.82),
		mat_carbono,
		Vector3.ZERO
	)
	_add_sphere(
		_raiz_modelo_visual,
		"CubiertaSuperiorNaranja",
		Vector3(0.50, 0.16, 0.36),
		mat_naranja,
		Vector3(0.0, 0.25, 0.02),
		Vector3(-0.08, 0.0, 0.0)
	)
	_add_cylinder_between(
		_raiz_modelo_visual,
		"TanqueHorizontalNaranja",
		Vector3(-0.5, -0.48, 0.0),
		Vector3(0.5, -0.48, 0.0),
		0.30,
		mat_naranja
	)
	_crear_niveles_tanque_visual(mat_agua)

	var posiciones_rotor: Array[Vector3] = [
		Vector3(-1.55, 0.08, -1.18),
		Vector3(1.55, 0.08, -1.18),
		Vector3(-1.55, 0.08, 1.18),
		Vector3(1.55, 0.08, 1.18),
	]
	for indice: int in range(posiciones_rotor.size()):
		var posicion: Vector3 = posiciones_rotor[indice]
		_add_cylinder_between(
			_raiz_modelo_visual,
			"Brazo%d" % indice,
			Vector3.ZERO,
			posicion,
			0.08,
			mat_carbono
		)
		_crear_rotor_visual(
			_raiz_modelo_visual, "Rotor%d" % indice, posicion, mat_metal, mat_helice_disco
		)


func _crear_visual_ehang(
	mat_carbono: StandardMaterial3D,
	mat_naranja: StandardMaterial3D,
	mat_metal: StandardMaterial3D,
	mat_helice_disco: StandardMaterial3D,
	mat_agua: StandardMaterial3D,
	mat_cristal: StandardMaterial3D
) -> void:
	_add_capsule(
		_raiz_modelo_visual,
		"CabinaOvalada",
		0.52,
		2.1,
		mat_naranja,
		Vector3(0.0, 0.08, 0.0),
		Vector3.ONE,
		Vector3(PI * 0.5, 0.0, 0.0)
	)
	_add_sphere(
		_raiz_modelo_visual,
		"VisorFrontal",
		Vector3(0.45, 0.26, 0.11),
		mat_cristal,
		Vector3(0.0, 0.08, -0.90)
	)
	_add_box(
		_raiz_modelo_visual,
		"RefuerzoInferiorCarbono",
		Vector3(0.70, 0.16, 1.35),
		mat_carbono,
		Vector3(0.0, -0.48, 0.0)
	)
	_add_cylinder_between(
		_raiz_modelo_visual,
		"TanqueInferiorNaranja",
		Vector3(-0.425, -0.66, 0.0),
		Vector3(0.425, -0.66, 0.0),
		0.28,
		mat_naranja
	)
	_crear_niveles_tanque_visual(mat_agua)

	var posiciones_rotor: Array[Vector3] = [
		Vector3(-1.42, 0.02, -0.92),
		Vector3(1.42, 0.02, -0.92),
		Vector3(-1.42, 0.02, 0.92),
		Vector3(1.42, 0.02, 0.92),
	]
	for indice: int in range(posiciones_rotor.size()):
		var posicion: Vector3 = posiciones_rotor[indice]
		var inicio_brazo: Vector3 = Vector3(
			signf(posicion.x) * 0.42, posicion.y, posicion.z * 0.32
		)
		_add_cylinder_between(
			_raiz_modelo_visual,
			"BrazoCoaxial%d" % indice,
			inicio_brazo,
			posicion,
			0.095,
			mat_carbono
		)
		_crear_rotor_visual(
			_raiz_modelo_visual, "RotorInferior%d" % indice, posicion, mat_metal,
			mat_helice_disco
		)
		_crear_rotor_visual(
			_raiz_modelo_visual,
			"RotorSuperior%d" % indice,
			posicion + Vector3(0.0, 0.34, 0.0),
			mat_metal,
			mat_helice_disco
		)


func _crear_visual_walkera(
	mat_carbono: StandardMaterial3D,
	mat_naranja: StandardMaterial3D,
	mat_metal: StandardMaterial3D,
	mat_helice_disco: StandardMaterial3D,
	mat_agua: StandardMaterial3D
) -> void:
	_add_box(
		_raiz_modelo_visual,
		"FuselajeAlargadoCarbono",
		Vector3(0.92, 0.48, 1.85),
		mat_carbono,
		Vector3.ZERO
	)
	_add_capsule(
		_raiz_modelo_visual,
		"FranjaSuperiorNaranja",
		0.20,
		1.65,
		mat_naranja,
		Vector3(0.0, 0.27, 0.0),
		Vector3(0.55, 1.0, 0.7)
	)
	for indice_tanque: int in range(2):
		var lado: float = -1.0 if indice_tanque == 0 else 1.0
		_add_cylinder(
			_raiz_modelo_visual,
			"TanqueLateral%d" % indice_tanque,
			0.27,
			0.76,
			mat_naranja,
			Vector3(lado * 0.63, -0.54, 0.0)
		)
	_crear_niveles_tanque_visual(mat_agua)
	_add_box(
		_raiz_modelo_visual,
		"VigaInferiorMetalica",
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
		_add_cylinder_between(
			_raiz_modelo_visual,
			"BrazoHexa%d" % indice,
			inicio,
			posicion,
			0.10,
			mat_carbono
		)
		_crear_rotor_visual(
			_raiz_modelo_visual, "RotorHexa%d" % indice, posicion, mat_metal,
			mat_helice_disco
		)


func _crear_visual_guofei(
	mat_carbono: StandardMaterial3D,
	mat_naranja: StandardMaterial3D,
	mat_metal: StandardMaterial3D,
	mat_helice_disco: StandardMaterial3D,
	mat_agua: StandardMaterial3D
) -> void:
	_add_cylinder(
		_raiz_modelo_visual,
		"ChasisOctogonal",
		1.0,
		0.52,
		mat_carbono,
		Vector3.ZERO,
		8
	)
	_add_sphere(
		_raiz_modelo_visual,
		"CupulaNaranja",
		Vector3(0.78, 0.27, 0.78),
		mat_naranja,
		Vector3(0.0, 0.35, 0.0)
	)
	for indice_tanque: int in range(2):
		var lado: float = -1.0 if indice_tanque == 0 else 1.0
		_add_cylinder(
			_raiz_modelo_visual,
			"TanquePesado%d" % indice_tanque,
			0.40,
			0.92,
			mat_naranja,
			Vector3(lado * 0.58, -0.72, 0.0)
		)
		_add_cylinder(
			_raiz_modelo_visual,
			"AcopleDoble%d" % indice_tanque,
			0.13,
			0.22,
			mat_metal,
			Vector3(lado * 0.58, -1.28, -0.10)
		)
	_crear_niveles_tanque_visual(mat_agua)

	for indice: int in range(8):
		var angulo: float = TAU * float(indice) / 8.0
		var posicion: Vector3 = Vector3(
			cos(angulo) * 3.05, 0.08, sin(angulo) * 3.05
		)
		var inicio: Vector3 = Vector3(
			cos(angulo) * 0.84, 0.0, sin(angulo) * 0.84
		)
		var mat_brazo: StandardMaterial3D = (
			mat_naranja if indice % 2 == 0 else mat_carbono
		)
		_add_cylinder_between(
			_raiz_modelo_visual,
			"BrazoOcto%d" % indice,
			inicio,
			posicion,
			0.12,
			mat_brazo
		)
		_crear_rotor_visual(
			_raiz_modelo_visual, "RotorOcto%d" % indice, posicion, mat_metal,
			mat_helice_disco
		)


func _crear_niveles_tanque_visual(mat_agua: StandardMaterial3D) -> void:
	for indice: int in range(2):
		var x: float = -0.075 if indice == 0 else 0.075
		var nivel: MeshInstance3D = _add_cylinder(
			_raiz_modelo_visual,
			"NivelAgua%d" % indice,
			0.025,
			0.24,
			mat_agua,
			Vector3(x, -0.34, -0.16)
		)
		tank_fills.append(nivel)


func _crear_tren_aterrizaje_visual(
	mat_metal: StandardMaterial3D,
	largo_tren: float
) -> void:
	for indice: int in range(2):
		var lado: float = -1.0 if indice == 0 else 1.0
		var z: float = lado * 0.42
		_add_cylinder_between(
			_raiz_modelo_visual,
			"Patin%d" % indice,
			Vector3(-largo_tren * 0.5, -0.88, z),
			Vector3(largo_tren * 0.5, -0.88, z),
			0.04,
			mat_metal
		)
		for x_sign: float in [-1.0, 1.0]:
			_add_cylinder_between(
				_raiz_modelo_visual,
				"SoportePatin%d_%d" % [indice, int(x_sign)],
				Vector3(x_sign * 0.28, -0.36, z * 0.72),
				Vector3(x_sign * 0.42, -0.84, z),
				0.035,
				mat_metal
			)


func _crear_boquilla_visual(
	mat_metal: StandardMaterial3D,
	mat_naranja: StandardMaterial3D
) -> void:
	var nozzle_group: Node3D = Node3D.new()
	nozzle_group.name = "Boquilla"
	nozzle_group.position = Vector3(0.0, -0.16, -0.35)
	_raiz_modelo_visual.add_child(nozzle_group)
	nozzle = nozzle_group
	_add_cylinder_between(
		nozzle_group,
		"Tubo",
		Vector3.ZERO,
		Vector3(0.0, 0.0, -0.20),
		0.045,
		mat_metal
	)
	_add_cylinder_between(
		nozzle_group,
		"Boca",
		Vector3(0.0, 0.0, -0.17),
		Vector3(0.0, 0.0, -0.25),
		0.07,
		mat_naranja
	)


func _crear_detalles_visuales(
	mat_cristal: StandardMaterial3D,
	mat_led_cian: StandardMaterial3D,
	mat_led_verde: StandardMaterial3D,
	mat_led_blanco: StandardMaterial3D
) -> void:
	_add_sphere(
		_raiz_modelo_visual,
		"CarcasaCamara",
		Vector3(0.18, 0.14, 0.12),
		mat_cristal,
		Vector3(0.0, -0.10, -0.52)
	)
	blue_led = _add_light(
		_raiz_modelo_visual,
		"LED_Azul",
		Color8(30, 170, 255),
		Vector3(0.0, -0.10, -0.62)
	)
	red_led = _add_light(
		_raiz_modelo_visual,
		"LED_Rojo",
		Color8(255, 40, 35),
		Vector3(-0.48, 0.12, 0.0)
	)
	blue_led_lens = _add_sphere(
		_raiz_modelo_visual,
		"LenteCamaraCian",
		Vector3(0.065, 0.065, 0.04),
		mat_led_cian,
		Vector3(0.0, -0.10, -0.64)
	)
	red_led_lens = _add_led_lens(
		_raiz_modelo_visual,
		"LenteRoja",
		Color8(255, 40, 35),
		Vector3(-0.48, 0.12, 0.0)
	)
	_add_sphere(
		_raiz_modelo_visual,
		"LenteVerde",
		Vector3(0.065, 0.065, 0.04),
		mat_led_verde,
		Vector3(0.48, 0.12, 0.0)
	)
	_add_sphere(
		_raiz_modelo_visual,
		"LEDTraseroBlanco",
		Vector3(0.065, 0.065, 0.04),
		mat_led_blanco,
		Vector3(0.0, 0.12, 0.62)
	)


func _crear_rotor_visual(
	padre: Node3D,
	nombre: String,
	posicion: Vector3,
	mat_metal: StandardMaterial3D,
	mat_helice_disco: StandardMaterial3D
) -> Node3D:
	var soporte: Node3D = Node3D.new()
	soporte.name = nombre
	soporte.position = posicion
	padre.add_child(soporte)
	_add_cylinder(
		soporte, "Motor", 0.13, 0.20, mat_metal, Vector3(0.0, 0.05, 0.0)
	)

	var rotor: Node3D = Node3D.new()
	rotor.name = "Barrido"
	rotor.position = Vector3(0.0, 0.18, 0.0)
	soporte.add_child(rotor)
	rotors.append(rotor)

	var disco: CylinderMesh = CylinderMesh.new()
	disco.height = 0.012
	disco.top_radius = 0.55
	disco.bottom_radius = 0.55
	disco.radial_segments = 32
	var disco_instancia: MeshInstance3D = MeshInstance3D.new()
	disco_instancia.name = "DiscoBarrido"
	disco_instancia.mesh = disco
	disco_instancia.material_override = mat_helice_disco
	disco_instancia.position = Vector3(0.0, 0.025, 0.0)
	rotor.add_child(disco_instancia)

	var aspa: CapsuleMesh = CapsuleMesh.new()
	aspa.radius = 0.025
	aspa.height = 0.92
	aspa.radial_segments = 8
	aspa.rings = 4
	var aspa_instancia: MeshInstance3D = MeshInstance3D.new()
	aspa_instancia.name = "AspaBarrido"
	aspa_instancia.mesh = aspa
	aspa_instancia.material_override = mat_helice_disco
	aspa_instancia.position = Vector3(0.0, 0.036, 0.0)
	aspa_instancia.rotation.z = PI * 0.5
	rotor.add_child(aspa_instancia)

	var aro: TorusMesh = TorusMesh.new()
	aro.inner_radius = 0.55
	aro.outer_radius = 0.59
	aro.rings = 24
	aro.ring_segments = 8
	var aro_instancia: MeshInstance3D = MeshInstance3D.new()
	aro_instancia.name = "AroProtector"
	aro_instancia.mesh = aro
	aro_instancia.material_override = mat_metal
	aro_instancia.position = Vector3(0.0, 0.025, 0.0)
	rotor.add_child(aro_instancia)
	return rotor

func _crear_manguera_succion() -> void:
	var instancia: Object = MANGUERA_SCRIPT.new()
	if not instancia is Node3D:
		push_error("No se pudo crear el componente físico de la manguera.")
		return
	manguera_succion = instancia as Node3D
	manguera_succion.name = "MangueraSuccion"
	if not manguera_succion.has_method("configurar"):
		push_error("El componente de manguera no tiene método de configuración.")
		manguera_succion.queue_free()
		manguera_succion = null
		return
	manguera_succion.call(
		"configurar",
		longitud_manguera_maxima,
		not NetworkManager.es_servidor_headless()
	)
	add_child(manguera_succion)

func crear_efectos() -> void:
	if NetworkManager.es_servidor_headless():
		return
	water_stream = _crear_particulas(
		"ChorroAgua", self, Vector3.ZERO, 720, 1.25,
		Vector3(0.0, 0.0, -1.0), 32.0, 7.0, Color(0.66, 0.88, 1.0, 0.88)
	)
	if not is_instance_valid(water_stream):
		push_error("No se pudo crear el emisor de lluvia de agua.")
		return
	water_stream.top_level = true
	water_stream.local_coords = false
	if is_instance_valid(nozzle):
		water_stream.global_transform = nozzle.global_transform * Transform3D(
			Basis.IDENTITY,
			Vector3(0.0, 0.0, -0.2)
		)
	var stream_material := water_stream.process_material as ParticleProcessMaterial
	if not is_instance_valid(stream_material):
		push_error("El emisor de lluvia no tiene un material de proceso válido.")
		return
	stream_material.gravity = Vector3(0.0, -2.0, 0.0)
	stream_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	stream_material.emission_sphere_radius = 0.045
	stream_material.direction = Vector3(0.0, 0.0, -1.0)
	stream_material.spread = 7.0
	stream_material.scale_min = 0.65
	stream_material.scale_max = 1.35
	water_stream.visibility_aabb = AABB(
		Vector3(-3.0, -3.0, -alcance_chorro - 2.0),
		Vector3(6.0, 6.0, alcance_chorro * 2.0 + 4.0)
	)

	refill_particles = _crear_particulas(
		"ParticulasRecarga", self, Vector3.ZERO, cantidad_gotas_sifon,
		vida_gotas_sifon, Vector3.UP, velocidad_gotas_sifon, 9.0,
		Color(0.35, 0.78, 1.0, 0.9)
	)
	refill_particles.top_level = true
	refill_particles.local_coords = false
	var refill_material := refill_particles.process_material as ParticleProcessMaterial
	refill_material.gravity = Vector3(0.0, -1.1, 0.0)
	refill_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	refill_material.emission_box_extents = Vector3(0.32, 0.035, 0.32)
	refill_material.scale_min = 0.75
	refill_material.scale_max = 1.45
	var gotas_mesh := refill_particles.draw_pass_1 as SphereMesh
	gotas_mesh.radius = radio_gotas_sifon
	gotas_mesh.height = radio_gotas_sifon * 2.0

	surface_spray_particles = _crear_particulas(
		"SpraySuperficie", self, Vector3.ZERO, cantidad_spray_superficie,
		vida_spray_superficie, Vector3.UP, velocidad_spray_superficie, 72.0,
		Color(0.5, 0.84, 1.0, 0.82)
	)
	surface_spray_particles.top_level = true
	surface_spray_particles.local_coords = false
	var spray_material := surface_spray_particles.process_material as ParticleProcessMaterial
	spray_material.gravity = Vector3(0.0, -5.0, 0.0)
	spray_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	spray_material.emission_sphere_radius = 0.16
	spray_material.scale_min = 0.55
	spray_material.scale_max = 1.2
	var spray_mesh := surface_spray_particles.draw_pass_1 as SphereMesh
	spray_mesh.radius = radio_spray_superficie
	spray_mesh.height = radio_spray_superficie * 2.0
	_crear_ondas_recarga()

func _crear_ondas_recarga() -> void:
	for indice in range(2):
		var onda := MeshInstance3D.new()
		onda.name = "OndaRecarga%d" % indice
		var torus := TorusMesh.new()
		torus.inner_radius = 0.82
		torus.outer_radius = 1.0
		onda.mesh = torus
		var material_onda := StandardMaterial3D.new()
		material_onda.albedo_color = color_onda_recarga
		material_onda.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material_onda.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material_onda.emission_enabled = true
		material_onda.emission = color_onda_recarga
		material_onda.emission_energy_multiplier = 0.65
		onda.material_override = material_onda
		onda.top_level = true
		onda.visible = false
		add_child(onda)
		refill_waves.append(onda)
		refill_wave_materials.append(material_onda)

func _actualizar_efecto_recarga() -> void:
	if (
		not is_instance_valid(refill_particles)
		or not is_instance_valid(surface_spray_particles)
	):
		return
	if not is_refilling and not bombeo_continuo_activo:
		refill_particles.emitting = false
		surface_spray_particles.emitting = false
		for onda in refill_waves:
			if is_instance_valid(onda):
				onda.visible = false
		return

	var posicion_agua := _obtener_posicion_superficie_agua()
	if posicion_agua.is_empty():
		refill_particles.emitting = false
		surface_spray_particles.emitting = false
		for onda in refill_waves:
			if is_instance_valid(onda):
				onda.visible = false
		return

	if not is_instance_valid(model):
		refill_particles.emitting = false
		surface_spray_particles.emitting = false
		for onda in refill_waves:
			if is_instance_valid(onda):
				onda.visible = false
		return

	var posicion_superficie: Vector3 = posicion_agua["posicion"]
	refill_particles.global_position = posicion_superficie
	surface_spray_particles.global_position = posicion_superficie
	var caudal_agua: float = gasto_por_segundo if bombeo_continuo_activo else recarga_por_segundo
	var factor_emision := clampf(
		caudal_agua / maxf(velocidad_emision_referencia, 1.0),
		emision_minima_recarga,
		1.0
	)
	refill_particles.amount_ratio = factor_emision
	surface_spray_particles.amount_ratio = factor_emision
	var material_gotas := refill_particles.process_material as ParticleProcessMaterial
	var material_spray := surface_spray_particles.process_material as ParticleProcessMaterial
	if not is_instance_valid(material_gotas) or not is_instance_valid(material_spray):
		push_error("Las partículas de recarga no tienen materiales de proceso válidos.")
		return
	material_gotas.direction = Vector3.UP
	material_gotas.gravity = Vector3(0.0, -0.18, 0.0)
	var velocidad_burbujas: float = minf(velocidad_gotas_sifon * factor_emision, 1.1)
	material_gotas.initial_velocity_min = velocidad_burbujas * 0.55
	material_gotas.initial_velocity_max = velocidad_burbujas
	var velocidad_spray := velocidad_spray_superficie * factor_emision
	material_spray.initial_velocity_min = velocidad_spray * 0.55
	material_spray.initial_velocity_max = velocidad_spray
	refill_particles.emitting = true
	surface_spray_particles.emitting = true

	var tiempo: float = float(Time.get_ticks_msec()) / 1000.0
	for indice in range(refill_waves.size()):
		var onda := refill_waves[indice]
		if not is_instance_valid(onda):
			continue
		if indice >= refill_wave_materials.size():
			continue
		var material_onda := refill_wave_materials[indice]
		if not is_instance_valid(material_onda):
			continue
		onda.global_position = posicion_superficie + Vector3.UP * 0.035
		var fase := fposmod(
			tiempo / maxf(duracion_onda_recarga, 0.1) + float(indice) * 0.5,
			1.0
		)
		onda.scale = Vector3.ONE * lerpf(0.18, escala_maxima_onda_recarga, fase)
		var color_onda := color_onda_recarga
		color_onda.a *= 1.0 - fase
		material_onda.albedo_color = color_onda
		onda.visible = true

func _actualizar_manguera_fisica(delta: float) -> void:
	if (
		not is_instance_valid(manguera_succion)
		or manguera_succion.is_queued_for_deletion()
		or not manguera_succion.has_method("actualizar")
		or not is_instance_valid(model)
	):
		_manguera_toca_agua = false
		bombeo_continuo_activo = false
		manguera_fuera_alcance = false
		_objetivo_bombeo_actual = null
		_hay_objetivo_bombeo = false
		_cache_objetivo_bombeo.clear()
		_proxima_busqueda_bombeo_ms = 0
		is_refilling = false
		is_discharging = false
		return
	var solicitud_despliegue: bool = recarga_solicitada
	if (
		multiplayer.has_multiplayer_peer()
		and not multiplayer.is_server()
		and not is_multiplayer_authority()
	):
		solicitud_despliegue = is_refilling
	var datos_agua: Dictionary = _obtener_posicion_superficie_agua()
	var tiene_objetivo_agua: bool = not datos_agua.is_empty()
	var posicion_agua: Vector3 = Vector3.ZERO
	var distancia_agua: float = INF
	if tiene_objetivo_agua:
		posicion_agua = datos_agua["posicion"]
		var ancla_manguera: Vector3 = model.to_global(Vector3(0.0, -0.43, 0.0))
		distancia_agua = ancla_manguera.distance_to(posicion_agua)
	var alcanza_agua: bool = (
		tiene_objetivo_agua and distancia_agua <= longitud_manguera_maxima
	)
	is_near_water_source = alcanza_agua
	is_near_river_water = alcanza_agua and str(datos_agua.get("tipo", "")) == "rio"
	if solicitud_despliegue and alcanza_agua:
		var ahora_ms: int = Time.get_ticks_msec()
		var nodo_cacheado: Variant = _cache_objetivo_bombeo.get("nodo")
		var nodo_cacheado_invalido: bool = (
			_cache_objetivo_bombeo.has("nodo")
			and not is_instance_valid(nodo_cacheado)
		)
		if ahora_ms >= _proxima_busqueda_bombeo_ms or nodo_cacheado_invalido:
			_cache_objetivo_bombeo = _buscar_objetivo_bombeo(posicion_agua)
			_proxima_busqueda_bombeo_ms = ahora_ms + INTERVALO_CACHE_PUNTERIA_MS
	else:
		_cache_objetivo_bombeo.clear()
		_proxima_busqueda_bombeo_ms = 0
	var info_objetivo_bombeo: Dictionary = _cache_objetivo_bombeo
	_hay_objetivo_bombeo = not info_objetivo_bombeo.is_empty()
	_objetivo_bombeo_actual = info_objetivo_bombeo.get("nodo") as Node3D
	_posicion_objetivo_bombeo = info_objetivo_bombeo.get(
		"posicion",
		Vector3.ZERO
	)
	var desplegar: bool = (
		solicitud_despliegue
		and alcanza_agua
		and (_hay_objetivo_bombeo or not tanque_lleno())
		and not _menu_pausa_abierto
	)
	var ancla: Vector3 = model.to_global(Vector3(0.0, -0.43, 0.0))
	var viento: Vector3 = Vector3.ZERO
	if is_instance_valid(FireGridServer) and FireGridServer.activa:
		var viento_actual: Vector2 = FireGridServer.obtener_viento()
		var factor_viento: float = FireGridServer.obtener_factor_deriva_dron()
		viento = Vector3(viento_actual.x, 0.0, viento_actual.y) * factor_viento
	_manguera_toca_agua = bool(
		manguera_succion.call(
			"actualizar",
			delta,
			ancla,
			model.global_basis,
			posicion_agua,
			desplegar and tiene_objetivo_agua,
			velocity,
			viento,
			terrain_generator
		)
	)
	var bombeo_previo: bool = bombeo_continuo_activo
	bombeo_continuo_activo = (
		solicitud_despliegue
		and alcanza_agua
		and _hay_objetivo_bombeo
		and _manguera_toca_agua
	)
	manguera_fuera_alcance = recarga_solicitada and not alcanza_agua
	is_refilling = (
		solicitud_despliegue
		and alcanza_agua
		and _manguera_toca_agua
		and not _hay_objetivo_bombeo
		and not tanque_lleno()
	)
	is_discharging = bombeo_continuo_activo
	if bombeo_continuo_activo:
		_orientar_chorro_bombeo()
	if bombeo_continuo_activo and not bombeo_previo:
		ultima_actualizacion_punteria_ms = -INTERVALO_CACHE_PUNTERIA_MS

func _obtener_posicion_superficie_agua() -> Dictionary:
	var mejor_fuente: Dictionary = {}
	var distancia_mas_cercana: float = INF
	for fuente_variant: Node in get_tree().get_nodes_in_group("fuente_agua"):
		if (
			not is_instance_valid(fuente_variant)
			or fuente_variant.is_queued_for_deletion()
			or not fuente_variant is Node3D
			or not fuente_variant.has_method("obtener_punto_superficie_agua")
		):
			continue
		var fuente: Node3D = fuente_variant as Node3D
		var superficie_variant: Variant = fuente.call(
			"obtener_punto_superficie_agua",
			global_position
		)
		if not superficie_variant is Vector3:
			continue
		var superficie: Vector3 = superficie_variant
		var distancia: float = global_position.distance_to(superficie)
		if distancia >= distancia_mas_cercana:
			continue
		distancia_mas_cercana = distancia
		mejor_fuente = {
			"posicion": superficie,
			"distancia": distancia,
			"tipo": "estanque",
		}
	if (
		is_instance_valid(terrain_generator)
		and not terrain_generator.is_queued_for_deletion()
		and terrain_generator.has_method("get_river_center_x")
		and terrain_generator.has_method("get_river_width")
		and terrain_generator.has_method("get_river_surface_y")
	):
		var centro_rio_x: float = float(
			terrain_generator.call("get_river_center_x", global_position.z)
		)
		var ancho_rio: float = float(terrain_generator.call("get_river_width"))
		var superficie_rio_y: float = float(
			terrain_generator.call("get_river_surface_y", global_position.z)
		)
		var punto_rio: Vector3 = Vector3(
			clampf(
				global_position.x,
				centro_rio_x - ancho_rio * 0.5,
				centro_rio_x + ancho_rio * 0.5
			),
			superficie_rio_y,
			global_position.z
		)
		var distancia_rio: float = global_position.distance_to(punto_rio)
		if distancia_rio < distancia_mas_cercana:
			mejor_fuente = {
				"posicion": punto_rio,
				"distancia": distancia_rio,
				"tipo": "rio",
			}
	return mejor_fuente

func _buscar_objetivo_bombeo(posicion_agua: Vector3) -> Dictionary:
	var mejor_objetivo: Dictionary = {}
	var distancia_minima: float = INF
	var origen_chorro: Vector3 = nozzle.global_position
	var distancia_maxima_agua: float = longitud_manguera_maxima + alcance_chorro
	if is_instance_valid(FireGridServer) and FireGridServer.activa:
		var celdas: PackedInt32Array = FireGridServer.obtener_celdas_ardiendo()
		var alturas: PackedFloat32Array = FireGridServer.obtener_alturas()
		var origen: Vector2 = FireGridServer.obtener_origen()
		var tamano: Vector2i = FireGridServer.obtener_tamano_celdas()
		if tamano.x <= 0:
			return mejor_objetivo
		for indice: int in celdas:
			if indice < 0 or indice >= alturas.size():
				continue
			var celda_x: int = indice % tamano.x
			var celda_y: int = floori(float(indice) / float(tamano.x))
			var posicion: Vector3 = Vector3(
				origen.x + (float(celda_x) + 0.5) * 2.0,
				alturas[indice],
				origen.y + (float(celda_y) + 0.5) * 2.0
			)
			var altura_caida: float = global_position.y - posicion.y
			if (
				altura_caida < 0.0
				or altura_caida > minf(ALTURA_MAXIMA_LLUVIAS, alcance_chorro)
			):
				continue
			var distancia_chorro: float = origen_chorro.distance_to(posicion)
			if (
				distancia_chorro > alcance_chorro
				or posicion_agua.distance_to(posicion) > distancia_maxima_agua
				or distancia_chorro >= distancia_minima
			):
				continue
			distancia_minima = distancia_chorro
			mejor_objetivo = {"posicion": posicion}
		return mejor_objetivo

	for fuego: Node in get_tree().get_nodes_in_group("fuego"):
		if (
			not is_instance_valid(fuego)
			or fuego.is_queued_for_deletion()
			or not fuego.is_inside_tree()
			or not fuego.is_visible_in_tree()
			or not fuego.is_in_group("arbol_simulado")
			or not fuego.has_method("recibir_agua")
			or not fuego is Node3D
		):
			continue
		var intensidad_variant: Variant = fuego.get("intensidad_fuego")
		if (
			typeof(intensidad_variant) != TYPE_FLOAT
			and typeof(intensidad_variant) != TYPE_INT
		):
			continue
		if float(intensidad_variant) <= 0.0:
			continue
		var arbol: Node3D = fuego as Node3D
		var posicion_arbol: Vector3 = arbol.global_position
		if arbol.has_method("get_fire_target_position"):
			var posicion_objetivo_variant: Variant = arbol.call(
				"get_fire_target_position"
			)
			if posicion_objetivo_variant is Vector3:
				posicion_arbol = posicion_objetivo_variant
		var distancia_chorro: float = origen_chorro.distance_to(posicion_arbol)
		if (
			distancia_chorro > alcance_chorro
			or posicion_agua.distance_to(posicion_arbol) > distancia_maxima_agua
			or distancia_chorro >= distancia_minima
		):
			continue
		distancia_minima = distancia_chorro
		mejor_objetivo = {
			"nodo": arbol,
			"posicion": posicion_arbol,
		}
	return mejor_objetivo

func _orientar_chorro_bombeo() -> void:
	if not _hay_objetivo_bombeo or not is_instance_valid(nozzle):
		return
	var direccion: Vector3 = _posicion_objetivo_bombeo - nozzle.global_position
	if direccion.length_squared() <= 0.000001:
		return
	var direccion_normalizada: Vector3 = direccion.normalized()
	var arriba: Vector3 = Vector3.UP
	if absf(direccion_normalizada.dot(arriba)) > 0.98:
		arriba = Vector3.FORWARD
	nozzle.look_at(_posicion_objetivo_bombeo, arriba)
	if is_instance_valid(water_stream):
		water_stream.global_transform = nozzle.global_transform * Transform3D(
			Basis.IDENTITY,
			Vector3(0.0, 0.0, -0.2)
		)
		water_stream.emitting = bombeo_continuo_activo

func _actualizar_visual_chorro() -> void:
	if is_instance_valid(water_jet_core):
		water_jet_core.scale.y = alcance_chorro
		water_jet_core.position.z = -alcance_chorro * 0.5
	if is_instance_valid(water_stream):
		var velocidad_particulas := maxf(alcance_chorro * 0.72, 12.0)
		water_stream.lifetime = alcance_chorro / maxf(velocidad_particulas * 0.65, 1.0)
		water_stream.visibility_aabb = AABB(
			Vector3(-3.0, -3.0, -alcance_chorro - 2.0),
			Vector3(6.0, 6.0, alcance_chorro * 2.0 + 4.0)
		)
		var stream_material := water_stream.process_material as ParticleProcessMaterial
		if is_instance_valid(stream_material):
			stream_material.direction = Vector3(0.0, 0.0, -1.0)
			stream_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			stream_material.emission_sphere_radius = 0.045
			stream_material.spread = 7.0
			stream_material.gravity = Vector3(0.0, -2.0, 0.0)
			stream_material.initial_velocity_min = velocidad_particulas * 0.75
			stream_material.initial_velocity_max = velocidad_particulas

func _crear_particulas(
	nombre: String, parent: Node3D, position: Vector3, amount: int, lifetime: float,
	direction: Vector3, initial_speed: float, spread: float, color: Color
) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.name = nombre
	particles.position = position
	particles.amount = amount
	particles.lifetime = lifetime
	particles.local_coords = true
	particles.emitting = false
	var process_material := ParticleProcessMaterial.new()
	process_material.direction = direction
	process_material.initial_velocity_min = initial_speed * 0.75
	process_material.initial_velocity_max = initial_speed
	process_material.spread = spread
	process_material.gravity = Vector3.ZERO
	particles.process_material = process_material
	var particle_material := _material(color, 0.25)
	particle_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var particle_mesh := SphereMesh.new()
	particle_mesh.radius = 0.10 if nombre == "ChorroAgua" else 0.045
	particle_mesh.height = 0.20 if nombre == "ChorroAgua" else 0.09
	particle_mesh.material = particle_material
	particles.draw_pass_1 = particle_mesh
	parent.add_child(particles)
	return particles

func _actualizar_nivel_tanques() -> void:
	var ratio := clampf(agua_actual / agua_maxima, 0.0, 1.0) if agua_maxima > 0.0 else 0.0
	for fill in tank_fills:
		fill.scale.y = maxf(ratio, 0.001)
		fill.position.y = -0.34 + 0.14 * ratio

func _material(color: Color, metallic: float = 0.0, roughness: float = 0.5) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material

func _add_cylinder(
	parent: Node3D, node_name: String, radius: float, height: float,
	material: StandardMaterial3D, position: Vector3, radial_segments: int = 24
) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = node_name
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = radial_segments
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	parent.add_child(instance)
	return instance

func _add_box(
	parent: Node3D, node_name: String, size: Vector3, material: StandardMaterial3D,
	position: Vector3, rotation_y: float = 0.0
) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = node_name
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	instance.rotation.y = rotation_y
	parent.add_child(instance)
	return instance

func _add_sphere(
	parent: Node3D,
	node_name: String,
	shape_scale: Vector3,
	material: StandardMaterial3D,
	position: Vector3,
	rotation: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = node_name
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 24
	mesh.rings = 12
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	instance.rotation = rotation
	instance.scale = shape_scale
	parent.add_child(instance)
	return instance

func _add_capsule(
	parent: Node3D,
	node_name: String,
	radius: float,
	height: float,
	material: StandardMaterial3D,
	position: Vector3,
	shape_scale: Vector3 = Vector3.ONE,
	rotation: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = node_name
	var mesh: CapsuleMesh = CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 20
	mesh.rings = 8
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	instance.scale = shape_scale
	instance.rotation = rotation
	parent.add_child(instance)
	return instance

func _add_cylinder_between(
	parent: Node3D, node_name: String, start: Vector3, finish: Vector3,
	radius: float, material: StandardMaterial3D
) -> MeshInstance3D:
	var difference := finish - start
	var instance := _add_cylinder(
		parent, node_name, radius, difference.length(), material, (start + finish) * 0.5
	)
	instance.quaternion = Quaternion(Vector3.UP, difference.normalized())
	return instance

func _add_light(parent: Node3D, node_name: String, color: Color, position: Vector3) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.name = node_name
	light.light_color = color
	light.light_energy = 1.2
	light.omni_range = 1.5
	light.position = position
	parent.add_child(light)
	return light

func _add_led_lens(parent: Node3D, node_name: String, color: Color, position: Vector3) -> MeshInstance3D:
	var lens := MeshInstance3D.new()
	lens.name = node_name
	var mesh := SphereMesh.new()
	mesh.radius = 0.035
	mesh.height = 0.07
	lens.mesh = mesh
	var material := _material(color, 0.1, 0.3)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 1.5
	lens.material_override = material
	lens.position = position
	parent.add_child(lens)
	return lens
