extends CanvasLayer

const TAMANO_BASE: Vector2 = Vector2(1280.0, 720.0)
const RUTA_FONDO: String = "res://assets/ui/carga/fondo.png"
const RUTA_TITULO: String = "res://assets/ui/carga/titulo.png"
const RUTA_DRON: String = "res://assets/ui/carga/dron.png"
const RUTA_FUEGO: String = "res://assets/ui/carga/fuego.png"
const RUTAS_FUENTE: Array[String] = [
	"res://assets/fonts/BlackOpsOne-Regular.ttf",
	"res://assets/fonts/StardosStencil-Bold.ttf",
]
const COLOR_NARANJA: Color = Color("#ff5a1f")
const COLOR_CIAN: Color = Color("#22e5f0")
const RECT_BARRA: Rect2 = Rect2(140.0, 468.0, 1000.0, 44.0)
const BORDE_BARRA: float = 5.0
const POSICIONES_LLAMA: Array[float] = [
	0.08, 0.18, 0.28, 0.38, 0.48, 0.58, 0.68, 0.78, 0.88, 0.97,
]
const INTERVALO_FRAME_FUEGO: float = 0.11
const DURACION_APAGADO_LLAMA: float = 0.22

var _raiz_ui: Control
var _fondo: ColorRect
var _base: Control
var _textura_titulo: TextureRect
var _titulo_dron: Label
var _titulo_ops: Label
var _texto_mision: Label
var _porcentaje: Label
var _marco_barra: Polygon2D
var _relleno_barra: Polygon2D
var _dron: Node2D
var _formas_dron: Array[Polygon2D] = []
var _helices: Array[Node2D] = []
var _agua: GPUParticles2D
var _llamas: Array[Dictionary] = []
var _texturas_pendientes: Array[String] = []
var _textura_fondo: TextureRect
var _cargador: Node
var _fuente_titulo: Font
var _tiempo: float = 0.0
var _tiempo_frame_fuego: float = 0.0
var _frame_fuego: int = 0
var _posicion_y_dron: float = 0.0
var _progreso_actualizado: float = -1.0


func _ready() -> void:
	layer = 1
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_cargador = get_node_or_null("/root/CargadorEscenas")
	if not is_instance_valid(_cargador):
		push_error("La pantalla de carga requiere el autoload CargadorEscenas.")
		set_process(false)
		return
	_fuente_titulo = _cargar_fuente_titulo()
	_crear_lienzo()
	_crear_fondo()
	_crear_marcas_hud()
	_crear_titulos()
	_crear_barra()
	_crear_llamas()
	_crear_dron()
	_crear_agua()
	_cargar_recursos_opcionales()
	get_viewport().size_changed.connect(_actualizar_disposicion)
	_actualizar_disposicion()
	var nombre_mision: String = str(_cargador.get("nombre_mision_actual"))
	_texto_mision.text = tr("LOADING_MISSION") % [nombre_mision]
	_actualizar_progreso()


func _process(delta: float) -> void:
	_tiempo += delta
	_tiempo_frame_fuego += delta
	if _tiempo_frame_fuego >= INTERVALO_FRAME_FUEGO:
		_tiempo_frame_fuego = fmod(_tiempo_frame_fuego, INTERVALO_FRAME_FUEGO)
		_frame_fuego = (_frame_fuego + 1) % 4
	_actualizar_progreso()
	_actualizar_animaciones(delta)
	_actualizar_texturas_pendientes()


func _crear_lienzo() -> void:
	_raiz_ui = Control.new()
	_raiz_ui.name = "LienzoCarga"
	_raiz_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_raiz_ui.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_raiz_ui)

	_fondo = ColorRect.new()
	_fondo.name = "FondoAzulNoche"
	_fondo.color = Color("#0b1220")
	_fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fondo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raiz_ui.add_child(_fondo)

	_base = Control.new()
	_base.name = "Composicion1280x720"
	_base.size = TAMANO_BASE
	_base.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raiz_ui.add_child(_base)


func _crear_fondo() -> void:
	_textura_fondo = TextureRect.new()
	_textura_fondo.name = "CurvasDeNivel"
	_textura_fondo.size = TAMANO_BASE
	_textura_fondo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_textura_fondo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_textura_fondo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_textura_fondo.modulate = Color.WHITE
	_textura_fondo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_base.add_child(_textura_fondo)

	if ResourceLoader.exists(RUTA_FONDO):
		return

	for indice in range(6):
		var puntos: Array[Vector2] = []
		var radio_x: float = 210.0 + float(indice) * 62.0
		var radio_y: float = 150.0 + float(indice) * 35.0
		for paso in range(49):
			var angulo: float = TAU * float(paso) / 48.0
			var ondulacion: float = sin(angulo * 3.0 + float(indice)) * 8.0
			puntos.append(Vector2(
				940.0 + cos(angulo) * (radio_x + ondulacion),
				356.0 + sin(angulo) * (radio_y + ondulacion)
			))
		var intensidad: float = 0.27 - float(indice) * 0.025
		_agregar_linea(
			_base,
			puntos,
			Color(0.18, 0.34, 0.49, intensidad),
			1.0
		)


func _crear_marcas_hud() -> void:
	var color_marca: Color = Color(0.24, 0.52, 0.63, 0.8)
	var esquinas: Array[Array] = [
		[Vector2(40, 42), Vector2(108, 42), Vector2(108, 45)],
		[Vector2(40, 42), Vector2(40, 110), Vector2(43, 110)],
		[Vector2(1240, 42), Vector2(1172, 42), Vector2(1172, 45)],
		[Vector2(1240, 42), Vector2(1240, 110), Vector2(1237, 110)],
		[Vector2(40, 678), Vector2(108, 678), Vector2(108, 675)],
		[Vector2(40, 678), Vector2(40, 610), Vector2(43, 610)],
		[Vector2(1240, 678), Vector2(1172, 678), Vector2(1172, 675)],
		[Vector2(1240, 678), Vector2(1240, 610), Vector2(1237, 610)],
	]
	for puntos: Array in esquinas:
		var puntos_linea: Array[Vector2] = []
		for punto: Vector2 in puntos:
			puntos_linea.append(punto)
		_agregar_linea(_base, puntos_linea, color_marca, 2.0)

	for indice in range(5):
		var x: float = 58.0 + float(indice) * 10.0
		_agregar_linea(
			_base,
			[Vector2(x, 58.0), Vector2(x, 65.0)],
			Color(0.24, 0.52, 0.63, 0.55),
			2.0
		)


func _crear_titulos() -> void:
	_textura_titulo = TextureRect.new()
	_textura_titulo.name = "ImagenTitulo"
	_textura_titulo.position = Vector2(100.0, 135.0)
	_textura_titulo.size = Vector2(1080.0, 130.0)
	_textura_titulo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_textura_titulo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_textura_titulo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_textura_titulo.visible = false
	_textura_titulo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_textura_titulo.z_index = 1
	_base.add_child(_textura_titulo)

	_titulo_dron = _crear_etiqueta("TituloDroneGuardian")
	_titulo_dron.text = tr("LOADING_BRAND_DRONE")
	_titulo_dron.position = Vector2(100.0, 150.0)
	_titulo_dron.size = Vector2(1080.0, 70.0)
	_titulo_dron.add_theme_font_size_override("font_size", 52)
	_titulo_dron.add_theme_color_override("font_color", COLOR_NARANJA)
	_titulo_dron.add_theme_constant_override("outline_size", 4)
	_titulo_dron.add_theme_color_override("font_outline_color", Color("#111c2a"))
	_titulo_dron.visible = false
	if is_instance_valid(_fuente_titulo):
		_titulo_dron.add_theme_font_override("font", _fuente_titulo)
	_base.add_child(_titulo_dron)

	_titulo_ops = _crear_etiqueta("TituloFireOps")
	_titulo_ops.text = tr("LOADING_BRAND_FIREOPS")
	_titulo_ops.position = Vector2(100.0, 215.0)
	_titulo_ops.size = Vector2(1080.0, 48.0)
	_titulo_ops.add_theme_font_size_override("font_size", 30)
	_titulo_ops.add_theme_color_override("font_color", Color("#f3f6fa"))
	_titulo_ops.add_theme_constant_override("outline_size", 3)
	_titulo_ops.add_theme_color_override("font_outline_color", Color("#111c2a"))
	_titulo_ops.visible = false
	if is_instance_valid(_fuente_titulo):
		_titulo_ops.add_theme_font_override("font", _fuente_titulo)
	_base.add_child(_titulo_ops)

	_texto_mision = _crear_etiqueta("NombreMision")
	_texto_mision.position = Vector2(160.0, 548.0)
	_texto_mision.size = Vector2(960.0, 40.0)
	_texto_mision.add_theme_font_size_override("font_size", 19)
	_texto_mision.add_theme_color_override("font_color", Color("#e1e9f2"))
	_base.add_child(_texto_mision)


func _crear_etiqueta(nombre: String) -> Label:
	var etiqueta: Label = Label.new()
	etiqueta.name = nombre
	etiqueta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	etiqueta.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	etiqueta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return etiqueta


func _crear_barra() -> void:
	_marco_barra = Polygon2D.new()
	_marco_barra.name = "MarcoNaranja"
	_marco_barra.polygon = _poligono_recortado(RECT_BARRA, 12.0)
	_marco_barra.color = COLOR_NARANJA
	_marco_barra.z_index = 2
	_base.add_child(_marco_barra)

	var interior: Rect2 = _rect_interior_barra()
	var fondo_interior: Polygon2D = Polygon2D.new()
	fondo_interior.name = "FondoBarra"
	fondo_interior.polygon = _poligono_recortado(interior, 7.0)
	fondo_interior.color = Color("#111c2a")
	fondo_interior.z_index = 3
	_base.add_child(fondo_interior)

	_relleno_barra = Polygon2D.new()
	_relleno_barra.name = "RellenoCian"
	_relleno_barra.color = COLOR_CIAN
	_relleno_barra.z_index = 4
	_base.add_child(_relleno_barra)

	_porcentaje = _crear_etiqueta("Porcentaje")
	_porcentaje.position = RECT_BARRA.position
	_porcentaje.size = RECT_BARRA.size
	_porcentaje.add_theme_font_size_override("font_size", 20)
	_porcentaje.add_theme_color_override("font_color", Color("#ffffff"))
	_porcentaje.add_theme_color_override("font_outline_color", Color("#0b1220"))
	_porcentaje.add_theme_constant_override("outline_size", 2)
	_porcentaje.z_index = 5
	_base.add_child(_porcentaje)

	var marcador: ColorRect = ColorRect.new()
	marcador.name = "MarcadorMision"
	marcador.color = COLOR_NARANJA
	marcador.position = Vector2(144.0, 563.0)
	marcador.size = Vector2(3.0, 12.0)
	marcador.z_index = 2
	_base.add_child(marcador)


func _crear_llamas() -> void:
	for indice in range(POSICIONES_LLAMA.size()):
		var avance: float = POSICIONES_LLAMA[indice]
		var posicion_x: float = _posicion_borde_relleno(avance)
		var nodo: Node2D = Node2D.new()
		nodo.name = "LlamaPixel_%02d" % indice
		nodo.position = Vector2(posicion_x, RECT_BARRA.position.y + 9.0)
		nodo.z_index = 3
		var formas: Array[Polygon2D] = _crear_formas_llama(nodo)
		_base.add_child(nodo)

		var humo: GPUParticles2D = _crear_humo(posicion_x)
		_base.add_child(humo)
		_llamas.append({
			"avance": avance,
			"nodo": nodo,
			"formas": formas,
			"sprite": null,
			"humo": humo,
			"apagada": false,
			"tiempo_apagado": 0.0,
			"indice": indice,
		})


func _crear_formas_llama(nodo: Node2D) -> Array[Polygon2D]:
	var exterior: Polygon2D = _crear_poligono(
		nodo,
		[
			Vector2(-10, 4), Vector2(-10, -5), Vector2(-7, -5),
			Vector2(-7, -14), Vector2(-3, -14), Vector2(-3, -22),
			Vector2(1, -22), Vector2(1, -15), Vector2(5, -15),
			Vector2(5, -10), Vector2(9, -10), Vector2(9, -3),
			Vector2(12, -3), Vector2(12, 4),
		],
		Color("#ff5a1f")
	)
	var interior: Polygon2D = _crear_poligono(
		nodo,
		[
			Vector2(-5, 3), Vector2(-5, -4), Vector2(-2, -4),
			Vector2(-2, -12), Vector2(2, -12), Vector2(2, -6),
			Vector2(6, -6), Vector2(6, 3),
		],
		Color("#ffd166")
	)
	return [exterior, interior]


func _crear_humo(posicion_x: float) -> GPUParticles2D:
	var humo: GPUParticles2D = GPUParticles2D.new()
	humo.name = "VaporPixel"
	humo.position = Vector2(posicion_x, RECT_BARRA.position.y + 3.0)
	humo.amount = 10
	humo.lifetime = 0.48
	humo.one_shot = true
	humo.explosiveness = 1.0
	humo.emitting = false
	humo.z_index = 4
	var material: ParticleProcessMaterial = ParticleProcessMaterial.new()
	material.direction = Vector3(0.0, -1.0, 0.0)
	material.spread = 32.0
	material.initial_velocity_min = 10.0
	material.initial_velocity_max = 28.0
	material.gravity = Vector3(0.0, -28.0, 0.0)
	material.scale_min = 0.45
	material.scale_max = 0.8
	material.color = Color(0.57, 0.65, 0.72, 0.82)
	humo.process_material = material
	humo.texture = _crear_textura_cuadrada(Color("#a7b3bd"), 4)
	return humo


func _crear_dron() -> void:
	_dron = Node2D.new()
	_dron.name = "DronDeDescarga"
	_dron.z_index = 6
	_base.add_child(_dron)

	var brazo_izquierdo: Polygon2D = _crear_poligono(
		_dron,
		[
			Vector2(-13, -2), Vector2(-40, -17), Vector2(-44, -13),
			Vector2(-16, 5),
		],
		Color("#7ca5b5")
	)
	var brazo_derecho: Polygon2D = _crear_poligono(
		_dron,
		[
			Vector2(13, -2), Vector2(40, -17), Vector2(44, -13),
			Vector2(16, 5),
		],
		Color("#7ca5b5")
	)
	_formas_dron.append_array([brazo_izquierdo, brazo_derecho])
	var cuerpo: Polygon2D = _crear_poligono(
		_dron,
		[
			Vector2(-18, -6), Vector2(-13, -12), Vector2(13, -12),
			Vector2(18, -6), Vector2(14, 6), Vector2(-14, 6),
		],
		Color("#e9f1f5")
	)
	_formas_dron.append(cuerpo)
	var tanque: Polygon2D = _crear_poligono(
		_dron,
		[
			Vector2(-8, 6), Vector2(8, 6), Vector2(6, 14),
			Vector2(-6, 14),
		],
		COLOR_CIAN
	)
	_formas_dron.append(tanque)

	for lado in [-1.0, 1.0]:
		var helice: Node2D = Node2D.new()
		helice.position = Vector2(32.0 * lado, -17.0)
		helice.z_index = 1
		var pala: Polygon2D = _crear_poligono(
			helice,
			[
				Vector2(-12, -2), Vector2(12, -2),
				Vector2(12, 2), Vector2(-12, 2),
			],
			COLOR_NARANJA
		)
		_formas_dron.append(pala)
		_dron.add_child(helice)
		_helices.append(helice)


func _crear_agua() -> void:
	_agua = GPUParticles2D.new()
	_agua.name = "AguaPixelada"
	_agua.amount = 28
	_agua.lifetime = 0.72
	_agua.preprocess = 0.18
	_agua.emitting = true
	_agua.local_coords = true
	_agua.z_index = 5
	var material: ParticleProcessMaterial = ParticleProcessMaterial.new()
	material.direction = Vector3(0.0, 1.0, 0.0)
	material.spread = 5.0
	material.initial_velocity_min = 36.0
	material.initial_velocity_max = 54.0
	material.gravity = Vector3(0.0, 100.0, 0.0)
	material.scale_min = 0.55
	material.scale_max = 0.9
	material.color = COLOR_CIAN
	_agua.process_material = material
	_agua.texture = _crear_textura_cuadrada(Color("#22e5f0"), 4)
	_base.add_child(_agua)


func _crear_textura_cuadrada(color: Color, tamano: int) -> Texture2D:
	var imagen: Image = Image.create(tamano, tamano, false, Image.FORMAT_RGBA8)
	imagen.fill(color)
	return ImageTexture.create_from_image(imagen)


func _crear_poligono(
	padre: Node2D,
	puntos: Array[Vector2],
	color: Color
) -> Polygon2D:
	var poligono: Polygon2D = Polygon2D.new()
	poligono.polygon = PackedVector2Array(puntos)
	poligono.color = color
	padre.add_child(poligono)
	return poligono


func _agregar_linea(
	padre: Node,
	puntos: Array[Vector2],
	color: Color,
	ancho: float
) -> void:
	var linea: Line2D = Line2D.new()
	linea.points = PackedVector2Array(puntos)
	linea.width = ancho
	linea.default_color = color
	linea.antialiased = false
	linea.begin_cap_mode = Line2D.LINE_CAP_BOX
	linea.end_cap_mode = Line2D.LINE_CAP_BOX
	padre.add_child(linea)


func _cargar_fuente_titulo() -> Font:
	for ruta: String in RUTAS_FUENTE:
		if not ResourceLoader.exists(ruta):
			continue
		var fuente: Font = load(ruta) as Font
		if is_instance_valid(fuente):
			return fuente
	return null


func _cargar_recursos_opcionales() -> void:
	var rutas: Array[String] = [RUTA_FONDO, RUTA_TITULO, RUTA_DRON, RUTA_FUEGO]
	for ruta: String in rutas:
		if not ResourceLoader.exists(ruta):
			continue
		var error_solicitud: Error = ResourceLoader.load_threaded_request(ruta)
		if error_solicitud != OK and error_solicitud != ERR_BUSY:
			push_error(
				"No se pudo iniciar la carga del recurso opcional %s (error %d)."
				% [ruta, error_solicitud]
			)
			continue
		_texturas_pendientes.append(ruta)


func _actualizar_texturas_pendientes() -> void:
	for indice in range(_texturas_pendientes.size() - 1, -1, -1):
		var ruta: String = _texturas_pendientes[indice]
		var estado: ResourceLoader.ThreadLoadStatus = (
			ResourceLoader.load_threaded_get_status(ruta)
		)
		if estado == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		_texturas_pendientes.remove_at(indice)
		if estado != ResourceLoader.THREAD_LOAD_LOADED:
			push_error("Falló la carga del recurso opcional %s." % ruta)
			continue
		var recurso: Resource = ResourceLoader.load_threaded_get(ruta)
		var textura: Texture2D = recurso as Texture2D
		if not is_instance_valid(textura):
			push_error("El recurso opcional %s no es una textura 2D." % ruta)
			continue
		match ruta:
			RUTA_FONDO:
				_textura_fondo.texture = textura
				_titulo_dron.visible = false
				_titulo_ops.visible = false
			RUTA_TITULO:
				_aplicar_textura_titulo(textura)
			RUTA_DRON:
				_aplicar_textura_dron(textura)
			RUTA_FUEGO:
				_aplicar_textura_fuego(textura)


func _aplicar_textura_titulo(textura: Texture2D) -> void:
	_textura_titulo.texture = textura
	_textura_titulo.visible = true
	_titulo_dron.visible = false
	_titulo_ops.visible = false


func _aplicar_textura_dron(textura: Texture2D) -> void:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.name = "DronTextura"
	sprite.texture = textura
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.scale = Vector2(90.0 / textura.get_width(), 60.0 / textura.get_height())
	_dron.add_child(sprite)
	for forma: Polygon2D in _formas_dron:
		forma.visible = false


func _aplicar_textura_fuego(textura: Texture2D) -> void:
	if textura.get_width() < 4 or textura.get_height() <= 0:
		push_warning("La textura del fuego no tiene cuatro fotogramas horizontales.")
		return
	for llama: Dictionary in _llamas:
		var sprite: Sprite2D = Sprite2D.new()
		sprite.name = "AnimacionFuego"
		sprite.texture = textura
		sprite.hframes = 4
		sprite.frame = _frame_fuego
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.scale = Vector2(
			24.0 / (float(textura.get_width()) / 4.0),
			30.0 / float(textura.get_height())
		)
		llama["nodo"].add_child(sprite)
		llama["sprite"] = sprite
		for forma: Polygon2D in llama["formas"]:
			forma.visible = false


func _actualizar_disposicion() -> void:
	var tamano_ventana: Vector2 = get_viewport().get_visible_rect().size
	if tamano_ventana.x <= 0.0 or tamano_ventana.y <= 0.0:
		return
	_posicion_y_dron = RECT_BARRA.position.y - 62.0
	var escala: float = minf(
		tamano_ventana.x / TAMANO_BASE.x,
		tamano_ventana.y / TAMANO_BASE.y
	)
	_base.scale = Vector2.ONE * escala
	_base.position = (
		tamano_ventana - TAMANO_BASE * escala
	) * 0.5
	if is_instance_valid(_dron):
		_dron.position.y = _posicion_y_dron
	if is_instance_valid(_agua) and is_instance_valid(_dron):
		_agua.position = _dron.position + Vector2(0.0, 20.0)


func _actualizar_progreso() -> void:
	if not is_instance_valid(_cargador) or not is_instance_valid(_relleno_barra):
		return
	var progreso: float = clampf(float(_cargador.get("progreso_carga")), 0.0, 1.0)
	var porcentaje: int = clampi(roundi(progreso * 100.0), 1, 100)
	var progreso_visual: float = float(porcentaje) / 100.0
	if progreso_visual < _progreso_actualizado:
		progreso_visual = _progreso_actualizado
	porcentaje = roundi(progreso_visual * 100.0)
	_progreso_actualizado = progreso_visual

	var interior: Rect2 = _rect_interior_barra()
	var ancho_relleno: float = interior.size.x * progreso_visual
	if ancho_relleno > 0.0:
		_relleno_barra.polygon = _poligono_recortado(
			Rect2(interior.position, Vector2(ancho_relleno, interior.size.y)),
			minf(7.0, ancho_relleno * 0.5)
		)
	else:
		_relleno_barra.polygon = PackedVector2Array()
	_porcentaje.text = "%d%%" % porcentaje

	var borde_x: float = interior.position.x + ancho_relleno
	_dron.position = Vector2(borde_x, _posicion_y_dron)
	_agua.position = _dron.position + Vector2(0.0, 20.0)
	_agua.emitting = progreso_visual < 1.0
	for llama: Dictionary in _llamas:
		if not bool(llama["apagada"]) and progreso_visual >= float(llama["avance"]):
			llama["apagada"] = true
			llama["humo"].emitting = true

	var mensaje_error: String = str(_cargador.get("mensaje_error"))
	if not mensaje_error.is_empty():
		_texto_mision.text = tr(mensaje_error)


func _actualizar_animaciones(delta: float) -> void:
	if not is_instance_valid(_dron):
		return
	_dron.position.y = _posicion_y_dron + sin(_tiempo * 2.7) * 3.0
	_agua.position = _dron.position + Vector2(0.0, 20.0)
	for indice in range(_helices.size()):
		_helices[indice].rotation = fmod(
			_helices[indice].rotation + delta * (18.0 + float(indice) * 2.0),
			TAU
		)
	for llama: Dictionary in _llamas:
		var nodo: Node2D = llama["nodo"]
		if bool(llama["apagada"]):
			llama["tiempo_apagado"] = float(llama["tiempo_apagado"]) + delta
			var opacidad: float = clampf(
				1.0 - float(llama["tiempo_apagado"]) / DURACION_APAGADO_LLAMA,
				0.0,
				1.0
			)
			nodo.scale = Vector2.ONE * opacidad
			nodo.modulate.a = opacidad
		else:
			var indice: int = int(llama["indice"])
			nodo.scale = Vector2(
				1.0,
				1.0 + sin(_tiempo * 8.0 + float(indice)) * 0.12
			)
			var sprite: Sprite2D = llama["sprite"]
			if is_instance_valid(sprite):
				sprite.frame = _frame_fuego


func _rect_interior_barra() -> Rect2:
	return Rect2(
		RECT_BARRA.position + Vector2(BORDE_BARRA, BORDE_BARRA),
		RECT_BARRA.size - Vector2(BORDE_BARRA * 2.0, BORDE_BARRA * 2.0)
	)


func _posicion_borde_relleno(progreso: float) -> float:
	var interior: Rect2 = _rect_interior_barra()
	return interior.position.x + interior.size.x * progreso


func _poligono_recortado(rectangulo: Rect2, recorte_solicitado: float) -> PackedVector2Array:
	var recorte: float = clampf(
		recorte_solicitado,
		0.0,
		minf(rectangulo.size.x, rectangulo.size.y) * 0.5
	)
	var x: float = rectangulo.position.x
	var y: float = rectangulo.position.y
	var derecha: float = x + rectangulo.size.x
	var abajo: float = y + rectangulo.size.y
	return PackedVector2Array([
		Vector2(x + recorte, y),
		Vector2(derecha - recorte, y),
		Vector2(derecha, y + recorte),
		Vector2(derecha, abajo - recorte),
		Vector2(derecha - recorte, abajo),
		Vector2(x + recorte, abajo),
		Vector2(x, abajo - recorte),
		Vector2(x, y + recorte),
	])
