extends Node

const ESCENA_PANTALLA_CARGA: PackedScene = preload("res://scenes/menus/pantalla_carga.tscn")
const DURACION_ESTIMADA_CARGA_MS: int = 18500
const DURACION_PAUSA_FINAL_MS: int = 650
const DURACION_FUNDIDO: float = 0.3

var progreso_carga: float = 0.0
var nombre_mision_actual: String = ""
var mensaje_error: String = ""
var _progreso_objetivo: float = 0.0
var _ruta_destino: String = ""
var _escena_destino: PackedScene
var _escena_anterior: String = ""
var _carga_activa: bool = false
var _pantalla_visible: bool = false
var _transicion_en_curso: bool = false
var _fallo_en_curso: bool = false
var _inicio_visible_ms: int = 0
var _inicio_progreso_completo_ms: int = 0
var _capa_fundido: CanvasLayer
var _cortina: ColorRect
var _fundido_actual: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_crear_capa_fundido()


func _process(delta: float) -> void:
	if not _carga_activa or _ruta_destino.is_empty():
		return
	var progreso: Array = []
	var estado: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(
		_ruta_destino,
		progreso
	)
	var progreso_tiempo: float = 0.0
	if _pantalla_visible:
		progreso_tiempo = clampf(
			float(Time.get_ticks_msec() - _inicio_visible_ms) / DURACION_ESTIMADA_CARGA_MS,
			0.0,
			1.0
		)
	var progreso_curva: float = progreso_tiempo * progreso_tiempo
	if not progreso.is_empty():
		_progreso_objetivo = maxf(
			_progreso_objetivo,
			minf(clampf(float(progreso[0]), 0.0, 1.0), minf(progreso_curva, 0.99))
		)
	match estado:
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			if is_instance_valid(_escena_destino):
				_progreso_objetivo = maxf(_progreso_objetivo, progreso_curva)
			elif not _fallo_en_curso and not _transicion_en_curso:
				call_deferred("_recuperar_carga_fallida", estado)
		ResourceLoader.THREAD_LOAD_LOADED:
			if not is_instance_valid(_escena_destino):
				var recurso: Resource = ResourceLoader.load_threaded_get(_ruta_destino)
				_escena_destino = recurso as PackedScene
				if not is_instance_valid(_escena_destino):
					call_deferred(
						"_al_fallar_carga",
						"El recurso cargado no es una escena válida."
					)
					return
			_progreso_objetivo = maxf(_progreso_objetivo, progreso_curva)
	if is_instance_valid(_escena_destino):
		progreso_carga = maxf(progreso_carga, progreso_curva)
	else:
		progreso_carga = maxf(
			progreso_carga,
			lerpf(progreso_carga, _progreso_objetivo, minf(delta * 3.5, 1.0))
		)
	if is_instance_valid(_escena_destino) and progreso_tiempo >= 1.0:
		progreso_carga = 1.0
	if progreso_carga >= 1.0:
		if _inicio_progreso_completo_ms == 0:
			_inicio_progreso_completo_ms = Time.get_ticks_msec()
		if (
			_pantalla_visible
			and not _transicion_en_curso
			and is_instance_valid(_escena_destino)
			and progreso_tiempo >= 1.0
			and Time.get_ticks_msec() - _inicio_progreso_completo_ms >= DURACION_PAUSA_FINAL_MS
		):
			call_deferred("_finalizar_carga")


func _recuperar_carga_fallida(estado: ResourceLoader.ThreadLoadStatus) -> void:
	if not _carga_activa or _fallo_en_curso or _transicion_en_curso:
		return
	var recurso: Resource = ResourceLoader.load(_ruta_destino, "PackedScene")
	_escena_destino = recurso as PackedScene
	if is_instance_valid(_escena_destino):
		push_warning(
			"La carga en segundo plano falló (estado %d); se usó la carga de respaldo."
			% estado
		)
		return
	await _al_fallar_carga(
		"Falló la carga de la escena solicitada (estado %d) y la carga de respaldo."
		% estado
	)


func cambiar_a(ruta: String, nombre_mision: String) -> bool:
	var ruta_limpia: String = ruta.strip_edges()
	if ruta_limpia.is_empty() or not ResourceLoader.exists(ruta_limpia):
		push_error("CargadorEscenas recibió una ruta de escena inexistente: %s." % ruta_limpia)
		return false
	if _carga_activa:
		push_error("CargadorEscenas ya está cargando otra escena.")
		return false
	var multijugador_activo: bool = (
		NetworkManager.multiplayer.has_multiplayer_peer()
		and not NetworkManager.codigo_sala.is_empty()
	)
	if multijugador_activo or NetworkManager.es_servidor_headless():
		return _cambiar_directamente(ruta_limpia)

	var error_solicitud: Error = ResourceLoader.load_threaded_request(ruta_limpia)
	if error_solicitud != OK:
		push_error(
			"No se pudo iniciar la carga de %s (error %d)."
			% [ruta_limpia, error_solicitud]
		)
		return false

	var escena_actual := get_tree().current_scene
	_escena_anterior = escena_actual.scene_file_path if is_instance_valid(escena_actual) else ""
	_ruta_destino = ruta_limpia
	_escena_destino = null
	progreso_carga = 0.0
	_progreso_objetivo = 0.0
	_inicio_progreso_completo_ms = 0
	mensaje_error = ""
	nombre_mision_actual = nombre_mision.strip_edges()
	_carga_activa = true
	_pantalla_visible = false
	_transicion_en_curso = true
	call_deferred("_mostrar_pantalla_carga")
	return true


func _cambiar_directamente(ruta: String) -> bool:
	var error_cambio: Error = get_tree().change_scene_to_file(ruta)
	if error_cambio != OK:
		push_error("No se pudo cambiar a %s (error %d)." % [ruta, error_cambio])
		return false
	return true


func _crear_capa_fundido() -> void:
	_capa_fundido = CanvasLayer.new()
	_capa_fundido.name = "CapaFundidoEscenas"
	_capa_fundido.layer = 100
	add_child(_capa_fundido)
	_cortina = ColorRect.new()
	_cortina.name = "Fundido"
	_cortina.color = Color.BLACK
	_cortina.modulate.a = 0.0
	_cortina.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cortina.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_capa_fundido.add_child(_cortina)


func _mostrar_pantalla_carga() -> void:
	await _fundir_a(1.0)
	var error_cambio: Error = get_tree().change_scene_to_packed(ESCENA_PANTALLA_CARGA)
	if error_cambio != OK:
		await _al_fallar_carga(
			"No se pudo mostrar la pantalla de carga (error %d)." % error_cambio
		)
		return
	await get_tree().scene_changed
	await _fundir_a(0.0)
	_inicio_visible_ms = Time.get_ticks_msec()
	_pantalla_visible = true
	_transicion_en_curso = false


func _finalizar_carga() -> void:
	if not _carga_activa or _transicion_en_curso or not is_instance_valid(_escena_destino):
		return
	_transicion_en_curso = true
	await get_tree().process_frame
	var error_cambio: Error = get_tree().change_scene_to_packed(_escena_destino)
	if error_cambio != OK:
		await _al_fallar_carga(
			"No se pudo abrir la escena cargada (error %d)." % error_cambio
		)
		return
	await get_tree().scene_changed
	_limpiar_estado_carga()


func _al_fallar_carga(mensaje: String) -> void:
	if not _carga_activa:
		return
	if _fallo_en_curso:
		return
	_fallo_en_curso = true
	push_error("%s Destino: %s." % [mensaje, _ruta_destino])
	mensaje_error = "LOADING_ERROR"
	_transicion_en_curso = true
	MissionLaunchOptions.cancel()
	if _pantalla_visible:
		await _fundir_a(1.0)
	await _restaurar_escena_anterior()


func _restaurar_escena_anterior() -> void:
	if not _escena_anterior.is_empty() and ResourceLoader.exists(_escena_anterior):
		var error_cambio: Error = get_tree().change_scene_to_file(_escena_anterior)
		if error_cambio != OK:
			push_error(
				"No se pudo restaurar la escena anterior (error %d)." % error_cambio
			)
			_limpiar_estado_carga()
			await _fundir_a(0.0)
			return
		await get_tree().scene_changed
	_limpiar_estado_carga()
	await _fundir_a(0.0)


func _limpiar_estado_carga() -> void:
	_ruta_destino = ""
	_escena_destino = null
	_escena_anterior = ""
	_carga_activa = false
	_pantalla_visible = false
	_transicion_en_curso = false
	_fallo_en_curso = false
	progreso_carga = 0.0
	_progreso_objetivo = 0.0
	_inicio_progreso_completo_ms = 0
	nombre_mision_actual = ""
	mensaje_error = ""


func _fundir_a(opacidad: float) -> void:
	if not is_instance_valid(_cortina):
		return
	if is_instance_valid(_fundido_actual):
		_fundido_actual.kill()
	_fundido_actual = create_tween()
	_fundido_actual.tween_property(
		_cortina,
		"modulate:a",
		clampf(opacidad, 0.0, 1.0),
		DURACION_FUNDIDO
	)
	await _fundido_actual.finished
