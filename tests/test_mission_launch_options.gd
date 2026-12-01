extends SceneTree

const SCRIPT_LAUNCH_OPTIONS: Script = preload(
	"res://scripts/autoload/mission_launch_options.gd"
)
const SCRIPT_FIRE_GRID: Script = preload("res://scripts/sim/fire_grid.gd")
const CONFIGURACION_AGUARAGUE: Resource = preload(
	"res://resources/sim/configuracion_aguarague.tres"
)


func _initialize() -> void:
	call_deferred("_probar_opciones_de_mision")


func _probar_opciones_de_mision() -> void:
	var opciones: Node = SCRIPT_LAUNCH_OPTIONS.new()
	root.add_child(opciones)
	var velocidad_original: float = float(CONFIGURACION_AGUARAGUE.get("velocidad_propagacion"))
	var combustible_original: float = float(CONFIGURACION_AGUARAGUE.get("combustible_bosque"))
	var viento_original: Resource = CONFIGURACION_AGUARAGUE.get("configuracion_viento")
	var perfil_original: Resource = CONFIGURACION_AGUARAGUE.get("perfil_bosque_seco")
	if not is_instance_valid(viento_original) or not is_instance_valid(perfil_original):
		push_error("La configuración base del escenario no contiene sus perfiles.")
		opciones.queue_free()
		call_deferred("quit", 1)
		return
	var velocidad_viento_original: float = float(viento_original.get("velocidad_base"))
	var calor_original: float = float(perfil_original.get("calor_umbral"))
	var consumo_original: float = float(perfil_original.get("tasa_consumo"))

	opciones.call("prepare_launch", "estándar", "pronóstico")
	var configuracion_estandar: Resource = opciones.call(
		"apply_to_configuration",
		CONFIGURACION_AGUARAGUE
	)
	if not is_instance_valid(configuracion_estandar):
		push_error("MissionLaunchOptions no devolvió la configuración estándar.")
		opciones.queue_free()
		call_deferred("quit", 1)
		return
	var viento_estandar: Resource = configuracion_estandar.get("configuracion_viento")
	if not is_instance_valid(viento_estandar):
		push_error("MissionLaunchOptions no devolvió el viento estándar.")
		opciones.queue_free()
		call_deferred("quit", 1)
		return
	var correcto: bool = (
		is_instance_valid(configuracion_estandar)
		and is_instance_valid(viento_estandar)
		and is_equal_approx(
			float(configuracion_estandar.get("velocidad_propagacion")),
			minf(velocidad_original * 1.1, 3.0)
		)
		and is_equal_approx(
			float(opciones.call("obtener_duracion_mision_segundos")),
			300.0
		)
		and int(configuracion_estandar.get("cantidad_celdas_foco_inicial")) == 5
		and is_equal_approx(
			float(configuracion_estandar.get("agua_por_celda_extincion")),
			50.0
		)
		and is_equal_approx(
			float(configuracion_estandar.get("duracion_etapa_calentamiento")),
			4.0
		)
		and is_equal_approx(
			float(configuracion_estandar.get("duracion_enfriamiento_agua")),
			12.0
		)
		and is_equal_approx(
			float(configuracion_estandar.get("intervalo_chispas_min")),
			6.0
		)
		and is_equal_approx(
			float(configuracion_estandar.get("intervalo_chispas_max")),
			9.0
		)
		and is_equal_approx(
			float(configuracion_estandar.get("probabilidad_salto_chispa")),
			0.5
		)
		and is_equal_approx(
			float(configuracion_estandar.get("radio_salto_chispas")),
			24.0
		)
		and is_equal_approx(
			float(viento_estandar.get("velocidad_base")),
			30.0 / 3.6
		)
		and int(CONFIGURACION_AGUARAGUE.get("cantidad_celdas_foco_inicial")) == 5
		and is_equal_approx(
			float(configuracion_estandar.get("combustible_bosque"))
			/ float(
				configuracion_estandar.get("perfil_bosque_seco").get("tasa_consumo")
			),
			300.0
		)
		and is_equal_approx(
			float(configuracion_estandar.get("combustible_pastizal"))
			/ float(
				configuracion_estandar.get("perfil_pastizal").get("tasa_consumo")
			),
			300.0
		)
		and is_equal_approx(
			float(configuracion_estandar.get("combustible_vivienda"))
			/ float(
				configuracion_estandar.get("perfil_vivienda").get("tasa_consumo")
			),
			300.0
		)
	)

	opciones.call("prepare_launch", "alta", "intenso")
	var configuracion_alta: Resource = opciones.call(
		"apply_to_configuration",
		CONFIGURACION_AGUARAGUE
	)
	if not is_instance_valid(configuracion_alta):
		push_error("MissionLaunchOptions no devolvió la configuración alta.")
		opciones.queue_free()
		call_deferred("quit", 1)
		return
	var viento_intenso: Resource = configuracion_alta.get("configuracion_viento")
	var perfil_alto: Resource = configuracion_alta.get("perfil_bosque_seco")
	if not is_instance_valid(viento_intenso) or not is_instance_valid(perfil_alto):
		push_error("MissionLaunchOptions no devolvió los perfiles de viento o bosque.")
		opciones.queue_free()
		call_deferred("quit", 1)
		return
	correcto = (
		correcto
		and is_instance_valid(configuracion_alta)
		and is_instance_valid(viento_intenso)
		and is_instance_valid(perfil_alto)
		and is_equal_approx(
			float(configuracion_alta.get("velocidad_propagacion")),
			minf(velocidad_original * 1.25, 3.0)
		)
		and is_equal_approx(
			float(opciones.call("obtener_duracion_mision_segundos")),
			180.0
		)
		and int(configuracion_alta.get("cantidad_celdas_foco_inicial")) == 7
		and is_equal_approx(
			float(configuracion_alta.get("agua_por_celda_extincion")),
			60.0
		)
		and is_equal_approx(
			float(configuracion_alta.get("duracion_etapa_calentamiento")),
			3.5
		)
		and is_equal_approx(
			float(configuracion_alta.get("intervalo_chispas_min")),
			5.0
		)
		and is_equal_approx(
			float(configuracion_alta.get("intervalo_chispas_max")),
			7.0
		)
		and is_equal_approx(
			float(configuracion_alta.get("probabilidad_salto_chispa")),
			0.6
		)
		and is_equal_approx(
			float(perfil_alto.get("tasa_consumo")),
			consumo_original * 1.3
		)
		and is_equal_approx(
			float(configuracion_alta.get("combustible_bosque"))
			/ float(perfil_alto.get("tasa_consumo")),
			180.0
		)
		and is_equal_approx(
			float(configuracion_alta.get("duracion_enfriamiento_agua")),
			8.0
		)
		and is_equal_approx(
			float(viento_intenso.get("velocidad_base")),
			55.0 / 3.6
		)
		and int(configuracion_alta.get("radio_salto_chispas")) == 24
		and float(perfil_alto.get("calor_umbral")) < calor_original
	)

	opciones.call("prepare_launch", "baja", "calmo")
	var configuracion_baja: Resource = opciones.call(
		"apply_to_configuration",
		CONFIGURACION_AGUARAGUE
	)
	if not is_instance_valid(configuracion_baja):
		push_error("MissionLaunchOptions no devolvió la configuración baja.")
		opciones.queue_free()
		call_deferred("quit", 1)
		return
	var viento_calmo: Resource = configuracion_baja.get("configuracion_viento")
	if not is_instance_valid(viento_calmo):
		push_error("MissionLaunchOptions no devolvió el viento calmo.")
		opciones.queue_free()
		call_deferred("quit", 1)
		return
	correcto = (
		correcto
		and is_instance_valid(configuracion_baja)
		and is_instance_valid(viento_calmo)
		and is_equal_approx(
			float(configuracion_baja.get("velocidad_propagacion")),
			minf(velocidad_original * 0.9, 3.0)
		)
		and is_equal_approx(
			float(opciones.call("obtener_duracion_mision_segundos")),
			420.0
		)
		and int(configuracion_baja.get("cantidad_celdas_foco_inicial")) == 3
		and is_equal_approx(
			float(configuracion_baja.get("agua_por_celda_extincion")),
			40.0
		)
		and is_equal_approx(
			float(configuracion_baja.get("duracion_etapa_calentamiento")),
			4.5
		)
		and is_equal_approx(
			float(configuracion_baja.get("intervalo_chispas_min")),
			9.0
		)
		and is_equal_approx(
			float(configuracion_baja.get("intervalo_chispas_max")),
			13.0
		)
		and is_equal_approx(
			float(configuracion_baja.get("probabilidad_salto_chispa")),
			0.4
		)
		and is_equal_approx(
			float(configuracion_baja.get("radio_salto_chispas")),
			10.0
		)
		and is_equal_approx(
			float(viento_calmo.get("velocidad_base")),
			8.0 / 3.6
		)
		and is_equal_approx(
			float(configuracion_baja.get("combustible_bosque"))
			/ float(
				configuracion_baja.get("perfil_bosque_seco").get("tasa_consumo")
			),
			420.0
		)
	)

	opciones.call("prepare_launch", "baja", "intenso")
	var configuracion_baja_intensa: Resource = opciones.call(
		"apply_to_configuration",
		CONFIGURACION_AGUARAGUE
	)
	if not is_instance_valid(configuracion_baja_intensa):
		push_error("Dificultad baja y viento intenso no se pueden combinar.")
		opciones.queue_free()
		call_deferred("quit", 1)
		return
	var viento_baja_intensa: Resource = configuracion_baja_intensa.get(
		"configuracion_viento"
	)
	var perfil_baja_intensa: Resource = configuracion_baja_intensa.get(
		"perfil_bosque_seco"
	)
	if (
		not is_instance_valid(viento_baja_intensa)
		or not is_instance_valid(perfil_baja_intensa)
	):
		push_error("La combinación baja/intenso perdió uno de sus perfiles.")
		opciones.queue_free()
		call_deferred("quit", 1)
		return
	correcto = (
		correcto
		and int(configuracion_baja_intensa.get("cantidad_celdas_foco_inicial")) == 3
		and is_equal_approx(
			float(configuracion_baja_intensa.get("velocidad_propagacion")),
			velocidad_original * 0.9
		)
		and is_equal_approx(
			float(configuracion_baja_intensa.get("radio_salto_chispas")),
			24.0
		)
		and is_equal_approx(
			float(configuracion_baja_intensa.get("factor_deriva_dron")),
			0.08
		)
		and is_equal_approx(
			float(configuracion_baja_intensa.get("intervalo_chispas_min")),
			9.0
		)
		and is_equal_approx(
			float(viento_baja_intensa.get("velocidad_base")),
			55.0 / 3.6
		)
		and is_equal_approx(
			float(perfil_baja_intensa.get("tasa_consumo")),
			consumo_original * 0.75
		)
	)

	opciones.call("prepare_launch", "alta", "calmo")
	var configuracion_alta_calma: Resource = opciones.call(
		"apply_to_configuration",
		CONFIGURACION_AGUARAGUE
	)
	if not is_instance_valid(configuracion_alta_calma):
		push_error("Dificultad alta y viento calmo no se pueden combinar.")
		opciones.queue_free()
		call_deferred("quit", 1)
		return
	var viento_alta_calma: Resource = configuracion_alta_calma.get(
		"configuracion_viento"
	)
	if not is_instance_valid(viento_alta_calma):
		push_error("La combinación alta/calmo perdió el perfil de viento.")
		opciones.queue_free()
		call_deferred("quit", 1)
		return
	correcto = (
		correcto
		and int(configuracion_alta_calma.get("cantidad_celdas_foco_inicial")) == 7
		and is_equal_approx(
			float(configuracion_alta_calma.get("velocidad_propagacion")),
			minf(velocidad_original * 1.25, 3.0)
		)
		and is_equal_approx(
			float(configuracion_alta_calma.get("radio_salto_chispas")),
			10.0
		)
		and is_equal_approx(
			float(configuracion_alta_calma.get("factor_deriva_dron")),
			0.0
		)
		and is_equal_approx(
			float(configuracion_alta_calma.get("intervalo_chispas_min")),
			5.0
		)
		and is_equal_approx(
			float(viento_alta_calma.get("velocidad_base")),
			8.0 / 3.6
		)
	)
	opciones.call("reapply_last_launch")
	var configuracion_reintentada: Resource = opciones.call(
		"apply_to_configuration",
		CONFIGURACION_AGUARAGUE
	)
	if not is_instance_valid(configuracion_reintentada):
		push_error("MissionLaunchOptions no recuperó la configuración al reintentar.")
		opciones.queue_free()
		call_deferred("quit", 1)
		return
	var viento_reintentado: Resource = configuracion_reintentada.get(
		"configuracion_viento"
	)
	if not is_instance_valid(viento_reintentado):
		push_error("MissionLaunchOptions no recuperó el viento al reintentar.")
		opciones.queue_free()
		call_deferred("quit", 1)
		return
	correcto = (
		correcto
		and is_instance_valid(configuracion_reintentada)
		and is_equal_approx(
			float(viento_reintentado.get("velocidad_base")),
			8.0 / 3.6
		)
		and int(configuracion_reintentada.get("cantidad_celdas_foco_inicial")) == 7
		and is_equal_approx(
			float(configuracion_reintentada.get("agua_por_celda_extincion")),
			60.0
		)
		and is_equal_approx(
			float(configuracion_reintentada.get("combustible_bosque"))
			/ float(
				configuracion_reintentada.get("perfil_bosque_seco").get("tasa_consumo")
			),
			180.0
		)
		and is_equal_approx(
			float(CONFIGURACION_AGUARAGUE.get("velocidad_propagacion")),
			velocidad_original
		)
		and is_equal_approx(
			float(CONFIGURACION_AGUARAGUE.get("combustible_bosque")),
			combustible_original
		)
		and is_equal_approx(
			float(viento_original.get("velocidad_base")),
			velocidad_viento_original
		)
		and is_equal_approx(
			float(perfil_original.get("calor_umbral")),
			calor_original
		)
		and opciones.call("apply_to_configuration", CONFIGURACION_AGUARAGUE)
		== CONFIGURACION_AGUARAGUE
	)
	opciones.call("prepare_launch", "estándar", "real_yacuiba")
	var configuracion_clima_real: Resource = opciones.call(
		"apply_to_configuration",
		CONFIGURACION_AGUARAGUE
	)
	if not is_instance_valid(configuracion_clima_real):
		push_error("MissionLaunchOptions no preparó el perfil de clima real.")
		opciones.queue_free()
		call_deferred("quit", 1)
		return
	var viento_clima_real: Resource = configuracion_clima_real.get("configuracion_viento")
	if not is_instance_valid(viento_clima_real):
		push_error("MissionLaunchOptions no preparó el viento de clima real.")
		opciones.queue_free()
		call_deferred("quit", 1)
		return
	var direccion_viento_real: Variant = viento_clima_real.get("direccion")
	correcto = (
		correcto
		and bool(opciones.call("usa_clima_real"))
		and int(viento_clima_real.get("modo")) == 0
		and direccion_viento_real is Vector2
		and is_equal_approx(direccion_viento_real.x, -0.7071068)
		and is_equal_approx(direccion_viento_real.y, -0.7071068)
		and is_equal_approx(
			float(viento_clima_real.get("velocidad_base")),
			18.0 / 3.6
		)
		and is_equal_approx(
			float(viento_clima_real.get("amplitud_velocidad")),
			0.0
		)
		and int(configuracion_clima_real.get("cantidad_celdas_foco_inicial")) == 5
	)
	var propagacion_baja: int = _medir_propagacion(configuracion_baja)
	var propagacion_normal: int = _medir_propagacion(configuracion_estandar)
	var propagacion_alta: int = _medir_propagacion(configuracion_alta_calma)
	correcto = (
		correcto
		and propagacion_baja < propagacion_normal
		and propagacion_normal < propagacion_alta
	)
	if correcto:
		print(
			"MissionLaunchOptions: 7/5/3-minute fuel and timer presets; spread "
			+ "%d < %d < %d ignitions." % [
				propagacion_baja,
				propagacion_normal,
				propagacion_alta,
			]
		)
	else:
		push_error("MissionLaunchOptions: preset application or resource isolation failed.")
	opciones.queue_free()
	call_deferred("quit", 0 if correcto else 1)


func _medir_propagacion(configuracion: Resource) -> int:
	var grilla: RefCounted = SCRIPT_FIRE_GRID.new(
		Vector2.ZERO,
		Vector2i(31, 31),
		20261130
	)
	grilla.call("configurar_terreno_sin_combustible")
	var tipos: PackedByteArray = grilla.get("tipo_combustible")
	tipos.fill(0)
	grilla.set("tipo_combustible", tipos)
	var combustible: PackedFloat32Array = grilla.get("combustible")
	combustible.fill(float(configuracion.get("combustible_bosque")))
	grilla.set("combustible", combustible)
	grilla.call(
		"configurar_perfil_combustible",
		0,
		configuracion.get("perfil_bosque_seco")
	)
	grilla.set("velocidad_propagacion", configuracion.get("velocidad_propagacion"))
	grilla.set(
		"duracion_etapa_calentamiento",
		configuracion.get("duracion_etapa_calentamiento")
	)
	grilla.call("reconstruir_contadores")
	grilla.call("encender", Vector2i(15, 15))
	for _tick in range(120):
		grilla.call("paso", 0.3, Vector2.ZERO)
	var cantidad_ignitada: int = int(grilla.call("contar_celdas_que_ardieron"))
	grilla = null
	return cantidad_ignitada
