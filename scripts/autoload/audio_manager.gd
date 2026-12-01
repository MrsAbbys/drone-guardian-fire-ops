extends Node

const RUTA_CONFIG: String = "user://audio.cfg"
const MAXIMO_FUEGOS_AUDIBLES: int = 8
const MAXIMO_IGNICIONES_AUDIBLES: int = 4
const DISTANCIA_MAXIMA_IGNICION: float = 140.0
const INTERVALO_ACTUALIZACION: float = 0.15
const BUS_AMBIENTE: String = "Ambiente"
const FRECUENCIA_VIENTO: float = 22050.0
const STREAM_ROTOR: AudioStreamWAV = preload("res://assets/audio/rotor.wav")
const STREAM_FUEGO: AudioStreamWAV = preload("res://assets/audio/fire_crackle.wav")
const STREAM_IGNICION: AudioStreamWAV = preload("res://assets/audio/fire_ignite.wav")
const STREAM_AGUA: AudioStreamWAV = preload("res://assets/audio/water_spray.wav")
const STREAM_ALERTA: AudioStreamWAV = preload("res://assets/audio/alert.wav")
const STREAM_CLIC: AudioStreamWAV = preload("res://assets/audio/ui_click.wav")
const BUSES: Array[String] = ["Maestro", "Efectos", "Musica", "UI"]

@export_group("Audio de recarga")
@export_range(-30.0, -4.0, 0.5) var volumen_recarga_db: float = -10.0
@export_range(0.05, 1.0, 0.05) var duracion_entrada_recarga: float = 0.3
@export_range(0.1, 2.0, 0.05) var duracion_salida_recarga: float = 0.55
@export_range(10.0, 100.0, 1.0) var distancia_maxima_audio_recarga: float = 40.0

var _volumenes: Dictionary = {
	"Maestro": 1.0,
	"Efectos": 1.0,
	"Musica": 1.0,
	"UI": 1.0,
}
var _reproductor_clic: AudioStreamPlayer
var _reproductor_alerta: AudioStreamPlayer
var _reproductor_viento: AudioStreamPlayer
var _reproductores_fuego: Array[AudioStreamPlayer3D] = []
var _reproductores_ignicion: Array[AudioStreamPlayer3D] = []
var _audio_drones: Dictionary = {}
var _stream_rotor: AudioStreamWAV
var _stream_fuego: AudioStreamWAV
var _stream_ignicion: AudioStreamWAV
var _stream_agua: AudioStreamWAV
var _stream_siseo: AudioStreamWAV
var _stream_viento: AudioStreamGenerator
var _reproduccion_viento: AudioStreamGeneratorPlayback
var _filtro_viento: AudioEffectLowPassFilter
var _rng_viento: RandomNumberGenerator = RandomNumberGenerator.new()
var _ruido_viento_filtrado: float = 0.0
var _fase_rafaga_viento: float = 0.0
var _acumulador: float = 0.0
var _indice_ignicion: int = 0
var _rng_efectos: RandomNumberGenerator = RandomNumberGenerator.new()
var _sin_audio: bool = false


func _ready() -> void:
	_sin_audio = DisplayServer.get_name() == "headless"
	if _sin_audio:
		set_process(false)
		return

	_stream_rotor = STREAM_ROTOR.duplicate() as AudioStreamWAV
	_stream_fuego = STREAM_FUEGO.duplicate() as AudioStreamWAV
	_stream_ignicion = STREAM_IGNICION.duplicate() as AudioStreamWAV
	_stream_agua = STREAM_AGUA.duplicate() as AudioStreamWAV
	_stream_siseo = STREAM_AGUA.duplicate() as AudioStreamWAV
	_stream_rotor.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_stream_fuego.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_stream_ignicion.loop_mode = AudioStreamWAV.LOOP_DISABLED
	_stream_agua.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_stream_siseo.loop_mode = AudioStreamWAV.LOOP_DISABLED
	_rng_viento.randomize()
	_rng_efectos.randomize()
	_configurar_buses()
	_cargar_volumenes()
	_crear_reproductores_globales()
	get_tree().node_added.connect(_al_agregar_nodo)
	for arbol: Node in get_tree().get_nodes_in_group("arbol_simulado"):
		_conectar_audio_arbol(arbol)
	for fuego: Node in get_tree().get_nodes_in_group("fuego"):
		_conectar_audio_arbol(fuego)
	FireGridServer.viento_proximo.connect(_al_anunciar_viento)
	FireGridServer.objetivo_critico_amenazado.connect(_al_amenazar_objetivo)
	_aplicar_volumenes()


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_al_agregar_nodo):
		get_tree().node_added.disconnect(_al_agregar_nodo)
	if FireGridServer.viento_proximo.is_connected(_al_anunciar_viento):
		FireGridServer.viento_proximo.disconnect(_al_anunciar_viento)
	if FireGridServer.objetivo_critico_amenazado.is_connected(_al_amenazar_objetivo):
		FireGridServer.objetivo_critico_amenazado.disconnect(_al_amenazar_objetivo)
	for canales_variant in _audio_drones.values():
		if canales_variant is Dictionary:
			_liberar_canales_audio(canales_variant)
	_audio_drones.clear()
	if is_instance_valid(_reproductor_viento):
		_reproductor_viento.stop()
	for reproductor: AudioStreamPlayer3D in _reproductores_fuego:
		if is_instance_valid(reproductor):
			reproductor.stop()
	for reproductor: AudioStreamPlayer3D in _reproductores_ignicion:
		if is_instance_valid(reproductor):
			reproductor.stop()
	if is_instance_valid(_reproductor_alerta):
		_reproductor_alerta.stop()
	if is_instance_valid(_reproductor_clic):
		_reproductor_clic.stop()


func _process(delta: float) -> void:
	_actualizar_audio_viento(delta)
	_acumulador += delta
	if _acumulador < INTERVALO_ACTUALIZACION:
		return
	_acumulador = 0.0
	_actualizar_audio_drones()
	_actualizar_audio_fuegos()


func configurar_volumen_bus(nombre: String, volumen: float) -> void:
	if not BUSES.has(nombre):
		push_error("No existe el bus de audio solicitado: %s." % nombre)
		return
	var indice := AudioServer.get_bus_index(nombre)
	if indice < 0:
		push_error("No se encontró el bus de audio: %s." % nombre)
		return
	_volumenes[nombre] = clampf(volumen, 0.0, 1.0)
	AudioServer.set_bus_volume_db(indice, _volumen_a_db(float(_volumenes[nombre])))
	if nombre == "Maestro":
		GraphicsSettings.configurar_volumen_maestro(float(_volumenes[nombre]))
	var configuracion := ConfigFile.new()
	var error_carga := configuracion.load(RUTA_CONFIG)
	if error_carga != OK and error_carga != ERR_FILE_NOT_FOUND:
		push_error("No se pudieron leer los volúmenes guardados: %s." % error_carga)
		return
	configuracion.set_value("audio", nombre, _volumenes[nombre])
	var error_guardado := configuracion.save(RUTA_CONFIG)
	if error_guardado != OK:
		push_error(
			"No se pudo guardar el volumen del bus %s (error %d)." % [nombre, error_guardado]
		)


func obtener_volumen_bus(nombre: String) -> float:
	return float(_volumenes.get(nombre, 1.0))


func reproducir_ignicion(posicion: Vector3) -> void:
	if _sin_audio or _reproductores_ignicion.is_empty():
		return
	var camara := get_viewport().get_camera_3d()
	if (
		not is_instance_valid(camara)
		or camara.global_position.distance_squared_to(posicion)
		> DISTANCIA_MAXIMA_IGNICION * DISTANCIA_MAXIMA_IGNICION
	):
		return
	var reproductor := _reproductores_ignicion[_indice_ignicion]
	_indice_ignicion = (_indice_ignicion + 1) % _reproductores_ignicion.size()
	reproductor.stop()
	reproductor.global_position = posicion
	reproductor.pitch_scale = _rng_efectos.randf_range(0.92, 1.08)
	reproductor.play()


func reproducir_alerta_viento() -> void:
	_reproducir_alerta(0.92)


func reproducir_alerta_objetivo() -> void:
	_reproducir_alerta(1.22)


func _configurar_buses() -> void:
	for nombre in BUSES:
		var indice := AudioServer.get_bus_index(nombre)
		if indice >= 0:
			continue
		AudioServer.add_bus()
		indice = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(indice, nombre)
		AudioServer.set_bus_send(indice, "Maestro" if nombre != "Maestro" else "Master")
	var indice_ambiente: int = AudioServer.get_bus_index(BUS_AMBIENTE)
	if indice_ambiente < 0:
		AudioServer.add_bus()
		indice_ambiente = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(indice_ambiente, BUS_AMBIENTE)
	AudioServer.set_bus_send(indice_ambiente, "Efectos")
	for indice_efecto: int in range(AudioServer.get_bus_effect_count(indice_ambiente)):
		var efecto_existente: AudioEffect = AudioServer.get_bus_effect(
			indice_ambiente,
			indice_efecto
		)
		if efecto_existente is AudioEffectLowPassFilter:
			_filtro_viento = efecto_existente as AudioEffectLowPassFilter
			break
	if not is_instance_valid(_filtro_viento):
		_filtro_viento = AudioEffectLowPassFilter.new()
		_filtro_viento.cutoff_hz = 900.0
		AudioServer.add_bus_effect(indice_ambiente, _filtro_viento)


func _cargar_volumenes() -> void:
	_volumenes["Maestro"] = GraphicsSettings.volumen_maestro
	var configuracion := ConfigFile.new()
	var error_carga := configuracion.load(RUTA_CONFIG)
	if error_carga != OK and error_carga != ERR_FILE_NOT_FOUND:
		push_error("No se pudieron cargar los volúmenes de audio: %s." % error_carga)
		return
	if error_carga != OK:
		return
	for nombre in BUSES:
		if not configuracion.has_section_key("audio", nombre):
			continue
		var valor: Variant = configuracion.get_value("audio", nombre)
		if valor is int or valor is float:
			_volumenes[nombre] = clampf(float(valor), 0.0, 1.0)
		else:
			push_warning("El volumen guardado del bus %s no es válido." % nombre)


func _aplicar_volumenes() -> void:
	for nombre in BUSES:
		var indice := AudioServer.get_bus_index(nombre)
		if indice >= 0:
			AudioServer.set_bus_volume_db(indice, _volumen_a_db(float(_volumenes[nombre])))


func _volumen_a_db(volumen: float) -> float:
	return linear_to_db(volumen) if volumen > 0.0 else -80.0


func _crear_reproductores_globales() -> void:
	_reproductor_clic = AudioStreamPlayer.new()
	_reproductor_clic.name = "ReproductorClicUI"
	_reproductor_clic.stream = STREAM_CLIC
	_reproductor_clic.bus = "UI"
	add_child(_reproductor_clic)

	_reproductor_alerta = AudioStreamPlayer.new()
	_reproductor_alerta.name = "ReproductorAlertas"
	_reproductor_alerta.stream = STREAM_ALERTA
	_reproductor_alerta.bus = "Efectos"
	add_child(_reproductor_alerta)

	for indice in range(MAXIMO_FUEGOS_AUDIBLES):
		var reproductor := AudioStreamPlayer3D.new()
		reproductor.name = "Fuego3D_%d" % indice
		reproductor.stream = _stream_fuego
		reproductor.bus = "Efectos"
		reproductor.max_distance = 100.0
		reproductor.unit_size = 18.0
		reproductor.top_level = true
		add_child(reproductor)
		_reproductores_fuego.append(reproductor)
	for indice in range(MAXIMO_IGNICIONES_AUDIBLES):
		var reproductor := AudioStreamPlayer3D.new()
		reproductor.name = "Ignicion3D_%d" % indice
		reproductor.stream = _stream_ignicion
		reproductor.bus = "Efectos"
		reproductor.volume_db = -2.0
		reproductor.max_distance = DISTANCIA_MAXIMA_IGNICION
		reproductor.unit_size = 12.0
		reproductor.top_level = true
		add_child(reproductor)
		_reproductores_ignicion.append(reproductor)
	_crear_audio_viento()


func _crear_audio_viento() -> void:
	_stream_viento = AudioStreamGenerator.new()
	_stream_viento.mix_rate = FRECUENCIA_VIENTO
	_stream_viento.buffer_length = 0.25
	_reproductor_viento = AudioStreamPlayer.new()
	_reproductor_viento.name = "AudioAmbienteViento"
	_reproductor_viento.stream = _stream_viento
	_reproductor_viento.bus = BUS_AMBIENTE
	_reproductor_viento.volume_db = -80.0
	add_child(_reproductor_viento)


func _al_agregar_nodo(nodo: Node) -> void:
	if not is_instance_valid(nodo):
		return
	if nodo is BaseButton and not nodo.has_meta("audio_click_conectado"):
		var boton: BaseButton = nodo as BaseButton
		boton.pressed.connect(_reproducir_clic)
		boton.set_meta("audio_click_conectado", true)
	if nodo.has_signal("intensidad_fuego_cambiada"):
		_conectar_audio_arbol(nodo)


func _conectar_audio_arbol(nodo: Node) -> void:
	if (
		not is_instance_valid(nodo)
		or not nodo.has_signal("intensidad_fuego_cambiada")
		or nodo.has_meta("audio_intensidad_conectada")
	):
		return
	nodo.connect("intensidad_fuego_cambiada", _al_cambiar_intensidad_arbol)
	nodo.set_meta("audio_intensidad_conectada", true)


func _al_cambiar_intensidad_arbol(
	arbol: Node3D,
	intensidad: float,
	reduccion: float
) -> void:
	if (
		not is_instance_valid(arbol)
		or arbol.is_queued_for_deletion()
		or reduccion <= 0.0
		or intensidad < 0.0
		or not is_instance_valid(_stream_siseo)
	):
		return
	for hijo: Node in arbol.get_children():
		if (
			hijo is AudioStreamPlayer3D
			and hijo.name == "AudioSiseoExtincion"
		):
			var siseo_existente: AudioStreamPlayer3D = hijo as AudioStreamPlayer3D
			if siseo_existente.playing:
				return
	var siseo: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
	siseo.name = "AudioSiseoExtincion"
	siseo.stream = _stream_siseo
	siseo.bus = "Efectos"
	siseo.volume_db = _volumen_a_db(clampf(reduccion / 45.0, 0.12, 0.8))
	siseo.pitch_scale = clampf(1.05 + reduccion / 180.0, 1.05, 1.6)
	siseo.max_distance = 55.0
	siseo.unit_size = 9.0
	arbol.add_child(siseo)
	siseo.finished.connect(siseo.queue_free)
	siseo.play()


func _actualizar_audio_viento(delta: float) -> void:
	if (
		not is_instance_valid(_reproductor_viento)
		or not is_instance_valid(_stream_viento)
		or not is_instance_valid(_filtro_viento)
	):
		return
	if not FireGridServer.activa:
		if _reproductor_viento.playing:
			_reproductor_viento.stop()
		_reproduccion_viento = null
		_ruido_viento_filtrado = 0.0
		return

	var vector_viento: Vector2 = FireGridServer.obtener_viento()
	var velocidad_viento: float = vector_viento.length()
	var proporcion_viento: float = clampf(velocidad_viento / (55.0 / 3.6), 0.0, 1.0)
	var dron: CharacterBody3D = _obtener_dron_local()
	var altura_normalizada: float = 0.0
	var empuje_contra_viento: float = 0.0
	if is_instance_valid(dron):
		altura_normalizada = smoothstep(8.0, 100.0, maxf(dron.global_position.y, 0.0))
		var movimiento_horizontal: Vector2 = Vector2(dron.velocity.x, dron.velocity.z)
		if movimiento_horizontal.length_squared() > 0.16 and velocidad_viento > 0.0:
			empuje_contra_viento = maxf(
				-movimiento_horizontal.normalized().dot(vector_viento.normalized()),
				0.0
			)
	else:
		var camara: Camera3D = get_viewport().get_camera_3d()
		if is_instance_valid(camara):
			altura_normalizada = smoothstep(8.0, 100.0, maxf(camara.global_position.y, 0.0))

	var intensidad_ambiente: float = clampf(
		proporcion_viento * (
			0.25 + altura_normalizada * 0.35 + empuje_contra_viento * 0.4
		),
		0.0,
		1.0
	)
	_reproductor_viento.volume_db = lerpf(-38.0, -7.0, intensidad_ambiente)
	var respuesta_filtro: float = clampf(
		proporcion_viento * 0.55 + altura_normalizada * 0.25 + empuje_contra_viento * 0.2,
		0.0,
		1.0
	)
	_filtro_viento.cutoff_hz = lerpf(650.0, 9000.0, respuesta_filtro)
	_fase_rafaga_viento += delta * lerpf(1.2, 5.0, proporcion_viento)

	if not _reproductor_viento.playing:
		_reproductor_viento.play()
		_reproduccion_viento = (
			_reproductor_viento.get_stream_playback() as AudioStreamGeneratorPlayback
		)
	elif not is_instance_valid(_reproduccion_viento):
		_reproduccion_viento = (
			_reproductor_viento.get_stream_playback() as AudioStreamGeneratorPlayback
		)
	if not is_instance_valid(_reproduccion_viento):
		return

	var frames_disponibles: int = _reproduccion_viento.get_frames_available()
	var frecuencia_muestreo: float = _stream_viento.mix_rate
	var coeficiente_filtro: float = clampf(
		TAU * _filtro_viento.cutoff_hz / frecuencia_muestreo,
		0.001,
		1.0
	)
	var modulacion_rafaga: float = 0.72 + 0.28 * maxf(sin(_fase_rafaga_viento), 0.0)
	for indice_marco: int in range(frames_disponibles):
		var ruido_blanco: float = _rng_viento.randf_range(-1.0, 1.0)
		_ruido_viento_filtrado = lerpf(
			_ruido_viento_filtrado,
			ruido_blanco,
			coeficiente_filtro
		)
		var agudos_viento: float = ruido_blanco - _ruido_viento_filtrado
		var muestra_viento: float = (
			_ruido_viento_filtrado * 0.72 + agudos_viento * 0.28
		) * modulacion_rafaga
		_reproduccion_viento.push_frame(Vector2(muestra_viento, muestra_viento))


func _obtener_dron_local() -> CharacterBody3D:
	for candidato: Node in get_tree().get_nodes_in_group("jugador"):
		if not is_instance_valid(candidato) or not candidato is CharacterBody3D:
			continue
		var dron: CharacterBody3D = candidato as CharacterBody3D
		if dron.is_queued_for_deletion():
			continue
		return dron
	return null


func _reproducir_clic() -> void:
	if is_instance_valid(_reproductor_clic):
		_reproductor_clic.play()


func _reproducir_alerta(tono: float) -> void:
	if not is_instance_valid(_reproductor_alerta):
		return
	_reproductor_alerta.pitch_scale = tono
	_reproductor_alerta.play()


func _al_anunciar_viento(_direccion: Vector2, _velocidad: float, _segundos: float) -> void:
	reproducir_alerta_viento()


func _al_amenazar_objetivo(_objetivo: Resource) -> void:
	reproducir_alerta_objetivo()


func _actualizar_audio_drones() -> void:
	var vistos: Dictionary = {}
	for candidato in get_tree().get_nodes_in_group("jugador"):
		if not is_instance_valid(candidato) or not candidato is CharacterBody3D:
			continue
		var dron := candidato as CharacterBody3D
		if dron.is_queued_for_deletion():
			continue
		var id := dron.get_instance_id()
		vistos[id] = true
		var canales: Dictionary = _audio_drones.get(id, {})
		if canales.is_empty() or not _canales_audio_validos(canales):
			_liberar_canales_audio(canales)
			canales = _crear_audio_dron(dron)
			if canales.is_empty():
				continue
			_audio_drones[id] = canales
		var velocidad := dron.velocity.length()
		var rotor := canales["rotor"] as AudioStreamPlayer3D
		if not is_instance_valid(rotor):
			continue
		rotor.pitch_scale = clampf(0.78 + velocidad / 42.0, 0.78, 1.5)
		var rociador := canales["agua"] as AudioStreamPlayer3D
		if not is_instance_valid(rociador):
			continue
		var rociando := bool(dron.get("is_discharging"))
		if rociando and not rociador.playing:
			rociador.play()
		elif not rociando and rociador.playing:
			rociador.stop()
		var recargando := bool(dron.get("is_refilling"))
		if recargando != bool(canales.get("recargando", false)):
			_transicionar_audio_recarga(canales, recargando)
			canales["recargando"] = recargando
	for id_variant in _audio_drones.keys():
		var id := int(id_variant)
		if vistos.has(id):
			continue
		var canales_variant: Variant = _audio_drones[id]
		_audio_drones.erase(id)
		if canales_variant is Dictionary:
			_liberar_canales_audio(canales_variant)


func _canales_audio_validos(canales: Dictionary) -> bool:
	for nombre in ["rotor", "agua", "recarga"]:
		if not is_instance_valid(canales.get(nombre)):
			return false
	return true


func _liberar_canales_audio(canales: Dictionary) -> void:
	var tween: Variant = canales.get("tween_recarga")
	if tween is Tween and is_instance_valid(tween) and tween.is_running():
		tween.kill()
	for nombre in ["rotor", "agua", "recarga"]:
		var reproductor: Variant = canales.get(nombre)
		if not is_instance_valid(reproductor):
			continue
		reproductor.stop()
		reproductor.queue_free()


func _transicionar_audio_recarga(canales: Dictionary, activo: bool) -> void:
	var reproductor := canales.get("recarga") as AudioStreamPlayer3D
	if not is_instance_valid(reproductor):
		return
	var tween_anterior: Variant = canales.get("tween_recarga")
	if (
		tween_anterior is Tween
		and is_instance_valid(tween_anterior)
		and tween_anterior.is_running()
	):
		tween_anterior.kill()
	if activo and not reproductor.playing:
		reproductor.volume_db = -42.0
		reproductor.play()
	var tween := reproductor.create_tween()
	canales["tween_recarga"] = tween
	if activo:
		tween.tween_property(
			reproductor, "volume_db", volumen_recarga_db, duracion_entrada_recarga
		).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	else:
		tween.tween_property(
			reproductor, "volume_db", -60.0, duracion_salida_recarga
		).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tween.tween_callback(Callable(reproductor, "stop"))


func _crear_audio_dron(dron: CharacterBody3D) -> Dictionary:
	if not is_instance_valid(dron) or dron.is_queued_for_deletion():
		return {}
	var rotor := AudioStreamPlayer3D.new()
	rotor.name = "AudioRotor"
	rotor.stream = _stream_rotor
	rotor.bus = "Efectos"
	rotor.volume_db = -13.0
	rotor.max_distance = 45.0
	rotor.unit_size = 8.0
	dron.add_child(rotor)
	rotor.play()

	var agua := AudioStreamPlayer3D.new()
	agua.name = "AudioRociado"
	agua.stream = _stream_agua
	agua.bus = "Efectos"
	agua.volume_db = -5.0
	agua.max_distance = 35.0
	agua.unit_size = 7.0
	dron.add_child(agua)

	var recarga := AudioStreamPlayer3D.new()
	recarga.name = "AudioRecarga"
	recarga.stream = _stream_agua
	recarga.bus = "Efectos"
	recarga.volume_db = -42.0
	recarga.max_distance = distancia_maxima_audio_recarga
	recarga.unit_size = 8.0
	dron.add_child(recarga)
	return {
		"rotor": rotor,
		"agua": agua,
		"recarga": recarga,
		"recargando": false,
	}


func _actualizar_audio_fuegos() -> void:
	var camara := get_viewport().get_camera_3d()
	if not is_instance_valid(camara):
		for reproductor in _reproductores_fuego:
			if is_instance_valid(reproductor):
				reproductor.stop()
		return
	var candidatos: Array[Dictionary] = []
	var intensidad_total: float = 0.0
	for elemento: Node in get_tree().get_nodes_in_group("arbol_simulado"):
		if (
			not is_instance_valid(elemento)
			or not elemento is Node3D
			or not elemento.is_in_group("fuego")
			or elemento.is_queued_for_deletion()
			or not elemento.is_visible_in_tree()
		):
			continue
		var fuego := elemento as Node3D
		var intensidad: float = clampf(float(fuego.get("intensidad_fuego")) / 100.0, 0.0, 1.0)
		var fase: int = int(fuego.get("_fase_fuego"))
		if intensidad <= 0.0 or (fase != 1 and fase != 2):
			continue
		var distancia := camara.global_position.distance_squared_to(fuego.global_position)
		if distancia > 14400.0:
			continue
		intensidad_total += intensidad * 100.0
		candidatos.append({
			"nodo": fuego,
			"distancia": distancia,
			"intensidad": intensidad,
			"fase": fase,
		})
	if candidatos.is_empty():
		for elemento: Node in get_tree().get_nodes_in_group("fuego"):
			if (
				not is_instance_valid(elemento)
				or not elemento is Node3D
				or elemento.is_in_group("arbol_simulado")
				or elemento.is_queued_for_deletion()
				or not elemento.is_visible_in_tree()
			):
				continue
			var fuego_generico: Node3D = elemento as Node3D
			var intensidad_generica: float = clampf(
				float(fuego_generico.get("intensidad_fuego")) / 100.0,
				0.0,
				1.0
			)
			if intensidad_generica <= 0.0:
				continue
			var distancia_generica: float = camara.global_position.distance_squared_to(
				fuego_generico.global_position
			)
			if distancia_generica > 14400.0:
				continue
			intensidad_total += intensidad_generica * 100.0
			candidatos.append({
				"nodo": fuego_generico,
				"distancia": distancia_generica,
				"intensidad": intensidad_generica,
				"fase": 2,
			})
	candidatos.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["distancia"]) < float(b["distancia"])
	)

	for indice in range(_reproductores_fuego.size()):
		var reproductor := _reproductores_fuego[indice]
		if not is_instance_valid(reproductor):
			continue
		if indice >= candidatos.size():
			reproductor.stop()
			continue
		var fuego: Variant = candidatos[indice]["nodo"]
		if not is_instance_valid(fuego):
			reproductor.stop()
			continue
		fuego = fuego as Node3D
		var distancia: float = sqrt(float(candidatos[indice]["distancia"]))
		var intensidad: float = float(candidatos[indice]["intensidad"])
		var fase: int = int(candidatos[indice]["fase"])
		var alcance_colectivo: float = clampf(intensidad_total / 600.0, 0.0, 1.0)
		var atenuacion_distancia: float = clampf(1.0 - distancia / 120.0, 0.01, 1.0)
		var ganancia_individual: float = lerpf(0.1, 0.75, intensidad)
		var ganancia_colectiva: float = lerpf(0.35, 1.0, alcance_colectivo)
		var impulso_fase_intensa: float = 1.12 if fase == 2 else 1.0
		var volumen_fuego: float = clampf(
			atenuacion_distancia
			* ganancia_individual
			* ganancia_colectiva
			* impulso_fase_intensa,
			0.0,
			0.85
		)
		reproductor.global_position = fuego.global_position
		reproductor.volume_db = _volumen_a_db(volumen_fuego)
		reproductor.pitch_scale = clampf(
			0.82
			+ intensidad * 0.38
			+ alcance_colectivo * 0.12
			+ (0.12 if fase == 2 else 0.0),
			0.75,
			1.5
		)
		if not reproductor.playing:
			reproductor.play()
