extends CanvasLayer

@onready var datos_rendimiento: Label = $Panel/Contenido/DatosRendimiento

var tiempo_actualizacion: float = 0.0
const INTERVALO_ACTUALIZACION: float = 0.25

func _ready() -> void:
	visible = false
	set_process(false)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		visible = not visible
		set_process(visible)
		if visible:
			tiempo_actualizacion = 0.0
			_actualizar_datos()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not visible:
		return
	tiempo_actualizacion += delta
	if tiempo_actualizacion >= INTERVALO_ACTUALIZACION:
		tiempo_actualizacion = 0.0
		_actualizar_datos()

func _actualizar_datos() -> void:
	var fps := Engine.get_frames_per_second()
	var tiempo_frame_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var llamadas_dibujo := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var objetos_en_pantalla := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	var memoria_video_mb := float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / (1024.0 * 1024.0)
	var cantidad_nodos := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var particulas_visibles := 0
	for nodo in get_tree().get_nodes_in_group("particulas_fuego"):
		if nodo is GPUParticles3D and nodo.is_visible_in_tree() and nodo.emitting:
			particulas_visibles += 1
	var fuegos_activos := get_tree().get_nodes_in_group("fuego").size()
	datos_rendimiento.text = (
		"FPS: %d\n" % fps
		+ "Tiempo de frame: %.2f ms\n" % tiempo_frame_ms
		+ "Draw calls: %d\n" % llamadas_dibujo
		+ "Objetos en pantalla: %d\n" % objetos_en_pantalla
		+ "Memoria de video: %.1f MiB\n" % memoria_video_mb
		+ "Nodos: %d\n" % cantidad_nodos
		+ "Partículas de fuego visibles: %d\n" % particulas_visibles
		+ "Fuegos activos: %d" % fuegos_activos
	)
