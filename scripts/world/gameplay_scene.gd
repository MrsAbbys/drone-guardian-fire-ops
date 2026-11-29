extends Node

const WEATHER_MANAGER_SCRIPT: Script = preload("res://scripts/world/yacuiba_weather_manager.gd")

func _enter_tree() -> void:
	if NetworkManager.es_servidor_headless():
		return
	_instanciar_escena_visual("res://scenes/ui/tactical_hud.tscn", "TacticalHUD")
	_instanciar_escena_visual("res://scenes/ui/perf_overlay.tscn", "PerfOverlay")

func _ready() -> void:
	var gestor_clima: Node = WEATHER_MANAGER_SCRIPT.new() as Node
	if not is_instance_valid(gestor_clima):
		push_error("No se pudo crear el gestor meteorológico de Yacuiba.")
		return
	gestor_clima.name = "YacuibaWeatherManager"
	add_child(gestor_clima)
	if not NetworkManager.multiplayer.has_multiplayer_peer():
		call_deferred("_aplicar_modelo_piloto")

func _aplicar_modelo_piloto() -> void:
	var datos_dron: Dictionary = ProgresoPiloto.obtener_dron_equipado()
	if datos_dron.is_empty():
		push_error("No se encontró el dron equipado en el catálogo.")
		return
	var dron_aplicado: bool = false
	var drones: Array[Node] = get_tree().get_nodes_in_group("jugador")
	for dron: Node in drones:
		if (
			not is_instance_valid(dron)
			or dron.is_queued_for_deletion()
			or not dron.has_method("aplicar_modelo_catalogo")
		):
			continue
		if bool(dron.call("aplicar_modelo_catalogo", datos_dron)):
			dron_aplicado = true
	if not dron_aplicado:
		push_error("No se encontró un dron de jugador para aplicar el modelo equipado.")

func _instanciar_escena_visual(ruta: String, nombre: String) -> void:
	var escena := load(ruta) as PackedScene
	if not is_instance_valid(escena):
		push_error("No se pudo cargar la escena visual: %s." % ruta)
		return
	var instancia := escena.instantiate()
	if not is_instance_valid(instancia):
		push_error("No se pudo instanciar la escena visual: %s." % ruta)
		return
	instancia.name = nombre
	add_child(instancia)
