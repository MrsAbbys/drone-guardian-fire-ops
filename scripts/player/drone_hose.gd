extends Node3D

const CANTIDAD_NODOS: int = 14
const LADOS_TUBO: int = 8
const RADIO_MANGUERA: float = 0.065
const LONGITUD_RETRAIDA: float = 0.72
const VELOCIDAD_DESPLIEGUE: float = 3.8
const GRAVEDAD_MANGUERA: Vector3 = Vector3(0.0, -9.81, 0.0)
const LONGITUD_MAXIMA_CONFIGURABLE: float = 60.0

var _longitud_maxima: float = 12.0
var _longitud_actual: float = 0.0
var _ancla_actual: Vector3 = Vector3.ZERO
var _objetivo_actual: Vector3 = Vector3.ZERO
var _objetivo_activo: bool = false
var _contacto_agua: bool = false
var _visual_habilitado: bool = false
var _puntos: Array[Vector3] = []
var _puntos_anteriores: Array[Vector3] = []
var _malla_dinamica: ImmediateMesh
var _instancia_manguera: MeshInstance3D
var _acople_superior: Node3D
var _cabezal_succion: Node3D
var _material_manguera: StandardMaterial3D
var _material_manguera_kevlar: StandardMaterial3D
var _material_abrazadera: StandardMaterial3D
var _material_acople: StandardMaterial3D
var _material_seguridad: StandardMaterial3D
var _material_rejilla: StandardMaterial3D
var _material_punta: StandardMaterial3D


func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	if not _visual_habilitado:
		return
	_crear_materiales()
	_crear_acople_superior()
	_crear_cabezal_succion()
	_instancia_manguera = MeshInstance3D.new()
	_instancia_manguera.name = "MallaManguera"
	_malla_dinamica = ImmediateMesh.new()
	_instancia_manguera.mesh = _malla_dinamica
	_instancia_manguera.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_instancia_manguera)


func _exit_tree() -> void:
	if is_instance_valid(_instancia_manguera):
		_instancia_manguera.mesh = null
	_puntos.clear()
	_puntos_anteriores.clear()
	_malla_dinamica = null
	_instancia_manguera = null
	_acople_superior = null
	_cabezal_succion = null


func configurar(longitud_maxima: float, visual_habilitado: bool) -> void:
	_longitud_maxima = clampf(
		longitud_maxima,
		LONGITUD_RETRAIDA,
		LONGITUD_MAXIMA_CONFIGURABLE
	)
	_visual_habilitado = visual_habilitado


func actualizar(
	delta: float,
	ancla: Vector3,
	base: Basis,
	objetivo_agua: Vector3,
	desplegar: bool,
	velocidad_dron: Vector3,
	viento: Vector3,
	terreno: Node3D
) -> bool:
	if delta <= 0.0:
		return _contacto_agua
	_ancla_actual = ancla
	_objetivo_actual = objetivo_agua if desplegar else Vector3.ZERO
	_objetivo_activo = desplegar
	var distancia_objetivo: float = ancla.distance_to(objetivo_agua) if desplegar else 0.0
	var longitud_objetivo: float = LONGITUD_RETRAIDA
	if desplegar:
		longitud_objetivo = minf(
			distancia_objetivo + minf(0.65, distancia_objetivo * 0.12),
			_longitud_maxima
		)
	_longitud_actual = move_toward(
		_longitud_actual,
		longitud_objetivo,
		VELOCIDAD_DESPLIEGUE * delta
	)
	_contacto_agua = (
		desplegar
		and distancia_objetivo <= _longitud_maxima
		and _longitud_actual + 0.08 >= distancia_objetivo
	)
	if not _visual_habilitado:
		return _contacto_agua

	var direccion: Vector3 = Vector3.DOWN
	if desplegar and distancia_objetivo > 0.001:
		direccion = (objetivo_agua - ancla) / distancia_objetivo
	var extremo: Vector3
	if _contacto_agua:
		extremo = objetivo_agua + Vector3.DOWN * 0.06
	elif desplegar:
		var alcance_actual: float = maxf(_longitud_actual - 0.14, 0.0)
		extremo = ancla + direccion * minf(alcance_actual, distancia_objetivo)
	else:
		extremo = ancla + Vector3.DOWN * maxf(_longitud_actual - 0.14, 0.0)

	if _puntos.size() != CANTIDAD_NODOS:
		_inicializar_puntos(ancla, extremo)
	_simular_puntos(delta, ancla, extremo, velocidad_dron, viento, terreno)
	if _visual_habilitado:
		if (
			not is_instance_valid(_instancia_manguera)
			or not is_instance_valid(_malla_dinamica)
		):
			push_error("La malla de la manguera dejó de estar disponible.")
			return _contacto_agua
		_actualizar_acople(ancla, base)
		_actualizar_cabezal(extremo)
		_actualizar_malla()
	return _contacto_agua


func puede_tocar(posicion_agua: Vector3) -> bool:
	if (
		not _objetivo_activo
		or not is_finite(_longitud_actual)
		or _longitud_actual <= 0.0
		or _objetivo_actual.distance_to(posicion_agua) > 0.15
	):
		return false
	var distancia: float = _ancla_actual.distance_to(posicion_agua)
	return distancia <= _longitud_maxima and _longitud_actual + 0.08 >= distancia


func _inicializar_puntos(ancla: Vector3, extremo: Vector3) -> void:
	_puntos.clear()
	_puntos_anteriores.clear()
	for indice: int in range(CANTIDAD_NODOS):
		var fraccion: float = float(indice) / float(CANTIDAD_NODOS - 1)
		var punto: Vector3 = ancla.lerp(extremo, fraccion)
		punto.y -= sin(fraccion * PI) * minf(_longitud_actual * 0.055, 0.55)
		_puntos.append(punto)
		_puntos_anteriores.append(punto)


func _simular_puntos(
	delta: float,
	ancla: Vector3,
	extremo: Vector3,
	velocidad_dron: Vector3,
	viento: Vector3,
	terreno: Node3D
) -> void:
	var indice_final: int = CANTIDAD_NODOS - 1
	_puntos[0] = ancla
	_puntos[indice_final] = extremo
	var aceleracion_inercial: Vector3 = -velocidad_dron * 0.035
	var aceleracion_viento: Vector3 = viento * 0.12
	var aceleracion_total: Vector3 = (
		GRAVEDAD_MANGUERA + aceleracion_inercial + aceleracion_viento
	)
	var delta_cuadrado: float = delta * delta
	for indice: int in range(1, indice_final):
		var actual: Vector3 = _puntos[indice]
		var desplazamiento: Vector3 = (actual - _puntos_anteriores[indice]) * 0.992
		_puntos_anteriores[indice] = actual
		_puntos[indice] = actual + desplazamiento + aceleracion_total * delta_cuadrado

	var longitud_segmento: float = maxf(
		_longitud_actual / float(CANTIDAD_NODOS - 1),
		0.015
	)
	for iteracion: int in range(5):
		_puntos[0] = ancla
		_puntos[indice_final] = extremo
		for indice: int in range(CANTIDAD_NODOS - 1):
			var diferencia: Vector3 = _puntos[indice + 1] - _puntos[indice]
			var distancia: float = diferencia.length()
			if distancia <= 0.0001:
				continue
			var correccion: Vector3 = diferencia * (
				(distancia - longitud_segmento) / distancia
			)
			if indice == 0:
				_puntos[indice + 1] -= correccion
			elif indice + 1 == indice_final:
				_puntos[indice] += correccion
			else:
				_puntos[indice] += correccion * 0.5
				_puntos[indice + 1] -= correccion * 0.5
	for indice: int in range(1, indice_final):
		_puntos[indice] = _ajustar_sobre_terreno(_puntos[indice], terreno)


func _ajustar_sobre_terreno(posicion: Vector3, terreno: Node3D) -> Vector3:
	if (
		not is_instance_valid(terreno)
		or terreno.is_queued_for_deletion()
		or (
			not terreno.has_method("get_ground_height_at")
			and not terreno.has_method("get_exact_ground_y")
		)
	):
		return posicion
	var altura_suelo: float
	if terreno.has_method("get_ground_height_at"):
		altura_suelo = float(
			terreno.call("get_ground_height_at", posicion.x, posicion.z)
		)
	else:
		altura_suelo = float(
			terreno.call("get_exact_ground_y", posicion.x, posicion.z)
		)
	if not is_finite(altura_suelo):
		return posicion
	posicion.y = maxf(posicion.y, altura_suelo + 0.055)
	return posicion


func _crear_materiales() -> void:
	_material_manguera = StandardMaterial3D.new()
	_material_manguera.albedo_color = Color(0.96, 0.42, 0.07)
	_material_manguera.albedo_texture = _crear_textura_trenzada()
	_material_manguera.metallic = 0.16
	_material_manguera.roughness = 0.38
	_material_manguera.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material_manguera.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_material_manguera_kevlar = StandardMaterial3D.new()
	_material_manguera_kevlar.albedo_color = Color(0.12, 0.13, 0.15)
	_material_manguera_kevlar.albedo_texture = _crear_textura_trenzada()
	_material_manguera_kevlar.metallic = 0.32
	_material_manguera_kevlar.roughness = 0.44
	_material_manguera_kevlar.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material_manguera_kevlar.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_material_abrazadera = _crear_material(Color(1.0, 0.85, 0.1), 0.55, 0.24)
	_material_acople = _crear_material(Color("#343C43"), 0.82, 0.32)
	_material_seguridad = _crear_material(Color("#F05A24"), 0.35, 0.38)
	_material_rejilla = _crear_material(Color("#68757C"), 0.88, 0.3)
	_material_punta = _crear_material(Color(0.12, 0.13, 0.15), 0.72, 0.28)


func _crear_acople_superior() -> void:
	_acople_superior = Node3D.new()
	_acople_superior.name = "AcopleMetalicoSuperior"
	add_child(_acople_superior)
	_crear_cilindro(
		_acople_superior,
		"Carrete",
		0.13,
		0.13,
		0.22,
		_material_acople,
		Vector3(0.0, -0.04, 0.0)
	)
	_crear_cilindro(
		_acople_superior,
		"BridaCarrete",
		0.17,
		0.17,
		0.045,
		_material_acople,
		Vector3(0.0, -0.15, 0.0)
	)
	_crear_toro(
		_acople_superior,
		"AnilloSeguridadNaranja",
		0.14,
		0.18,
		_material_seguridad,
		Vector3(0.0, -0.18, 0.0)
	)
	_crear_cilindro(
		_acople_superior,
		"SalidaManguera",
		0.075,
		0.075,
		0.13,
		_material_acople,
		Vector3(0.0, -0.24, 0.0)
	)


func _crear_cabezal_succion() -> void:
	_cabezal_succion = Node3D.new()
	_cabezal_succion.name = "BoquillaFiltroSumergible"
	add_child(_cabezal_succion)
	_crear_cilindro(
		_cabezal_succion,
		"CuerpoFiltro",
		0.062,
		0.052,
		0.19,
		_material_acople,
		Vector3.ZERO
	)
	_crear_cilindro(
		_cabezal_succion,
		"CuelloSuccionMetalico",
		0.076,
		0.055,
		0.13,
		_material_rejilla,
		Vector3(0.0, -0.12, 0.0)
	)
	_crear_cilindro(
		_cabezal_succion,
		"PuntaPerforadaOscura",
		0.056,
		0.05,
		0.035,
		_material_punta,
		Vector3(0.0, -0.20, 0.0)
	)
	_crear_toro(
		_cabezal_succion,
		"AnilloSuperiorFiltro",
		0.05,
		0.068,
		_material_rejilla,
		Vector3(0.0, -0.07, 0.0)
	)
	_crear_toro(
		_cabezal_succion,
		"AnilloInferiorFiltro",
		0.043,
		0.06,
		_material_rejilla,
		Vector3(0.0, 0.07, 0.0)
	)
	for indice: int in range(8):
		var angulo: float = TAU * float(indice) / 8.0
		_crear_cilindro(
			_cabezal_succion,
			"BarraFiltro%d" % indice,
			0.006,
			0.006,
			0.12,
			_material_rejilla,
			Vector3(cos(angulo) * 0.052, 0.0, sin(angulo) * 0.052)
		)


func _actualizar_acople(ancla: Vector3, base: Basis) -> void:
	if not is_instance_valid(_acople_superior):
		return
	_acople_superior.global_position = ancla
	_acople_superior.global_basis = base


func _actualizar_cabezal(extremo: Vector3) -> void:
	if not is_instance_valid(_cabezal_succion):
		return
	_cabezal_succion.global_position = extremo
	if _puntos.size() >= 2:
		var direccion: Vector3 = _puntos[-1] - _puntos[-2]
		if direccion.length_squared() > 0.0001:
			_cabezal_succion.global_basis = Basis(
				Quaternion(Vector3.UP, direccion.normalized())
			)


func _actualizar_malla() -> void:
	if (
		not is_instance_valid(_malla_dinamica)
		or not is_instance_valid(_material_manguera)
		or not is_instance_valid(_material_manguera_kevlar)
		or not is_instance_valid(_material_abrazadera)
		or _puntos.size() != CANTIDAD_NODOS
	):
		return
	_malla_dinamica.clear_surfaces()
	var vertices_anillos: Array[PackedVector3Array] = []
	var normales_anillos: Array[PackedVector3Array] = []
	var distancias_acumuladas: PackedFloat32Array = PackedFloat32Array()
	var distancia_total: float = 0.0
	distancias_acumuladas.append(0.0)
	for indice: int in range(CANTIDAD_NODOS):
		var anterior: Vector3 = _puntos[maxi(indice - 1, 0)]
		var siguiente: Vector3 = _puntos[mini(indice + 1, CANTIDAD_NODOS - 1)]
		var tangente: Vector3 = siguiente - anterior
		if tangente.length_squared() <= 0.0001:
			tangente = Vector3.DOWN
		else:
			tangente = tangente.normalized()
		var lateral: Vector3 = tangente.cross(Vector3.RIGHT)
		if lateral.length_squared() <= 0.0001:
			lateral = tangente.cross(Vector3.FORWARD)
		lateral = lateral.normalized()
		var vertical: Vector3 = tangente.cross(lateral).normalized()
		var vertices: PackedVector3Array = PackedVector3Array()
		var normales: PackedVector3Array = PackedVector3Array()
		for lado: int in range(LADOS_TUBO):
			var angulo: float = TAU * float(lado) / float(LADOS_TUBO)
			var normal: Vector3 = (
				lateral * cos(angulo) + vertical * sin(angulo)
			).normalized()
			vertices.append(_puntos[indice] + normal * RADIO_MANGUERA)
			normales.append(normal)
		vertices_anillos.append(vertices)
		normales_anillos.append(normales)
		if indice < CANTIDAD_NODOS - 1:
			distancia_total += _puntos[indice].distance_to(_puntos[indice + 1])
			distancias_acumuladas.append(distancia_total)

	var materiales: Array[StandardMaterial3D] = [
		_material_manguera,
		_material_manguera_kevlar,
	]
	for acabado: int in range(materiales.size()):
		_malla_dinamica.surface_begin(
			Mesh.PRIMITIVE_TRIANGLES,
			materiales[acabado]
		)
		for indice: int in range(CANTIDAD_NODOS - 1):
			if indice % 2 != acabado:
				continue
			var u_inicio: float = (
				distancias_acumuladas[indice] / maxf(_longitud_maxima, 0.1)
			)
			var u_final: float = (
				distancias_acumuladas[indice + 1] / maxf(_longitud_maxima, 0.1)
			)
			for lado: int in range(LADOS_TUBO):
				var siguiente_lado: int = (lado + 1) % LADOS_TUBO
				var v_inicio: float = float(lado) / float(LADOS_TUBO)
				var v_final: float = float(lado + 1) / float(LADOS_TUBO)
				_agregar_vertice(
					vertices_anillos[indice][lado],
					normales_anillos[indice][lado],
					Vector2(u_inicio, v_inicio)
				)
				_agregar_vertice(
					vertices_anillos[indice + 1][lado],
					normales_anillos[indice + 1][lado],
					Vector2(u_final, v_inicio)
				)
				_agregar_vertice(
					vertices_anillos[indice + 1][siguiente_lado],
					normales_anillos[indice + 1][siguiente_lado],
					Vector2(u_final, v_final)
				)
				_agregar_vertice(
					vertices_anillos[indice][lado],
					normales_anillos[indice][lado],
					Vector2(u_inicio, v_inicio)
				)
				_agregar_vertice(
					vertices_anillos[indice + 1][siguiente_lado],
					normales_anillos[indice + 1][siguiente_lado],
					Vector2(u_final, v_final)
				)
				_agregar_vertice(
					vertices_anillos[indice][siguiente_lado],
					normales_anillos[indice][siguiente_lado],
					Vector2(u_inicio, v_final)
				)
		_malla_dinamica.surface_end()
	_dibujar_abrazaderas(normales_anillos)


func _dibujar_abrazaderas(normales_anillos: Array[PackedVector3Array]) -> void:
	if (
		not is_instance_valid(_malla_dinamica)
		or not is_instance_valid(_material_abrazadera)
		or normales_anillos.size() != CANTIDAD_NODOS
	):
		return
	_malla_dinamica.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material_abrazadera)
	for indice: int in range(5, CANTIDAD_NODOS - 1, 5):
		var tangente: Vector3 = (
			_puntos[indice + 1] - _puntos[indice - 1]
		).normalized()
		var centro: Vector3 = _puntos[indice]
		var borde_inicio: Vector3 = centro - tangente * 0.035
		var borde_final: Vector3 = centro + tangente * 0.035
		for lado: int in range(LADOS_TUBO):
			var siguiente_lado: int = (lado + 1) % LADOS_TUBO
			var radial_a: Vector3 = normales_anillos[indice][lado]
			var radial_b: Vector3 = normales_anillos[indice][siguiente_lado]
			var normal: Vector3 = (radial_a + radial_b).normalized()
			var u: float = float(indice) / float(CANTIDAD_NODOS - 1)
			var v_inicio: float = float(lado) / float(LADOS_TUBO)
			var v_final: float = float(lado + 1) / float(LADOS_TUBO)
			_agregar_vertice(
				borde_inicio + radial_a * 0.078,
				normal,
				Vector2(u, v_inicio)
			)
			_agregar_vertice(
				borde_final + radial_a * 0.078,
				normal,
				Vector2(u, v_inicio)
			)
			_agregar_vertice(
				borde_final + radial_b * 0.078,
				normal,
				Vector2(u, v_final)
			)
			_agregar_vertice(
				borde_inicio + radial_a * 0.078,
				normal,
				Vector2(u, v_inicio)
			)
			_agregar_vertice(
				borde_final + radial_b * 0.078,
				normal,
				Vector2(u, v_final)
			)
			_agregar_vertice(
				borde_inicio + radial_b * 0.078,
				normal,
				Vector2(u, v_final)
			)
	_malla_dinamica.surface_end()


func _agregar_vertice(posicion_global: Vector3, normal: Vector3, uv: Vector2) -> void:
	if not is_instance_valid(_malla_dinamica):
		return
	_malla_dinamica.surface_set_normal(global_basis.inverse() * normal)
	_malla_dinamica.surface_set_uv(uv)
	_malla_dinamica.surface_add_vertex(to_local(posicion_global))


func _crear_textura_trenzada() -> Texture2D:
	var imagen: Image = Image.create(64, 16, false, Image.FORMAT_RGBA8)
	for y: int in range(16):
		for x: int in range(64):
			var color: Color
			if x % 8 <= 1:
				color = Color(0.9, 0.9, 0.9)
			elif (x + y * 2) % 9 <= 1:
				color = Color(0.32, 0.32, 0.32)
			elif (x - y + 64) % 7 <= 1:
				color = Color(0.56, 0.56, 0.56)
			else:
				color = Color(0.76, 0.76, 0.76)
			imagen.set_pixel(x, y, color)
	return ImageTexture.create_from_image(imagen)


func _crear_material(color: Color, metalico: float, rugosidad: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metalico
	material.roughness = rugosidad
	return material


func _crear_cilindro(
	padre: Node3D,
	nombre: String,
	radio_superior: float,
	radio_inferior: float,
	altura: float,
	material: StandardMaterial3D,
	posicion: Vector3
) -> MeshInstance3D:
	var instancia: MeshInstance3D = MeshInstance3D.new()
	instancia.name = nombre
	var malla: CylinderMesh = CylinderMesh.new()
	malla.top_radius = radio_superior
	malla.bottom_radius = radio_inferior
	malla.height = altura
	malla.radial_segments = 12
	instancia.mesh = malla
	instancia.material_override = material
	instancia.position = posicion
	padre.add_child(instancia)
	return instancia


func _crear_toro(
	padre: Node3D,
	nombre: String,
	radio_interior: float,
	radio_exterior: float,
	material: StandardMaterial3D,
	posicion: Vector3
) -> MeshInstance3D:
	var instancia: MeshInstance3D = MeshInstance3D.new()
	instancia.name = nombre
	var malla: TorusMesh = TorusMesh.new()
	malla.inner_radius = radio_interior
	malla.outer_radius = radio_exterior
	malla.rings = 12
	malla.ring_segments = 8
	instancia.mesh = malla
	instancia.material_override = material
	instancia.position = posicion
	padre.add_child(instancia)
	return instancia
