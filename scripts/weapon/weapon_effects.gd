class_name WeaponEffects
extends RefCounted
## Efekty wizualne strzału i trafienia, budowane z jednorazowych chmur cząsteczek
## (GPUParticles3D), krótkich błysków światła i śladów po trafieniu (Decal).
## Każdy efekt sam się usuwa, gdy się skończy.

## Ile śladów po trafieniach zostaje na mapie (najstarsze znikają).
const MAX_DECALS := 40

static var _soft_texture: Texture2D
## Ślady po trafieniach (bez typu, bo mogą tu być ślady już usunięte razem z mapą).
static var _decals: Array = []


## Błysk, płomień, dym z wylotu lufy i kurz podniesiony z ziemi pod lufą.
static func muzzle_blast(world: Node, muzzle: Vector3, direction: Vector3, ground: Variant) -> void:
	_flash_light(world, muzzle + direction * 0.5, Color(1.0, 0.72, 0.4), 14.0, 18.0, 0.09)
	_burst(world, muzzle, direction, {
		amount = 16, lifetime = 0.12, speed = Vector2(15, 70), spread = 22.0, damping = 300.0,
		size = Vector2(0.5, 1.1), grow = 1.6, additive = true,
		colors = [Color(4.0, 3.4, 2.2, 1.0), Color(2.6, 1.0, 0.25, 0.8), Color(0.6, 0.15, 0.02, 0.0)],
	})
	_burst(world, muzzle, direction, {
		amount = 6, lifetime = 0.05, speed = Vector2(0, 4), spread = 180.0, size = Vector2(1.2, 1.8), additive = true,
		colors = [Color(5.0, 4.5, 3.5, 1.0), Color(3.0, 2.0, 1.0, 0.0)],
	})
	_burst(world, muzzle + direction * 1.5, direction, {
		amount = 28, lifetime = 3.2, speed = Vector2(4, 22), spread = 35.0, damping = 9.0,
		gravity = Vector3(0, 0.4, 0), size = Vector2(0.8, 1.6), grow = 4.0, lit = true,
		colors = [Color(0.72, 0.71, 0.68, 0.55), Color(0.62, 0.62, 0.6, 0.3), Color(0.6, 0.6, 0.58, 0.0)],
	})
	if ground is Dictionary and not ground.is_empty():
		var flat := (direction - Vector3.UP * direction.y).normalized()
		_burst(world, ground.position + Vector3.UP * 0.3, (flat + Vector3.UP * 0.6).normalized(), {
			amount = 36, lifetime = 2.6, speed = Vector2(3, 14), spread = 70.0, damping = 4.0,
			gravity = Vector3(0, -0.6, 0), size = Vector2(0.9, 1.8), grow = 3.0, lit = true,
			colors = [Color(0.55, 0.49, 0.38, 0.6), Color(0.5, 0.45, 0.36, 0.3), Color(0.5, 0.45, 0.36, 0.0)],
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


## Trafienie: błysk, iskry (pancerz) albo grudy ziemi (grunt), kurz lub dym i ślad na powierzchni.
static func impact(world: Node, point: Vector3, normal: Vector3, armor: bool) -> void:
	_flash_light(world, point + normal * 0.4, Color(1.0, 0.8, 0.55), 8.0 if armor else 4.0, 10.0, 0.07)
	if armor:
		_burst(world, point, normal, {
			amount = 70, lifetime = 0.7, speed = Vector2(12, 45), spread = 75.0, damping = 1.5,
			gravity = Vector3(0, -9.8, 0), size = Vector2(0.05, 0.12), additive = true,
			colors = [Color(5.0, 3.6, 1.6, 1.0), Color(3.0, 1.2, 0.3, 1.0), Color(1.0, 0.2, 0.0, 0.0)],
		})
		_burst(world, point, normal, {
			amount = 22, lifetime = 4.5, speed = Vector2(1, 5), spread = 60.0, damping = 2.0,
			gravity = Vector3(0, 0.8, 0), size = Vector2(0.8, 1.4), grow = 3.5, lit = true,
			colors = [Color(0.2, 0.2, 0.2, 0.7), Color(0.3, 0.3, 0.3, 0.4), Color(0.35, 0.35, 0.35, 0.0)],
		})
	else:
		var clod := BoxMesh.new()
		clod.size = Vector3(0.12, 0.09, 0.1)
		var dirt := StandardMaterial3D.new()
		dirt.albedo_color = Color(0.3, 0.26, 0.2)
		clod.material = dirt
		_burst(world, point, normal, {
			amount = 18, lifetime = 1.6, speed = Vector2(6, 18), spread = 45.0, damping = 1.0,
			gravity = Vector3(0, -9.8, 0), mesh = clod, spin = 600.0,
		})
		_burst(world, point, normal, {
			amount = 30, lifetime = 3.0, speed = Vector2(3, 12), spread = 40.0, damping = 3.0,
			gravity = Vector3(0, -1.2, 0), size = Vector2(0.9, 1.7), grow = 3.0, lit = true,
			colors = [Color(0.5, 0.44, 0.34, 0.75), Color(0.48, 0.43, 0.35, 0.35), Color(0.48, 0.43, 0.35, 0.0)],
		})
	_scorch(world, point, normal, 0.7 if armor else 1.3)


## Jedna jednorazowa chmura cząsteczek. Klucze `settings`:
## amount, lifetime, speed (min, max), spread, damping, gravity, size (min, max), grow (ile razy
## rośnie do końca życia), colors (kolory od początku do końca), additive (świeci), lit (oświetlony,
## np. dym), mesh (własna bryła zamiast płaskiej plamki), spin (obrót w stopniach na sekundę).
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
	var grow: float = settings.get("grow", 1.0)
	if grow != 1.0:
		var curve := Curve.new()
		curve.max_value = maxf(grow, 1.0)
		curve.add_point(Vector2(0.0, 1.0))
		curve.add_point(Vector2(1.0, grow), 0.0, 0.0)
		var curve_texture := CurveTexture.new()
		curve_texture.curve = curve
		process.scale_curve = curve_texture
	if settings.has("colors"):
		var gradient := Gradient.new()
		var colors: Array = settings.colors
		gradient.offsets = PackedFloat32Array()
		gradient.colors = PackedColorArray()
		for i in colors.size():
			gradient.add_point(float(i) / maxf(colors.size() - 1, 1), colors[i])
		var ramp := GradientTexture1D.new()
		ramp.gradient = gradient
		ramp.use_hdr = true
		process.color_ramp = ramp
	if settings.has("spin"):
		process.angular_velocity_min = -settings.spin
		process.angular_velocity_max = settings.spin
		process.particle_flag_rotate_y = true
		process.angle_min = -180.0
		process.angle_max = 180.0
	particles.process_material = process

	if settings.has("mesh"):
		particles.draw_pass_1 = settings.mesh
	else:
		var quad := QuadMesh.new()
		quad.material = _sprite_material(settings.get("additive", false), settings.get("lit", false))
		particles.draw_pass_1 = quad

	world.add_child(particles)
	particles.global_transform = Transform3D(_basis_facing(direction), position)
	particles.emitting = true
	particles.finished.connect(particles.queue_free)
	return particles


static func _sprite_material(additive: bool, lit: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = _soft()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if lit else BaseMaterial3D.SHADING_MODE_UNSHADED
	if additive:
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	else:
		material.proximity_fade_enabled = true
		material.proximity_fade_distance = 0.6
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


static func _flash_light(world: Node, position: Vector3, color: Color, energy: float, light_range: float, duration: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = light_range
	light.shadow_enabled = false
	world.add_child(light)
	light.global_position = position
	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, duration)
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
