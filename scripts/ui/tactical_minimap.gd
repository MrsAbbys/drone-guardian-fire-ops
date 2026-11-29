extends Control

const COLOR_SANO: Color = Color(0.16, 0.39, 0.18, 1.0)
const COLOR_ARDIENDO: Color = Color(0.94, 0.16, 0.06, 1.0)
const COLOR_QUEMADO: Color = Color(0.34, 0.35, 0.36, 1.0)
const COLOR_MOJADO: Color = Color(0.08, 0.48, 0.9, 1.0)
const COLOR_BOSQUE: Color = Color("#477c4e")
const COLOR_PASTIZAL: Color = Color("#9b8956")
const COLOR_VIVIENDA: Color = Color("#777d83")
const COLOR_SIN_COMBUSTIBLE: Color = Color("#303b43")
const INTERVALO_REDIBUJO: float = 0.25
const CELDA_METROS: float = 2.0

var _imagen: Image
var _textura: ImageTexture
var _imagen_marcadores: Image
var _textura_marcadores: ImageTexture
var _vista_textura: TextureRect
var _vista_marcadores: TextureRect
var _temporizador: Timer
var _origen: Vector2 = Vector2.ZERO
var _tamano_celdas: Vector2i = Vector2i.ZERO
var _textura_sucia: bool = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vista_textura = TextureRect.new()
	_vista_textura.name = "TexturaGrilla"
	_vista_textura.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vista_textura.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vista_textura.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_vista_textura.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_vista_textura.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_vista_textura)

	_vista_marcadores = TextureRect.new()
	_vista_marcadores.name = "CapaMarcadoresTacticos"
	_vista_marcadores.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vista_marcadores.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vista_marcadores.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_vista_marcadores.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_vista_marcadores.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_vista_marcadores)

	FireGridServer.celdas_modificadas.connect(_al_modificarse_celdas)
	FireGridServer.estado_inicial.connect(_al_estado_inicial)
	_temporizador = Timer.new()
	_temporizador.name = "TemporizadorMinimapa"
	_temporizador.wait_time = INTERVALO_REDIBUJO
	_temporizador.timeout.connect(_actualizar_minimapa)
	add_child(_temporizador)
	_temporizador.start()
	if FireGridServer.activa:
		_inicializar_imagen()

func _exit_tree() -> void:
	if FireGridServer.celdas_modificadas.is_connected(_al_modificarse_celdas):
		FireGridServer.celdas_modificadas.disconnect(_al_modificarse_celdas)
	if FireGridServer.estado_inicial.is_connected(_al_estado_inicial):
		FireGridServer.estado_inicial.disconnect(_al_estado_inicial)

func _al_estado_inicial(_datos: PackedByteArray) -> void:
	_inicializar_imagen()

func _inicializar_imagen() -> void:
	if not FireGridServer.activa:
		return
	_origen = FireGridServer.obtener_origen()
	_tamano_celdas = FireGridServer.obtener_tamano_celdas()
	if _tamano_celdas.x <= 0 or _tamano_celdas.y <= 0:
		return
	_imagen = Image.create(
		_tamano_celdas.x,
		_tamano_celdas.y,
		false,
		Image.FORMAT_RGBA8
	)
	var estados := FireGridServer.obtener_estado_celdas()
	var tipos := FireGridServer.obtener_tipos_combustible_celdas()
	if estados.size() != tipos.size():
		push_error("El minimapa recibió estados y combustibles de dimensiones distintas.")
		return
	for indice in range(estados.size()):
		_imagen.set_pixel(
			indice % _tamano_celdas.x,
			floori(float(indice) / float(_tamano_celdas.x)),
			_color_estado(int(estados[indice]), int(tipos[indice]))
		)
	_textura = ImageTexture.create_from_image(_imagen)
	_vista_textura.texture = _textura
	_imagen_marcadores = Image.create(
		_tamano_celdas.x,
		_tamano_celdas.y,
		false,
		Image.FORMAT_RGBA8
	)
	_imagen_marcadores.fill(Color.TRANSPARENT)
	_textura_marcadores = ImageTexture.create_from_image(_imagen_marcadores)
	_vista_marcadores.texture = _textura_marcadores
	_textura_sucia = false
	_actualizar_capa_marcadores()

func _al_modificarse_celdas(deltas: Array) -> void:
	if _imagen == null:
		_inicializar_imagen()
	if _imagen == null:
		return
	var tipos := FireGridServer.obtener_tipos_combustible_celdas()
	for cambio in deltas:
		if not cambio is Array or cambio.size() != 2:
			continue
		var indice := int(cambio[0])
		if indice < 0 or indice >= _tamano_celdas.x * _tamano_celdas.y:
			continue
		if indice >= tipos.size():
			push_error("El minimapa recibió un tipo de combustible fuera de rango.")
			continue
		_imagen.set_pixel(
			indice % _tamano_celdas.x,
			floori(float(indice) / float(_tamano_celdas.x)),
			_color_estado(int(cambio[1]), int(tipos[indice]))
		)
		_textura_sucia = true

func _actualizar_minimapa() -> void:
	if _imagen == null and FireGridServer.activa:
		_inicializar_imagen()
	if _textura_sucia and is_instance_valid(_textura):
		_textura.update(_imagen)
		_textura_sucia = false
	_actualizar_capa_marcadores()

func _actualizar_capa_marcadores() -> void:
	if (
		_imagen_marcadores == null
		or not is_instance_valid(_textura_marcadores)
		or not FireGridServer.activa
	):
		return
	_imagen_marcadores.fill(Color.TRANSPARENT)
	var estados: PackedByteArray = FireGridServer.obtener_estado_celdas()
	var origen: Vector2 = FireGridServer.obtener_origen()
	for base in get_tree().get_nodes_in_group("base_helipad"):
		if is_instance_valid(base) and base is Node3D:
			_dibujar_marcador((base as Node3D).global_position, Color("#93f27b"), 5.0)
			_dibujar_marcador((base as Node3D).global_position, Color("#f0ffd0"), 2.0)
	for indice in FireGridServer.obtener_celdas_ardiendo():
		if indice < 0 or indice >= estados.size() or estados[indice] != 1:
			continue
		var celda_x: int = indice % _tamano_celdas.x
		var celda_y: int = floori(float(indice) / float(_tamano_celdas.x))
		var posicion: Vector3 = Vector3(
			origen.x + (float(celda_x) + 0.5) * CELDA_METROS,
			0.0,
			origen.y + (float(celda_y) + 0.5) * CELDA_METROS
		)
		_dibujar_marcador(posicion, Color("#ffb13b"), 7.0)
		_dibujar_marcador(posicion, Color("#ff2918"), 3.0)

	for fuente in get_tree().get_nodes_in_group("fuente_agua"):
		if is_instance_valid(fuente) and fuente is Node3D:
			_dibujar_marcador((fuente as Node3D).global_position, Color("#35cfff"), 2.5)
	for marcador in FireGridServer.obtener_marcadores_objetivos_criticos():
		var posicion_objetivo: Variant = marcador.get("posicion", Vector3.ZERO)
		if posicion_objetivo is Vector3:
			_dibujar_marcador(posicion_objetivo, Color("#ffe45b"), 2.0)

	var drones: Dictionary = NetworkManager.obtener_drones_por_id()
	for id_variant in drones.keys():
		var dron: Variant = drones[id_variant]
		if is_instance_valid(dron) and dron is Node3D:
			var color: Color = Color("#54e6ff")
			var datos: Dictionary = NetworkManager.jugadores.get(int(id_variant), {})
			if datos.has("equipo"):
				color = _color_equipo(str(datos["equipo"]))
			_dibujar_marcador((dron as Node3D).global_position, color, 4.0)
			_dibujar_marcador((dron as Node3D).global_position, Color.WHITE, 1.5)
	if drones.is_empty() and not multiplayer.has_multiplayer_peer():
		for dron in get_tree().get_nodes_in_group("jugador"):
			if is_instance_valid(dron) and dron is Node3D:
				_dibujar_marcador(
					(dron as Node3D).global_position,
					Color("#54e6ff"),
					4.0
				)
				_dibujar_marcador(
					(dron as Node3D).global_position,
					Color.WHITE,
					1.5
				)
	_textura_marcadores.update(_imagen_marcadores)

func _dibujar_marcador(posicion: Vector3, color: Color, radio: float) -> void:
	var punto: Vector2 = Vector2(
		(posicion.x - _origen.x)
		/ (float(_tamano_celdas.x) * CELDA_METROS)
		* float(_imagen_marcadores.get_width()),
		(posicion.z - _origen.y)
		/ (float(_tamano_celdas.y) * CELDA_METROS)
		* float(_imagen_marcadores.get_height())
	)
	if (
		punto.x < 0.0
		or punto.y < 0.0
		or punto.x >= float(_imagen_marcadores.get_width())
		or punto.y >= float(_imagen_marcadores.get_height())
	):
		return
	var centro_x: int = floori(punto.x)
	var centro_y: int = floori(punto.y)
	var escala_imagen: float = 1.0
	if _vista_marcadores.size.x > 0.0 and _vista_marcadores.size.y > 0.0:
		escala_imagen = maxf(
			float(_imagen_marcadores.get_width()) / _vista_marcadores.size.x,
			float(_imagen_marcadores.get_height()) / _vista_marcadores.size.y
		)
	var radio_pixeles: int = maxi(1, ceili(radio * escala_imagen))
	var inicio_y: int = maxi(0, centro_y - radio_pixeles)
	var fin_y: int = mini(_imagen_marcadores.get_height(), centro_y + radio_pixeles + 1)
	var inicio_x: int = maxi(0, centro_x - radio_pixeles)
	var fin_x: int = mini(_imagen_marcadores.get_width(), centro_x + radio_pixeles + 1)
	for y in range(inicio_y, fin_y):
		for x in range(inicio_x, fin_x):
			if (
				Vector2(float(x - centro_x), float(y - centro_y)).length_squared()
				<= float(radio_pixeles * radio_pixeles)
			):
				_imagen_marcadores.set_pixel(x, y, color)

func _color_estado(estado: int, tipo_combustible: int) -> Color:
	match estado:
		1:
			return COLOR_ARDIENDO
		2:
			return COLOR_QUEMADO
		3:
			return COLOR_MOJADO
	match tipo_combustible:
		FireGrid.BOSQUE_SECO:
			return COLOR_BOSQUE
		FireGrid.PASTIZAL:
			return COLOR_PASTIZAL
		FireGrid.VIVIENDA:
			return COLOR_VIVIENDA
		FireGrid.SIN_COMBUSTIBLE:
			return COLOR_SIN_COMBUSTIBLE
		_:
			return COLOR_SANO

func _color_equipo(equipo: String) -> Color:
	var indice := absi(equipo.hash()) % 6
	var colores: Array[Color] = [
		Color("#54e6ff"),
		Color("#ffa943"),
		Color("#d47bff"),
		Color("#83e36a"),
		Color("#ff7190"),
		Color("#f2e85b"),
	]
	return colores[indice]
