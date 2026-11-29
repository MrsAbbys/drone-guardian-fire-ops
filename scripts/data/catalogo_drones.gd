extends RefCounted
class_name CatalogoDrones

const MODELOS: Array[Dictionary] = [
	{
		"id": "dji_agras_t40f",
		"nombre_key": "DRONE_DJI_T40F_NAME",
		"descripcion_key": "DRONE_DJI_T40F_DESCRIPTION",
		"desbloqueo_puntos": 0,
		"capacidad_tanque": 50.0,
		"velocidad_max": 36.0,
		"largo_manguera": 12.0,
	},
	{
		"id": "ehang_216f",
		"nombre_key": "DRONE_EHANG_216F_NAME",
		"descripcion_key": "DRONE_EHANG_216F_DESCRIPTION",
		"desbloqueo_puntos": 1000,
		"capacidad_tanque": 150.0,
		"velocidad_max": 55.0,
		"largo_manguera": 25.0,
	},
	{
		"id": "walkera_v1100",
		"nombre_key": "DRONE_WALKERA_V1100_NAME",
		"descripcion_key": "DRONE_WALKERA_V1100_DESCRIPTION",
		"desbloqueo_puntos": 2500,
		"capacidad_tanque": 220.0,
		"velocidad_max": 45.0,
		"largo_manguera": 50.0,
	},
	{
		"id": "guofei_x1200",
		"nombre_key": "DRONE_GUOFEI_X1200_NAME",
		"descripcion_key": "DRONE_GUOFEI_X1200_DESCRIPTION",
		"desbloqueo_puntos": 5000,
		"capacidad_tanque": 300.0,
		"velocidad_max": 65.0,
		"largo_manguera": 60.0,
	},
]


static func obtener_modelos() -> Array[Dictionary]:
	var modelos: Array[Dictionary] = []
	for modelo: Dictionary in MODELOS:
		modelos.append(modelo.duplicate(true))
	return modelos


static func obtener_modelo(id: String) -> Dictionary:
	for modelo: Dictionary in MODELOS:
		if str(modelo["id"]) == id:
			return modelo.duplicate(true)
	return {}


static func esta_desbloqueado(id: String, puntos: int) -> bool:
	var modelo: Dictionary = obtener_modelo(id)
	return (
		not modelo.is_empty()
		and puntos >= int(modelo["desbloqueo_puntos"])
	)
