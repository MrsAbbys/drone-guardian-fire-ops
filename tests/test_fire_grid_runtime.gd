extends Node

class FireGridStub:
	extends RefCounted

	func contar_celdas_ardiendo() -> int:
		return 0

	func contar_celdas_que_ardieron() -> int:
		return 2


const ESCENA_AGUARAGUE: PackedScene = preload("res://scenes/levels/escena_aguarague.tscn")
const ESCENAS_ADICIONALES: Array[PackedScene] = [
	preload("res://scenes/levels/escena_campo_pajoso.tscn"),
	preload("res://scenes/levels/escena_interfase_urbana.tscn"),
]
const SCRIPT_ARBOL_EN_LLAMAS: Script = preload("res://scripts/world/burning_tree.gd")
const SCRIPT_FIRE_MANAGER: Script = preload("res://scripts/world/fire_manager.gd")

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
	var pruebas_visuales_disponibles: bool = is_instance_valid(vista)
	var visuales_por_celda: Dictionary = {}
	var arboles_por_celda: Dictionary = {}
	if pruebas_visuales_disponibles:
		visuales_por_celda = vista.get("_visuales_por_celda")
		arboles_por_celda = vista.get("_arboles_por_celda")
	var minimapa := escena.find_child("MinimapaFireGrid", true, false)
	var visuales := get_tree().get_nodes_in_group("fuego")
	var arboles_calentando: int = 0
	var arboles_con_llamas_visibles: int = 0
	var arboles_intensos: int = 0
	var celdas_en_llamas_sin_arbol: int = 0
	var estados_actuales: PackedByteArray = FireGridServer.obtener_estado_celdas()
	if pruebas_visuales_disponibles:
		for indice in range(estados_actuales.size()):
			if (
				estados_actuales[indice] == 1
				and not arboles_por_celda.has(indice)
			):
				celdas_en_llamas_sin_arbol += 1
	var fuego_visible_en_mapa: bool = false
	if pruebas_visuales_disponibles and is_instance_valid(minimapa):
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
	if pruebas_visuales_disponibles:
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
	var correcto_modelo: bool = (
		FireGridServer.activa
		and FireGridServer.obtener_cantidad_ardiendo() == 5
		and float(FireGridServer.get("_retardo_propagacion_restante")) == 0.0
		and estados_no_iniciales == 0
		and is_equal_approx(float(dron.get("agua_actual")), 0.0)
	)
	var correcto_visual: bool = (
		not pruebas_visuales_disponibles
		or (
			arboles_calentando >= 5
			and arboles_con_llamas_visibles >= 5
			and arboles_intensos == 0
			and fuego_visible_en_mapa
			and celdas_en_llamas_sin_arbol == 0
			and visuales_por_celda.size() == 5
			and visuales.size() <= FirePool.TAMANO_MAX
		)
	)
	var correcto: bool = correcto_modelo and correcto_visual
	var temporizador_grilla := FireGridServer.get_node("TemporizadorFireGrid") as Timer
	while float(FireGridServer.get("_retardo_propagacion_restante")) > 0.0:
		await temporizador_grilla.timeout
	correcto = correcto and FireGridServer.obtener_cantidad_ardiendo() == 5
	FireGridServer.set("_ultima_medicion_frente_ms", Time.get_ticks_msec() - 10000)
	FireGridServer.debug_velocidad_frente()
	if pruebas_visuales_disponibles:
		var camara := get_viewport().get_camera_3d()
		if not is_instance_valid(camara):
			correcto = false
		else:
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
	if pruebas_visuales_disponibles:
		correcto = correcto and arboles_intensos_despues_calentamiento >= 5
	var igniciones_aguara: int = FireGridServer.obtener_total_ignitado()
	print(
		"EscenaAguarague: focos_iniciales=%d igniciones=%d"
		% [FireGridServer.obtener_cantidad_focos_iniciales(), igniciones_aguara]
	)
	correcto = (
		correcto
		and igniciones_aguara >= 5
		and FireGridServer.obtener_cantidad_ardiendo() >= 5
	)
	if correcto and pruebas_visuales_disponibles:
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
		print(
			"%s: focos_iniciales=%d"
			% [
				escenario.name,
				FireGridServer.obtener_cantidad_focos_iniciales(),
			]
		)
		correcto = correcto and tiene_focos
		escenario.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	FireGridServer.call("_comprobar_derrota")
	correcto = correcto and not bool(FireGridServer.get("_mision_fallida"))
	var mission_results: Node = get_tree().root.get_node("MissionResults")
	mission_results.set("_mision_activa", true)
	mission_results.set("_resultado_publicado", false)
	mission_results.call("_al_agotar_tiempo")
	correcto = correcto and (
		str(mission_results.get("resultado_actual").get("motivo", ""))
		== "tiempo_agotado"
		and not FireGridServer.activa
	)
	var fire_manager_test: Node = SCRIPT_FIRE_MANAGER.new()
	get_tree().root.add_child(fire_manager_test)
	await get_tree().process_frame
	fire_manager_test.set("_cantidad_focos_iniciales", 2)
	fire_manager_test.set("_focos_extinguidos_por_agua", {100: true})
	FireGridServer.grilla = FireGridStub.new()
	FireGridServer.activa = true
	FireGridServer._indices_arboles_foco = {100: true, 101: true}
	FireGridServer._objetivos_finalizados = true
	var finales_observados: Array[String] = []
	fire_manager_test.incendio_agotado.connect(
		_registrar_fin_mision.bind(finales_observados, "combustible_agotado")
	)
	fire_manager_test.incendio_controlado.connect(
		_registrar_fin_mision.bind(finales_observados, "incendio_controlado")
	)
	fire_manager_test.call("_actualizar_conteos")
	correcto = correcto and finales_observados == ["combustible_agotado"]
	fire_manager_test.set(
		"_focos_extinguidos_por_agua",
		{100: true, 101: true}
	)
	fire_manager_test.set("_incendio_finalizado", false)
	fire_manager_test.call("_actualizar_conteos")
	correcto = correcto and finales_observados == [
		"combustible_agotado",
		"incendio_controlado",
	]
	fire_manager_test.queue_free()
	await get_tree().process_frame
	FireGridServer.detener()
	if not correcto:
		push_error("La clasificación de fin de incendio por agua/combustible falló.")
	var detalle_visuales: String = (
		"%d visuales" % visuales.size()
		if pruebas_visuales_disponibles
		else "pruebas visuales omitidas en modo headless"
	)
	print("Integración FireGrid/escenarios: %s (%s)" % ["OK" if correcto else "FALLO", detalle_visuales])
	get_tree().quit(0 if correcto else 1)


func _registrar_fin_mision(
	finales_observados: Array[String],
	motivo: String
) -> void:
	finales_observados.append(motivo)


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
