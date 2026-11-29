extends Node

const ESCENA_AGUARAGUE: PackedScene = preload("res://scenes/levels/escena_aguarague.tscn")
const ESCENAS_ADICIONALES: Array[PackedScene] = [
	preload("res://scenes/levels/escena_campo_pajoso.tscn"),
	preload("res://scenes/levels/escena_interfase_urbana.tscn"),
]
const SCRIPT_ARBOL_EN_LLAMAS: Script = preload("res://scripts/world/burning_tree.gd")

func _ready() -> void:
	call_deferred("_probar_integracion")

func _probar_integracion() -> void:
	get_tree().root.get_node("MissionLaunchOptions").call(
		"prepare_launch",
		"estándar",
		"pronóstico"
	)
	var escena := ESCENA_AGUARAGUE.instantiate()
	get_tree().root.add_child(escena)
	await get_tree().process_frame
	var dron := escena.find_child("DronePlayer", true, false) as Node3D
	if not is_instance_valid(dron):
		push_error("La escena Aguaragüe no contiene DronePlayer.")
		get_tree().quit(1)
		return
	dron.global_position = Vector3(500.0, 100.0, 500.0)
	for _marco in range(40):
		await get_tree().process_frame

	var vista := escena.find_child("FireGridView", true, false)
	var visuales_por_celda: Dictionary = vista.get("_visuales_por_celda")
	var arboles_por_celda: Dictionary = vista.get("_arboles_por_celda")
	var minimapa := escena.find_child("MinimapaFireGrid", true, false)
	var visuales := get_tree().get_nodes_in_group("fuego")
	var combustible: PackedFloat32Array = FireGridServer.get("_combustible_temporal")
	var arboles_calentando: int = 0
	var arboles_con_llamas_visibles: int = 0
	var arboles_intensos: int = 0
	var celdas_con_combustible_sin_arbol: int = 0
	var celdas_en_llamas_sin_arbol: int = 0
	var estados_actuales: PackedByteArray = FireGridServer.obtener_estado_celdas()
	for indice in range(combustible.size()):
		if combustible[indice] > 0.0 and not arboles_por_celda.has(indice):
			celdas_con_combustible_sin_arbol += 1
		if (
			indice < estados_actuales.size()
			and estados_actuales[indice] == 1
			and not arboles_por_celda.has(indice)
		):
			celdas_en_llamas_sin_arbol += 1
	var fuego_visible_en_mapa: bool = false
	if is_instance_valid(minimapa):
		minimapa.call("_actualizar_capa_marcadores")
		var imagen_marcadores: Variant = minimapa.get("_imagen_marcadores")
		if imagen_marcadores is Image:
			var tamano_mapa: Vector2i = FireGridServer.obtener_tamano_celdas()
			for indice in FireGridServer.obtener_celdas_ardiendo():
				var x: int = indice % tamano_mapa.x
				var y: int = floori(float(indice) / float(tamano_mapa.x))
				var pixel: Color = imagen_marcadores.get_pixel(x, y)
				if pixel.r > 0.9 and pixel.g < 0.2 and pixel.b < 0.2:
					fuego_visible_en_mapa = true
					break
	for arbol in get_tree().get_nodes_in_group("arbol_simulado"):
		if is_instance_valid(arbol):
			var fase_fuego: int = int(arbol.get("_fase_fuego"))
			if fase_fuego >= 1 and fase_fuego <= 2:
				arboles_calentando += 1
			var llamas: Variant = arbol.get("_llamas")
			if is_instance_valid(llamas) and llamas is GPUParticles3D and llamas.emitting:
				arboles_con_llamas_visibles += 1
			if fase_fuego == 2:
				arboles_intensos += 1
	var estados_iniciales := FireGridServer.obtener_estado_celdas()
	var estados_no_iniciales: int = 0
	for estado in estados_iniciales:
		if estado != 0 and estado != 1:
			estados_no_iniciales += 1
	var correcto: bool = (
		FireGridServer.activa
		and FireGridServer.obtener_cantidad_ardiendo() == 5
		and float(FireGridServer.get("_retardo_propagacion_restante")) == 0.0
		and estados_no_iniciales == 0
		and arboles_calentando >= 5
		and arboles_con_llamas_visibles >= 5
		and arboles_intensos == 0
		and fuego_visible_en_mapa
		and celdas_con_combustible_sin_arbol == 0
		and celdas_en_llamas_sin_arbol == 0
		and is_equal_approx(float(dron.get("agua_actual")), 0.0)
		and visuales_por_celda.size() == 5
		and visuales.size() <= FirePool.TAMANO_MAX
	)
	var temporizador_grilla := FireGridServer.get_node("TemporizadorFireGrid") as Timer
	while float(FireGridServer.get("_retardo_propagacion_restante")) > 0.0:
		await temporizador_grilla.timeout
	correcto = correcto and FireGridServer.obtener_cantidad_ardiendo() == 5
	FireGridServer.set("_ultima_medicion_frente_ms", Time.get_ticks_msec() - 10000)
	FireGridServer.debug_velocidad_frente()
	var camara := get_viewport().get_camera_3d()
	vista.call("_reconciliar_visuales")
	correcto = correcto and visuales_por_celda.size() >= 5
	camara.global_position = Vector3(55.0, 20.0, -90.0)
	vista.call("_reconciliar_visuales")
	correcto = correcto and visuales_por_celda.size() >= 5
	for _etapa in range(120):
		await temporizador_grilla.timeout
	var arboles_intensos_despues_calentamiento: int = 0
	for arbol in get_tree().get_nodes_in_group("arbol_simulado"):
		if is_instance_valid(arbol) and int(arbol.get("_fase_fuego")) == 2:
			arboles_intensos_despues_calentamiento += 1
	correcto = correcto and arboles_intensos_despues_calentamiento >= 5
	correcto = correcto and FireGridServer.obtener_cantidad_ardiendo() > 5
	if correcto:
		var visual := visuales_por_celda.values()[0] as Node3D
		var identificador := visual.get_instance_id()
		FirePool.liberar(visual)
		FirePool.liberar(visual)
		var reutilizado := FirePool.adquirir(Vector3.ZERO, Vector3.ZERO, false)
		correcto = is_instance_valid(reutilizado) and reutilizado.get_instance_id() == identificador
		if is_instance_valid(reutilizado):
			FirePool.liberar(reutilizado)
	var arbol_seco_correcto: bool = await _comprobar_arbol_seco_por_agua()
	correcto = correcto and arbol_seco_correcto
	escena.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	var opciones_lanzamiento: Node = get_tree().root.get_node_or_null("MissionLaunchOptions")
	if (
		not is_instance_valid(opciones_lanzamiento)
		or not opciones_lanzamiento.has_method("prepare_launch")
	):
		push_error("La prueba no encuentra MissionLaunchOptions.")
		get_tree().quit(1)
		return
	var dificultades_adicionales: Array[String] = ["baja", "alta"]
	var vientos_adicionales: Array[String] = ["calmo", "intenso"]
	var focos_esperados: Array[int] = [3, 7]
	for indice_escenario: int in range(ESCENAS_ADICIONALES.size()):
		opciones_lanzamiento.call(
			"prepare_launch",
			dificultades_adicionales[indice_escenario],
			vientos_adicionales[indice_escenario]
		)
		var escena_adicional: PackedScene = ESCENAS_ADICIONALES[indice_escenario]
		var escenario: Node = escena_adicional.instantiate()
		get_tree().root.add_child(escenario)
		await get_tree().process_frame
		var tiene_focos: bool = (
			FireGridServer.activa
			and (
				FireGridServer.obtener_cantidad_ardiendo()
				== focos_esperados[indice_escenario]
			)
		)
		correcto = correcto and tiene_focos
		escenario.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	FireGridServer.call("_comprobar_derrota")
	correcto = correcto and not bool(FireGridServer.get("_mision_fallida"))
	print("Integración FireGrid/escenarios: %s (%d visuales)" % ["OK" if correcto else "FALLO", visuales.size()])
	get_tree().quit(0 if correcto else 1)

func _comprobar_arbol_seco_por_agua() -> bool:
	var arbol: Node3D = Node3D.new()
	arbol.set_script(SCRIPT_ARBOL_EN_LLAMAS)
	get_tree().root.add_child(arbol)
	await get_tree().process_frame
	arbol.call("actualizar_estado_fuego", 1)
	var copa_variant: Variant = arbol.get_node_or_null("CopaViva")
	if not is_instance_valid(copa_variant) or not copa_variant is Node3D:
		arbol.queue_free()
		await get_tree().process_frame
		return false
	var copa: Node3D = copa_variant as Node3D
	arbol.call("actualizar_estado_fuego", 3)
	var hojas_visibles: int = 0
	for hoja: Node in copa.get_children():
		if hoja is MeshInstance3D and hoja.visible:
			hojas_visibles += 1
	var resultado_correcto: bool = (
		hojas_visibles < copa.get_child_count()
		and copa.scale.x < 1.0
	)
	arbol.queue_free()
	await get_tree().process_frame
	return resultado_correcto
