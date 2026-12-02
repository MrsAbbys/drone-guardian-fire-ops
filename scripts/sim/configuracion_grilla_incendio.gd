extends Resource
class_name ConfiguracionGrillaIncendio

const CONFIGURACION_VIENTO_DEFAULT: Resource = preload("res://resources/sim/viento_rachas.tres")

@export var origen: Vector2 = Vector2(-600.0, -600.0)
@export var tamano_celdas: Vector2i = Vector2i(600, 600)
@export var centro_foco: Vector2 = Vector2(55.0, -120.0)
@export var centros_foco_iniciales: Array[Vector3] = []
@export_range(1.0, 300.0, 0.5) var radio_foco: float = 65.0
@export_range(1, 30, 1) var cantidad_celdas_foco_inicial: int = 5
@export_range(10.0, 250.0, 1.0) var agua_por_celda_extincion: float = 100.0
@export_range(0.5, 20.0, 0.1) var duracion_etapa_calentamiento: float = 5.0
@export_range(0.0, 60.0, 0.5) var duracion_enfriamiento_agua: float = 18.0
@export_range(0.0, 50.0, 0.5) var radio_salto_chispas: float = 24.0
@export_range(0.5, 60.0, 0.5) var intervalo_chispas_min: float = 6.0
@export_range(0.5, 60.0, 0.5) var intervalo_chispas_max: float = 10.0
@export_range(0.01, 1.0, 0.01) var probabilidad_salto_chispa: float = 0.45
@export_range(0.0, 0.2, 0.005) var factor_deriva_dron: float = 0.0
@export_range(1.0, 4.0, 0.1) var factor_viento_fuego_maximo: float = 2.0
@export_range(0.0, 120.0, 0.5) var retardo_propagacion: float = 0.0
@export_range(0.1, 3.0, 0.05) var velocidad_propagacion: float = 1.5
@export_range(1.0, 40.0, 0.5) var radio_nucleo_arbol: float = 5.0
@export_range(1.0, 50.0, 0.5) var radio_combustible_arbol: float = 12.0
@export_enum("Bosque seco:0", "Pastizal:1", "Vivienda:2", "Sin combustible:3") var tipo_combustible_base: int = 3
@export_range(0.0, 1000.0, 1.0) var combustible_base: float = 0.0
@export_range(1.0, 1000.0, 1.0) var combustible_bosque: float = 100.0
@export_range(1.0, 1000.0, 1.0) var combustible_pastizal: float = 40.0
@export_range(1.0, 1000.0, 1.0) var combustible_vivienda: float = 120.0
@export_range(1.0, 100.0, 1.0) var porcentaje_derrota: float = 70.0
@export_range(-1, 3, 1) var tipo_objetivo_derrota: int = -1
@export_range(0, 100000, 100) var bono_cero_perdidas: int = 1000
@export_range(0.0, 100.0, 0.5) var ancho_lineas_sin_combustible: float = 0.0
@export var lineas_sin_combustible: Array[Vector4] = []
@export var zonas_sin_combustible: Array[Vector3] = []
@export var zonas_vivienda: Array[Vector3] = []
@export var objetivos_criticos: Array[Resource] = []
@export var zona_viento_erratico: Vector3 = Vector3.ZERO
@export_range(0.0, 180.0, 1.0) var amplitud_viento_erratico_grados: float = 0.0
@export var configuracion_viento: Resource = CONFIGURACION_VIENTO_DEFAULT
@export var perfil_bosque_seco: Resource
@export var perfil_pastizal: Resource
@export var perfil_vivienda: Resource
@export var perfil_sin_combustible: Resource


func obtener_centros_foco_iniciales() -> Array[Vector3]:
	if not centros_foco_iniciales.is_empty():
		return centros_foco_iniciales.duplicate()
	return [Vector3(centro_foco.x, 0.0, centro_foco.y)]
