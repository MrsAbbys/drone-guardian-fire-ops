extends Node

const URL_CLIMA: String = "https://api.open-meteo.com/v1/forecast?latitude=-22.0164&longitude=-63.6775&current=temperature_2m,relative_humidity_2m,wind_speed_10m,wind_direction_10m,weather_code&timezone=America%2FLa_Paz"
const TIEMPO_LIMITE_SOLICITUD: float = 4.0
const INTERVALO_ACTUALIZACION: float = 300.0
const DIRECCION_FALLBACK: Vector2 = Vector2(-0.7071068, -0.7071068)

var _solicitud_http: HTTPRequest
var _temporizador_actualizacion: Timer
var _clima_real_en_uso: bool = false
var _solicitud_en_curso: bool = false
var _viento_pendiente: bool = false
var _datos_clima: Dictionary = {}

func _ready() -> void:
	var opciones: Node = get_node_or_null("/root/MissionLaunchOptions")
	_clima_real_en_uso = (
		is_instance_valid(opciones)
		and opciones.has_method("usa_clima_real")
		and bool(opciones.call("usa_clima_real"))
	)
	_solicitud_http = HTTPRequest.new()
	_solicitud_http.name = "SolicitudClimaYacuiba"
	_solicitud_http.timeout = TIEMPO_LIMITE_SOLICITUD
	_solicitud_http.request_completed.connect(_al_completar_solicitud)
	add_child(_solicitud_http)
	_temporizador_actualizacion = Timer.new()
	_temporizador_actualizacion.name = "TemporizadorClimaYacuiba"
	_temporizador_actualizacion.wait_time = INTERVALO_ACTUALIZACION
	_temporizador_actualizacion.timeout.connect(_solicitar_clima)
	add_child(_temporizador_actualizacion)
	_datos_clima = _crear_datos_fallback()
	_aplicar_datos_clima(_datos_clima)
	_solicitar_clima()
	_temporizador_actualizacion.start()

func _process(_delta: float) -> void:
	if _viento_pendiente and FireGridServer.activa:
		_aplicar_viento_actual()

func _exit_tree() -> void:
	if is_instance_valid(_temporizador_actualizacion):
		_temporizador_actualizacion.stop()
		if _temporizador_actualizacion.timeout.is_connected(_solicitar_clima):
			_temporizador_actualizacion.timeout.disconnect(_solicitar_clima)
	if is_instance_valid(_solicitud_http):
		if _solicitud_http.request_completed.is_connected(_al_completar_solicitud):
			_solicitud_http.request_completed.disconnect(_al_completar_solicitud)
		if _solicitud_en_curso:
			_solicitud_http.cancel_request()
	_datos_clima.clear()
	_solicitud_http = null
	_temporizador_actualizacion = null

func _solicitar_clima() -> void:
	if not is_instance_valid(_solicitud_http) or _solicitud_en_curso:
		return
	var resultado: int = _solicitud_http.request(URL_CLIMA)
	if resultado != OK:
		push_warning("No se pudo iniciar la consulta meteorológica de Yacuiba (%d)." % resultado)
		return
	_solicitud_en_curso = true

func _al_completar_solicitud(
	resultado: int,
	codigo_http: int,
	_cabeceras: PackedStringArray,
	cuerpo: PackedByteArray
) -> void:
	_solicitud_en_curso = false
	if resultado != HTTPRequest.RESULT_SUCCESS or codigo_http != 200:
		push_warning(
			"La consulta meteorológica de Yacuiba falló; se conserva el último clima válido."
		)
		return
	var respuesta: Variant = JSON.parse_string(cuerpo.get_string_from_utf8())
	if not respuesta is Dictionary:
		push_warning("La respuesta meteorológica de Yacuiba no contiene un objeto JSON válido.")
		return
	var actual: Variant = respuesta.get("current", {})
	if not actual is Dictionary:
		push_warning("La respuesta meteorológica de Yacuiba no incluye datos actuales.")
		return
	var temperatura: Variant = actual.get("temperature_2m")
	var humedad: Variant = actual.get("relative_humidity_2m")
	var velocidad: Variant = actual.get("wind_speed_10m")
	var direccion: Variant = actual.get("wind_direction_10m")
	var codigo_clima: Variant = actual.get("weather_code")
	if (
		not _es_numero_valido(temperatura)
		or not _es_numero_valido(humedad)
		or not _es_numero_valido(velocidad)
		or not _es_numero_valido(direccion)
		or not _es_numero_valido(codigo_clima)
	):
		push_warning("La respuesta meteorológica de Yacuiba contiene valores inválidos.")
		return
	_datos_clima = _construir_datos_clima(
		float(temperatura),
		int(humedad),
		float(velocidad),
		float(direccion),
		int(codigo_clima)
	)
	_aplicar_datos_clima(_datos_clima)

func _es_numero_valido(valor: Variant) -> bool:
	if typeof(valor) != TYPE_INT and typeof(valor) != TYPE_FLOAT:
		return false
	var numero: float = float(valor)
	return not is_nan(numero) and not is_inf(numero)

func _construir_datos_clima(
	temperatura: float,
	humedad: int,
	velocidad_kmh: float,
	direccion_desde_grados: float,
	codigo_clima: int
) -> Dictionary:
	var direccion_normalizada: float = fposmod(direccion_desde_grados, 360.0)
	var radianes: float = deg_to_rad(direccion_normalizada)
	var direccion_hacia: Vector2 = Vector2(-sin(radianes), cos(radianes)).normalized()
	return {
		"temperature": temperatura,
		"humidity": clampi(humedad, 0, 100),
		"wind_speed_kmh": maxf(velocidad_kmh, 0.0),
		"wind_direction_degrees": direccion_normalizada,
		"wind_direction_cardinal": _punto_cardinal_desde_grados(direccion_normalizada),
		"wind_vector": direccion_hacia,
		"weather_code": codigo_clima,
	}

func _crear_datos_fallback() -> Dictionary:
	return _construir_datos_clima(32.0, 35, 18.0, 135.0, 1)

func _punto_cardinal_desde_grados(grados: float) -> String:
	var puntos: Array[String] = ["N", "NE", "E", "SE", "S", "SO", "O", "NO"]
	var indice: int = posmod(roundi(fposmod(grados, 360.0) / 45.0), puntos.size())
	return puntos[indice]

func _aplicar_datos_clima(datos: Dictionary) -> void:
	if _clima_real_en_uso:
		_viento_pendiente = true
		_aplicar_viento_actual()
	var atmosfera: Node = get_tree().get_first_node_in_group("map_atmosphere")
	if is_instance_valid(atmosfera) and atmosfera.has_method("aplicar_clima_real"):
		atmosfera.call("aplicar_clima_real", int(datos.get("weather_code", 1)))
	var hud: Node = get_tree().root.find_child("TacticalHUD", true, false)
	if is_instance_valid(hud) and hud.has_method("actualizar_clima_real"):
		hud.call("actualizar_clima_real", datos, _clima_real_en_uso)

func _aplicar_viento_actual() -> void:
	if not _clima_real_en_uso or not _viento_pendiente or not FireGridServer.activa:
		return
	var direccion: Variant = _datos_clima.get("wind_vector", DIRECCION_FALLBACK)
	if not direccion is Vector2:
		push_error("El gestor meteorológico recibió una dirección de viento inválida.")
		_viento_pendiente = false
		return
	FireGridServer.aplicar_viento_meteorologico(
		direccion as Vector2,
		float(_datos_clima.get("wind_speed_kmh", 18.0))
	)
	_viento_pendiente = false
