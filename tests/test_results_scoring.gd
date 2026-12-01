extends Node

const SCRIPT_RESULTADOS: Script = preload("res://scripts/ui/resultados.gd")


func _ready() -> void:
	call_deferred("_probar_puntuacion")


func _probar_puntuacion() -> void:
	var resultados: Control = SCRIPT_RESULTADOS.new()
	var casos: Array[Dictionary] = [
		{
			"nombre": "misión fallida",
			"esperado": 0.0,
			"datos": _datos_mision(false, 20.0, 300.0, 100.0),
		},
		{
			"nombre": "bosque perdido por encima del 60 por ciento",
			"esperado": 0.0,
			"datos": _datos_mision(true, 60.1, 300.0, 100.0),
		},
		{
			"nombre": "pérdidas altas",
			"esperado": 1.0,
			"datos": _datos_mision(true, 40.0, 500.0, 100.0),
		},
		{
			"nombre": "tiempo cercano al límite",
			"esperado": 1.5,
			"datos": _datos_mision(true, 5.0, 661.0, 100.0),
		},
		{
			"nombre": "daño en el dron",
			"esperado": 1.5,
			"datos": _datos_mision(true, 5.0, 400.0, 99.0),
		},
		{
			"nombre": "pérdidas moderadas",
			"esperado": 2.0,
			"datos": _datos_mision(true, 20.0, 500.0, 100.0),
		},
		{
			"nombre": "buena operación",
			"esperado": 2.5,
			"datos": _datos_mision(true, 5.0, 450.0, 100.0),
		},
		{
			"nombre": "operación perfecta",
			"esperado": 3.0,
			"datos": _datos_mision(true, 5.0, 419.0, 100.0),
		},
	]
	var control_sin_aterrizaje := _datos_mision(true, 5.0, 450.0, 100.0)
	control_sin_aterrizaje["aterrizo_en_base"] = false
	control_sin_aterrizaje["motivo"] = "incendio_controlado"
	casos.append({
		"nombre": "incendio controlado sin aterrizaje",
		"esperado": 2.5,
		"datos": control_sin_aterrizaje,
	})
	var correcto: bool = true
	for caso: Dictionary in casos:
		var obtenido: float = float(
			resultados.call("_calcular_estrellas", caso["datos"])
		)
		if not is_equal_approx(obtenido, float(caso["esperado"])):
			push_error(
				"%s: se esperaba %.1f estrellas y se obtuvieron %.1f."
				% [str(caso["nombre"]), float(caso["esperado"]), obtenido]
			)
			correcto = false
	var puntos_mision: int = int(resultados.call(
		"_calcular_puntos_ganados",
		{"motivo": "", "focos_apagados": 6},
		2.5
	))
	if puntos_mision != 1225:
		push_error("La recompensa debía ser 1225 puntos y fue %d." % puntos_mision)
		correcto = false
	var puntos_por_tiempo_agotado: int = int(resultados.call(
		"_calcular_puntos_ganados",
		{"motivo": "tiempo_agotado", "focos_apagados": 6},
		3.0
	))
	if puntos_por_tiempo_agotado != 0:
		push_error(
			"Una misión agotada por tiempo debía otorgar 0 puntos y otorgó %d."
			% puntos_por_tiempo_agotado
		)
		correcto = false
	var puntos_por_combustible_agotado: int = int(resultados.call(
		"_calcular_puntos_ganados",
		{"motivo": "combustible_agotado", "focos_apagados": 6},
		3.0
	))
	if puntos_por_combustible_agotado != 0:
		push_error(
			"Una misión agotada por combustible debía otorgar 0 puntos y otorgó %d."
			% puntos_por_combustible_agotado
		)
		correcto = false
	resultados.free()
	get_tree().quit(0 if correcto else 1)


func _datos_mision(
	victoria: bool,
	bosque_perdido_pct: float,
	tiempo_segundos: float,
	integridad_dron_pct: float
) -> Dictionary:
	return {
		"victoria": victoria,
		"aterrizo_en_base": victoria,
		"porcentaje_bosque_perdido": bosque_perdido_pct,
		"tiempo_segundos": tiempo_segundos,
		"integridad_dron_pct": integridad_dron_pct,
		"focos_extinguidos_pct": 100.0,
	}
