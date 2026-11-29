extends Node3D

const PALETA := preload("res://scripts/world/paleta.gd")
const DENSIDAD_NIEBLA_CLARA: float = 0.00045

@export_group("Paleta del escenario")
@export var clear_top_color: Color = Color("#397db8")
@export var clear_horizon_color: Color = Color("#dceafa")
@export var clear_ground_color: Color = PALETA.PASTO
@export var clear_fog_color: Color = Color("#d8e8f4")
@export var clear_sun_color: Color = Color("#ffedca")
@export var color_sol_tras_incendio: Color = Color(1.0, 0.91, 0.74, 1.0)
@export_range(0.0, 0.02, 0.0001) var densidad_niebla_clara: float = DENSIDAD_NIEBLA_CLARA
@export_range(0.0, 1500.0, 10.0) var fog_depth_end_override: float = 0.0
@export_range(0.1, 3.0, 0.01) var clear_ambient_energy: float = 0.58
@export_range(0.1, 3.0, 0.01) var clear_sun_energy: float = 0.95
@export_range(0.0, 2.0, 0.01) var intensidad_resplandor: float = 0.04
@export_range(0.0, 2.0, 0.01) var fuerza_resplandor: float = 0.12

@export_group("Zona del incendio")
@export var centro_incendio: Vector3 = Vector3(55.0, 60.0, -120.0)
@export_range(50.0, 300.0, 1.0) var radio_zona: float = 155.0
@export_range(0.0, 0.02, 0.0001) var densidad_niebla_incendio: float = 0.0045
@export var color_niebla_incendio: Color = Color(0.48, 0.39, 0.34, 1.0)
@export_range(0.1, 10.0, 0.1) var duracion_transicion: float = 3.2

@export_group("Cielo y nubes")
@export var crear_nubes: bool = true
@export_range(1.0, 30.0, 0.5) var velocidad_nubes: float = 2.0

var world_environment: WorldEnvironment
var environment: Environment
var sky_material: ProceduralSkyMaterial
var sun: DirectionalLight3D
var ambient_tween: Tween
var is_in_fire_zone: bool = false
var cloud_roots: Array[Node3D] = []
var cloud_directions: Array[float] = []
var cloud_material: StandardMaterial3D
var lluvia: GPUParticles3D
var direccion_viento: Vector2 = Vector2.RIGHT
var velocidad_viento: float = 0.0

func _ready() -> void:
	world_environment = get_tree().root.find_child("WorldEnvironment", true, false) as WorldEnvironment
	sun = get_tree().root.find_child("SunLight", true, false) as DirectionalLight3D
	if not is_instance_valid(world_environment) or not is_instance_valid(world_environment.environment):
		push_error("MapAtmosphere requiere un WorldEnvironment con Environment asignado.")
		return
	environment = world_environment.environment
	add_to_group("map_atmosphere")
	GraphicsSettings.calidad_cambiada.connect(_aplicar_perfil_calidad)
	FireGridServer.viento_cambiado.connect(_al_cambiar_viento)
	var viento_actual := FireGridServer.obtener_viento()
	if viento_actual.length_squared() > 0.0:
		_al_cambiar_viento(viento_actual.normalized(), viento_actual.length())
	if (
		is_instance_valid(environment.sky)
		and environment.sky.sky_material is ProceduralSkyMaterial
	):
		sky_material = environment.sky.sky_material as ProceduralSkyMaterial
		sky_material.sky_top_color = clear_top_color
		sky_material.sky_horizon_color = clear_horizon_color
		sky_material.ground_horizon_color = clear_ground_color
	if is_instance_valid(sun):
		sun.light_color = clear_sun_color
	_configure_clear_weather()
	_aplicar_perfil_calidad(GraphicsSettings.calidad_actual)
	_create_fire_zone()
	if crear_nubes:
		_create_clouds()
	_create_rain_effect()

func _process(delta: float) -> void:
	if is_instance_valid(lluvia):
		var camara: Camera3D = get_viewport().get_camera_3d()
		if is_instance_valid(camara):
			lluvia.global_position = camara.global_position + Vector3(0.0, 20.0, 0.0)
	for index in range(cloud_roots.size() - 1, -1, -1):
		var cloud := cloud_roots[index]
		if not is_instance_valid(cloud) or cloud.is_queued_for_deletion():
			cloud_roots.remove_at(index)
			cloud_directions.remove_at(index)
			continue
		var avance := velocidad_nubes * cloud_directions[index] * velocidad_viento / 8.3 * delta
		cloud.position.x += direccion_viento.x * avance
		cloud.position.z += direccion_viento.y * avance
		if cloud.position.x > 620.0:
			cloud.position.x = -620.0
		elif cloud.position.x < -620.0:
			cloud.position.x = 620.0
		if cloud.position.z > 620.0:
			cloud.position.z = -620.0
		elif cloud.position.z < -620.0:
			cloud.position.z = 620.0

func _exit_tree() -> void:
	if FireGridServer.viento_cambiado.is_connected(_al_cambiar_viento):
		FireGridServer.viento_cambiado.disconnect(_al_cambiar_viento)
	if GraphicsSettings.calidad_cambiada.is_connected(_aplicar_perfil_calidad):
		GraphicsSettings.calidad_cambiada.disconnect(_aplicar_perfil_calidad)
	if is_instance_valid(ambient_tween) and ambient_tween.is_running():
		ambient_tween.kill()
	ambient_tween = null
	cloud_roots.clear()
	cloud_directions.clear()
	world_environment = null
	environment = null
	sky_material = null
	cloud_material = null
	lluvia = null
	sun = null

func _al_cambiar_viento(nueva_direccion: Vector2, nueva_velocidad: float) -> void:
	if nueva_direccion.length_squared() > 0.0:
		direccion_viento = nueva_direccion.normalized()
	velocidad_viento = maxf(nueva_velocidad, 0.0)

func aplicar_clima_real(codigo_clima: int) -> void:
	var llueve: bool = (
		(codigo_clima >= 51 and codigo_clima <= 67)
		or (codigo_clima >= 80 and codigo_clima <= 82)
		or codigo_clima >= 95
	)
	if is_instance_valid(lluvia):
		lluvia.emitting = llueve
	var fog_target: float = 0.00035
	var ambient_target: float = 0.58
	var sun_target: float = 0.95
	match codigo_clima:
		0, 1:
			clear_top_color = Color("#397db8")
			clear_horizon_color = Color("#dceafa")
			clear_ground_color = Color("#9ab177")
			clear_fog_color = Color("#d8e8f4")
			clear_sun_color = Color("#ffedca")
			fog_target = 0.00035
			ambient_target = 0.58
			sun_target = 0.95
			if is_instance_valid(cloud_material):
				cloud_material.albedo_color = Color("#edf3f7")
		2, 3, 45, 48, 71, 73, 75, 77, 85, 86:
			clear_top_color = Color("#6587a7")
			clear_horizon_color = Color("#c2d0dc")
			clear_ground_color = Color("#89967b")
			clear_fog_color = Color("#bdcbd5")
			clear_sun_color = Color("#e4e6e5")
			fog_target = 0.00075
			ambient_target = 0.48
			sun_target = 0.68
			if is_instance_valid(cloud_material):
				cloud_material.albedo_color = Color("#bfc8cf")
		_:
			clear_top_color = Color("#536b82")
			clear_horizon_color = Color("#a8b7c5")
			clear_ground_color = Color("#767e6f")
			clear_fog_color = Color("#aab8c4")
			clear_sun_color = Color("#d5d9dc")
			fog_target = 0.001
			ambient_target = 0.40
			sun_target = 0.52
			if is_instance_valid(cloud_material):
				cloud_material.albedo_color = Color("#9eabb5")
	color_sol_tras_incendio = clear_sun_color
	densidad_niebla_clara = fog_target
	clear_ambient_energy = ambient_target
	clear_sun_energy = sun_target
	if not is_instance_valid(environment) or is_in_fire_zone:
		return
	if is_instance_valid(ambient_tween) and ambient_tween.is_running():
		ambient_tween.kill()
	ambient_tween = create_tween().set_parallel(true)
	ambient_tween.tween_property(environment, "fog_density", fog_target, duracion_transicion)
	ambient_tween.tween_property(
		environment,
		"fog_light_color",
		clear_fog_color,
		duracion_transicion
	)
	ambient_tween.tween_property(
		environment,
		"ambient_light_energy",
		ambient_target,
		duracion_transicion
	)
	if is_instance_valid(sky_material):
		ambient_tween.tween_property(
			sky_material,
			"sky_top_color",
			clear_top_color,
			duracion_transicion
		)
		ambient_tween.tween_property(
			sky_material,
			"sky_horizon_color",
			clear_horizon_color,
			duracion_transicion
		)
		ambient_tween.tween_property(
			sky_material,
			"ground_horizon_color",
			clear_ground_color,
			duracion_transicion
		)
	if is_instance_valid(sun):
		ambient_tween.tween_property(sun, "light_energy", sun_target, duracion_transicion)
		ambient_tween.tween_property(sun, "light_color", clear_sun_color, duracion_transicion)

func _configure_clear_weather() -> void:
	environment.background_mode = Environment.BG_SKY
	environment.fog_enabled = true
	environment.fog_light_color = clear_fog_color
	environment.fog_density = densidad_niebla_clara
	environment.ambient_light_energy = clear_ambient_energy
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 0.85
	environment.glow_enabled = true
	environment.glow_intensity = intensidad_resplandor
	environment.glow_strength = fuerza_resplandor
	if is_instance_valid(sky_material):
		sky_material.sky_top_color = clear_top_color
		sky_material.sky_horizon_color = clear_horizon_color
		sky_material.ground_horizon_color = clear_ground_color
	if is_instance_valid(sun):
		sun.light_color = clear_sun_color
		sun.shadow_enabled = true

func _aplicar_perfil_calidad(calidad: int) -> void:
	var perfil := GraphicsSettings.obtener_perfil(calidad)
	if perfil.is_empty():
		return
	densidad_niebla_incendio = float(perfil["fog_density"])
	if is_instance_valid(environment):
		var profundidad_niebla: float = float(perfil["fog_depth_end"])
		if fog_depth_end_override > 0.0:
			profundidad_niebla = maxf(
				profundidad_niebla,
				fog_depth_end_override
			)
		environment.fog_depth_end = profundidad_niebla
		environment.fog_density = (
			densidad_niebla_incendio if is_in_fire_zone else densidad_niebla_clara
		)
	if is_instance_valid(sun):
		sun.shadow_enabled = bool(perfil["shadow_enabled"])
		sun.directional_shadow_max_distance = float(perfil["directional_shadow_max_distance"])
		sun.directional_shadow_mode = int(perfil["directional_shadow_mode"])

func _create_fire_zone() -> void:
	var area := Area3D.new()
	area.name = "ZonaAmbienteIncendio"
	area.position = centro_incendio
	area.collision_layer = 0
	area.collision_mask = 1
	area.monitoring = true
	add_child(area)
	var collision := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radio_zona
	shape.height = 420.0
	collision.shape = shape
	area.add_child(collision)
	area.body_entered.connect(_on_body_entered)
	area.body_exited.connect(_on_body_exited)
	area.set_meta("drone_area", true)
	call_deferred("_sync_overlapping_bodies", area)

func _sync_overlapping_bodies(area: Area3D) -> void:
	if not is_instance_valid(area):
		return
	for body in area.get_overlapping_bodies():
		_on_body_entered(body)

func _on_body_entered(body: Node3D) -> void:
	if is_instance_valid(body) and not body.is_queued_for_deletion() and body.is_in_group("jugador"):
		_set_fire_ambience(true)

func _on_body_exited(body: Node3D) -> void:
	if is_instance_valid(body) and body.is_in_group("jugador"):
		_set_fire_ambience(false)

func _set_fire_ambience(active: bool) -> void:
	if is_in_fire_zone == active or not is_instance_valid(environment):
		return
	is_in_fire_zone = active
	if is_instance_valid(ambient_tween) and ambient_tween.is_running():
		ambient_tween.kill()
	ambient_tween = create_tween().set_parallel(true)
	var target_fog := densidad_niebla_incendio if active else densidad_niebla_clara
	var target_fog_color := color_niebla_incendio if active else clear_fog_color
	var target_ambient := 0.46 if active else clear_ambient_energy
	ambient_tween.tween_property(environment, "fog_density", target_fog, duracion_transicion)
	ambient_tween.tween_property(environment, "fog_light_color", target_fog_color, duracion_transicion)
	ambient_tween.tween_property(environment, "ambient_light_energy", target_ambient, duracion_transicion)
	if is_instance_valid(sky_material):
		var fire_top := Color(0.43, 0.47, 0.52, 1.0) if active else clear_top_color
		var fire_horizon := Color(0.72, 0.55, 0.43, 1.0) if active else clear_horizon_color
		var fire_ground := Color(0.42, 0.36, 0.33, 1.0) if active else clear_ground_color
		ambient_tween.tween_property(sky_material, "sky_top_color", fire_top, duracion_transicion)
		ambient_tween.tween_property(sky_material, "sky_horizon_color", fire_horizon, duracion_transicion)
		ambient_tween.tween_property(sky_material, "ground_horizon_color", fire_ground, duracion_transicion)
	if is_instance_valid(sun):
		ambient_tween.tween_property(sun, "light_energy", 0.72 if active else clear_sun_energy, duracion_transicion)
		var color_objetivo_sol: Color = (
			Color(0.82, 0.62, 0.48, 1.0) if active else color_sol_tras_incendio
		)
		ambient_tween.tween_property(
			sun,
			"light_color",
			color_objetivo_sol,
			duracion_transicion
		)

func _create_clouds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 34592
	cloud_material = StandardMaterial3D.new()
	cloud_material.albedo_color = Color("#e5e9e4")
	cloud_material.roughness = 1.0
	var cloud_mesh := SphereMesh.new()
	cloud_mesh.radial_segments = 8
	cloud_mesh.rings = 5
	for cloud_index in range(10):
		var cloud := Node3D.new()
		cloud.name = "NubeLowPoly_%02d" % cloud_index
		cloud.position = Vector3(
			rng.randf_range(-600.0, 600.0),
			rng.randf_range(105.0, 155.0),
			rng.randf_range(-560.0, 560.0)
		)
		add_child(cloud)
		var puffs := rng.randi_range(3, 5)
		for puff_index in range(puffs):
			var puff := MeshInstance3D.new()
			puff.mesh = cloud_mesh
			puff.material_override = cloud_material
			puff.position = Vector3(
				rng.randf_range(-7.0, 7.0),
				rng.randf_range(-1.5, 1.5),
				rng.randf_range(-4.0, 4.0)
			)
			var size := rng.randf_range(4.5, 8.0)
			puff.scale = Vector3(size * 1.4, size * 0.55, size)
			cloud.add_child(puff)
		cloud_roots.append(cloud)
		cloud_directions.append(rng.randf_range(0.65, 1.0))

func _create_rain_effect() -> void:
	lluvia = GPUParticles3D.new()
	lluvia.name = "LluviaLigera"
	lluvia.amount = 420
	lluvia.amount_ratio = 0.28
	lluvia.lifetime = 1.8
	lluvia.preprocess = 1.8
	lluvia.emitting = false
	lluvia.visibility_aabb = AABB(Vector3(-48.0, -20.0, -48.0), Vector3(96.0, 60.0, 96.0))
	var proceso: ParticleProcessMaterial = ParticleProcessMaterial.new()
	proceso.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proceso.emission_box_extents = Vector3(45.0, 0.1, 45.0)
	proceso.direction = Vector3(0.0, -1.0, 0.0)
	proceso.spread = 5.0
	proceso.initial_velocity_min = 13.0
	proceso.initial_velocity_max = 17.0
	proceso.gravity = Vector3(0.0, -1.0, 0.0)
	lluvia.process_material = proceso
	var gota: QuadMesh = QuadMesh.new()
	gota.size = Vector2(0.035, 0.65)
	var material_gota: StandardMaterial3D = StandardMaterial3D.new()
	material_gota.albedo_color = Color(0.67, 0.81, 0.93, 0.48)
	material_gota.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material_gota.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material_gota.cull_mode = BaseMaterial3D.CULL_DISABLED
	gota.material = material_gota
	lluvia.draw_pass_1 = gota
	add_child(lluvia)
