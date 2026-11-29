extends Node

const CATALOGO_DRONES = preload("res://scripts/data/catalogo_drones.gd")
const RUTA_PROGRESO: String = "user://progreso_piloto.cfg"
const SECCION_PILOTO: String = "piloto"
const DRON_INICIAL_ID: String = "dji_agras_t40f"

var puntos_totales: int = 0
var dron_equipado_id: String = DRON_INICIAL_ID


func _ready() -> void:
	_cargar_progreso()


func _cargar_progreso() -> void:
	var archivo: ConfigFile = ConfigFile.new()
	var error_carga: Error = archivo.load(RUTA_PROGRESO)
	if error_carga == ERR_FILE_NOT_FOUND:
		_guardar_progreso()
		return
	if error_carga != OK:
		push_error("No se pudo cargar el progreso del piloto (error %d)." % error_carga)
		return

	var puntos_guardados: Variant = archivo.get_value(
		SECCION_PILOTO,
		"puntos_totales",
		0
	)
	if typeof(puntos_guardados) != TYPE_INT:
		push_error("El archivo de progreso contiene puntos totales inválidos.")
		return
	puntos_totales = maxi(int(puntos_guardados), 0)

	var dron_guardado: Variant = archivo.get_value(
		SECCION_PILOTO,
		"dron_equipado_id",
		DRON_INICIAL_ID
	)
	if typeof(dron_guardado) != TYPE_STRING:
		push_error("El archivo de progreso contiene un identificador de dron inválido.")
		return
	var id_guardado: String = str(dron_guardado)
	if not CATALOGO_DRONES.esta_desbloqueado(id_guardado, puntos_totales):
		push_warning("El dron guardado no está desbloqueado; se equipa el DJI Agras T40-F.")
		dron_equipado_id = DRON_INICIAL_ID
		_guardar_progreso()
		return
	dron_equipado_id = id_guardado


func registrar_puntos(cantidad: int) -> int:
	if cantidad <= 0:
		return puntos_totales
	var puntos_anteriores: int = puntos_totales
	puntos_totales += cantidad
	if not _guardar_progreso():
		puntos_totales = puntos_anteriores
	return puntos_totales


func equipar_dron(id: String) -> bool:
	if not CATALOGO_DRONES.esta_desbloqueado(id, puntos_totales):
		push_warning("No se puede equipar el dron '%s': está bloqueado o no existe." % id)
		return false
	var id_anterior: String = dron_equipado_id
	dron_equipado_id = id
	if not _guardar_progreso():
		dron_equipado_id = id_anterior
		return false
	return true


func obtener_dron_equipado() -> Dictionary:
	return CATALOGO_DRONES.obtener_modelo(dron_equipado_id)


func _guardar_progreso() -> bool:
	var archivo: ConfigFile = ConfigFile.new()
	archivo.set_value(SECCION_PILOTO, "puntos_totales", puntos_totales)
	archivo.set_value(SECCION_PILOTO, "dron_equipado_id", dron_equipado_id)
	var error_guardado: Error = archivo.save(RUTA_PROGRESO)
	if error_guardado != OK:
		push_error("No se pudo guardar el progreso del piloto (error %d)." % error_guardado)
		return false
	return true
