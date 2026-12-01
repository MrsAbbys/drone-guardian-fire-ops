extends Control

const RUTA_REGISTROS: String = "user://records.cfg"

@onready var etiqueta_estado: Label = $Panel/Contenido/Estado
@onready var etiqueta_estrellas: Control = $Panel/Contenido/Estrellas
@onready var etiqueta_tiempo: Label = $Panel/Contenido/Tiempo
@onready var etiqueta_superficie: Label = $Panel/Contenido/Superficie
@onready var etiqueta_bosque_conservado: Label = $Panel/Contenido/BosqueConservado
@onready var etiqueta_celdas_apagadas: Label = $Panel/Contenido/CeldasApagadas
@onready var etiqueta_nota_bosque: Label = $Panel/Contenido/NotaBosque
@onready var etiqueta_integridad_dron: Label = $Panel/Contenido/IntegridadDron
@onready var etiqueta_objetivos: Label = $Panel/Contenido/Objetivos
@onready var etiqueta_agua: Label = $Panel/Contenido/AguaDesperdiciada
@onready var etiqueta_veredicto: Label = $Panel/Contenido/VeredictoHartman
@onready var etiqueta_record: Label = $Panel/Contenido/Record
@onready var etiqueta_puntos: Label = $Panel/Contenido/Puntos
@onready var boton_reintentar: Button = $Panel/Contenido/Botones/Reintentar
@onready var boton_menu: Button = $Panel/Contenido/Botones/Menu
var _recompensa_aplicada: bool = false


func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	boton_reintentar.text = tr("RESULT_RETRY")
	boton_menu.text = tr("RESULT_MENU")
	boton_reintentar.pressed.connect(MissionResults.reintentar)
	boton_menu.pressed.connect(MissionResults.volver_al_menu)
	_mostrar_resultado()


func _mostrar_resultado() -> void:
	var datos := MissionResults.resultado_actual
	if datos.is_empty():
		push_error("La pantalla de resultados se abrió sin datos de misión.")
		return
	var porcentaje := clampf(float(datos.get("superficie_salvada_pct", 0.0)), 0.0, 100.0)
	var objetivos_salvados := int(datos.get("objetivos_salvados", 0))
	var objetivos_totales := int(datos.get("objetivos_totales", 0))
	var victoria := bool(datos.get("victoria", false))
	var motivo: String = str(datos.get("motivo", ""))
	var segundos := maxf(float(datos.get("tiempo_segundos", 0.0)), 0.0)
	var agua_desperdiciada := maxf(float(datos.get("wasted_water_time", 0.0)), 0.0)
	var celdas_bosque_conservadas: int = int(datos.get("celdas_bosque_conservadas", 0))
	var celdas_bosque_totales: int = int(datos.get("celdas_bosque_totales", 0))
	var celdas_apagadas_con_agua: int = int(
		datos.get("celdas_apagadas_con_agua", 0)
	)
	var bosque_perdido_pct: float = clampf(
		float(datos.get("porcentaje_bosque_perdido", 100.0)),
		0.0,
		100.0
	)
	var integridad_dron_pct: float = clampf(
		float(datos.get("integridad_dron_pct", 0.0)),
		0.0,
		100.0
	)
	var estrellas: float = _calcular_estrellas(datos)
	var puntos_ganados: int = _calcular_puntos_ganados(datos, estrellas)
	var puntos_totales: int = ProgresoPiloto.puntos_totales
	if not _recompensa_aplicada:
		puntos_totales = ProgresoPiloto.registrar_puntos(puntos_ganados)
		_recompensa_aplicada = true
	etiqueta_puntos.text = tr("RESULT_PILOT_POINTS") % [
		puntos_ganados,
		puntos_totales,
	]
	var texto_estado := tr("RESULT_COMPLETED") if victoria else tr("RESULT_FAILED")
	if motivo == "tiempo_agotado":
		texto_estado = tr("RESULT_TIME_EXPIRED")
	elif motivo == "combustible_agotado":
		texto_estado = tr("RESULT_FUEL_EXHAUSTED")
	etiqueta_estado.text = texto_estado
	etiqueta_estado.add_theme_color_override(
		"font_color",
		Color("#74d7a1") if victoria else Color("#ff7b72")
	)
	if not etiqueta_estrellas.has_method("establecer_puntuacion"):
		push_error("La escena de resultados requiere el control de estrellas medias.")
		return
	etiqueta_estrellas.call("establecer_puntuacion", estrellas)
	etiqueta_tiempo.text = tr("RESULT_TIME") % _formatear_tiempo(segundos)
	etiqueta_superficie.text = tr("RESULT_SAVED_SURFACE") % porcentaje
	etiqueta_bosque_conservado.text = tr("RESULT_FOREST_CELLS_SAVED") % [
		celdas_bosque_conservadas,
		celdas_bosque_totales,
		bosque_perdido_pct,
	]
	etiqueta_nota_bosque.text = tr("RESULT_FOREST_CELL_NOTE")
	etiqueta_celdas_apagadas.text = (
		tr("RESULT_WATER_EXTINGUISHED_CELLS") % celdas_apagadas_con_agua
	)
	etiqueta_integridad_dron.text = tr("RESULT_DRONE_INTEGRITY") % integridad_dron_pct
	etiqueta_objetivos.text = (
		tr("RESULT_CRITICAL_OBJECTIVES") % [objetivos_salvados, objetivos_totales]
	)
	etiqueta_agua.text = tr("RESULT_WASTED_WATER") % agua_desperdiciada
	etiqueta_veredicto.text = tr("RESULT_HARTMAN_VERDICT") % _veredicto_hartman(
		estrellas,
		victoria,
		motivo
	)
	etiqueta_record.text = _guardar_y_leer_record(datos, estrellas)


func _calcular_puntos_ganados(datos: Dictionary, estrellas: float) -> int:
	if str(datos.get("motivo", "")) in ["tiempo_agotado", "combustible_agotado"]:
		return 0
	var focos_apagados: int = maxi(int(datos.get("focos_apagados", 0)), 0)
	return focos_apagados * 100 + int(roundf(estrellas * 250.0))


func _calcular_estrellas(datos: Dictionary) -> float:
	var victoria: bool = bool(datos.get("victoria", false))
	var aterrizo_en_base: bool = bool(datos.get("aterrizo_en_base", false))
	var tiempo_segundos: float = maxf(float(datos.get("tiempo_segundos", INF)), 0.0)
	var motivo: String = str(datos.get("motivo", ""))
	var incendio_controlado: bool = motivo == "incendio_controlado"
	var bosque_perdido_pct: float = clampf(
		float(datos.get("porcentaje_bosque_perdido", 100.0)),
		0.0,
		100.0
	)
	var focos_extinguidos_pct: float = clampf(
		float(datos.get("focos_extinguidos_pct", 0.0)),
		0.0,
		100.0
	)
	var integridad_dron_pct: float = clampf(
		float(datos.get("integridad_dron_pct", 0.0)),
		0.0,
		100.0
	)
	var nota: float = 2.5
	if (
		not victoria
		or (not aterrizo_en_base and not incendio_controlado)
		or bosque_perdido_pct > 60.0
	):
		nota = 0.0
	elif bosque_perdido_pct > 35.0:
		nota = 1.0
	elif tiempo_segundos > 660.0 or integridad_dron_pct < 100.0:
		nota = 1.5
	elif bosque_perdido_pct >= 10.0:
		nota = 2.0
	elif (
		focos_extinguidos_pct >= 100.0
		and bosque_perdido_pct < 10.0
		and tiempo_segundos < 420.0
		and integridad_dron_pct >= 100.0
	):
		nota = 3.0
	return roundf(nota * 2.0) / 2.0


func _veredicto_hartman(nota: float, victoria: bool, motivo: String) -> String:
	if motivo == "tiempo_agotado":
		return tr("RESULT_VERDICT_TIMEOUT")
	if not victoria:
		return tr("RESULT_VERDICT_FAILED")
	if nota >= 3.0:
		return tr("RESULT_VERDICT_PERFECT")
	if nota >= 2.0:
		return tr("RESULT_VERDICT_GOOD")
	return tr("RESULT_VERDICT_LIMITED")


func _guardar_y_leer_record(datos: Dictionary, estrellas: float) -> String:
	var registros := ConfigFile.new()
	var error_carga := registros.load(RUTA_REGISTROS)
	if error_carga != OK and error_carga != ERR_FILE_NOT_FOUND:
		push_error("No se pudieron leer los mejores puntajes: %s." % error_carga)
		return tr("RESULT_RECORD_LOAD_FAILED")
	var escenario := str(datos.get("escenario", "sin_escenario"))
	var actual := {
		"estrellas": estrellas,
		"superficie_salvada_pct": float(datos.get("superficie_salvada_pct", 0.0)),
		"tiempo_segundos": float(datos.get("tiempo_segundos", 0.0)),
	}
	var anterior: Variant = registros.get_value("records", escenario, {})
	var guardar_nuevo := not anterior is Dictionary
	if anterior is Dictionary:
		guardar_nuevo = _es_mejor_record(actual, anterior)
	if guardar_nuevo:
		registros.set_value("records", escenario, actual)
		var error_guardado := registros.save(RUTA_REGISTROS)
		if error_guardado != OK:
			push_error("No se pudo guardar el mejor puntaje (error %d)." % error_guardado)
			return tr("RESULT_NEW_RECORD") % float(actual["superficie_salvada_pct"])
		anterior = actual
	return (
		tr("RESULT_BEST_SCORE")
		% [
			_formatear_estrellas(float(anterior.get("estrellas", 0.0))),
			float(anterior.get("superficie_salvada_pct", 0.0)),
		]
	)


func _es_mejor_record(actual: Dictionary, anterior: Dictionary) -> bool:
	var estrellas_anteriores: float = float(anterior.get("estrellas", 0.0))
	var estrellas_actuales: float = float(actual["estrellas"])
	if not is_equal_approx(estrellas_actuales, estrellas_anteriores):
		return estrellas_actuales > estrellas_anteriores
	var superficie_anterior := float(anterior.get("superficie_salvada_pct", 0.0))
	if not is_equal_approx(float(actual["superficie_salvada_pct"]), superficie_anterior):
		return float(actual["superficie_salvada_pct"]) > superficie_anterior
	var tiempo_anterior := float(anterior.get("tiempo_segundos", INF))
	return float(actual["tiempo_segundos"]) < tiempo_anterior


func _formatear_tiempo(segundos: float) -> String:
	var total := int(round(segundos))
	return "%02d:%02d" % [floori(float(total) / 60.0), total % 60]


func _formatear_estrellas(estrellas: float) -> String:
	return "%.1f" % estrellas
