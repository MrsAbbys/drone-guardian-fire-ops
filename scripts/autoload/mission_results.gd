extends Node

signal mision_finalizada(victoria: bool, motivo: String)

const RUTA_RESULTADOS: String = "res://scenes/ui/resultados.tscn"
const RUTA_MENU: String = "res://scenes/menus/main_menu.tscn"
const CLAVES_NOMBRE_MISION: Dictionary = {
	"res://scenes/levels/escena_aguarague.tscn": "MENU_SCENARIO_AGUARAGUE",
	"res://scenes/levels/escena_campo_pajoso.tscn": "MENU_SCENARIO_CAMPO",
	"res://scenes/levels/escena_interfase_urbana.tscn": "MENU_SCENARIO_URBAN",
}

var resultado_actual: Dictionary = {}
var ruta_mision: String = ""
var escenario_id: String = ""
var _inicio_mision_ms: int = 0
var _resultado_publicado: bool = false
var _temporizador_limite: Timer
var _mision_activa: bool = false
var _motivo_final: String = ""


func _ready() -> void:
	_temporizador_limite = Timer.new()
	_temporizador_limite.name = "TemporizadorLimiteMision"
	_temporizador_limite.one_shot = true
	_temporizador_limite.timeout.connect(_al_agotar_tiempo)
	add_child(_temporizador_limite)
	get_tree().scene_changed.connect(_al_cambiar_escena)


func _al_cambiar_escena() -> void:
	if is_instance_valid(_temporizador_limite):
		_temporizador_limite.stop()
	_mision_activa = false
	var escena := get_tree().current_scene
	if not is_instance_valid(escena) or escena.scene_file_path == RUTA_RESULTADOS:
		return
	var gestor := escena.get_node_or_null("FireManager")
	if not is_instance_valid(gestor):
		return
	ruta_mision = escena.scene_file_path
	escenario_id = escena.name
	_inicio_mision_ms = Time.get_ticks_msec()
	_resultado_publicado = false
	_motivo_final = ""
	_mision_activa = true
	if not is_instance_valid(_temporizador_limite):
		_mision_activa = false
		push_error("MissionResults no tiene su temporizador de límite disponible.")
		return
	_temporizador_limite.start(
		MissionLaunchOptions.obtener_duracion_mision_segundos()
	)


func _al_agotar_tiempo() -> void:
	finalizar_mision(false, "tiempo_agotado")


func tiempo_restante_segundos() -> float:
	if not _mision_activa:
		return (
			0.0
			if _resultado_publicado
			else MissionLaunchOptions.obtener_duracion_mision_segundos()
		)
	if not is_instance_valid(_temporizador_limite):
		return 0.0
	return maxf(_temporizador_limite.time_left, 0.0)


func finalizar_mision(victoria: bool, motivo: String = "mision_fallida") -> void:
	if not _mision_activa or _resultado_publicado:
		return
	_mision_activa = false
	if is_instance_valid(_temporizador_limite):
		_temporizador_limite.stop()
	_resultado_publicado = true
	_motivo_final = motivo
	resultado_actual = _crear_resultado(victoria)
	mision_finalizada.emit(victoria, motivo)
	call_deferred("_mostrar_resultados", resultado_actual, ruta_mision)


func _crear_resultado(victoria: bool) -> Dictionary:
	var porcentaje_salvado := FireGridServer.obtener_porcentaje_superficie_salvada()
	var estadisticas_bosque: Dictionary = FireGridServer.obtener_estadisticas_bosque()
	var objetivos := FireGridServer.obtener_resumen_objetivos_criticos()
	var objetivos_salvados: int = 0
	for objetivo: Variant in objetivos:
		if objetivo is Dictionary and str(objetivo.get("estado", "")) == "SALVADO":
			objetivos_salvados += 1
	var agua_desperdiciada: float = 0.0
	var integridad_dron_pct: float = 100.0
	var drones_evaluados: int = 0
	for dron in get_tree().get_nodes_in_group("jugador"):
		if is_instance_valid(dron):
			agua_desperdiciada += float(dron.get("wasted_water_time"))
			var salud_maxima: float = maxf(float(dron.get("max_health")), 1.0)
			var salud_actual: float = clampf(float(dron.get("current_health")), 0.0, salud_maxima)
			var integridad_actual: float = 100.0 * salud_actual / salud_maxima
			integridad_dron_pct = minf(integridad_dron_pct, integridad_actual)
			drones_evaluados += 1
	if drones_evaluados == 0:
		integridad_dron_pct = 0.0
	var focos_totales: int = FireGridServer.obtener_total_ignitado()
	var focos_restantes: int = FireGridServer.obtener_cantidad_ardiendo()
	var focos_apagados: int = maxi(focos_totales - focos_restantes, 0)
	var focos_extinguidos_pct: float = (
		100.0 * float(focos_apagados) / float(focos_totales)
		if focos_totales > 0
		else 0.0
	)
	var celdas_apagadas_con_agua: int = (
		FireGridServer.obtener_total_celdas_apagadas_por_agua()
	)
	return {
		"victoria": victoria,
		"motivo": _motivo_final,
		"escenario": escenario_id,
		"tiempo_segundos": maxf(float(Time.get_ticks_msec() - _inicio_mision_ms) / 1000.0, 0.0),
		"superficie_salvada_pct": porcentaje_salvado,
		"celdas_bosque_totales": int(
			estadisticas_bosque.get("celdas_bosque_totales", 0)
		),
		"celdas_bosque_conservadas": int(
			estadisticas_bosque.get("celdas_bosque_conservadas", 0)
		),
		"celdas_bosque_perdidas": int(
			estadisticas_bosque.get("celdas_bosque_perdidas", 0)
		),
		"focos_apagados": focos_apagados,
		"porcentaje_bosque_perdido": float(
			estadisticas_bosque.get("porcentaje_bosque_perdido", 0.0)
		),
		"celdas_apagadas_con_agua": celdas_apagadas_con_agua,
		"focos_extinguidos_pct": focos_extinguidos_pct,
		"integridad_dron_pct": integridad_dron_pct,
		"aterrizo_en_base": victoria and _motivo_final == "aterrizaje_exitoso",
		"objetivos_salvados": objetivos_salvados,
		"objetivos_totales": objetivos.size(),
		"wasted_water_time": agua_desperdiciada,
	}


func _mostrar_resultados(datos: Dictionary, escena: String) -> void:
	resultado_actual = datos.duplicate(true)
	ruta_mision = escena
	if is_instance_valid(FireGridServer):
		FireGridServer.detener()
	if DisplayServer.get_name() == "headless":
		return
	var error_cambio := get_tree().change_scene_to_file(RUTA_RESULTADOS)
	if error_cambio != OK:
		push_error("No se pudo abrir la pantalla de resultados (error %d)." % error_cambio)


func reintentar() -> void:
	if ruta_mision.is_empty() or not ResourceLoader.exists(ruta_mision):
		push_error("No se conoce una escena válida para reintentar la misión.")
		return
	_recargar_escena(ruta_mision)

func _recargar_escena(escena: String) -> void:
	MissionLaunchOptions.reapply_last_launch()
	var clave_nombre: String = str(
		CLAVES_NOMBRE_MISION.get(escena, "LOADING_MISSION_UNKNOWN")
	)
	if not CargadorEscenas.cambiar_a(escena, tr(clave_nombre)):
		MissionLaunchOptions.cancel()


func volver_al_menu() -> void:
	var error_cambio_local: Error = get_tree().change_scene_to_file(RUTA_MENU)
	if error_cambio_local != OK:
		push_error("No se pudo volver al menú principal (error %d)." % error_cambio_local)
