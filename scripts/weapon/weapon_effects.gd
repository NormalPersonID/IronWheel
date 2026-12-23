class_name WeaponEffects
extends RefCounted
## Efekty strzału i trafienia. Trzy rodzaje elementów:
## - oświetlone kłęby dymu i kurzu (cząsteczki z shaders/smoke_particles.gdshader i teksturą
##   textures/smoke_atlas.png): wylatują, zwalniają i płyną z wiatrem (węzeł Wind na mapie),
## - wolumetryczna mgiełka (SmokeVolume), która łapie światło błysku i słońca,
## - iskry, grudy ziemi, płatki sabotu i błyski światła.
## Każdy element sam się usuwa, gdy się skończy.

## Ile śladów po trafieniach zostaje na mapie (najstarsze znikają).
const MAX_DECALS := 40

const SMOKE_GRAY := [Color(0.8, 0.77, 0.72, 0.55), Color(0.76, 0.75, 0.72, 0.42), Color(0.74, 0.74, 0.72, 0.22), Color(0.74, 0.74, 0.72, 0.0)]
const FIRE := [Color(6.0, 4.2, 2.0, 1.0), Color(4.0, 1.7, 0.45, 0.9), Color(1.2, 0.35, 0.08, 0.5), Color(0.15, 0.1, 0.08, 0.0)]
const HIT_FIRE := [Color(3.5, 2.2, 0.9, 1.0), Color(2.6, 1.1, 0.3, 0.8), Color(0.8, 0.25, 0.06, 0.4), Color(0.1, 0.08, 0.06, 0.0)]
const DUST := [Color(0.62, 0.55, 0.44, 0.8), Color(0.6, 0.55, 0.46, 0.55), Color(0.62, 0.58, 0.5, 0.25), Color(0.62, 0.58, 0.5, 0.0)]
const DARK_SMOKE := [Color(0.16, 0.16, 0.16, 0.85), Color(0.25, 0.25, 0.25, 0.6), Color(0.35, 0.35, 0.35, 0.25), Color(0.4, 0.4, 0.4, 0.0)]

static var _smoke_shader: Shader = preload("res://shaders/smoke_particles.gdshader")
static var _atlas: Texture2D = preload("res://textures/smoke_atlas.png")
static var _atlas_normal: Texture2D = preload("res://textures/smoke_atlas_normal.png")
static var _soft_texture: Texture2D
static var _materials := {}
static var _decals: Array = []
## Cząsteczki utworzone przez ostatnie wywołania _smoke (do ukrycia ognia i dymu z wylotu w celowniku).
static var _spawned: Array = []


## Strzał: błysk światła, żar, kula ognia, chmura dymu z przodu i na boki, mgiełka
## wolumetryczna, kurz poderwany z ziemi i dymiąca lufa.
## `hidden_layers` (np. warstwa własnego wozu): ogień i dym z wylotu nie są widoczne w celowniku
## strzelającego (patrzy wzdłuż lufy, więc zasłaniałyby cały ekran). Widać je z kamery za wozem.
static func muzzle_blast(world: Node, muzzle: Vector3, direction: Vector3, ground: Variant, barrel: Node3D = null,
		hidden_layers := 0) -> void:
	_flash_light(world, muzzle + direction * 1.5, Color(1.0, 0.74, 0.38), 24.0, 32.0, 0.06, 1.0)
	_flame_cone(world, muzzle, direction, hidden_layers)
	var start := _spawned.size()
	_smoke(world, muzzle, direction, {
		amount = 4, lifetime = 0.05, spread = 180.0, speed = Vector2(0, 2), drag = 10.0, wind = 0.0,
		size = Vector2(1.0, 1.6), grow = 1.5, colors = [Color(6, 5, 3.5, 1), Color(4, 2.6, 1.1, 0)], fire = true,
	})
	_smoke(world, muzzle, direction, {
		amount = 16, lifetime = 0.18, spread = 16.0, speed = Vector2(20, 75), drag = 12.0, wind = 0.0,
		size = Vector2(0.7, 1.3), grow = 2.8, colors = FIRE, fire = true,
	})
	_smoke(world, muzzle + direction * 0.5, direction, {
		amount = 110, lifetime = 10.0, spread = 14.0, speed = Vector2(4, 42), drag = 2.4, buoyancy = 0.3,
		turbulence = 0.9, size = Vector2(1.2, 2.2), grow = 5.0, colors = SMOKE_GRAY, radius = 0.5,
	})
	_smoke(world, muzzle, direction, {
		amount = 40, lifetime = 7.0, spread = 70.0, speed = Vector2(4, 12), drag = 3.2, buoyancy = 0.2,
		turbulence = 0.7, size = Vector2(0.9, 1.5), grow = 4.0, colors = SMOKE_GRAY, radius = 0.4,
	})
	if hidden_layers != 0:
		for i in range(start, _spawned.size()):
			if is_instance_valid(_spawned[i]):
				(_spawned[i] as VisualInstance3D).layers = hidden_layers
	_spawned.clear()
	for i in 3:
		var distance := 3.0 + i * 3.5
		SmokeVolume.spawn(world, muzzle + direction * distance, direction * (24.0 - i * 6.0),
				0.8 + i * 0.3, 2.4 + i * 0.9, 6.0, 0.7, Color(0.82, 0.8, 0.76), 0.06 if i < 2 else 0.0, direction)
	if ground is Dictionary and not ground.is_empty():
		var flat := (direction - Vector3.UP * direction.y).normalized()
		var at: Vector3 = ground.position + Vector3.UP * 0.2
		_smoke(world, at, (flat * 0.6 + Vector3.UP).normalized(), {
			amount = 34, lifetime = 8.0, spread = 80.0, speed = Vector2(4, 15), drag = 2.6, buoyancy = -0.35,
			turbulence = 0.6, size = Vector2(1.0, 1.9), grow = 4.0, colors = DUST, radius = 1.2,
		})
		SmokeVolume.spawn(world, at + flat * 2.0, flat * 6.0, 1.2, 4.5, 7.0, 0.9, Color(0.66, 0.6, 0.5), 0.0, flat)
	if barrel:
		barrel_smoke(barrel)


## Płomień z wylotu lufy: jasny stożek ognia przez 2-3 klatki.
static func _flame_cone(world: Node, muzzle: Vector3, direction: Vector3, layers: int) -> void:
	var cone := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.04
	mesh.bottom_radius = 0.55
	mesh.height = 3.2
	mesh.radial_segments = 16
	mesh.rings = 1
	mesh.cap_top = false
	mesh.cap_bottom = false
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(3.5, 2.4, 1.0, 1.0)
	material.albedo_texture = _soft()
	mesh.material = material
	cone.mesh = mesh
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if layers != 0:
		cone.layers = layers
	world.add_child(cone)
	# Walec stoi wzdłuż osi Y: szeroki koniec (dół) przy wylocie, wąski daleko przed lufą.
	var basis := _basis_facing(direction)
	var along := Basis(basis.x, basis.z, -basis.y)
	cone.global_transform = Transform3D(along, muzzle + direction * 1.6)
	var tween := cone.create_tween()
	tween.tween_property(material, "albedo_color", Color(2.0, 0.8, 0.2, 0.0), 0.035)
	tween.tween_callback(cone.queue_free)


## Cienkie smużki dymu z wylotu lufy przez kilka sekund po strzale.
## `muzzle_point` to węzeł na wylocie lufy (dym jedzie z lufą, ale zostaje w powietrzu).
static func barrel_smoke(muzzle_point: Node3D) -> void:
	_spawned.clear()
	var wisps := _smoke(muzzle_point, muzzle_point.global_position, muzzle_point.global_basis.z, {
		amount = 26, lifetime = 3.0, spread = 40.0, speed = Vector2(0.3, 1.2), drag = 1.4, buoyancy = 0.7,
		turbulence = 0.35, size = Vector2(0.18, 0.32), grow = 4.0, radius = 0.05, spread_in_time = true,
		colors = [Color(0.85, 0.84, 0.82, 0.0), Color(0.82, 0.82, 0.8, 0.4), Color(0.8, 0.8, 0.78, 0.15), Color(0.8, 0.8, 0.78, 0.0)],
	})
	wisps.position = Vector3.ZERO


## Dym z komory łusek przy wyrzucie łuski.
static func casing_puff(world: Node, at: Vector3, up: Vector3) -> void:
	_spawned.clear()
	_smoke(world, at, up, {
		amount = 10, lifetime = 3.0, spread = 30.0, speed = Vector2(1.5, 4.5), drag = 2.5, buoyancy = 0.5,
		turbulence = 0.4, size = Vector2(0.35, 0.6), grow = 3.5, colors = SMOKE_GRAY, radius = 0.1,
	})


## Odpadające części sabotu: trzy płatki odlatują na boki tuż za wylotem lufy.
static func sabot_discard(world: Node, muzzle: Vector3, velocity: Vector3) -> void:
	var petal := BoxMesh.new()
	petal.size = Vector3(0.035, 0.08, 0.24)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.28, 0.28, 0.27)
	metal.metallic = 0.7
	metal.roughness = 0.4
	petal.material = metal
	_burst(world, muzzle + velocity.normalized() * 0.6, velocity.normalized(), {
		amount = 3, lifetime = 1.4, speed = Vector2(velocity.length() * 0.2, velocity.length() * 0.3),
		spread = 9.0, damping = 260.0, gravity = Vector3(0, -9.8, 0), mesh = petal, spin = 900.0,
	})


## Trafienie: w pancerz iskry i ciemny dym, w ziemię fontanna grud i słup kurzu. Zawsze błysk i ślad.
static func impact(world: Node, point: Vector3, normal: Vector3, armor: bool) -> void:
	_spawned.clear()
	_flash_light(world, point + normal * 0.5, Color(1.0, 0.8, 0.55), 18.0 if armor else 8.0, 14.0, 0.07)
	if armor:
		_burst(world, point, normal, {
			amount = 120, lifetime = 0.5, speed = Vector2(8, 32), spread = 80.0, damping = 4.0,
			gravity = Vector3(0, -9.8, 0), size = Vector2(0.6, 1.0), streaks = true,
			colors = [Color(3.0, 2.2, 1.0, 1.0), Color(2.2, 0.9, 0.25, 0.9), Color(0.8, 0.15, 0.0, 0.0)],
		})
		_smoke(world, point, normal, {
			amount = 10, lifetime = 0.16, spread = 60.0, speed = Vector2(3, 12), drag = 10.0, wind = 0.0,
			size = Vector2(0.4, 0.8), grow = 2.2, colors = HIT_FIRE, fire = true,
		})
		_smoke(world, point, normal, {
			amount = 26, lifetime = 9.0, spread = 55.0, speed = Vector2(2, 9), drag = 2.0, buoyancy = 0.7,
			turbulence = 0.8, size = Vector2(0.8, 1.4), grow = 5.0, colors = DARK_SMOKE, radius = 0.4,
		})
		SmokeVolume.spawn(world, point + normal * 1.0, normal * 3.0, 1.0, 4.5, 8.0, 2.0, Color(0.3, 0.3, 0.3))
	else:
		var clod := BoxMesh.new()
		clod.size = Vector3(0.14, 0.1, 0.12)
		var dirt := StandardMaterial3D.new()
		dirt.albedo_color = Color(0.28, 0.24, 0.18)
		clod.material = dirt
		_burst(world, point, normal, {
			amount = 45, lifetime = 1.8, speed = Vector2(5, 16), spread = 35.0, damping = 0.5,
			gravity = Vector3(0, -9.8, 0), mesh = clod, spin = 700.0,
		})
		_smoke(world, point, normal, {
			amount = 60, lifetime = 9.0, spread = 30.0, speed = Vector2(5, 20), drag = 2.0, buoyancy = -0.25,
			turbulence = 0.7, size = Vector2(1.4, 2.6), grow = 4.5, colors = DUST, radius = 0.7,
		})
		_smoke(world, point, normal, {
			amount = 30, lifetime = 7.0, spread = 85.0, speed = Vector2(3, 10), drag = 3.0, buoyancy = -0.5,
			turbulence = 0.5, size = Vector2(1.2, 2.0), grow = 3.5, colors = DUST, radius = 1.0,
		})
		SmokeVolume.spawn(world, point + normal * 1.5, normal * 4.0, 1.5, 6.0, 8.0, 1.6, Color(0.62, 0.56, 0.46))
	_scorch(world, point, normal, 1.0 if armor else 2.2)


## Kłęby dymu/kurzu/ognia. Klucze `settings`: amount, lifetime, spread (stopnie), speed (min, max),
## drag (jak szybko zwalnia do wiatru), wind (wpływ wiatru), buoyancy (unoszenie), turbulence,
## size (min, max), grow, colors (od początku do końca), radius (wielkość miejsca narodzin),
## fire (świeci, bez oświetlenia), spread_in_time (kłęby pojawiają się przez cały czas życia emitera).
static func _smoke(parent: Node, position: Vector3, direction: Vector3, settings: Dictionary) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = settings.get("amount", 10)
	particles.lifetime = settings.get("lifetime", 3.0)
	particles.one_shot = true
	particles.explosiveness = 0.0 if settings.get("spread_in_time", false) else 1.0
	particles.local_coords = false
	particles.fixed_fps = 0
	particles.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	particles.visibility_aabb = AABB(Vector3(-80, -40, -80), Vector3(160, 120, 160))
	particles.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH

	var process := ShaderMaterial.new()
	process.shader = _smoke_shader
	var speed: Vector2 = settings.get("speed", Vector2(1, 3))
	var size: Vector2 = settings.get("size", Vector2(1, 2))
	process.set_shader_parameter(&"spread_deg", settings.get("spread", 25.0))
	process.set_shader_parameter(&"speed_min", speed.x)
	process.set_shader_parameter(&"speed_max", speed.y)
	process.set_shader_parameter(&"drag", settings.get("drag", 2.5))
	process.set_shader_parameter(&"wind_influence", settings.get("wind", 1.0))
	process.set_shader_parameter(&"buoyancy", settings.get("buoyancy", 0.3))
	process.set_shader_parameter(&"turbulence", settings.get("turbulence", 0.5))
	process.set_shader_parameter(&"size_min", size.x)
	process.set_shader_parameter(&"size_max", size.y)
	process.set_shader_parameter(&"grow", settings.get("grow", 3.0))
	process.set_shader_parameter(&"emit_radius", settings.get("radius", 0.2))
	process.set_shader_parameter(&"color_ramp", _ramp(settings.get("colors", SMOKE_GRAY)))
	particles.process_material = process

	var quad := QuadMesh.new()
	quad.material = _smoke_material(settings.get("fire", false))
	particles.draw_pass_1 = quad
	parent.add_child(particles)
	particles.global_transform = Transform3D(_basis_facing(direction), position)
	particles.emitting = true
	particles.finished.connect(particles.queue_free)
	_spawned.append(particles)
	return particles


static func _smoke_material(fire: bool) -> StandardMaterial3D:
	var key := "fire" if fire else "smoke"
	if _materials.has(key):
		return _materials[key]
	var material := StandardMaterial3D.new()
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	material.particles_anim_h_frames = 4
	material.particles_anim_v_frames = 4
	material.particles_anim_loop = false
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = _atlas
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Kłęby tuż przy kamerze znikają, żeby dym nie zasłaniał całego ekranu (np. w celowniku).
	material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	material.distance_fade_min_distance = 1.5 if fire else 3.0
	material.distance_fade_max_distance = 4.0 if fire else 9.0
	if fire:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	else:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		material.normal_enabled = true
		material.normal_texture = _atlas_normal
		material.roughness = 1.0
		material.backlight_enabled = true
		material.backlight = Color(0.45, 0.43, 0.4)
		material.proximity_fade_enabled = true
		material.proximity_fade_distance = 1.2
	_materials[key] = material
	return material


static func _ramp(colors: Array) -> GradientTexture1D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array()
	gradient.colors = PackedColorArray()
	for i in colors.size():
		gradient.add_point(float(i) / maxf(colors.size() - 1, 1), colors[i])
	var ramp := GradientTexture1D.new()
	ramp.gradient = gradient
	ramp.use_hdr = true
	return ramp


## Iskry, grudy ziemi, płatki sabotu: zwykłe cząsteczki z grawitacją. Klucze `settings`:
## amount, lifetime, speed (min, max), spread, damping, gravity, size (min, max), colors,
## additive (świeci), mesh (własna bryła zamiast plamki), spin (obrót w stopniach na sekundę).
static func _burst(world: Node, position: Vector3, direction: Vector3, settings: Dictionary) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = settings.get("amount", 10)
	particles.lifetime = settings.get("lifetime", 1.0)
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.local_coords = false
	particles.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	particles.visibility_aabb = AABB(Vector3(-60, -60, -60), Vector3(120, 120, 120))

	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0, 0, 1)
	process.spread = settings.get("spread", 30.0)
	var speed: Vector2 = settings.get("speed", Vector2(1, 2))
	process.initial_velocity_min = speed.x
	process.initial_velocity_max = speed.y
	process.gravity = settings.get("gravity", Vector3.ZERO)
	process.damping_min = settings.get("damping", 0.0)
	process.damping_max = settings.get("damping", 0.0)
	var size: Vector2 = settings.get("size", Vector2(1, 1))
	process.scale_min = size.x
	process.scale_max = size.y
	if settings.has("colors"):
		process.color_ramp = _ramp(settings.colors)
	if settings.has("spin"):
		process.angular_velocity_min = -settings.spin
		process.angular_velocity_max = settings.spin
		process.particle_flag_rotate_y = true
		process.angle_min = -180.0
		process.angle_max = 180.0
	particles.process_material = process

	if settings.has("mesh"):
		particles.draw_pass_1 = settings.mesh
	elif settings.get("streaks", false):
		# Iskra jako krótka kreska wzdłuż kierunku lotu (obraca się tylko wokół tej osi do kamery).
		process.particle_flag_align_y = true
		var streak := QuadMesh.new()
		streak.size = Vector2(0.04, 0.45)
		streak.material = _spark_material(true)
		particles.draw_pass_1 = streak
	else:
		var quad := QuadMesh.new()
		quad.material = _spark_material(false)
		particles.draw_pass_1 = quad

	world.add_child(particles)
	particles.global_transform = Transform3D(_basis_facing(direction), position)
	particles.emitting = true
	particles.finished.connect(particles.queue_free)
	return particles


static func _spark_material(streak: bool) -> StandardMaterial3D:
	var key := "streak" if streak else "spark"
	if _materials.has(key):
		return _materials[key]
	var material := StandardMaterial3D.new()
	material.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y if streak else BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = _soft()
	_materials[key] = material
	return material


## Miękka okrągła plamka (biała w środku, przezroczysta na brzegach).
static func _soft() -> Texture2D:
	if _soft_texture == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1, 1, 1, 1))
		gradient.set_color(1, Color(1, 1, 1, 0))
		var texture := GradientTexture2D.new()
		texture.gradient = gradient
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(0.5, 0.0)
		texture.width = 64
		texture.height = 64
		_soft_texture = texture
	return _soft_texture


## Krótki, mocny błysk światła (oświetla też dym wolumetryczny).
static func _flash_light(world: Node, position: Vector3, color: Color, energy: float, light_range: float, duration: float,
		fog_energy := 3.0) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.light_volumetric_fog_energy = fog_energy
	light.omni_range = light_range
	light.omni_attenuation = 1.4
	light.shadow_enabled = true
	world.add_child(light)
	light.global_position = position
	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_callback(light.queue_free)


## Ciemny ślad po trafieniu na powierzchni.
static func _scorch(world: Node, point: Vector3, normal: Vector3, size: float) -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.05, 0.045, 0.04, 0.95))
	gradient.set_color(1, Color(0.1, 0.09, 0.08, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	var decal := Decal.new()
	decal.texture_albedo = texture
	decal.size = Vector3(size, 0.6, size)
	world.add_child(decal)
	# Decal rzutuje wzdłuż swojej osi -Y, więc oś Y ustawiamy na normalną powierzchni.
	var y := normal.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	decal.global_transform = Transform3D(Basis(x, y, x.cross(y)), point)
	_decals = _decals.filter(is_instance_valid)
	_decals.append(decal)
	while _decals.size() > MAX_DECALS:
		var oldest: Object = _decals.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()


## Obrót, w którym oś +Z wskazuje `direction`.
static func _basis_facing(direction: Vector3) -> Basis:
	var z := direction.normalized()
	var helper := Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT
	var x := helper.cross(z).normalized()
	return Basis(x, z.cross(x), z)
