extends Node3D

const PALETA := preload("res://scripts/world/paleta.gd")
const SEMILLA_TERRENO: int = 481516
const CRESTA_OESTE_X: float = -360.0
const CRESTA_ESTE_X: float = 245.0
const CENTRO_VALLE_X: float = -75.0
const ANCHO_FONDO_CAUCE: float = 8.0
const SOLAPAMIENTO_LATERAL_RIO: float = 4.0
const ANCHO_RIO: float = ANCHO_FONDO_CAUCE + SOLAPAMIENTO_LATERAL_RIO * 2.0
const ANCHO_EXCAVACION_CAUCE: float = ANCHO_RIO + 4.0
const PROFUNDIDAD_CAUCE_RIO: float = 1.8
const ALTURA_AGUA_RIO: float = 1.1
const SECCIONES_RIO_ANCHO: int = 8
const POSICIONES_QUEBRADAS: Array[float] = [-470.0, -235.0, 0.0, 235.0, 470.0]

@export var terrain_size: Vector2 = Vector2(1400, 1400)
@export var mountain_height: float = 155.0
@export var block_step: float = 3.0

const TERRAIN_SUBDIVISIONS := 160
var ground_height_grid: Array[float] = []
var ground_grid_width: int = 0
var ground_grid_cells: int = 0
var positive_diagonal: bool = false
var terrain_noise: FastNoiseLite = FastNoiseLite.new()

func _ready() -> void:
	_configurar_ruido_terreno()
	generate_voxel_terrain()

func generate_voxel_terrain() -> void:
	var plane_mesh = PlaneMesh.new()
	plane_mesh.size = terrain_size
	plane_mesh.subdivide_width = TERRAIN_SUBDIVISIONS
	plane_mesh.subdivide_depth = TERRAIN_SUBDIVISIONS
	
	var surface_tool = SurfaceTool.new()
	surface_tool.create_from(plane_mesh, 0)
	var data = surface_tool.commit_to_arrays()
	var vertices = data[Mesh.ARRAY_VERTEX]
	var base_indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var colors := PackedColorArray()
	ground_grid_width = roundi(sqrt(float(vertices.size())))
	ground_grid_cells = ground_grid_width - 1
	if ground_grid_width * ground_grid_width != vertices.size() or ground_grid_cells < 1:
		push_error("No se pudo determinar la cuadrícula del terreno.")
		return
	var grid_width := ground_grid_width
	var grid_step_x := terrain_size.x / float(ground_grid_cells)
	var grid_step_z := terrain_size.y / float(ground_grid_cells)
	ground_height_grid.resize(grid_width * grid_width)
	
	for i in range(vertices.size()):
		var v: Vector3 = vertices[i]
		var ridge_west: float = _perfil_cresta(v.x, CRESTA_OESTE_X, v.z)
		var ridge_east: float = _perfil_cresta(v.x, CRESTA_ESTE_X, v.z)
		var ridge_profile: float = maxf(ridge_west, ridge_east)
		var valley_profile: float = exp(-pow((v.x - CENTRO_VALLE_X) / 190.0, 2.0))
		var ridge_height: float = ridge_profile * mountain_height * (1.0 - 0.72 * valley_profile)
		var noise_amplitude: float = 2.0 + ridge_profile * 11.0
		var terrain_variation: float = terrain_noise.get_noise_2d(v.x, v.z) * noise_amplitude
		var gully_cut: float = _profundidad_quebradas(v, ridge_profile)
		var raw_elev: float = maxf(
			ridge_height + terrain_variation - gully_cut,
			0.0
		)

		var dist_to_base: float = Vector2(v.x - (-120.0), v.z - 40.0).length()
		var base_flatten = clamp((dist_to_base - 28.0) / 22.0, 0.0, 1.0)

		var stepped_elev = floor(raw_elev / block_step) * block_step
		var river_cut: float = _profundidad_cauce_rio(v.x, v.z)
		v.y = maxf(stepped_elev * base_flatten - river_cut, 0.0)
		vertices[i] = v
		var grid_x := clampi(roundi((v.x + terrain_size.x * 0.5) / grid_step_x), 0, ground_grid_cells)
		var grid_z := clampi(roundi((v.z + terrain_size.y * 0.5) / grid_step_z), 0, ground_grid_cells)
		ground_height_grid[grid_z * grid_width + grid_x] = v.y
		var height_ratio := clampf(v.y / maxf(mountain_height, 1.0), 0.0, 1.0)
		colors.append(PALETA.PASTO.lerp(PALETA.PASTO_OSCURO, height_ratio * 0.35))

	positive_diagonal = _uses_positive_diagonal(vertices, base_indices)
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_COLOR] = colors
	
	var final_mesh = ArrayMesh.new()
	final_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	surface_tool.clear()
	surface_tool.create_from(final_mesh, 0)
	surface_tool.deindex()
	surface_tool.generate_normals()
	var calculated_mesh = surface_tool.commit()
	
	var mesh_inst = $TerrainMesh
	if mesh_inst:
		calculated_mesh.surface_set_material(0, _crear_material_terreno())
		mesh_inst.mesh = calculated_mesh
		
	var col_shape = $TerrainCollision
	if col_shape:
		col_shape.shape = calculated_mesh.create_trimesh_shape()
	_crear_rio()
	_crear_camino_valle()

func _configurar_ruido_terreno() -> void:
	terrain_noise.seed = SEMILLA_TERRENO
	terrain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	terrain_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	terrain_noise.fractal_octaves = 5
	terrain_noise.frequency = 0.0022

func _perfil_cresta(posicion_x: float, centro_x: float, posicion_z: float) -> float:
	var centro_desviado: float = (
		centro_x
		+ sin(posicion_z * 0.0016) * 34.0
		+ terrain_noise.get_noise_2d(centro_x, posicion_z) * 16.0
	)
	var desplazamiento: float = posicion_x - centro_desviado
	var ancho_ladera: float = 390.0 if desplazamiento < 0.0 else 205.0
	return exp(-pow(desplazamiento / ancho_ladera, 2.0))

func _profundidad_quebradas(posicion: Vector3, perfil_cresta: float) -> float:
	var distancia_valle: float = absf(posicion.x - CENTRO_VALLE_X)
	var influencia_ladera: float = clampf(distancia_valle / 110.0, 0.0, 1.0)
	var profundidad_total: float = 0.0
	for indice: int in range(POSICIONES_QUEBRADAS.size()):
		var z_base: float = POSICIONES_QUEBRADAS[indice]
		var ondulacion: float = (
			sin(posicion.x * 0.003 + float(indice) * 1.1) * 42.0
			+ terrain_noise.get_noise_2d(posicion.x + float(indice) * 137.0, z_base) * 24.0
		)
		var distancia_quebrada: float = posicion.z - z_base - ondulacion
		var perfil_quebrada: float = exp(-pow(distancia_quebrada / 34.0, 2.0))
		profundidad_total += perfil_quebrada * perfil_cresta * influencia_ladera * 22.0
	return minf(profundidad_total, 34.0)

func _centro_rio_x(posicion_z: float) -> float:
	var meandro_suave: float = sin(posicion_z * 0.0024) * 44.0
	var meandro_ruidoso: float = terrain_noise.get_noise_2d(posicion_z + 1700.0, 315.0) * 22.0
	return CENTRO_VALLE_X + meandro_suave + meandro_ruidoso

func _profundidad_cauce_rio(posicion_x: float, posicion_z: float) -> float:
	var distancia: float = absf(posicion_x - _centro_rio_x(posicion_z))
	var semiancho_fondo: float = ANCHO_FONDO_CAUCE * 0.5
	var semiancho_cauce: float = ANCHO_EXCAVACION_CAUCE * 0.5
	if distancia <= semiancho_fondo:
		return PROFUNDIDAD_CAUCE_RIO
	if distancia >= semiancho_cauce:
		return 0.0
	var transicion: float = clampf(
		(distancia - semiancho_fondo) / (semiancho_cauce - semiancho_fondo),
		0.0,
		1.0
	)
	var curva_suave: float = transicion * transicion * (3.0 - 2.0 * transicion)
	return PROFUNDIDAD_CAUCE_RIO * (1.0 - curva_suave)

func get_river_center_x(posicion_z: float) -> float:
	return _centro_rio_x(posicion_z)

func get_river_width() -> float:
	return ANCHO_RIO

func get_river_surface_y(posicion_z: float) -> float:
	var centro_x: float = _centro_rio_x(posicion_z)
	return get_ground_height_at(centro_x, posicion_z) + ALTURA_AGUA_RIO

func _crear_rio() -> void:
	var surface_tool: SurfaceTool = SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cantidad_segmentos: int = maxi(1, ceili(terrain_size.y / 10.0))
	var inicio_z: float = -terrain_size.y * 0.5
	var paso_z: float = terrain_size.y / float(cantidad_segmentos)
	var semiancho_rio: float = ANCHO_RIO * 0.5
	for indice: int in range(cantidad_segmentos):
		var z0: float = inicio_z + float(indice) * paso_z
		var z1: float = z0 + paso_z
		var x0: float = _centro_rio_x(z0)
		var x1: float = _centro_rio_x(z1)
		var fondo_centro0: float = get_ground_height_at(x0, z0)
		var fondo_centro1: float = get_ground_height_at(x1, z1)
		for seccion: int in range(SECCIONES_RIO_ANCHO):
			var fraccion0: float = float(seccion) / float(SECCIONES_RIO_ANCHO)
			var fraccion1: float = float(seccion + 1) / float(SECCIONES_RIO_ANCHO)
			var x_izquierda0: float = x0 - semiancho_rio + fraccion0 * ANCHO_RIO
			var x_derecha0: float = x0 - semiancho_rio + fraccion1 * ANCHO_RIO
			var x_izquierda1: float = x1 - semiancho_rio + fraccion0 * ANCHO_RIO
			var x_derecha1: float = x1 - semiancho_rio + fraccion1 * ANCHO_RIO
			var terreno_izquierda0: float = get_ground_height_at(x_izquierda0, z0)
			var terreno_derecha0: float = get_ground_height_at(x_derecha0, z0)
			var terreno_izquierda1: float = get_ground_height_at(x_izquierda1, z1)
			var terreno_derecha1: float = get_ground_height_at(x_derecha1, z1)
			var agua_izquierda0: Vector3 = Vector3(
				x_izquierda0,
				minf(terreno_izquierda0, fondo_centro0) + ALTURA_AGUA_RIO,
				z0
			)
			var agua_derecha0: Vector3 = Vector3(
				x_derecha0,
				minf(terreno_derecha0, fondo_centro0) + ALTURA_AGUA_RIO,
				z0
			)
			var agua_izquierda1: Vector3 = Vector3(
				x_izquierda1,
				minf(terreno_izquierda1, fondo_centro1) + ALTURA_AGUA_RIO,
				z1
			)
			var agua_derecha1: Vector3 = Vector3(
				x_derecha1,
				minf(terreno_derecha1, fondo_centro1) + ALTURA_AGUA_RIO,
				z1
			)
			surface_tool.add_vertex(agua_izquierda0)
			surface_tool.add_vertex(agua_izquierda1)
			surface_tool.add_vertex(agua_derecha0)
			surface_tool.add_vertex(agua_derecha0)
			surface_tool.add_vertex(agua_izquierda1)
			surface_tool.add_vertex(agua_derecha1)
	surface_tool.generate_normals()
	var rio: MeshInstance3D = MeshInstance3D.new()
	rio.name = "RioDelValle"
	rio.mesh = surface_tool.commit()
	rio.material_override = _crear_material_rio()
	rio.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rio)
	_crear_espuma_rio()

func _crear_espuma_rio() -> void:
	var material_espuma: StandardMaterial3D = StandardMaterial3D.new()
	material_espuma.albedo_color = Color(0.88, 0.95, 0.96, 0.76)
	material_espuma.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material_espuma.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var malla_espuma: PlaneMesh = PlaneMesh.new()
	malla_espuma.size = Vector2(0.75, 0.14)
	malla_espuma.material = material_espuma
	var cantidad_emisores: int = maxi(1, ceili(terrain_size.y / 55.0))
	for indice: int in range(cantidad_emisores):
		var posicion_z: float = (
			-terrain_size.y * 0.5
			+ (float(indice) + 0.5) * terrain_size.y / float(cantidad_emisores)
		)
		var espuma: GPUParticles3D = GPUParticles3D.new()
		espuma.name = "EspumaCorriente%d" % indice
		espuma.amount = 22
		espuma.lifetime = 3.0
		espuma.visibility_aabb = AABB(
			Vector3(-ANCHO_RIO, -2.0, -10.0),
			Vector3(ANCHO_RIO * 2.0, 5.0, 20.0)
		)
		var proceso_espuma: ParticleProcessMaterial = ParticleProcessMaterial.new()
		proceso_espuma.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		proceso_espuma.emission_box_extents = Vector3(ANCHO_RIO * 0.38, 0.04, 7.0)
		proceso_espuma.direction = Vector3(0.0, 0.0, 1.0)
		proceso_espuma.spread = 24.0
		proceso_espuma.initial_velocity_min = 0.12
		proceso_espuma.initial_velocity_max = 0.55
		proceso_espuma.gravity = Vector3(0.0, -0.035, 0.0)
		proceso_espuma.scale_min = 0.55
		proceso_espuma.scale_max = 1.3
		espuma.process_material = proceso_espuma
		espuma.draw_pass_1 = malla_espuma
		espuma.position = Vector3(
			_centro_rio_x(posicion_z),
			get_river_surface_y(posicion_z) + 0.035,
			posicion_z
		)
		espuma.local_coords = false
		espuma.emitting = true
		add_child(espuma)

func _crear_camino_valle() -> void:
	var surface_tool: SurfaceTool = SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cantidad_segmentos: int = maxi(1, ceili(terrain_size.y / 14.0))
	var inicio_z: float = -terrain_size.y * 0.5
	var paso_z: float = terrain_size.y / float(cantidad_segmentos)
	var semiancho_camino: float = 3.5
	for indice: int in range(cantidad_segmentos):
		var z0: float = inicio_z + float(indice) * paso_z
		var z1: float = z0 + paso_z
		var centro0: Vector2 = Vector2(_centro_rio_x(z0) + 30.0, z0)
		var centro1: Vector2 = Vector2(_centro_rio_x(z1) + 30.0, z1)
		var direccion: Vector2 = (centro1 - centro0).normalized()
		var lateral: Vector2 = Vector2(-direccion.y, direccion.x) * semiancho_camino
		var izquierda0: Vector2 = centro0 + lateral
		var derecha0: Vector2 = centro0 - lateral
		var izquierda1: Vector2 = centro1 + lateral
		var derecha1: Vector2 = centro1 - lateral
		var punto_izquierda0: Vector3 = Vector3(
			izquierda0.x,
			get_ground_height_at(izquierda0.x, izquierda0.y) + 0.1,
			izquierda0.y
		)
		var punto_derecha0: Vector3 = Vector3(
			derecha0.x,
			get_ground_height_at(derecha0.x, derecha0.y) + 0.1,
			derecha0.y
		)
		var punto_izquierda1: Vector3 = Vector3(
			izquierda1.x,
			get_ground_height_at(izquierda1.x, izquierda1.y) + 0.1,
			izquierda1.y
		)
		var punto_derecha1: Vector3 = Vector3(
			derecha1.x,
			get_ground_height_at(derecha1.x, derecha1.y) + 0.1,
			derecha1.y
		)
		surface_tool.add_vertex(punto_izquierda0)
		surface_tool.add_vertex(punto_izquierda1)
		surface_tool.add_vertex(punto_derecha0)
		surface_tool.add_vertex(punto_derecha0)
		surface_tool.add_vertex(punto_izquierda1)
		surface_tool.add_vertex(punto_derecha1)
	surface_tool.generate_normals()
	var camino: MeshInstance3D = MeshInstance3D.new()
	camino.name = "CaminoSinuosoDelValle"
	camino.mesh = surface_tool.commit()
	var material_camino: StandardMaterial3D = StandardMaterial3D.new()
	material_camino.albedo_color = Color(0.36, 0.27, 0.18, 1.0)
	material_camino.roughness = 1.0
	material_camino.cull_mode = BaseMaterial3D.CULL_DISABLED
	camino.material_override = material_camino
	camino.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(camino)

func _crear_material_rio() -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(0.22, 0.62, 0.64, 0.72)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.12
	material.metallic = 0.08
	material.clearcoat_enabled = true
	material.clearcoat = 0.62
	material.clearcoat_roughness = 0.2
	material.emission_enabled = true
	material.emission = Color(0.025, 0.09, 0.1, 1.0)
	material.emission_energy_multiplier = 0.08
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material

func get_ground_height_at(px: float, pz: float) -> float:
	if ground_grid_width < 2:
		push_error("La cuadrícula de alturas del terreno aún no está lista.")
		return 0.0
	var grid_step_x := terrain_size.x / float(ground_grid_cells)
	var grid_step_z := terrain_size.y / float(ground_grid_cells)
	var grid_x := clampf((px + terrain_size.x * 0.5) / grid_step_x, 0.0, float(ground_grid_cells))
	var grid_z := clampf((pz + terrain_size.y * 0.5) / grid_step_z, 0.0, float(ground_grid_cells))
	var cell_x := mini(floori(grid_x), ground_grid_cells - 1)
	var cell_z := mini(floori(grid_z), ground_grid_cells - 1)
	var u := grid_x - float(cell_x)
	var v := grid_z - float(cell_z)
	var y00 := ground_height_grid[cell_z * ground_grid_width + cell_x]
	var y10 := ground_height_grid[cell_z * ground_grid_width + cell_x + 1]
	var y01 := ground_height_grid[(cell_z + 1) * ground_grid_width + cell_x]
	var y11 := ground_height_grid[(cell_z + 1) * ground_grid_width + cell_x + 1]
	if positive_diagonal:
		if u >= v:
			return y00 * (1.0 - u) + y10 * (u - v) + y11 * v
		return y00 * (1.0 - v) + y01 * (v - u) + y11 * u
	if u + v <= 1.0:
		return y00 * (1.0 - u - v) + y10 * u + y01 * v
	return y10 * (1.0 - v) + y01 * (1.0 - u) + y11 * (u + v - 1.0)

func _uses_positive_diagonal(vertices: PackedVector3Array, indices: PackedInt32Array) -> bool:
	if indices.size() < 3:
		return false
	for first in range(3):
		for second in range(first + 1, 3):
			var a := vertices[indices[first]]
			var b := vertices[indices[second]]
			var difference := (a.x - b.x) * (a.z - b.z)
			if not is_zero_approx(difference):
				return difference > 0.0
	return false

func _crear_material_terreno() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 grass_color : source_color = vec3(0.39, 0.50, 0.30);
uniform vec3 soil_color : source_color = vec3(0.34, 0.29, 0.22);
uniform vec3 stone_color : source_color = vec3(0.37, 0.38, 0.36);
varying vec3 world_normal;

float hash_cell(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 blend = fract(p);
	blend = blend * blend * (3.0 - 2.0 * blend);
	float a = hash_cell(cell);
	float b = hash_cell(cell + vec2(1.0, 0.0));
	float c = hash_cell(cell + vec2(0.0, 1.0));
	float d = hash_cell(cell + vec2(1.0, 1.0));
	return mix(mix(a, b, blend.x), mix(c, d, blend.x), blend.y);
}

float fbm(vec2 p) {
	float value = 0.0;
	float amplitude = 0.55;
	for (int octave = 0; octave < 4; octave++) {
		value += value_noise(p) * amplitude;
		p *= 2.03;
		amplitude *= 0.5;
	}
	return value;
}

void vertex() {
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec2 p = UV * 34.0;
	float broad = fbm(p);
	float detail = value_noise(p * 2.7);
	float soil = smoothstep(0.43, 0.60, broad * 0.72 + detail * 0.28);
	float steep = 1.0 - smoothstep(0.74, 0.94, world_normal.y);
	vec3 grass = grass_color * mix(0.90, 1.07, COLOR.g);
	vec3 ground = mix(grass, soil_color, soil * 0.62);
	float rock_detail = smoothstep(0.22, 0.82, fbm(p * 0.55) * 0.7 + detail * 0.3);
	vec3 rocky = mix(stone_color * 0.76, stone_color * 1.15, rock_detail);
	ground = mix(ground, rocky, steep * 0.9);
	ALBEDO = ground;
	ROUGHNESS = 0.98;
	SPECULAR = 0.04;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	return material
