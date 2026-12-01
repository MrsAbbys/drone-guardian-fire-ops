extends Control

const RUTA_CARATULA_JPG: String = "res://assets/ui/portada/portada_principal.jpg"
const RUTA_CARATULA_PNG: String = "res://assets/ui/portada/portada_principal.png"
const RUTA_MENU_PRINCIPAL: String = "res://scenes/menus/main_menu.tscn"
const RUTA_SONIDO_CONFIRMACION: String = "res://assets/audio/ui_click.wav"
const TEMA_MENU: Theme = preload("res://assets/ui/menu_theme.tres")
const IMAGEN_RESPALDO: Texture2D = preload("res://assets/ui/menu_background.png")
const DURACION_FUNDIDO_ENTRADA: float = 0.8
const DURACION_TRANSICION: float = 0.65
const ESCALA_RESPIRACION: float = 1.045
const ESCALA_TRANSICION: float = 1.12

var _fondo_sin_imagen: ColorRect
var _imagen_portada: TextureRect
var _particulas_brasas: GPUParticles2D
var _particulas_gotas: GPUParticles2D
var _particulas_vapor: GPUParticles2D
var _material_brasas: ParticleProcessMaterial
var _material_gotas: ParticleProcessMaterial
var _material_vapor: ParticleProcessMaterial
var _textura_particula: Texture2D
var _degradado_inferior: TextureRect
var _aviso: Label
var _destello: ColorRect
var _cortina_negra: ColorRect
var _tween_respiracion: Tween
var _tween_pulso: Tween
var _iniciando: bool = false


func _ready() -> void:
	theme = TEMA_MENU
	if DisplayServer.get_name() == "headless":
		_iniciando = true
		call_deferred("_cambiar_al_menu")
		return
	_crear_elementos()
	get_viewport().size_changed.connect(_actualizar_disposicion)
	_actualizar_disposicion()
	call_deferred("_iniciar_entrada")


func _input(event: InputEvent) -> void:
	if _iniciando:
		return
	var iniciar: bool = false
	if event is InputEventKey:
		var tecla: InputEventKey = event as InputEventKey
		iniciar = tecla.pressed and not tecla.echo
	elif event is InputEventMouseButton:
		var boton: InputEventMouseButton = event as InputEventMouseButton
		iniciar = (
			boton.pressed
			and (
				boton.button_index == MOUSE_BUTTON_LEFT
				or boton.button_index == MOUSE_BUTTON_RIGHT
				or boton.button_index == MOUSE_BUTTON_MIDDLE
				or boton.button_index == MOUSE_BUTTON_XBUTTON1
				or boton.button_index == MOUSE_BUTTON_XBUTTON2
			)
		)
	if iniciar:
		get_viewport().set_input_as_handled()
		_iniciar_operaciones()


func _crear_elementos() -> void:
	_fondo_sin_imagen = ColorRect.new()
	_fondo_sin_imagen.name = "FondoAzulOscuro"
	_fondo_sin_imagen.color = Color("#0b1220")
	_fondo_sin_imagen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fondo_sin_imagen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fondo_sin_imagen.z_index = -10
	add_child(_fondo_sin_imagen)

	_imagen_portada = TextureRect.new()
	_imagen_portada.name = "IlustracionPortada"
	_imagen_portada.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_imagen_portada.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_imagen_portada.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_imagen_portada.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_imagen_portada.texture = _cargar_imagen_portada()
	_imagen_portada.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_imagen_portada)

	_textura_particula = _crear_textura_particula()
	_crear_particulas()
	_crear_degradado_inferior()
	_crear_aviso()
	_crear_cortinas()


func _cargar_imagen_portada() -> Texture2D:
	var rutas: Array[String] = [RUTA_CARATULA_JPG, RUTA_CARATULA_PNG]
	for ruta: String in rutas:
		if not ResourceLoader.exists(ruta):
			continue
		var textura: Texture2D = load(ruta) as Texture2D
		if is_instance_valid(textura):
			return textura
		push_error("No se pudo cargar la imagen de portada: %s." % ruta)
	push_warning(
		"No se encontró portada_principal.jpg ni portada_principal.png; "
		+ "se usará menu_background.png."
	)
	return IMAGEN_RESPALDO


func _crear_particulas() -> void:
	_particulas_brasas = _crear_sistema_particulas(
		"Brasas",
		24,
		3.4,
		8.0,
		20.0,
		Vector2(0.0, -1.0),
		24.0,
		Vector2(0.0, -6.0),
		0.8,
		1.7,
		Color("#ff762e")
	)
	_material_brasas = _particulas_brasas.process_material as ParticleProcessMaterial

	_particulas_gotas = _crear_sistema_particulas(
		"GotasCian",
		16,
		1.5,
		10.0,
		22.0,
		Vector2(0.0, -1.0),
		48.0,
		Vector2(0.0, -8.0),
		0.65,
		1.35,
		Color("#63f2ff")
	)
	_material_gotas = _particulas_gotas.process_material as ParticleProcessMaterial

	_particulas_vapor = _crear_sistema_particulas(
		"VaporBlanco",
		10,
		2.0,
		2.0,
		7.0,
		Vector2(0.0, -1.0),
		70.0,
		Vector2(0.0, -5.0),
		1.2,
		2.4,
		Color(0.88, 0.96, 1.0, 0.48)
	)
	_material_vapor = _particulas_vapor.process_material as ParticleProcessMaterial


func _crear_sistema_particulas(
	nombre: String,
	cantidad: int,
	duracion: float,
	velocidad_minima: float,
	velocidad_maxima: float,
	direccion: Vector2,
	difusion: float,
	gravedad: Vector2,
	escala_minima: float,
	escala_maxima: float,
	color: Color
) -> GPUParticles2D:
	var material: ParticleProcessMaterial = ParticleProcessMaterial.new()
	material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	material.direction = Vector3(direccion.x, direccion.y, 0.0)
	material.spread = difusion
	material.initial_velocity_min = velocidad_minima
	material.initial_velocity_max = velocidad_maxima
	material.gravity = Vector3(gravedad.x, gravedad.y, 0.0)
	material.scale_min = escala_minima
	material.scale_max = escala_maxima
	material.color = color

	var particulas: GPUParticles2D = GPUParticles2D.new()
	particulas.name = nombre
	particulas.amount = cantidad
	particulas.lifetime = duracion
	particulas.preprocess = 1.0
	particulas.emitting = true
	particulas.process_material = material
	particulas.texture = _textura_particula
	particulas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	particulas.z_index = 2
	add_child(particulas)
	return particulas


func _crear_textura_particula() -> Texture2D:
	var imagen: Image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	imagen.fill(Color.WHITE)
	return ImageTexture.create_from_image(imagen)


func _crear_degradado_inferior() -> void:
	var gradiente: Gradient = Gradient.new()
	gradiente.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	gradiente.colors = PackedColorArray([
		Color(0.02, 0.04, 0.07, 0.0),
		Color(0.02, 0.04, 0.07, 0.52),
		Color(0.01, 0.025, 0.045, 0.94),
	])
	var textura_gradiente: GradientTexture2D = GradientTexture2D.new()
	textura_gradiente.gradient = gradiente
	textura_gradiente.width = 4
	textura_gradiente.height = 256
	textura_gradiente.fill_from = Vector2(0.0, 0.0)
	textura_gradiente.fill_to = Vector2(0.0, 1.0)

	_degradado_inferior = TextureRect.new()
	_degradado_inferior.name = "DegradadoOscuroInferior"
	_degradado_inferior.texture = textura_gradiente
	_degradado_inferior.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_degradado_inferior.stretch_mode = TextureRect.STRETCH_SCALE
	_degradado_inferior.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_degradado_inferior.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_degradado_inferior.z_index = 4
	add_child(_degradado_inferior)


func _crear_aviso() -> void:
	_aviso = Label.new()
	_aviso.name = "AvisoParaIniciar"
	_aviso.text = tr("SPLASH_PRESS_START")
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_aviso.add_theme_font_size_override("font_size", 25)
	_aviso.add_theme_color_override("font_color", Color("#ffffff"))
	_aviso.add_theme_color_override("font_outline_color", Color("#0b1220"))
	_aviso.add_theme_constant_override("outline_size", 3)
	_aviso.modulate.a = 0.35
	_aviso.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aviso.z_index = 5
	add_child(_aviso)


func _crear_cortinas() -> void:
	_destello = ColorRect.new()
	_destello.name = "DestelloConfirmacion"
	_destello.color = Color("#bdfaff")
	_destello.modulate.a = 0.0
	_destello.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_destello.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_destello.z_index = 50
	add_child(_destello)

	_cortina_negra = ColorRect.new()
	_cortina_negra.name = "CortinaNegra"
	_cortina_negra.color = Color.BLACK
	_cortina_negra.modulate.a = 1.0
	_cortina_negra.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cortina_negra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cortina_negra.z_index = 40
	add_child(_cortina_negra)


func _actualizar_disposicion() -> void:
	var tamano: Vector2 = get_viewport_rect().size
	if tamano.x <= 0.0 or tamano.y <= 0.0:
		return
	_imagen_portada.pivot_offset = _imagen_portada.size / 2.0
	_degradado_inferior.position = Vector2(0.0, tamano.y * 0.70)
	_degradado_inferior.size = Vector2(tamano.x, tamano.y * 0.30)
	_aviso.position = Vector2(tamano.x * 0.04, tamano.y * 0.81)
	_aviso.size = Vector2(tamano.x * 0.92, tamano.y * 0.10)

	_particulas_brasas.position = Vector2(tamano.x * 0.18, tamano.y * 0.84)
	_material_brasas.emission_box_extents = Vector3(
		tamano.x * 0.17,
		tamano.y * 0.08,
		0.0
	)
	_particulas_gotas.position = Vector2(tamano.x * 0.58, tamano.y * 0.82)
	_material_gotas.emission_box_extents = Vector3(
		tamano.x * 0.055,
		tamano.y * 0.018,
		0.0
	)
	_particulas_vapor.position = _particulas_gotas.position
	_material_vapor.emission_box_extents = Vector3(
		tamano.x * 0.05,
		tamano.y * 0.025,
		0.0
	)
	var limites_visibles: Rect2 = Rect2(
		Vector2(-tamano.x, -tamano.y),
		tamano * 3.0
	)
	_particulas_brasas.visibility_rect = limites_visibles
	_particulas_gotas.visibility_rect = limites_visibles
	_particulas_vapor.visibility_rect = limites_visibles


func _iniciar_entrada() -> void:
	await get_tree().process_frame
	_actualizar_disposicion()

	_tween_respiracion = create_tween().set_loops()
	_tween_respiracion.tween_property(
		_imagen_portada,
		"scale",
		Vector2.ONE * ESCALA_RESPIRACION,
		4.0
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween_respiracion.tween_property(
		_imagen_portada,
		"scale",
		Vector2.ONE,
		4.0
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	_tween_pulso = create_tween().set_loops()
	_tween_pulso.tween_property(_aviso, "modulate:a", 1.0, 1.0)
	_tween_pulso.tween_property(_aviso, "modulate:a", 0.35, 1.0)

	var tween_entrada: Tween = create_tween()
	tween_entrada.tween_property(
		_cortina_negra,
		"modulate:a",
		0.0,
		DURACION_FUNDIDO_ENTRADA
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _iniciar_operaciones() -> void:
	if _iniciando:
		return
	_iniciando = true
	_aviso.text = tr("SPLASH_STARTING")
	_aviso.modulate.a = 1.0
	if is_instance_valid(_tween_pulso):
		_tween_pulso.kill()
	if is_instance_valid(_tween_respiracion):
		_tween_respiracion.kill()
	_imagen_portada.scale = Vector2.ONE
	if ResourceLoader.exists(RUTA_SONIDO_CONFIRMACION):
		AudioManager._reproducir_clic()

	var tween_destello: Tween = create_tween()
	tween_destello.tween_property(_destello, "modulate:a", 0.35, 0.08)
	tween_destello.tween_property(_destello, "modulate:a", 0.0, 0.32)

	var tween_inicio: Tween = create_tween().set_parallel(true)
	tween_inicio.tween_property(
		_imagen_portada,
		"scale",
		Vector2.ONE * ESCALA_TRANSICION,
		DURACION_TRANSICION
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween_inicio.tween_property(
		_cortina_negra,
		"modulate:a",
		1.0,
		DURACION_TRANSICION
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tween_inicio.finished

	var error_cambio: Error = get_tree().change_scene_to_file(RUTA_MENU_PRINCIPAL)
	if error_cambio != OK:
		push_error(
			"No se pudo abrir el menú principal (error %d)." % error_cambio
		)
		_cortina_negra.modulate.a = 0.0
		_iniciando = false


func _cambiar_al_menu() -> void:
	var error_cambio: Error = get_tree().change_scene_to_file(RUTA_MENU_PRINCIPAL)
	if error_cambio != OK:
		push_error(
			"No se pudo abrir el menú principal desde el servidor (error %d)."
			% error_cambio
		)
