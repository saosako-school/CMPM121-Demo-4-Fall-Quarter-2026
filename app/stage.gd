## The world around the dragon: starry night sky, parallax stars, and storm-cloud
## borders. Open sky replaces solid floor tiles so the dragon flies above the night sky.
class_name Stage
extends Node3D

const SKY_TOP := Color("#0e1730")
const HORIZON := Color("#223663")
const SKY_DEEP := Color("#0c152b")
const PARALLAX_MIN := Vector2(-24.0, -24.0)
const PARALLAX_MAX := Vector2(72.0, 72.0)

const SKY_SHADER := """
shader_type sky;

uniform vec3 sky_top : source_color = vec3(0.027, 0.043, 0.094);
uniform vec3 sky_horizon : source_color = vec3(0.086, 0.137, 0.267);
uniform vec3 sky_deep : source_color = vec3(0.020, 0.031, 0.071);

float hash13(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float star_layer(vec3 dir, float scale, float threshold, float radius, float time) {
	vec3 p = dir * scale;
	vec3 id = floor(p);
	vec3 f = fract(p);
	float pick = hash13(id);
	if (pick < threshold) {
		return 0.0;
	}
	vec3 center = 0.22 + 0.56 * hash33(id + 7.13);
	float dist = length(f - center);
	float size = radius * mix(0.65, 1.25, hash13(id + 19.7));
	float dot_val = smoothstep(size, size * 0.18, dist);
	float phase = hash13(id + 31.4) * 6.28318;
	float speed = 1.2 + 2.2 * hash13(id + 53.1);
	float twinkle = 0.72 + 0.28 * sin(time * speed + phase);
	return dot_val * twinkle;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 col = dir.y >= 0.0
		? mix(sky_horizon, sky_top, pow(dir.y, 0.6))
		: mix(sky_horizon, sky_deep, pow(-dir.y, 0.52));

	float stars_big = star_layer(dir, 24.0, 0.915, 0.085, TIME);
	float stars_fine = star_layer(dir, 56.0, 0.855, 0.068, TIME) * 0.75;
	col += vec3(1.18, 1.15, 1.08) * (stars_big + stars_fine);

	COLOR = col;
}
"""

var rng := RandomNumberGenerator.new()  # seeded, so the stage looks the same every load


## art/dragon_kit.glb holds one object per piece: the dragon's head, straight, turn,
## and tail, plus one per tile kind in Board.TILES. Returns piece name -> Mesh. Only
## the meshes matter: where build_art.py placed each object (spread out, so the .glb
## previews well in a model viewer) is ignored.
static func load_kit() -> Dictionary:
	var meshes := {}
	var kit: Node = load("res://art/dragon_kit.glb").instantiate()
	for child in kit.find_children("*", "MeshInstance3D"):
		meshes[String(child.name)] = child.mesh
		_use_vertex_colors(child.mesh)
	kit.free()
	return meshes


## glTF says vertex colors (COLOR_0) tint the base color, but Godot's importer only
## turns that on for some materials. If you bake shading into vertex colors in
## Blender, this makes sure it shows.
static func _use_vertex_colors(mesh: Mesh) -> void:
	for surface in mesh.get_surface_count():
		var material := mesh.surface_get_material(surface) as BaseMaterial3D
		if material and mesh.surface_get_arrays(surface)[Mesh.ARRAY_COLOR] != null:
			material.vertex_color_use_as_albedo = true


## tiles maps each cell (Vector2i) to a kind name ("floor", "wall", ...); meshes maps
## kind names to the kit's meshes. Open sky replaces solid "floor" tiles.
func _init(tiles: Dictionary, meshes: Dictionary) -> void:
	rng.seed = 121
	add_child(_world())
	add_child(_sun())
	add_child(_parallax_stars())
	var cells_of := {}  # kind -> the cells that hold it
	for cell in tiles:
		cells_of.get_or_add(tiles[cell], []).append(cell)
	for kind in cells_of:
		if kind == "floor":
			continue
		if kind in meshes:
			add_child(_scatter(meshes[kind], cells_of[kind]))
		else:
			push_warning("The kit has no piece named %s; add one and run deno task art" % kind)


## Sky, ambient light, tonemapping, glow, ambient occlusion, and fog.
func _world() -> WorldEnvironment:
	var shader := Shader.new()
	shader.code = SKY_SHADER
	var sky_material := ShaderMaterial.new()
	sky_material.shader = shader
	sky_material.set_shader_parameter("sky_top", SKY_TOP)
	sky_material.set_shader_parameter("sky_horizon", HORIZON)
	sky_material.set_shader_parameter("sky_deep", SKY_DEEP)

	var sky := Sky.new()
	sky.sky_material = sky_material

	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 1.15
	# AgX keeps hues as they brighten, so embers stay orange instead of going yellow-white.
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_agx_contrast = 1.25
	# Glow lets stars, dragon eyes, and embers bleed light softly.
	environment.glow_enabled = true
	environment.glow_hdr_threshold = 0.85
	environment.glow_intensity = 0.9
	environment.glow_bloom = 0.04
	environment.adjustment_enabled = true
	environment.adjustment_brightness = 1.12
	environment.adjustment_saturation = 1.15
	environment.ssao_enabled = true
	# Depth fog melts distant storm clouds and deep parallax layers into the night sky.
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = Color("#142244")
	environment.fog_depth_begin = 28.0
	environment.fog_depth_end = 85.0
	environment.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = environment
	return world


## Cool moonlight matching the night-sky backdrop.
func _sun() -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_color = Color("#c8dcff")
	sun.light_energy = 2.2
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 60.0
	return sun


## 3D stars scattered across multiple depths below y = 0 for perspective parallax.
func _parallax_stars() -> MultiMeshInstance3D:
	var count := 280
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1.35, 1.35, 1.35)

	var sphere := SphereMesh.new()
	sphere.radius = 0.09
	sphere.height = 0.18
	sphere.radial_segments = 6
	sphere.rings = 3
	sphere.material = mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = sphere
	mm.instance_count = count

	var tints := [Color("#fff6d1"), Color("#d6e6ff"), Color("#ffe29a")]
	for i in count:
		var pos := Vector3(
			rng.randf_range(PARALLAX_MIN.x, PARALLAX_MAX.x),
			rng.randf_range(-26.0, -5.0),
			rng.randf_range(PARALLAX_MIN.y, PARALLAX_MAX.y),
		)
		var scale := rng.randf_range(0.45, 1.35)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * scale), pos))
		mm.set_instance_color(i, tints[rng.randi_range(0, tints.size() - 1)])

	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return inst


## One MultiMesh draws a copy of mesh in every cell, placed exactly as the kit modeled it.
func _scatter(mesh: Mesh, cells: Array) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true  # must be set before instance_count
	multimesh.mesh = _tintable(mesh)
	multimesh.instance_count = cells.size()
	for i in cells.size():
		var cell: Vector2i = cells[i]
		# Quarter turns and slight shade changes keep a thousand copies from looking stamped.
		var turn := Basis(Vector3.UP, rng.randi_range(0, 3) * PI / 2)
		multimesh.set_instance_transform(
			i, Transform3D(turn, Vector3(cell.x + 0.5, 0, cell.y + 0.5))
		)
		var shade := (1.0 if (cell.x + cell.y) % 2 == 0 else 0.92) * rng.randf_range(0.95, 1.04)
		multimesh.set_instance_color(i, Color(shade, shade, shade))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	return instance


## Instance colors only show when the material multiplies albedo by vertex color, so
## we copy the kit's mesh and switch that on (the shared kit mesh stays untouched).
func _tintable(mesh: Mesh) -> Mesh:
	var copy: Mesh = mesh.duplicate()
	for surface in copy.get_surface_count():
		var material := copy.surface_get_material(surface)
		if material is BaseMaterial3D and not material.vertex_color_use_as_albedo:
			material = material.duplicate()
			material.vertex_color_use_as_albedo = true
			copy.surface_set_material(surface, material)
	return copy
