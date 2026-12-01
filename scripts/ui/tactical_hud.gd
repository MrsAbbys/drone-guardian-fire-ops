extends CanvasLayer

signal incendio_controlado

const FLECHAS_BASE: Array[String] = ["↑", "↗", "→", "↘", "↓", "↙", "←", "↖"]
const RETRATO_NORMAL := preload("res://imagenes_sargento/bien.jpg")
const RETRATO_CERCA := preload("res://imagenes_sargento/cerca.jpg")
const RETRATO_ENOJADO := preload("res://imagenes_sargento/enojado.png")
const RETRATO_CONTENTO := preload("res://imagenes_sargento/bien.jpg")
const TextosHartman := preload("res://scripts/ui/textos_hartman.gd")
const SCRIPT_MARCADORES_TERMICOS := preload("res://scripts/ui/thermal_grid_overlay.gd")
const SCRIPT_MINIMAPA := preload("res://scripts/ui/tactical_minimap.gd")
const SHADER_VISION_TERMICA := preload("res://assets/shaders/thermal_vision.gdshader")
const BLOQUEO_GUIA_ALARMA_MS: int = 4000
const INTERVALO_MENSAJES_GUIA_MS: int = 2000
const INTERVALO_ANIMO_POSICION_MS: int = 5000
const INTERVALO_ANIMO_EXITO_MS: int = 4000
const TEXTOS_ESCENA: Dictionary = {
	"TopBar/TitleBox/GameTitle": "HUD_GAME_TITLE",
	"TopBar/TitleBox/SectorLabel": "HUD_SECTOR_LABEL",
	"TopBar/GridData/DroneModel": "HUD_DRONE_MODEL",
	"TopBar/GridData/Signal": "HUD_TELEMETRY_STATUS",
	"TopBar/GridData/GPS": "HUD_GPS_STATUS",
	"LeftColumn/LeftStack/WeatherPanel/Title": "HUD_WEATHER_TITLE",
	"RightColumn/RightStack/FireStatePanel/Title": "HUD_FIRE_TITLE",
	"RightColumn/RightStack/TacticalRadar/RadarTitle": "HUD_MAP_TITLE",
	"RightColumn/RightStack/TacticalRadar/Legend": "HUD_MAP_LEGEND",
	"RightColumn/RightStack/EventsPanel/EventsContent/Title": "HUD_EVENT_LOG_TITLE",
	"BottomBar/BottomContent/BottomBlocks/CamerasBox/Content/CamHeader": "HUD_CAMERA_TITLE",
	"BottomBar/BottomContent/BottomBlocks/CamerasBox/Content/BtnRow/BtnRGB": "HUD_CAMERA_RGB",
	"BottomBar/BottomContent/BottomBlocks/CamerasBox/Content/BtnRow/BtnThermal": "HUD_CAMERA_THERMAL",
	"BottomBar/BottomContent/BottomBlocks/CamerasBox/Content/BtnRow/BtnRecon": "HUD_CAMERA_RECON",
	"BottomBar/BottomContent/BottomBlocks/CamerasBox/Content/CamInfo": "HUD_CAMERA_INFO",
	"BottomBar/BottomContent/BottomBlocks/HartmanBox/PixelArtPortrait/PortraitLabel": "HUD_HARTMAN_PORTRAIT",
	"BottomBar/BottomContent/BottomBlocks/HartmanBox/NameTag": "HUD_HARTMAN_NAME",
	"BottomBar/BottomContent/BottomBlocks/MissionObjectives/ObjTitle": "HUD_OBJECTIVES_TITLE",
	"BottomBar/BottomContent/BottomBlocks/AlertsTimeBlock/AlertsBox/AlertTitle": "HUD_ALERTS_TITLE",
	"BottomBar/BottomContent/BottomBlocks/AlertsTimeBlock/TimerBox/TimerTitle": "HUD_TIMER_TITLE",
	"BottomBar/BottomContent/BottomBlocks/AlertsTimeBlock/TimerBox/BtnRTL": "HUD_RETURN_TO_BASE",
}

@export_group("Feedback de recarga")
@export_range(0.1, 1.5, 0.05) var duracion_pulso_barra_agua: float = 0.45
@export var color_pulso_barra_agua: Color = Color(0.35, 0.8, 1.0, 1.0)
@export var texto_estado_recarga: String = "RECARGANDO…"
@export_range(5.0, 40.0, 1.0) var velocidad_animacion_barra_agua: float = 18.0

var textos_hartman = TextosHartman.new()
@onready var lbl_alt: Label = $TopBar/GridData/AltVal
@onready var lbl_speed: Label = $TopBar/GridData/SpeedVal
@onready var lbl_dist: Label = $TopBar/GridData/DistVal
@onready var lbl_time: Label = $TopBar/GridData/TimeVal
@onready var lbl_timer_bottom: Label = $BottomBar/BottomContent/BottomBlocks/AlertsTimeBlock/TimerBox/TimeLeftVal
@onready var dialogue_text: Label = $BottomBar/BottomContent/BottomBlocks/HartmanBox/DialogueText
@onready var fire_ext_label: Label = $RightColumn/RightStack/FireStatePanel/FireData
@onready var obj_checklist: Label = $BottomBar/BottomContent/BottomBlocks/MissionObjectives/ObjList
@onready var alert_label: Label = $BottomBar/BottomContent/BottomBlocks/AlertsTimeBlock/AlertsBox/AlertList
@onready var water_bar: ProgressBar = $BottomBar/BottomContent/BottomBlocks/AlertsTimeBlock/AlertsBox/WaterBar
@onready var hartman_portrait: TextureRect = $BottomBar/BottomContent/BottomBlocks/HartmanBox/PixelArtPortrait
@onready var detalles_meteorologia: Label = $LeftColumn/LeftStack/WeatherPanel/Details

var flight_seconds: float = 192.0
var mission_seconds_left: float = 900.0
var fires_remaining: int = 0
var initial_fire_count: int = 0
var is_fire_defeated: bool = false
var is_mission_failed: bool = false
var post_mission_timer: float = 0.0
var drone_landed: bool = false
var fire_manager: Node
var speed_feedback_label: Label
var alcance_chorro_label: Label
var speed_feedback_tween: Tween
var capa_punteria: Control
var reticula_punteria: Label
var distancia_punteria_label: Label
var punto_impacto_punteria: ColorRect
var flecha_punteria: Label
var ultimo_mensaje_guia: String = ""
var ultima_guia_ms: int = -10000
var ultima_alarma_ms: int = -10000
var ultima_advertencia_desperdicio: String = ""
var ultima_advertencia_desperdicio_ms: int = -10000
var guia_visible_hasta_ms: int = -10000
var ultima_clave_dialogo_hartman: String = ""
var indicador_viento: VBoxContainer
var flecha_viento: Label
var texto_viento: Label
var aviso_viento: Label
var _viento_direccion: Vector2 = Vector2.RIGHT
var _viento_velocidad: float = 0.0
var _temperatura_clima: float = 32.0
var _humedad_clima: int = 35
var _velocidad_clima_kmh: float = 18.0
var _direccion_clima: String = "SE"
var _clima_real_en_uso: bool = false
var _aviso_viento_direccion: Vector2 = Vector2.RIGHT
var _aviso_viento_velocidad: float = 0.0
var _aviso_viento_segundos: float = 0.0
var _tiempo_parpadeo_viento: float = 0.0
var _rol_local: StringName = &""
var _vision_termica_restante: float = 0.0
var _marca_objetivo_posicion: Vector3 = Vector3.ZERO
var _marca_objetivo_hasta_ms: int = 0
var _capa_vision_termica: ColorRect
var _marcadores_termicos: Control
var _material_vision_termica: ShaderMaterial
var _etiqueta_rol: Label
var _etiqueta_marca_objetivo: Label
var _alerta_objetivo_critico: Label
var _flecha_objetivo_critico: Label
var _dron_local_objetivo: Node3D
var _helipuerto_base: Node3D
var _indicador_regreso_base: Label
var _objetivo_critico_actual: Dictionary = {}
var _objetivos_criticos_estado: Dictionary = {}
var _tiempo_parpadeo_objetivo: float = 0.0
var _texto_resumen_objetivos: String = ""
var _panel_eventos: PanelContainer
var _scroll_eventos: ScrollContainer
var _texto_eventos: Label
var _eventos: Array[String] = []
var _ultima_reaccion_posicion_ms: int = -10000
var _ultima_reaccion_descarga_ms: int = -10000
var _ultima_reaccion_exito_ms: int = -10000
var _buena_posicion_previa: bool = false
var _menu_pausa: Control
var _menu_pausa_abierto: bool = false
var _pauso_simulacion: bool = false
var _recarga_activa: bool = false
var _bombeo_continuo_activo: bool = false
var _manguera_fuera_alcance: bool = false
var _pulso_barra_agua: Tween
var _color_barra_agua_original: Color = Color.WHITE
var _agua_barra_visual: float = 0.0
var _agua_barra_objetivo: float = 0.0
var _agua_barra_maxima: float = 50.0

func _ready() -> void:
	_traducir_textos_escena()
	get_viewport().size_changed.connect(_adaptar_layout_hud)
	_panel_eventos = $RightColumn/RightStack/EventsPanel
	_scroll_eventos = $RightColumn/RightStack/EventsPanel/EventsContent/EventsScroll
	_texto_eventos = $RightColumn/RightStack/EventsPanel/EventsContent/EventsScroll/Events
	if is_instance_valid(_scroll_eventos):
		_scroll_eventos.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_scroll_eventos.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	if is_instance_valid(_texto_eventos):
		_texto_eventos.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if is_instance_valid(water_bar):
		_color_barra_agua_original = water_bar.modulate
	_decir_hartman("bienvenida", "near")
	FireGridServer.viento_cambiado.connect(_al_cambiar_viento)
	FireGridServer.viento_proximo.connect(_al_anunciar_viento)
	FireGridServer.objetivo_critico_amenazado.connect(_al_objetivo_critico_amenazado)
	FireGridServer.objetivo_critico_perdido.connect(_al_objetivo_critico_perdido)
	FireGridServer.objetivos_criticos_actualizados.connect(_al_resultado_objetivos_criticos)
	fire_manager = get_tree().root.find_child("FireManager", true, false)
	if is_instance_valid(fire_manager):
		_conectar_senal_fire_manager("fuegos_actualizados", _on_fuegos_actualizados)
		_conectar_senal_fire_manager("incendio_controlado", _on_manager_incendio_controlado)
		_conectar_senal_fire_manager("incendio_agotado", _on_manager_incendio_agotado)
		_conectar_senal_fire_manager(
			"incendio_descontrolado", _on_manager_incendio_descontrolado
		)
	_crear_vision_termica()
	speed_feedback_label = Label.new()
	speed_feedback_label.anchor_left = 0.5
	speed_feedback_label.anchor_right = 0.5
	speed_feedback_label.offset_left = -200.0
	speed_feedback_label.offset_top = 122.0
	speed_feedback_label.offset_right = 200.0
	speed_feedback_label.offset_bottom = 148.0
	speed_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	speed_feedback_label.add_theme_font_size_override("font_size", 22)
	speed_feedback_label.add_theme_color_override("font_color", Color("#d5e7a5"))
	speed_feedback_label.visible = false
	add_child(speed_feedback_label)
	alcance_chorro_label = Label.new()
	alcance_chorro_label.text = tr("HUD_OUT_OF_RANGE")
	alcance_chorro_label.anchor_left = 0.5
	alcance_chorro_label.anchor_right = 0.5
	alcance_chorro_label.offset_left = -130.0
	alcance_chorro_label.offset_top = 64.0
	alcance_chorro_label.offset_right = 130.0
	alcance_chorro_label.offset_bottom = 88.0
	alcance_chorro_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	alcance_chorro_label.add_theme_font_size_override("font_size", 14)
	alcance_chorro_label.add_theme_color_override("font_color", Color("#ff684f"))
	alcance_chorro_label.visible = false
	add_child(alcance_chorro_label)
	_crear_interfaz_punteria()
	_crear_indicador_viento()
	_crear_indicadores_rol()
	_crear_indicador_objetivo_critico()
	_crear_minimapa_tactico()
	_crear_indicador_regreso_base()
	_crear_menu_pausa()
	_adaptar_layout_hud()
	_helipuerto_base = get_tree().get_first_node_in_group("base_helipad") as Node3D
	if not MissionResults.mision_finalizada.is_connected(_al_finalizar_mision):
		MissionResults.mision_finalizada.connect(_al_finalizar_mision)
	var viento_actual := FireGridServer.obtener_viento()
	_al_cambiar_viento(
		FireGridServer.obtener_direccion_viento(),
		viento_actual.length()
	)
	_configurar_filtros_mouse(self)

func _conectar_senal_fire_manager(nombre: String, callback: Callable) -> void:
	if not is_instance_valid(fire_manager):
		return
	if not fire_manager.has_signal(nombre):
		push_error("FireManager no tiene la señal %s." % nombre)
		return
	if not fire_manager.is_connected(nombre, callback):
		fire_manager.connect(nombre, callback)

func _configurar_filtros_mouse(nodo: Node) -> void:
	if nodo is Control:
		var control := nodo as Control
		control.mouse_filter = (
			Control.MOUSE_FILTER_STOP
			if control is BaseButton or control == _menu_pausa
			else Control.MOUSE_FILTER_IGNORE
		)
	if not nodo.child_entered_tree.is_connected(_al_agregar_control_hud):
		nodo.child_entered_tree.connect(_al_agregar_control_hud)
	for hijo in nodo.get_children():
		_configurar_filtros_mouse(hijo)

func _al_agregar_control_hud(nodo: Node) -> void:
	_configurar_filtros_mouse(nodo)

func _traducir_textos_escena() -> void:
	for ruta in TEXTOS_ESCENA:
		var control := get_node_or_null(str(ruta)) as Control
		if not is_instance_valid(control):
			push_error("No se encontró el texto del HUD en la ruta %s." % ruta)
			continue
		control.set("text", tr(str(TEXTOS_ESCENA[ruta])))

func _adaptar_layout_hud() -> void:
	var tamano := get_viewport().get_visible_rect().size
	if tamano.x <= 0.0 or tamano.y <= 0.0:
		return
	var ancho_columna: float = 240.0 if tamano.x >= 1200.0 else 216.0
	if tamano.x < 960.0:
		ancho_columna = 192.0
	var columna_izquierda := get_node_or_null("LeftColumn") as MarginContainer
	var columna_derecha := get_node_or_null("RightColumn") as MarginContainer
	if is_instance_valid(columna_izquierda):
		columna_izquierda.offset_right = 12.0 + ancho_columna
	if is_instance_valid(columna_derecha):
		columna_derecha.offset_left = -12.0 - ancho_columna

	var altura_reducida: bool = tamano.y < 800.0
	var muy_baja: bool = tamano.y < 560.0
	var clima := get_node_or_null("LeftColumn/LeftStack/WeatherPanel") as Control
	var titulo_clima := get_node_or_null(
		"LeftColumn/LeftStack/WeatherPanel/Title"
	) as Label
	var detalles_clima := get_node_or_null(
		"LeftColumn/LeftStack/WeatherPanel/Details"
	) as Label
	var panel_fuego := get_node_or_null("RightColumn/RightStack/FireStatePanel") as Control
	var titulo_fuego := get_node_or_null(
		"RightColumn/RightStack/FireStatePanel/Title"
	) as Label
	var datos_fuego := get_node_or_null(
		"RightColumn/RightStack/FireStatePanel/FireData"
	) as Label
	var panel_mapa := get_node_or_null("RightColumn/RightStack/TacticalRadar") as Control
	var mapa := get_node_or_null("RightColumn/RightStack/TacticalRadar/MapSim") as Control
	var titulo_mapa := get_node_or_null(
		"RightColumn/RightStack/TacticalRadar/RadarTitle"
	) as Label
	var leyenda_mapa := get_node_or_null(
		"RightColumn/RightStack/TacticalRadar/Legend"
	) as Label
	var panel_eventos := get_node_or_null("RightColumn/RightStack/EventsPanel") as Control
	var altura_fuego: float = 112.0 if muy_baja else (132.0 if altura_reducida else 170.0)
	var altura_mapa: float = 130.0 if muy_baja else (166.0 if altura_reducida else 196.0)
	var altura_clima: float = (
		140.0 if muy_baja else (210.0 if tamano.y >= 680.0 else 170.0)
	)
	if is_instance_valid(clima):
		clima.custom_minimum_size.y = altura_clima
	if is_instance_valid(titulo_clima):
		titulo_clima.offset_right = ancho_columna - 16.0
	if is_instance_valid(detalles_clima):
		detalles_clima.offset_right = ancho_columna - 16.0
		detalles_clima.add_theme_font_size_override(
			"font_size",
			9 if muy_baja else 10
		)
		detalles_clima.add_theme_constant_override("line_spacing", 0)
	if is_instance_valid(indicador_viento):
		indicador_viento.position = Vector2(8.0, 146.0)
		indicador_viento.size = Vector2(ancho_columna - 16.0, 56.0)
		indicador_viento.custom_minimum_size = Vector2(ancho_columna - 16.0, 56.0)
		indicador_viento.visible = tamano.y >= 680.0
	if is_instance_valid(panel_fuego):
		panel_fuego.custom_minimum_size.y = altura_fuego
	if is_instance_valid(titulo_fuego):
		titulo_fuego.offset_right = ancho_columna - 16.0
	if is_instance_valid(datos_fuego):
		datos_fuego.offset_right = ancho_columna - 16.0
		datos_fuego.offset_bottom = altura_fuego - 8.0
		datos_fuego.add_theme_font_size_override(
			"font_size",
			9 if muy_baja else (10 if altura_reducida else 11)
		)
	if is_instance_valid(panel_mapa):
		panel_mapa.custom_minimum_size.y = altura_mapa
	if is_instance_valid(mapa):
		mapa.offset_right = ancho_columna - 10.0
		mapa.offset_bottom = altura_mapa - 38.0
	if is_instance_valid(titulo_mapa):
		titulo_mapa.offset_right = ancho_columna - 8.0
	if is_instance_valid(leyenda_mapa):
		leyenda_mapa.offset_top = altura_mapa - 32.0
		leyenda_mapa.offset_right = ancho_columna - 8.0
		leyenda_mapa.offset_bottom = altura_mapa - 6.0
	if is_instance_valid(panel_eventos):
		panel_eventos.visible = tamano.y >= 560.0
		panel_eventos.custom_minimum_size.y = 58.0 if altura_reducida else 80.0

	var grid_datos := get_node_or_null("TopBar/GridData") as Control
	if is_instance_valid(grid_datos):
		grid_datos.offset_left = -minf(840.0, maxf(tamano.x - 400.0, 420.0))
		grid_datos.add_theme_constant_override(
			"separation",
			8 if tamano.x < 1100.0 else 18
		)
	var etiqueta_sector := get_node_or_null("TopBar/TitleBox/SectorLabel") as Control
	if is_instance_valid(etiqueta_sector):
		etiqueta_sector.visible = tamano.x >= 900.0
	var bloques_inferiores := get_node_or_null(
		"BottomBar/BottomContent/BottomBlocks"
	) as HBoxContainer
	if is_instance_valid(bloques_inferiores):
		var ancho_bloque: float = clampf((tamano.x - 64.0) / 4.0, 176.0, 240.0)
		for bloque in bloques_inferiores.get_children():
			if bloque is Control:
				(bloque as Control).custom_minimum_size.x = ancho_bloque

func _process(delta: float) -> void:
	if _pauso_simulacion:
		return
	if is_instance_valid(water_bar):
		_agua_barra_visual = move_toward(
			_agua_barra_visual,
			_agua_barra_objetivo,
			velocidad_animacion_barra_agua * delta
		)
		water_bar.max_value = _agua_barra_maxima
		water_bar.value = _agua_barra_visual
	_actualizar_alerta_objetivo_critico(delta)
	if _rol_local == &"tactico":
		_actualizar_etiqueta_rol()
	if _vision_termica_restante > 0.0:
		_vision_termica_restante = maxf(_vision_termica_restante - delta, 0.0)
		if _vision_termica_restante <= 0.0:
			_capa_vision_termica.visible = false
			_material_vision_termica.set_shader_parameter("thermal_enabled", false)
	if Time.get_ticks_msec() >= _marca_objetivo_hasta_ms:
		_etiqueta_marca_objetivo.visible = false
	else:
		_actualizar_posicion_marca_objetivo()
	flight_seconds += delta
	mission_seconds_left = MissionResults.tiempo_restante_segundos()
	if _aviso_viento_segundos > 0.0:
		_aviso_viento_segundos = maxf(0.0, _aviso_viento_segundos - delta)
		_tiempo_parpadeo_viento += delta
		aviso_viento.text = tr("HUD_WIND_CHANGE_IN") % [
			ceili(_aviso_viento_segundos), _punto_cardinal(_aviso_viento_direccion)
		]
		aviso_viento.modulate.a = 0.35 + absf(sin(_tiempo_parpadeo_viento * 5.0)) * 0.65
		aviso_viento.visible = _aviso_viento_segundos > 0.0
	else:
		aviso_viento.visible = false
	
	var f_min = int(flight_seconds) / 60
	var f_sec = int(flight_seconds) % 60
	if lbl_time:
		lbl_time.text = "%02d:%02d\n%s" % [f_min, f_sec, tr("HUD_TIME")]
		
	var segundos_restantes: int = ceili(mission_seconds_left)
	var m_min: int = segundos_restantes / 60
	var m_sec: int = segundos_restantes % 60
	if lbl_timer_bottom:
		lbl_timer_bottom.text = "%02d:%02d" % [m_min, m_sec]

	# Si la misión ya acabó y el dron sigue dando vueltas en lugar de aterrizar
	if is_fire_defeated and not drone_landed:
		post_mission_timer += delta
		_actualizar_guia_regreso_base()
		if post_mission_timer >= 12.0 and post_mission_timer < 12.2:
			trigger_hartman_warning("delay_rtb")
		elif post_mission_timer >= 24.0 and post_mission_timer < 24.2:
			_decir_hartman("regreso_urgente", "angry")
	elif is_instance_valid(_indicador_regreso_base):
		_indicador_regreso_base.visible = false

func _unhandled_input(event: InputEvent) -> void:
	if (
		event is InputEventKey
		and event.pressed
		and not event.echo
		and event.keycode == KEY_ESCAPE
	):
		_alternar_menu_pausa()
		get_viewport().set_input_as_handled()
		return
func update_telemetry(alt: float, spd: float, dist: float, water: float, max_water: float, near_water: bool, health: float) -> void:
	if lbl_alt:
		lbl_alt.text = "%d M\n%s" % [int(alt), tr("HUD_ALTITUDE")]
	if lbl_speed:
		lbl_speed.text = "%d M/S\n%s" % [int(spd), tr("HUD_SPEED")]
	if lbl_dist:
		lbl_dist.text = "%d M\n%s" % [int(dist), tr("HUD_BASE_DISTANCE")]

	update_water_level(water, max_water)
	if alert_label:
		alert_label.add_theme_font_size_override("font_size", 14)
		if health <= 35.0:
			alert_label.text = tr("HUD_CRITICAL_DAMAGE") % int(health)
		elif _bombeo_continuo_activo:
			alert_label.text = tr("HUD_PUMPING_CONTINUOUS")
		elif _manguera_fuera_alcance:
			alert_label.text = tr("HUD_HOSE_OUT_OF_RANGE")
		elif _recarga_activa:
			alert_label.text = texto_estado_recarga
		elif near_water and water < max_water:
			alert_label.text = tr("HUD_REFILLING") % [int(water), int(max_water)]
		else:
			alert_label.text = tr("HUD_WATER_HEALTH") % [
				int(water), int(max_water), int(health)
			]

func update_water_level(current: float, maximum: float) -> void:
	if water_bar:
		_agua_barra_maxima = maximum
		_agua_barra_objetivo = clampf(current, 0.0, maximum)
		if _agua_barra_objetivo <= 0.0:
			_agua_barra_visual = 0.0

func actualizar_estado_recarga(activa: bool) -> void:
	if _recarga_activa == activa:
		return
	_recarga_activa = activa
	if is_instance_valid(_pulso_barra_agua) and _pulso_barra_agua.is_running():
		_pulso_barra_agua.kill()
	if not is_instance_valid(water_bar):
		return
	if not activa:
		water_bar.modulate = _color_barra_agua_original
		return
	_pulso_barra_agua = create_tween().set_loops()
	_pulso_barra_agua.tween_property(
		water_bar, "modulate", color_pulso_barra_agua, duracion_pulso_barra_agua * 0.5
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_pulso_barra_agua.tween_property(
		water_bar, "modulate", _color_barra_agua_original, duracion_pulso_barra_agua * 0.5
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func actualizar_estado_bombeo(activo: bool, fuera_de_alcance: bool) -> void:
	_bombeo_continuo_activo = activo
	_manguera_fuera_alcance = fuera_de_alcance and not activo

func notify_refilling(_current: float, _max_w: float) -> void:
	if ultima_clave_dialogo_hartman != "recargando":
		_decir_hartman("recargando")

func set_hartman_dialogue(text: String, portrait_state: String = "normal") -> void:
	ultima_clave_dialogo_hartman = ""
	if dialogue_text:
		dialogue_text.text = text
	if hartman_portrait:
		match portrait_state:
			"angry":
				hartman_portrait.texture = RETRATO_ENOJADO
			"near":
				hartman_portrait.texture = RETRATO_CERCA
			"happy":
				hartman_portrait.texture = RETRATO_CONTENTO
			_:
				hartman_portrait.texture = RETRATO_NORMAL

func _decir_hartman(clave: String, portrait_state: String = "normal", parametros: Dictionary = {}) -> String:
	var mensaje: String = textos_hartman.obtener(clave, parametros)
	if mensaje.is_empty():
		return ""
	set_hartman_dialogue(mensaje, portrait_state)
	ultima_clave_dialogo_hartman = clave
	return mensaje

func trigger_hartman_dialogue(text: String) -> void:
	set_hartman_dialogue(text)

func trigger_hartman_warning(reason: String, causa: String = "") -> void:
	if reason in ["empty_tank", "fire_damage", "delay_rtb"]:
		ultima_alarma_ms = Time.get_ticks_msec()
	if reason == "spray_out_of_range":
		if Time.get_ticks_msec() - ultima_alarma_ms < BLOQUEO_GUIA_ALARMA_MS:
			return
		_decir_hartman("fuera_de_alcance_antes_disparo", "near")
		return
	if reason == "wasted_water":
		if not causa.is_empty():
			var ahora_ms := Time.get_ticks_msec()
			if (
				causa == ultima_advertencia_desperdicio
				and ahora_ms - ultima_advertencia_desperdicio_ms < BLOQUEO_GUIA_ALARMA_MS
			):
				return
			ultima_advertencia_desperdicio = causa
			ultima_advertencia_desperdicio_ms = ahora_ms
	match reason:
		"idle":
			_decir_hartman("inactividad", "angry")
		"no_source":
			_decir_hartman("sin_fuente", "angry")
		"empty_tank":
			_decir_hartman("tanque_vacio", "angry")
		"wasted_water":
			match causa:
				"fuera_de_alcance":
					_decir_hartman("desperdicio_fuera_de_alcance", "angry")
				"punto_muy_bajo":
					_decir_hartman("desperdicio_punto_muy_bajo", "angry")
				"punto_muy_alto":
					_decir_hartman("desperdicio_punto_muy_alto", "angry")
				"desviado_lateral":
					_decir_hartman("desperdicio_desviado_lateral", "angry")
				_:
					_decir_hartman("desperdicio_pasto_limpio", "angry")
		"collision_damage":
			_decir_hartman("danio_colision", "angry")
		"fire_damage":
			_decir_hartman("alarma_termica", "angry")
		"delay_rtb":
			_decir_hartman("demora_regreso", "angry")

func register_fire_stream_hit(_amount: float, is_extinguished: bool) -> void:
	_actualizar_contador_fuego()
	if _amount <= 0.0:
		return
	var ahora_ms: int = Time.get_ticks_msec()
	if is_extinguished:
		if is_fire_defeated or ahora_ms - _ultima_reaccion_exito_ms < INTERVALO_ANIMO_EXITO_MS:
			return
		_ultima_reaccion_exito_ms = ahora_ms
		_ultima_reaccion_descarga_ms = ahora_ms
		set_hartman_dialogue("¡Buen trabajo, siga así!", "happy")
		return
	if is_fire_defeated:
		return
	if (
		AjustesAyuda.nivel_ayuda == AjustesAyuda.AYUDA_ALTA
		and ahora_ms < guia_visible_hasta_ms
	):
		return
	if ahora_ms - _ultima_reaccion_descarga_ms < 4500:
		return
	_ultima_reaccion_descarga_ms = ahora_ms
	_decir_hartman("buena_posicion_descarga", "near")

func notificar_buena_posicion_tiro(info: Dictionary) -> void:
	var buena_posicion: bool = (
		info.get("estado", "SIN_OBJETIVO") == "EN_BLANCO"
		and bool(info.get("dentro_del_chorro", false))
		and float(info.get("agua_actual", 0.0)) > 0.0
	)
	if not buena_posicion:
		_buena_posicion_previa = false
		return
	if _buena_posicion_previa:
		return
	_buena_posicion_previa = true
	var ahora_ms: int = Time.get_ticks_msec()
	if ahora_ms - _ultima_reaccion_posicion_ms < INTERVALO_ANIMO_POSICION_MS or is_fire_defeated:
		return
	_ultima_reaccion_posicion_ms = ahora_ms
	var disparando: bool = bool(info.get("disparando", false))
	set_hartman_dialogue(
		"¡Suelte el agua, piloto!" if disparando else "¡En posición, dispare ahora!",
		"near"
	)

func register_fire_tree(tree: Node) -> void:
	if not is_instance_valid(tree) or tree.is_queued_for_deletion():
		return
	if not tree.has_signal("fuego_apagado"):
		push_error("El árbol en llamas debe emitir la señal fuego_apagado.")
		return
	if not tree.is_connected("fuego_apagado", _on_tree_extinguished):
		tree.connect("fuego_apagado", _on_tree_extinguished)
	fires_remaining += 1
	initial_fire_count += 1
	_actualizar_contador_fuego()

func _on_tree_extinguished(_arbol: Node = null) -> void:
	fires_remaining = maxi(0, fires_remaining - 1)
	_actualizar_contador_fuego()
	if fires_remaining == 0 and initial_fire_count > 0:
		_completar_mision_incendio()

func _on_fuegos_actualizados(restantes: int, total: int) -> void:
	fires_remaining = restantes
	initial_fire_count = total
	_actualizar_contador_fuego()

func _on_manager_incendio_controlado() -> void:
	_completar_mision_incendio()

func _on_manager_incendio_descontrolado() -> void:
	if is_fire_defeated or is_mission_failed:
		return
	_decir_hartman("incendio_en_expansion", "angry")

func _completar_mision_incendio() -> void:
	if is_fire_defeated or is_mission_failed:
		return
	if is_instance_valid(FireGridServer) and FireGridServer.activa:
		var focos_ardiendo: int = FireGridServer.obtener_cantidad_ardiendo()
		if focos_ardiendo > 0:
			fires_remaining = focos_ardiendo
			initial_fire_count = maxi(
				initial_fire_count,
				FireGridServer.obtener_total_ignitado()
			)
			_actualizar_contador_fuego()
			return
	is_fire_defeated = true
	post_mission_timer = 0.0
	incendio_controlado.emit()
	_decir_hartman("incendio_controlado")
	if obj_checklist:
		obj_checklist.text = tr("HUD_MISSION_CONTROLLED")
		_mostrar_resumen_objetivos_criticos(
			FireGridServer.obtener_resumen_objetivos_criticos(),
			FireGridServer.obtener_puntaje_objetivos(),
			FireGridServer.obtener_bono_objetivos()
		)
	MissionResults.finalizar_mision(true, "incendio_controlado")

func _on_manager_incendio_agotado() -> void:
	if is_fire_defeated or is_mission_failed:
		return
	is_mission_failed = true
	MissionResults.finalizar_mision(false, "combustible_agotado")

func _al_finalizar_mision(victoria: bool, motivo: String) -> void:
	if victoria:
		return
	is_mission_failed = true
	if obj_checklist:
		obj_checklist.text = (
			tr("HUD_MISSION_TIME_EXPIRED")
			if motivo == "tiempo_agotado"
			else tr("HUD_MISSION_FAILED")
		)

func notify_speed_boost(speed: float) -> void:
	if not speed_feedback_label:
		return
	if speed_feedback_tween and speed_feedback_tween.is_running():
		speed_feedback_tween.kill()
	speed_feedback_label.text = tr("HUD_SPEED_BOOST") % speed
	speed_feedback_label.visible = true
	speed_feedback_label.modulate.a = 1.0
	speed_feedback_tween = create_tween()
	speed_feedback_tween.tween_property(speed_feedback_label, "modulate:a", 0.0, 1.4)

func notificar_alcance_chorro(fuera_de_alcance: bool) -> void:
	if alcance_chorro_label:
		alcance_chorro_label.visible = (
			AjustesAyuda.nivel_ayuda == AjustesAyuda.AYUDA_ALTA
			and fuera_de_alcance
		)

func _actualizar_contador_fuego() -> void:
	if not fire_ext_label:
		return
	var extinguished_count := maxi(0, initial_fire_count - fires_remaining)
	var percent := int(100.0 * float(extinguished_count) / float(initial_fire_count)) if initial_fire_count > 0 else 0
	var condition := (
		tr("HUD_FIRE_UNCONTROLLED")
		if is_mission_failed
		else (tr("HUD_FIRE_CONTROLLED") if fires_remaining == 0 and initial_fire_count > 0 else tr("HUD_FIRE_CONTAINING"))
	)
	fire_ext_label.text = (
		tr("HUD_FIRE_SUMMARY")
		% [
			fires_remaining,
			condition,
			tr("HUD_FIRE_EXTINGUISHED")
			if percent >= 100
			else (tr("HUD_FIRE_MEDIUM") if percent >= 50 else tr("HUD_FIRE_HIGH")),
			percent,
			fires_remaining,
			initial_fire_count,
		]
	)

func notify_successful_landing() -> void:
	if drone_landed or not is_fire_defeated:
		return
	drone_landed = true
	AjustesAyuda.completar_primera_mision()
	_decir_hartman("aterrizaje_exitoso", "happy")
	if obj_checklist:
		obj_checklist.text = tr("HUD_MISSION_LANDED")
		if not _texto_resumen_objetivos.is_empty():
			obj_checklist.text += "\n" + _texto_resumen_objetivos
	MissionResults.finalizar_mision(true, "aterrizaje_exitoso")

func actualizar_punteria(info: Dictionary, camara: Camera3D, nivel_ayuda: int) -> void:
	if (
		not is_instance_valid(capa_punteria)
		or not is_instance_valid(reticula_punteria)
		or not is_instance_valid(distancia_punteria_label)
		or not is_instance_valid(alcance_chorro_label)
		or not is_instance_valid(punto_impacto_punteria)
		or not is_instance_valid(flecha_punteria)
		or not is_instance_valid(camara)
	):
		return
	var ayuda_activa := nivel_ayuda != AjustesAyuda.AYUDA_NINGUNA
	var reticula_bombeo: bool = _bombeo_continuo_activo
	capa_punteria.visible = ayuda_activa or reticula_bombeo
	alcance_chorro_label.visible = (
		nivel_ayuda == AjustesAyuda.AYUDA_ALTA
		and info.get("estado", "SIN_OBJETIVO") == "FUERA_DE_ALCANCE"
	)
	flecha_punteria.visible = false
	if not ayuda_activa and not reticula_bombeo:
		return

	var estado := str(info.get("estado", "SIN_OBJETIVO"))
	var distancia := float(info.get("distancia", 0.0))
	var buena_posicion: bool = reticula_bombeo or (
		estado == "EN_BLANCO"
		and bool(info.get("dentro_del_chorro", false))
		and float(info.get("agua_actual", 0.0)) > 0.0
	)
	var color_punteria: Color = Color("#ff584f")
	if buena_posicion:
		color_punteria = Color("#22E5F0")
	reticula_punteria.add_theme_color_override("font_color", color_punteria)
	reticula_punteria.text = "[ + ]" if reticula_bombeo else "+"
	punto_impacto_punteria.color = color_punteria

	var tamano_vista := get_viewport().get_visible_rect().size
	capa_punteria.size = tamano_vista
	var centro := tamano_vista * 0.5
	reticula_punteria.position = centro - Vector2(24.0, 28.0)
	distancia_punteria_label.position = centro + Vector2(24.0, 6.0)
	var punto_impacto: Vector3 = info.get("punto_impacto", Vector3.ZERO)
	if camara.is_position_behind(punto_impacto):
		punto_impacto_punteria.visible = false
	else:
		var posicion_punto := camara.unproject_position(punto_impacto)
		punto_impacto_punteria.position = posicion_punto - Vector2(4.0, 4.0)
		punto_impacto_punteria.visible = true

	var objetivo: Variant = info.get("objetivo")
	var usa_grilla := bool(info.get("usa_grilla", false))
	if not is_instance_valid(objetivo) and not usa_grilla:
		distancia_punteria_label.visible = false
		return
	if estado == "SIN_OBJETIVO":
		distancia_punteria_label.visible = false
		return
	distancia_punteria_label.text = "%.0f m" % distancia
	distancia_punteria_label.visible = true
	var posicion_objetivo: Vector3 = info.get("posicion_objetivo", Vector3.ZERO)
	var posicion_proyectada := camara.unproject_position(posicion_objetivo)
	var fuera_de_vista := (
		camara.is_position_behind(posicion_objetivo)
		or not Rect2(Vector2.ZERO, tamano_vista).has_point(posicion_proyectada)
	)
	if nivel_ayuda < AjustesAyuda.AYUDA_BAJA and fuera_de_vista:
		_posicionar_flecha_punteria(posicion_proyectada, tamano_vista, camara.is_position_behind(posicion_objetivo))
		flecha_punteria.add_theme_color_override("font_color", color_punteria)
		flecha_punteria.visible = true

func guia_puntería(info: Dictionary) -> void:
	if AjustesAyuda.nivel_ayuda != AjustesAyuda.AYUDA_ALTA or is_fire_defeated:
		return
	if float(info.get("agua_actual", 0.0)) <= 0.0:
		return
	if info.get("estado", "SIN_OBJETIVO") == "SIN_OBJETIVO":
		return
	if info.get("estado") == "EN_BLANCO" and bool(info.get("disparando", false)):
		return

	var ahora_ms := Time.get_ticks_msec()
	if ahora_ms - ultima_alarma_ms < BLOQUEO_GUIA_ALARMA_MS:
		return
	if ahora_ms - ultima_guia_ms < INTERVALO_MENSAJES_GUIA_MS:
		return

	var estado := str(info.get("estado", "SIN_OBJETIVO"))
	var error_horizontal := float(info.get("error_horizontal", 0.0))
	var error_vertical := float(info.get("error_vertical", 0.0))
	var clave_mensaje: String
	if absf(error_horizontal) > 4.0:
		clave_mensaje = "guia_izquierda" if error_horizontal < 0.0 else "guia_derecha"
	elif absf(error_vertical) > 4.0:
		clave_mensaje = "guia_subir" if error_vertical > 0.0 else "guia_bajar"
	elif estado == "FUERA_DE_ALCANCE":
		clave_mensaje = "guia_acercarse"
	elif estado == "EN_BLANCO":
		clave_mensaje = "guia_en_blanco"
	else:
		clave_mensaje = "guia_correccion"

	var mensaje: String = textos_hartman.obtener(clave_mensaje)
	if mensaje == ultimo_mensaje_guia and ahora_ms - ultima_guia_ms < BLOQUEO_GUIA_ALARMA_MS:
		return
	set_hartman_dialogue(mensaje, "near")
	ultimo_mensaje_guia = mensaje
	ultima_guia_ms = ahora_ms
	guia_visible_hasta_ms = ahora_ms + INTERVALO_MENSAJES_GUIA_MS

func _crear_interfaz_punteria() -> void:
	capa_punteria = Control.new()
	capa_punteria.name = "CapaPunteria"
	capa_punteria.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	capa_punteria.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(capa_punteria)

	reticula_punteria = Label.new()
	reticula_punteria.text = "+"
	reticula_punteria.size = Vector2(48.0, 56.0)
	reticula_punteria.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reticula_punteria.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	reticula_punteria.add_theme_font_size_override("font_size", 40)
	reticula_punteria.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capa_punteria.add_child(reticula_punteria)

	distancia_punteria_label = Label.new()
	distancia_punteria_label.size = Vector2(120.0, 24.0)
	distancia_punteria_label.add_theme_font_size_override("font_size", 14)
	distancia_punteria_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	distancia_punteria_label.visible = false
	capa_punteria.add_child(distancia_punteria_label)

	punto_impacto_punteria = ColorRect.new()
	punto_impacto_punteria.size = Vector2(8.0, 8.0)
	punto_impacto_punteria.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capa_punteria.add_child(punto_impacto_punteria)

	flecha_punteria = Label.new()
	flecha_punteria.text = "▲"
	flecha_punteria.size = Vector2(30.0, 30.0)
	flecha_punteria.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	flecha_punteria.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	flecha_punteria.add_theme_font_size_override("font_size", 24)
	flecha_punteria.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flecha_punteria.visible = false
	capa_punteria.add_child(flecha_punteria)
	capa_punteria.visible = false

func _posicionar_flecha_punteria(posicion: Vector2, tamano_vista: Vector2, detras: bool) -> void:
	var centro := tamano_vista * 0.5
	var direccion := posicion - centro
	if detras:
		direccion = -direccion
	if direccion.length_squared() < 0.001:
		direccion = Vector2.DOWN if detras else Vector2.UP
	direccion = direccion.normalized()
	var limites := tamano_vista * 0.5 - Vector2(36.0, 36.0)
	var escala_x := limites.x / absf(direccion.x) if absf(direccion.x) > 0.001 else INF
	var escala_y := limites.y / absf(direccion.y) if absf(direccion.y) > 0.001 else INF
	var posicion_flecha := centro + direccion * minf(escala_x, escala_y)
	flecha_punteria.position = posicion_flecha - flecha_punteria.size * 0.5
	flecha_punteria.rotation = direccion.angle() + PI * 0.5

func _exit_tree() -> void:
	if is_instance_valid(_pulso_barra_agua) and _pulso_barra_agua.is_running():
		_pulso_barra_agua.kill()
	if is_instance_valid(speed_feedback_tween) and speed_feedback_tween.is_running():
		speed_feedback_tween.kill()
	if FireGridServer.viento_cambiado.is_connected(_al_cambiar_viento):
		FireGridServer.viento_cambiado.disconnect(_al_cambiar_viento)
	if FireGridServer.viento_proximo.is_connected(_al_anunciar_viento):
		FireGridServer.viento_proximo.disconnect(_al_anunciar_viento)
	if FireGridServer.objetivo_critico_amenazado.is_connected(_al_objetivo_critico_amenazado):
		FireGridServer.objetivo_critico_amenazado.disconnect(_al_objetivo_critico_amenazado)
	if FireGridServer.objetivo_critico_perdido.is_connected(_al_objetivo_critico_perdido):
		FireGridServer.objetivo_critico_perdido.disconnect(_al_objetivo_critico_perdido)
	if FireGridServer.objetivos_criticos_actualizados.is_connected(_al_resultado_objetivos_criticos):
		FireGridServer.objetivos_criticos_actualizados.disconnect(_al_resultado_objetivos_criticos)
	if MissionResults.mision_finalizada.is_connected(_al_finalizar_mision):
		MissionResults.mision_finalizada.disconnect(_al_finalizar_mision)
	if is_instance_valid(fire_manager):
		if fire_manager.has_signal("fuegos_actualizados") and fire_manager.is_connected(
			"fuegos_actualizados", _on_fuegos_actualizados
		):
			fire_manager.disconnect("fuegos_actualizados", _on_fuegos_actualizados)
		if fire_manager.has_signal("incendio_controlado") and fire_manager.is_connected(
			"incendio_controlado", _on_manager_incendio_controlado
		):
			fire_manager.disconnect("incendio_controlado", _on_manager_incendio_controlado)
		if fire_manager.has_signal("incendio_agotado") and fire_manager.is_connected(
			"incendio_agotado", _on_manager_incendio_agotado
		):
			fire_manager.disconnect("incendio_agotado", _on_manager_incendio_agotado)
		if fire_manager.has_signal("incendio_descontrolado") and fire_manager.is_connected(
			"incendio_descontrolado", _on_manager_incendio_descontrolado
		):
			fire_manager.disconnect("incendio_descontrolado", _on_manager_incendio_descontrolado)
	for arbol in get_tree().get_nodes_in_group("fuego"):
		if (
			is_instance_valid(arbol)
			and arbol.has_signal("fuego_apagado")
			and arbol.is_connected("fuego_apagado", _on_tree_extinguished)
		):
			arbol.disconnect("fuego_apagado", _on_tree_extinguished)
	_dron_local_objetivo = null
	_helipuerto_base = null
	_indicador_regreso_base = null
	fire_manager = null
	_menu_pausa = null

func registrar_dron_local(dron: Node3D) -> void:
	if is_instance_valid(dron) and not dron.is_queued_for_deletion():
		_dron_local_objetivo = dron

func desregistrar_dron_local(dron: Node3D) -> void:
	if _dron_local_objetivo == dron:
		_dron_local_objetivo = null

func _crear_indicador_regreso_base() -> void:
	_indicador_regreso_base = Label.new()
	_indicador_regreso_base.name = "IndicadorRegresoBase"
	_indicador_regreso_base.anchor_left = 0.5
	_indicador_regreso_base.anchor_right = 0.5
	_indicador_regreso_base.offset_left = -330.0
	_indicador_regreso_base.offset_top = 92.0
	_indicador_regreso_base.offset_right = 330.0
	_indicador_regreso_base.offset_bottom = 126.0
	_indicador_regreso_base.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_indicador_regreso_base.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_indicador_regreso_base.add_theme_font_size_override("font_size", 20)
	_indicador_regreso_base.add_theme_color_override("font_color", Color("#ffe45b"))
	_indicador_regreso_base.add_theme_color_override("font_outline_color", Color.BLACK)
	_indicador_regreso_base.add_theme_constant_override("outline_size", 5)
	_indicador_regreso_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_indicador_regreso_base.visible = false
	add_child(_indicador_regreso_base)

func _actualizar_guia_regreso_base() -> void:
	if not is_instance_valid(_indicador_regreso_base):
		return
	_indicador_regreso_base.visible = is_fire_defeated and not drone_landed
	if not _indicador_regreso_base.visible:
		return
	if not is_instance_valid(_helipuerto_base):
		_helipuerto_base = get_tree().get_first_node_in_group("base_helipad") as Node3D
	if (
		not is_instance_valid(_helipuerto_base)
		or not is_instance_valid(_dron_local_objetivo)
	):
		_indicador_regreso_base.text = "OBJETIVO: REGRESAR Y ATERRIZAR EN EL HELIPUERTO DE LA BASE"
		return
	var hacia_base: Vector3 = (
		_helipuerto_base.global_position - _dron_local_objetivo.global_position
	)
	var direccion_horizontal: Vector2 = Vector2(hacia_base.x, hacia_base.z)
	var distancia_base: float = direccion_horizontal.length()
	var frente_dron: Vector2 = Vector2(
		-_dron_local_objetivo.global_transform.basis.z.x,
		-_dron_local_objetivo.global_transform.basis.z.z
	).normalized()
	var indice_flecha: int = 0
	if direccion_horizontal.length_squared() > 0.001 and frente_dron.length_squared() > 0.001:
		var producto_cruzado: float = (
			frente_dron.x * direccion_horizontal.y
			- frente_dron.y * direccion_horizontal.x
		)
		var angulo: float = atan2(
			producto_cruzado,
			frente_dron.dot(direccion_horizontal)
		)
		indice_flecha = posmod(roundi(angulo / (PI / 4.0)), FLECHAS_BASE.size())
	_indicador_regreso_base.text = "%s REGRESAR Y ATERRIZAR EN EL HELIPUERTO  •  %d M" % [
		FLECHAS_BASE[indice_flecha],
		roundi(distancia_base),
	]

func _al_objetivo_critico_amenazado(objetivo: Resource) -> void:
	_registrar_evento("%s en peligro" % str(objetivo.get("nombre")))
	_actualizar_objetivo_critico(
		FireGridServer.obtener_datos_objetivo_critico(objetivo, "AMENAZADO")
	)

func _al_objetivo_critico_perdido(objetivo: Resource) -> void:
	_registrar_evento("%s perdida" % str(objetivo.get("nombre")))
	_actualizar_objetivo_critico(
		FireGridServer.obtener_datos_objetivo_critico(objetivo, "PERDIDO")
	)

func _actualizar_objetivo_critico(datos: Dictionary) -> void:
	var identificador := str(datos.get("identificador", ""))
	if identificador.is_empty():
		return
	_objetivos_criticos_estado[identificador] = datos.duplicate(true)
	_objetivo_critico_actual = datos.duplicate(true)
	_tiempo_parpadeo_objetivo = 0.0
	_actualizar_alerta_objetivo_critico(0.0)

func _actualizar_alerta_objetivo_critico(delta: float) -> void:
	if not is_instance_valid(_alerta_objetivo_critico) or _objetivo_critico_actual.is_empty():
		return
	var posicion_variant: Variant = _objetivo_critico_actual.get("posicion", Vector3.ZERO)
	if not posicion_variant is Vector3:
		_alerta_objetivo_critico.visible = false
		_flecha_objetivo_critico.visible = false
		return
	var posicion_objetivo: Vector3 = posicion_variant
	var estado_objetivo := str(_objetivo_critico_actual.get("estado", "AMENAZADO"))
	var nombre_objetivo := str(_objetivo_critico_actual.get("nombre", "Objetivo crítico"))
	var penalizacion := int(_objetivo_critico_actual.get("penalizacion", 0))
	var distancia := 0.0
	var texto_distancia := "-- m"
	if is_instance_valid(_dron_local_objetivo):
		distancia = _dron_local_objetivo.global_position.distance_to(posicion_objetivo)
		texto_distancia = "%.0f m" % distancia
	_alerta_objetivo_critico.text = (
		tr("HUD_CRITICAL_TARGET_LOST") % [nombre_objetivo, penalizacion, texto_distancia]
		if estado_objetivo == "PERDIDO"
		else tr("HUD_CRITICAL_TARGET_THREATENED") % [nombre_objetivo, texto_distancia]
	)
	_tiempo_parpadeo_objetivo += delta
	_alerta_objetivo_critico.modulate.a = 0.45 + absf(sin(_tiempo_parpadeo_objetivo * 6.0)) * 0.55
	_alerta_objetivo_critico.visible = true
	var tamano_vista := get_viewport().get_visible_rect().size
	_alerta_objetivo_critico.position = Vector2(
		maxf((tamano_vista.x - _alerta_objetivo_critico.size.x) * 0.5, 0.0),
		14.0
	)
	var camara: Camera3D = get_viewport().get_camera_3d()
	if not is_instance_valid(camara):
		_flecha_objetivo_critico.visible = false
		return
	var posicion_proyectada := camara.unproject_position(posicion_objetivo)
	var detras := camara.is_position_behind(posicion_objetivo)
	var dentro_de_vista := Rect2(Vector2.ZERO, tamano_vista).has_point(posicion_proyectada)
	if detras or not dentro_de_vista:
		var direccion := posicion_proyectada - tamano_vista * 0.5
		if detras:
			direccion = -direccion
		if direccion.length_squared() <= 0.001:
			direccion = Vector2.UP
		direccion = direccion.normalized()
		var limites := tamano_vista * 0.5 - Vector2(30.0, 30.0)
		var escala_x := limites.x / absf(direccion.x) if absf(direccion.x) > 0.001 else INF
		var escala_y := limites.y / absf(direccion.y) if absf(direccion.y) > 0.001 else INF
		posicion_proyectada = tamano_vista * 0.5 + direccion * minf(escala_x, escala_y)
		_flecha_objetivo_critico.rotation = direccion.angle() + PI * 0.5
	else:
		_flecha_objetivo_critico.rotation = 0.0
	_flecha_objetivo_critico.position = posicion_proyectada - _flecha_objetivo_critico.size * 0.5
	_flecha_objetivo_critico.visible = true

func _al_resultado_objetivos_criticos(resumen: Array, puntaje: int, bono: int) -> void:
	_mostrar_resumen_objetivos_criticos(resumen, puntaje, bono)

func _mostrar_resumen_objetivos_criticos(
	resumen: Array,
	puntaje: int,
	bono: int
) -> void:
	if not obj_checklist or resumen.is_empty():
		return
	var lineas := PackedStringArray([tr("HUD_CRITICAL_OBJECTIVE_RESULT")])
	lineas.append(tr("HUD_OBJECTIVE_SCORE") % puntaje)
	if bono > 0:
		lineas.append(tr("HUD_NO_LOSS_BONUS") % bono)
	for dato: Variant in resumen:
		if not dato is Dictionary:
			continue
		var objetivo: Dictionary = dato
		var salvado := str(objetivo.get("estado", "")) == "SALVADO"
		lineas.append(
			("%s %s" % ["✔" if salvado else "✖", str(objetivo.get("nombre", tr("HUD_OBJECTIVE")))])
			+ (
				tr("HUD_PENALTY") % int(objetivo.get("penalizacion", 0))
				if not salvado
				else ""
			)
		)
	_texto_resumen_objetivos = "\n".join(lineas)
	obj_checklist.text += "\n" + _texto_resumen_objetivos

func _crear_indicador_objetivo_critico() -> void:
	_alerta_objetivo_critico = Label.new()
	_alerta_objetivo_critico.name = "AlertaObjetivoCritico"
	_alerta_objetivo_critico.size = Vector2(620.0, 34.0)
	_alerta_objetivo_critico.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_alerta_objetivo_critico.add_theme_font_size_override("font_size", 19)
	_alerta_objetivo_critico.add_theme_color_override("font_color", Color("#ff3028"))
	_alerta_objetivo_critico.add_theme_color_override("font_shadow_color", Color.BLACK)
	_alerta_objetivo_critico.add_theme_constant_override("shadow_offset_x", 2)
	_alerta_objetivo_critico.add_theme_constant_override("shadow_offset_y", 2)
	_alerta_objetivo_critico.visible = false
	add_child(_alerta_objetivo_critico)

	_flecha_objetivo_critico = Label.new()
	_flecha_objetivo_critico.name = "FlechaObjetivoCritico"
	_flecha_objetivo_critico.size = Vector2(36.0, 36.0)
	_flecha_objetivo_critico.text = "▲"
	_flecha_objetivo_critico.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_flecha_objetivo_critico.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_flecha_objetivo_critico.add_theme_font_size_override("font_size", 28)
	_flecha_objetivo_critico.add_theme_color_override("font_color", Color("#ff3028"))
	_flecha_objetivo_critico.visible = false
	add_child(_flecha_objetivo_critico)

func _crear_minimapa_tactico() -> void:
	var radar: ColorRect = get_node_or_null("RightColumn/RightStack/TacticalRadar/MapSim")
	if is_instance_valid(radar):
		var minimapa := SCRIPT_MINIMAPA.new() as Control
		minimapa.name = "MinimapaFireGrid"
		minimapa.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		radar.add_child(minimapa)
		for nombre_icono in ["FirePoint", "DroneIcon", "BaseIcon", "WaterIcon"]:
			var icono: CanvasItem = radar.get_node_or_null(nombre_icono) as CanvasItem
			if is_instance_valid(icono):
				icono.visible = false
		var leyenda := get_node_or_null("RightColumn/RightStack/TacticalRadar/Legend") as Label
		if is_instance_valid(leyenda):
			leyenda.text = tr("HUD_FIREGRID_LEGEND")

func _aplicar_estilo_panel(panel: PanelContainer, color_borde: Color) -> void:
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.05, 0.08, 0.12, 0.82)
	estilo.border_color = color_borde
	estilo.set_border_width_all(1)
	estilo.set_content_margin_all(6.0)
	panel.add_theme_stylebox_override("panel", estilo)

func _crear_menu_pausa() -> void:
	_menu_pausa = Control.new()
	_menu_pausa.name = "MenuPausa"
	_menu_pausa.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu_pausa.mouse_filter = Control.MOUSE_FILTER_STOP
	_menu_pausa.process_mode = Node.PROCESS_MODE_ALWAYS
	_menu_pausa.visible = false
	add_child(_menu_pausa)

	var fondo := ColorRect.new()
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fondo.color = Color(0.0, 0.02, 0.06, 0.82)
	fondo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_pausa.add_child(fondo)

	var centrador := CenterContainer.new()
	centrador.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centrador.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_pausa.add_child(centrador)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(320.0, 0.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aplicar_estilo_panel(panel, Color("#55d8ff"))
	centrador.add_child(panel)

	var contenido := VBoxContainer.new()
	contenido.add_theme_constant_override("separation", 12)
	contenido.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(contenido)

	var titulo := Label.new()
	titulo.text = tr("PAUSE_TITLE")
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.add_theme_font_size_override("font_size", 22)
	titulo.add_theme_color_override("font_color", Color("#7fe8ff"))
	titulo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	contenido.add_child(titulo)

	var continuar := Button.new()
	continuar.text = tr("PAUSE_RESUME")
	continuar.custom_minimum_size = Vector2(0.0, 40.0)
	continuar.mouse_filter = Control.MOUSE_FILTER_STOP
	continuar.pressed.connect(_cerrar_menu_pausa)
	contenido.add_child(continuar)

	var menu_principal := Button.new()
	menu_principal.text = tr("PAUSE_MAIN_MENU")
	menu_principal.custom_minimum_size = Vector2(0.0, 40.0)
	menu_principal.mouse_filter = Control.MOUSE_FILTER_STOP
	menu_principal.pressed.connect(_volver_al_menu_desde_pausa)
	contenido.add_child(menu_principal)

func _alternar_menu_pausa() -> void:
	if _menu_pausa_abierto:
		_cerrar_menu_pausa()
	else:
		_abrir_menu_pausa()

func _abrir_menu_pausa() -> void:
	if not is_instance_valid(_menu_pausa):
		return
	_menu_pausa_abierto = true
	_menu_pausa.visible = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	_pauso_simulacion = not get_tree().paused
	if _pauso_simulacion:
		get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if is_instance_valid(_dron_local_objetivo):
		if _dron_local_objetivo.has_method("configurar_menu_pausa_abierto"):
			_dron_local_objetivo.call("configurar_menu_pausa_abierto", true)

func _cerrar_menu_pausa() -> void:
	if not _menu_pausa_abierto:
		return
	if _pauso_simulacion:
		get_tree().paused = false
	_menu_pausa_abierto = false
	_pauso_simulacion = false
	if is_instance_valid(_menu_pausa):
		_menu_pausa.visible = false
	if (
		is_instance_valid(_dron_local_objetivo)
		and _dron_local_objetivo.has_method("configurar_menu_pausa_abierto")
	):
		_dron_local_objetivo.call("configurar_menu_pausa_abierto", false)
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	process_mode = Node.PROCESS_MODE_INHERIT

func _volver_al_menu_desde_pausa() -> void:
	_cerrar_menu_pausa()
	MissionResults.volver_al_menu()

func _registrar_evento(texto: String) -> void:
	if not is_instance_valid(_texto_eventos):
		return
	_eventos.push_front(
		"%s  %s" % [Time.get_time_string_from_system(), _traducir_evento(texto)]
	)
	while _eventos.size() > 5:
		_eventos.pop_back()
	_texto_eventos.text = "\n".join(_eventos)
	if is_instance_valid(_scroll_eventos):
		_scroll_eventos.scroll_vertical = 0

func _traducir_evento(texto: String) -> String:
	var indice_apagado := texto.find(" apagó ")
	if indice_apagado > 0:
		var nombre := texto.substr(0, indice_apagado)
		var celdas := texto.substr(indice_apagado + 7).to_int()
		return tr("HUD_EVENT_EXTINGUISHED") % [nombre, celdas]
	return tr(texto)

func _crear_indicador_viento() -> void:
	var panel_meteorologia: Panel = get_node_or_null(
		"LeftColumn/LeftStack/WeatherPanel"
	) as Panel
	if not is_instance_valid(panel_meteorologia):
		push_error("No se encontró el panel de meteorología para el indicador de viento.")
		return
	indicador_viento = VBoxContainer.new()
	indicador_viento.name = "IndicadorViento"
	indicador_viento.position = Vector2(8.0, 146.0)
	indicador_viento.size = Vector2(224.0, 56.0)
	indicador_viento.custom_minimum_size = Vector2(224.0, 56.0)
	indicador_viento.add_theme_constant_override("separation", 0)
	panel_meteorologia.add_child(indicador_viento)

	var fila: HBoxContainer = HBoxContainer.new()
	fila.alignment = BoxContainer.ALIGNMENT_CENTER
	fila.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.add_theme_constant_override("separation", 6)
	indicador_viento.add_child(fila)
	flecha_viento = Label.new()
	flecha_viento.text = "↑"
	flecha_viento.custom_minimum_size = Vector2(28.0, 26.0)
	flecha_viento.pivot_offset = Vector2(14.0, 13.0)
	flecha_viento.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	flecha_viento.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	flecha_viento.add_theme_font_size_override("font_size", 22)
	fila.add_child(flecha_viento)
	texto_viento = Label.new()
	texto_viento.add_theme_font_size_override("font_size", 13)
	texto_viento.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fila.add_child(texto_viento)

	aviso_viento = Label.new()
	aviso_viento.name = "AvisoViento"
	aviso_viento.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	aviso_viento.add_theme_font_size_override("font_size", 9)
	aviso_viento.add_theme_color_override("font_color", Color("#ffd34d"))
	aviso_viento.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	aviso_viento.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	aviso_viento.visible = false
	indicador_viento.add_child(aviso_viento)

func _crear_vision_termica() -> void:
	_capa_vision_termica = ColorRect.new()
	_capa_vision_termica.name = "VisionTermica"
	_capa_vision_termica.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_capa_vision_termica.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_capa_vision_termica.visible = false
	_capa_vision_termica.z_index = -1
	_material_vision_termica = ShaderMaterial.new()
	_material_vision_termica.shader = SHADER_VISION_TERMICA
	_capa_vision_termica.material = _material_vision_termica
	add_child(_capa_vision_termica)
	move_child(_capa_vision_termica, 0)

	_marcadores_termicos = SCRIPT_MARCADORES_TERMICOS.new() as Control
	_marcadores_termicos.name = "MarcadoresTermicos"
	_marcadores_termicos.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marcadores_termicos.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marcadores_termicos.z_index = 1
	add_child(_marcadores_termicos)

func _crear_indicadores_rol() -> void:
	_etiqueta_rol = Label.new()
	_etiqueta_rol.name = "EstadoRol"
	_etiqueta_rol.position = Vector2(520.0, 154.0)
	_etiqueta_rol.add_theme_font_size_override("font_size", 13)
	_etiqueta_rol.add_theme_color_override("font_color", Color("#ffd34d"))
	_etiqueta_rol.visible = false
	add_child(_etiqueta_rol)

	_etiqueta_marca_objetivo = Label.new()
	_etiqueta_marca_objetivo.name = "MarcaObjetivo"
	_etiqueta_marca_objetivo.size = Vector2(220.0, 34.0)
	_etiqueta_marca_objetivo.add_theme_font_size_override("font_size", 16)
	_etiqueta_marca_objetivo.add_theme_color_override("font_color", Color("#ffdf56"))
	_etiqueta_marca_objetivo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_etiqueta_marca_objetivo.visible = false
	add_child(_etiqueta_marca_objetivo)

func configurar_rol_dron(rol: StringName) -> void:
	_rol_local = rol
	_etiqueta_rol.visible = rol == &"tactico"
	_actualizar_etiqueta_rol()

func activar_vision_termica(alcance: float, duracion: float) -> void:
	_vision_termica_restante = maxf(duracion, 0.0)
	_material_vision_termica.set_shader_parameter("alcance", maxf(alcance, 0.0))
	_material_vision_termica.set_shader_parameter("thermal_enabled", _vision_termica_restante > 0.0)
	_capa_vision_termica.visible = _vision_termica_restante > 0.0
	_marcadores_termicos.call("activar", alcance, duracion)

func mostrar_marca_objetivo(posicion: Vector3, nombre_piloto: String, duracion: float) -> void:
	_marca_objetivo_posicion = posicion
	_marca_objetivo_hasta_ms = Time.get_ticks_msec() + int(maxf(duracion, 0.0) * 1000.0)
	_etiqueta_marca_objetivo.text = tr("HUD_TARGET_MARKER") % nombre_piloto
	_etiqueta_marca_objetivo.visible = true
	_actualizar_posicion_marca_objetivo()

func _actualizar_posicion_marca_objetivo() -> void:
	var camara := get_viewport().get_camera_3d()
	if not is_instance_valid(camara):
		_etiqueta_marca_objetivo.visible = false
		return
	if camara.is_position_behind(_marca_objetivo_posicion):
		_etiqueta_marca_objetivo.visible = false
		return
	_etiqueta_marca_objetivo.position = (
		camara.unproject_position(_marca_objetivo_posicion)
		- _etiqueta_marca_objetivo.size * 0.5
	)

func _actualizar_etiqueta_rol() -> void:
	if _rol_local == &"tactico":
		if _aviso_viento_segundos > 0.0:
			_etiqueta_rol.text = tr("HUD_TACTIC_WIND_CHANGE") % [
				ceili(_aviso_viento_segundos), _punto_cardinal(_aviso_viento_direccion)
			]
		else:
			_etiqueta_rol.text = tr("HUD_TACTIC_CURRENT_WIND") % _punto_cardinal(_viento_direccion)

func _al_cambiar_viento(direccion: Vector2, velocidad: float) -> void:
	if direccion.length_squared() > 0.0:
		_viento_direccion = direccion.normalized()
	if is_instance_valid(flecha_viento):
		var direccion_pantalla := _viento_direccion
		flecha_viento.rotation = direccion_pantalla.angle() + PI * 0.5
		texto_viento.text = tr("HUD_WIND_SPEED") % [
			roundi(maxf(velocidad, 0.0) * 3.6),
			_punto_cardinal(_viento_direccion)
		]
	_viento_velocidad = maxf(velocidad, 0.0)
	_actualizar_meteorologia()
	_aviso_viento_segundos = 0.0
	if is_instance_valid(aviso_viento):
		aviso_viento.visible = false
	_actualizar_etiqueta_rol()

func _al_anunciar_viento(direccion: Vector2, velocidad: float, segundos: float) -> void:
	_aviso_viento_direccion = direccion.normalized()
	_aviso_viento_velocidad = maxf(velocidad, 0.0)
	_aviso_viento_segundos = maxf(segundos, 0.0)
	_tiempo_parpadeo_viento = 0.0
	_actualizar_meteorologia()
	_actualizar_etiqueta_rol()

func _punto_cardinal(direccion: Vector2) -> String:
	var angulo := atan2(-direccion.y, direccion.x)
	var indice := posmod(roundi(angulo / (PI / 4.0)), 8)
	var puntos: Array[String] = ["E", "NE", "N", "NO", "O", "SO", "S", "SE"]
	return puntos[indice]

func actualizar_clima_real(datos: Dictionary, usar_viento_real: bool) -> void:
	var temperatura: Variant = datos.get("temperature", _temperatura_clima)
	var humedad: Variant = datos.get("humidity", _humedad_clima)
	var velocidad: Variant = datos.get("wind_speed_kmh", _velocidad_clima_kmh)
	var direccion: Variant = datos.get("wind_direction_cardinal", _direccion_clima)
	if typeof(temperatura) == TYPE_INT or typeof(temperatura) == TYPE_FLOAT:
		_temperatura_clima = float(temperatura)
	if typeof(humedad) == TYPE_INT or typeof(humedad) == TYPE_FLOAT:
		_humedad_clima = clampi(int(humedad), 0, 100)
	if typeof(velocidad) == TYPE_INT or typeof(velocidad) == TYPE_FLOAT:
		_velocidad_clima_kmh = maxf(float(velocidad), 0.0)
	if direccion is String:
		_direccion_clima = direccion
	_clima_real_en_uso = usar_viento_real
	_actualizar_meteorologia()

func _actualizar_meteorologia() -> void:
	if not is_instance_valid(detalles_meteorologia):
		return
	var velocidad_mostrada := _aviso_viento_velocidad if _aviso_viento_segundos > 0.0 else _viento_velocidad
	var direccion_mostrada := _aviso_viento_direccion if _aviso_viento_segundos > 0.0 else _viento_direccion
	var velocidad_kmh: float = _velocidad_clima_kmh if _clima_real_en_uso else velocidad_mostrada * 3.6
	var direccion_cardinal: String = (
		_direccion_clima if _clima_real_en_uso else _punto_cardinal(direccion_mostrada)
	)
	detalles_meteorologia.text = (
		tr("HUD_WEATHER_DETAILS")
		% [
			_temperatura_clima,
			_humedad_clima,
			roundi(velocidad_kmh),
			direccion_cardinal,
		]
	)
