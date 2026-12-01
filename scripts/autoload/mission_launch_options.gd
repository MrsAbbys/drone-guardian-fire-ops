extends Node

const SCRIPT_CONFIGURACION_VIENTO: Script = preload("res://scripts/sim/configuracion_viento.gd")
const SCRIPT_PERFIL_COMBUSTIBLE: Script = preload("res://scripts/sim/perfil_combustible.gd")

var _pending: bool = false
var _difficulty_spread_multiplier: float = 1.0
var _difficulty_consumption_multiplier: float = 1.0
var _difficulty_is_high: bool = false
var _cantidad_focos_iniciales: int = 5
var _duracion_mision_segundos: float = 600.0
var _duracion_calentamiento: float = 5.0
var _agua_por_celda: float = 100.0
var _duracion_enfriamiento: float = 18.0
var _intervalo_chispas_min: float = 6.0
var _intervalo_chispas_max: float = 10.0
var _probabilidad_salto_chispa: float = 0.45
var _velocidad_viento_kmh: float = 30.0
var _radio_salto_chispas: float = 24.0
var _factor_deriva_dron: float = 0.035
var _factor_viento_fuego_maximo: float = 2.0
var _usar_clima_real: bool = false
var _ultima_dificultad: String = "normal"
var _ultimo_pronostico: String = "standard"


func prepare_launch(difficulty: String, wind: String) -> void:
	var difficulty_key: String = difficulty.strip_edges().to_lower()
	_ultima_dificultad = difficulty_key
	_ultimo_pronostico = wind.strip_edges().to_lower()
	_difficulty_is_high = false
	match difficulty_key:
		"easy", "baja", "low":
			_difficulty_spread_multiplier = 0.9
			_difficulty_consumption_multiplier = 0.75
			_cantidad_focos_iniciales = 3
			_duracion_mision_segundos = 420.0
			_duracion_calentamiento = 4.5
			_agua_por_celda = 40.0
			_duracion_enfriamiento = 16.0
			_intervalo_chispas_min = 9.0
			_intervalo_chispas_max = 13.0
			_probabilidad_salto_chispa = 0.4
		"hard", "alta", "high":
			_difficulty_spread_multiplier = 1.25
			_difficulty_consumption_multiplier = 1.3
			_difficulty_is_high = true
			_cantidad_focos_iniciales = 7
			_duracion_mision_segundos = 180.0
			_duracion_calentamiento = 3.5
			_agua_por_celda = 60.0
			_duracion_enfriamiento = 8.0
			_intervalo_chispas_min = 5.0
			_intervalo_chispas_max = 7.0
			_probabilidad_salto_chispa = 0.6
		"normal", "standard", "estandar", "estándar", "media", "medium":
			_difficulty_spread_multiplier = 1.1
			_difficulty_consumption_multiplier = 1.0
			_cantidad_focos_iniciales = 5
			_duracion_mision_segundos = 300.0
			_duracion_calentamiento = 4.0
			_agua_por_celda = 50.0
			_duracion_enfriamiento = 12.0
			_intervalo_chispas_min = 6.0
			_intervalo_chispas_max = 9.0
			_probabilidad_salto_chispa = 0.5
		_:
			push_warning("Dificultad desconocida '%s'; se usará la estándar." % difficulty)
			_difficulty_spread_multiplier = 1.1
			_difficulty_consumption_multiplier = 1.0
			_cantidad_focos_iniciales = 5
			_duracion_mision_segundos = 300.0
			_duracion_calentamiento = 4.0
			_agua_por_celda = 50.0
			_duracion_enfriamiento = 12.0
			_intervalo_chispas_min = 6.0
			_intervalo_chispas_max = 9.0
			_probabilidad_salto_chispa = 0.5
	var wind_key: String = wind.strip_edges().to_lower()
	_usar_clima_real = false
	match wind_key:
		"calm", "calma", "calmo", "baja", "low":
			_velocidad_viento_kmh = 8.0
			_radio_salto_chispas = 10.0
			_factor_deriva_dron = 0.0
			_factor_viento_fuego_maximo = 1.3
		"strong", "fuerte", "intenso", "alta", "high":
			_velocidad_viento_kmh = 55.0
			_radio_salto_chispas = 24.0
			_factor_deriva_dron = 0.08
			_factor_viento_fuego_maximo = 3.0
		"standard", "forecast", "estandar", "estándar", "pronostico", "pronóstico", "normal", "media", "medium":
			_velocidad_viento_kmh = 30.0
			_radio_salto_chispas = 24.0
			_factor_deriva_dron = 0.035
			_factor_viento_fuego_maximo = 2.0
		"real_yacuiba", "yacuiba", "clima_real":
			_usar_clima_real = true
			_velocidad_viento_kmh = 18.0
			_radio_salto_chispas = 12.0
			_factor_deriva_dron = 0.035
			_factor_viento_fuego_maximo = 2.0
		_:
			push_warning("Pronóstico desconocido '%s'; se usará el estándar." % wind)
			_velocidad_viento_kmh = 30.0
			_radio_salto_chispas = 24.0
			_factor_deriva_dron = 0.035
			_factor_viento_fuego_maximo = 2.0
	_pending = true


func reapply_last_launch() -> void:
	prepare_launch(_ultima_dificultad, _ultimo_pronostico)


func cancel() -> void:
	_pending = false
	_usar_clima_real = false


func usa_clima_real() -> bool:
	return _usar_clima_real


func obtener_duracion_mision_segundos() -> float:
	return _duracion_mision_segundos


func apply_to_configuration(configuration: Resource) -> Resource:
	if not _pending:
		return configuration
	if not is_instance_valid(configuration) or not configuration is ConfiguracionGrillaIncendio:
		push_error("MissionLaunchOptions requiere una ConfiguracionGrillaIncendio válida.")
		_pending = false
		return null

	var adjusted := configuration.duplicate(true) as ConfiguracionGrillaIncendio
	if not is_instance_valid(adjusted):
		push_error("No se pudo duplicar la configuración de misión.")
		_pending = false
		return null

	var wind_configuration: Resource = adjusted.configuracion_viento
	if (
		not is_instance_valid(wind_configuration)
		or wind_configuration.get_script() != SCRIPT_CONFIGURACION_VIENTO
	):
		push_error("La configuración de misión no contiene un perfil de viento válido.")
		_pending = false
		return null
	wind_configuration = wind_configuration.duplicate(true) as Resource
	if not is_instance_valid(wind_configuration):
		push_error("No se pudo duplicar el perfil de viento.")
		_pending = false
		return null

	var velocidad_viento_original: float = float(wind_configuration.get("velocidad_base"))
	if velocidad_viento_original <= 0.0:
		push_error("La velocidad base del viento debe ser mayor que cero.")
		_pending = false
		return null
	var factor_velocidad_viento: float = (_velocidad_viento_kmh / 3.6) / velocidad_viento_original
	adjusted.velocidad_propagacion = clampf(
		adjusted.velocidad_propagacion * _difficulty_spread_multiplier,
		0.1,
		3.0
	)
	adjusted.cantidad_celdas_foco_inicial = _cantidad_focos_iniciales
	adjusted.agua_por_celda_extincion = _agua_por_celda
	adjusted.duracion_etapa_calentamiento = _duracion_calentamiento
	adjusted.duracion_enfriamiento_agua = _duracion_enfriamiento
	adjusted.radio_salto_chispas = _radio_salto_chispas
	adjusted.intervalo_chispas_min = _intervalo_chispas_min
	adjusted.intervalo_chispas_max = _intervalo_chispas_max
	adjusted.probabilidad_salto_chispa = _probabilidad_salto_chispa
	adjusted.factor_deriva_dron = _factor_deriva_dron
	adjusted.factor_viento_fuego_maximo = _factor_viento_fuego_maximo
	wind_configuration.set(
		"velocidad_base",
		_velocidad_viento_kmh / 3.6
	)
	if _usar_clima_real:
		wind_configuration.set("modo", 0)
		wind_configuration.set("direccion", Vector2(-0.7071068, -0.7071068))
		wind_configuration.set("amplitud_velocidad", 0.0)
		wind_configuration.set("amplitud_direccion_grados", 0.0)
	else:
		wind_configuration.set(
			"amplitud_velocidad",
			maxf(float(wind_configuration.get("amplitud_velocidad")) * factor_velocidad_viento, 0.0)
		)
		wind_configuration.set(
			"amplitud_direccion_grados",
			clampf(
				float(wind_configuration.get("amplitud_direccion_grados")) * factor_velocidad_viento,
				0.0,
				180.0
			)
		)
	adjusted.configuracion_viento = wind_configuration
	if not _ajustar_perfil_bosque(adjusted):
		_pending = false
		return null
	if not _ajustar_combustible_por_duracion(adjusted):
		_pending = false
		return null
	_pending = false
	return adjusted


func _ajustar_perfil_bosque(configuration: ConfiguracionGrillaIncendio) -> bool:
	var perfil_original: Variant = configuration.get("perfil_bosque_seco")
	if (
		not is_instance_valid(perfil_original)
		or perfil_original.get_script() != SCRIPT_PERFIL_COMBUSTIBLE
	):
		push_error("La configuración requiere un perfil válido de bosque seco.")
		return false
	var perfil_ajustado: Resource = perfil_original.duplicate(true) as Resource
	if not is_instance_valid(perfil_ajustado):
		push_error("No se pudo duplicar el perfil de bosque seco.")
		return false
	perfil_ajustado.set(
		"tasa_consumo",
		maxf(
			float(perfil_ajustado.get("tasa_consumo"))
			* _difficulty_consumption_multiplier,
			0.0
		)
	)
	if _difficulty_is_high:
		perfil_ajustado.set(
			"calor_umbral",
			maxf(float(perfil_ajustado.get("calor_umbral")) * 0.85, 20.0)
		)
		perfil_ajustado.set(
			"tasa_ignicion",
			clampf(float(perfil_ajustado.get("tasa_ignicion")) * 1.15, 0.0, 1.0)
		)
		perfil_ajustado.set(
			"duracion_mojado",
			minf(float(perfil_ajustado.get("duracion_mojado")), 4.0)
		)
	configuration.set("perfil_bosque_seco", perfil_ajustado)
	return true


func _ajustar_combustible_por_duracion(
	configuration: ConfiguracionGrillaIncendio
) -> bool:
	var campos_combustible: Array[Dictionary] = [
		{"perfil": "perfil_bosque_seco", "combustible": "combustible_bosque"},
		{"perfil": "perfil_pastizal", "combustible": "combustible_pastizal"},
		{"perfil": "perfil_vivienda", "combustible": "combustible_vivienda"},
	]
	for campos: Dictionary in campos_combustible:
		var perfil: Variant = configuration.get(str(campos["perfil"]))
		if (
			not is_instance_valid(perfil)
			or perfil.get_script() != SCRIPT_PERFIL_COMBUSTIBLE
		):
			push_error(
				"MissionLaunchOptions requiere un perfil válido: %s."
				% str(campos["perfil"])
			)
			return false
		var tasa_consumo: float = float(perfil.get("tasa_consumo"))
		if not is_finite(tasa_consumo) or tasa_consumo < 0.0:
			push_error(
				"El perfil %s tiene una tasa de consumo inválida."
				% str(campos["perfil"])
			)
			return false
		if tasa_consumo > 0.0:
			configuration.set(
				str(campos["combustible"]),
				tasa_consumo * _duracion_mision_segundos
			)
	return true
