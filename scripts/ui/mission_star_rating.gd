extends Control

const COLOR_ESTRELLA_LLENA: Color = Color("#ffc94a")
const COLOR_ESTRELLA_VACIA: Color = Color("#33414d")
const COLOR_CONTORNO: Color = Color("#f5d477")
const CANTIDAD_ESTRELLAS: int = 3

var puntuacion: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func establecer_puntuacion(nota: float) -> void:
	puntuacion = clampf(nota, 0.0, float(CANTIDAD_ESTRELLAS))
	queue_redraw()


func _draw() -> void:
	var separacion: float = 12.0
	var tamano_estrella: float = minf(
		size.y - 6.0,
		(size.x - separacion * float(CANTIDAD_ESTRELLAS - 1)) / float(CANTIDAD_ESTRELLAS)
	)
	if tamano_estrella <= 0.0:
		return
	var ancho_total: float = (
		tamano_estrella * float(CANTIDAD_ESTRELLAS)
		+ separacion * float(CANTIDAD_ESTRELLAS - 1)
	)
	var inicio_x: float = (size.x - ancho_total) * 0.5
	for indice: int in range(CANTIDAD_ESTRELLAS):
		var centro: Vector2 = Vector2(
			inicio_x + float(indice) * (tamano_estrella + separacion) + tamano_estrella * 0.5,
			size.y * 0.5
		)
		var poligono: PackedVector2Array = _crear_poligono_estrella(
			centro,
			tamano_estrella * 0.48,
			tamano_estrella * 0.22
		)
		draw_colored_polygon(poligono, COLOR_ESTRELLA_VACIA)
		var fraccion: float = clampf(puntuacion - float(indice), 0.0, 1.0)
		if fraccion >= 1.0:
			draw_colored_polygon(poligono, COLOR_ESTRELLA_LLENA)
		elif fraccion >= 0.5:
			var mitad_izquierda: PackedVector2Array = _recortar_mitad_izquierda(
				poligono,
				centro.x
			)
			if mitad_izquierda.size() >= 3:
				draw_colored_polygon(mitad_izquierda, COLOR_ESTRELLA_LLENA)
		var contorno: PackedVector2Array = poligono.duplicate()
		contorno.append(poligono[0])
		draw_polyline(contorno, COLOR_CONTORNO, 2.0, true)


func _crear_poligono_estrella(
	centro: Vector2,
	radio_exterior: float,
	radio_interior: float
) -> PackedVector2Array:
	var puntos: PackedVector2Array = PackedVector2Array()
	for indice: int in range(10):
		var angulo: float = -PI * 0.5 + float(indice) * PI / 5.0
		var radio: float = radio_exterior if indice % 2 == 0 else radio_interior
		puntos.append(centro + Vector2(cos(angulo), sin(angulo)) * radio)
	return puntos


func _recortar_mitad_izquierda(
	poligono: PackedVector2Array,
	limite_x: float
) -> PackedVector2Array:
	var recortado: PackedVector2Array = PackedVector2Array()
	for indice: int in range(poligono.size()):
		var actual: Vector2 = poligono[indice]
		var siguiente: Vector2 = poligono[(indice + 1) % poligono.size()]
		var actual_dentro: bool = actual.x <= limite_x
		var siguiente_dentro: bool = siguiente.x <= limite_x
		if actual_dentro and siguiente_dentro:
			recortado.append(siguiente)
		elif actual_dentro and not siguiente_dentro:
			recortado.append(_interseccion_vertical(actual, siguiente, limite_x))
		elif not actual_dentro and siguiente_dentro:
			recortado.append(_interseccion_vertical(actual, siguiente, limite_x))
			recortado.append(siguiente)
	return recortado


func _interseccion_vertical(
	inicio: Vector2,
	fin: Vector2,
	limite_x: float
) -> Vector2:
	var ancho: float = fin.x - inicio.x
	if is_zero_approx(ancho):
		return Vector2(limite_x, inicio.y)
	var proporcion: float = (limite_x - inicio.x) / ancho
	return Vector2(limite_x, lerpf(inicio.y, fin.y, proporcion))
