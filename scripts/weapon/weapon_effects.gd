class_name WeaponEffects
extends RefCounted
## Efekty strzału i trafienia:
## - dym i kurz: prawdziwy dym objętościowy z symulacji powietrza (SmokeField, scripts/effects/smoke_field.gd).
##   Wylatuje z lufy, rozpręża się, kłębi, płynie z wiatrem (węzeł Wind) i opływa wozy,
## - ogień, iskry, grudy ziemi i płatki sabotu (cząsteczki),
## - błyski światła (oświetlają też dym) i ślady po trafieniach.
## Każdy element sam się usuwa, gdy się skończy.

## Ile śladów po trafieniach zostaje na mapie (najstarsze znikają).
const MAX_DECALS := 40

const FIRE := [Color(6.0, 4.2, 2.0, 1.0), Color(4.0, 1.7, 0.45, 0.9), Color(1.2, 0.35, 0.08, 0.5), Color(0.15, 0.1, 0.08, 0.0)]
const HIT_FIRE := [Color(3.5, 2.2, 0.9, 1.0), Color(2.6, 1.1, 0.3, 0.8), Color(0.8, 0.25, 0.06, 0.4), Color(0.1, 0.08, 0.06, 0.0)]

static var _soft_texture: Texture2D
static var _materials := {}
static var _decals: Array = []


## Strzał: płomień i kula ognia, błysk światła, gaz z lufy, podmuch, który podrywa kurz z ziemi przed wozem,
## i dymiąca potem lufa (`barrel` = wylot lufy). Każdy strzał jest inny: gaz wylatuje kilkoma kłębami
## w losowych kierunkach, a kurz w losowych miejscach.
## `hidden_layers` (warstwa własnego wozu): ogień nie jest widoczny w celowniku strzelającego,
## bo zamiast niego ekran celownika sam błyska.
static func muzzle_blast(world: Node, muzzle: Vector3, direction: Vector3, ground: Variant, barrel: Node3D = null,
		hidden_layers := 0) -> void:
	_flame_cone(world, muzzle, direction, hidden_layers)
	var fireball := _burst(world, muzzle, direction, {
		amount = 16, lifetime = 0.14, speed = Vector2(15, 70), spread = 16.0, damping = 380.0,
		size = Vector2(0.9, 1.9), colors = FIRE,
	})
	if hidden_layers != 0:
		fireball.layers = hidden_layers
	var flat := Vector3(direction.x, 0.0, direction.z)
	flat = flat.normalized() if flat.length() > 0.1 else Vector3.FORWARD
	var side := flat.cross(Vector3.UP)
	var field := SmokeField.at(world, muzzle, muzzle + flat * 9.0)
	_flash_light(world, muzzle + direction * 1.5, Color(1.0, 0.74, 0.38), 24.0, 32.0, 0.06)
	if field == null:
		return
	# Gaz prochowy: szybki strumień wzdłuż lufy...
	field.add_emitter({
		from = muzzle, to = muzzle + direction * randf_range(3.0, 5.0), radius = 0.9, duration = 0.06,
		velocity = direction * randf_range(35.0, 50.0), spread = 5.0, push = 0.8, smoke = randf_range(28.0, 40.0),
		heat = 30.0, jitter = 10.0, expand = 6.0, seed = randf() * 100.0,
	})
	# ...i kilka kłębów, które rozchodzą się za wylotem w losowych kierunkach (gorące, więc idą w górę).
	for _i in randi_range(3, 5):
		var heading := (direction + side * randf_range(-0.55, 0.55) + Vector3.UP * randf_range(-0.05, 0.45)).normalized()
		var start := muzzle + direction * randf_range(0.5, 3.0)
		field.add_emitter({
			from = start, to = start + heading * randf_range(1.5, 3.0), radius = randf_range(1.2, 2.0),
			duration = randf_range(0.04, 0.08), velocity = heading * randf_range(8.0, 22.0) + Vector3.UP * randf_range(0.5, 3.0),
			spread = randf_range(2.0, 8.0), push = 0.7, smoke = randf_range(22.0, 36.0), heat = randf_range(10.0, 16.0),
			jitter = 8.0, expand = randf_range(4.0, 10.0), seed = randf() * 100.0,
		})
	# Fala podmuchu uderza w ziemię przed wozem i podrywa kurz w kilku miejscach (im niżej lufa, tym więcej).
	if ground is Dictionary and not ground.is_empty():
		var at: Vector3 = ground.position
		var strength := clampf(1.3 - (muzzle.y - at.y) / 5.0, 0.3, 1.0)
		for _i in randi_range(2, 4):
			var spot := at + flat * randf_range(0.0, 7.0) + side * randf_range(-3.0, 3.0)
			var out := (spot - at - flat * 2.0).normalized() if spot.distance_to(at + flat * 2.0) > 0.5 else flat
			field.add_emitter({
				from = spot, to = spot + flat * randf_range(1.0, 3.0), radius = randf_range(1.4, 2.4), duration = 0.1,
				velocity = out * randf_range(3.0, 8.0) + Vector3.UP * randf_range(2.0, 5.0), spread = randf_range(2.0, 6.0),
				push = 0.6, flat = 0.7, dust = randf_range(12.0, 20.0) * strength, heat = 3.0, jitter = 6.0,
				seed = randf() * 100.0,
			})
	if barrel:
		smoulder(barrel, 4.0, 1.0)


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


## Dym z gorącego przedmiotu (wylot lufy po strzale, łuska): cienka smuga, która jedzie z przedmiotem
## i słabnie przez `seconds` sekund.
static func smoulder(node: Node3D, seconds: float, strength: float) -> void:
	var at := node.global_position
	var field := SmokeField.at(node.get_parent(), at, at)
	if field == null:
		return
	var along := node.global_basis.z.normalized()
	field.add_emitter({
		follow = node, from = at, to = at + along * 0.2, radius = 0.4, duration = seconds, fade_out = true,
		velocity = along * 0.6 + Vector3.UP * 0.5, push = 0.2, smoke = 1.8 * strength, heat = 2.0 * strength,
	})


## Dym z komory łusek przy wyrzucie łuski.
static func casing_puff(world: Node, at: Vector3, up: Vector3) -> void:
	var field := SmokeField.at(world, at, at)
	if field == null:
		return
	field.add_emitter({
		from = at, radius = 0.5, duration = 0.3, velocity = up * 3.0, push = 0.6, smoke = 5.0, heat = 3.0,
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


## Trafienie: w pancerz iskry, ogień i ciemny dym, który potem jeszcze się tli; w ziemię fontanna grud
## i słup kurzu. Zawsze błysk i ślad.
static func impact(world: Node, point: Vector3, normal: Vector3, armor: bool) -> void:
	var field := SmokeField.at(world, point, point, Vector3(36, 22, 36))
	_flash_light(world, point + normal * 0.5, Color(1.0, 0.8, 0.55), 18.0 if armor else 8.0, 14.0, 0.07)
	if armor:
		_burst(world, point, normal, {
			amount = 120, lifetime = 0.5, speed = Vector2(8, 32), spread = 80.0, damping = 4.0,
			gravity = Vector3(0, -9.8, 0), size = Vector2(0.6, 1.0), streaks = true,
			colors = [Color(3.0, 2.2, 1.0, 1.0), Color(2.2, 0.9, 0.25, 0.9), Color(0.8, 0.15, 0.0, 0.0)],
		})
		_burst(world, point, normal, {
			amount = 10, lifetime = 0.16, speed = Vector2(3, 12), spread = 60.0, damping = 60.0,
			size = Vector2(0.5, 1.0), colors = HIT_FIRE,
		})
		if field:
			field.add_emitter({
				from = point, to = point + normal * 2.0, radius = 1.1, duration = 0.12,
				velocity = normal * 12.0, spread = 9.0, push = 0.8, soot = 12.0, smoke = 5.0, heat = 26.0,
				jitter = 9.0, expand = 12.0,
			})
			field.add_emitter({
				from = point + normal * 0.3, radius = 0.5, duration = 5.0, fade_out = true,
				velocity = normal * 0.8 + Vector3.UP * 0.8, push = 0.2, soot = 1.6, heat = 4.0,
			})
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
		if field:
			# Kilka nierównych wyrzutów ziemi w różne strony (bez równego słupa) i niski kurz dookoła.
			for _i in 4:
				var throw := (normal * 1.4 + Vector3(randf_range(-1, 1), randf_range(0.2, 1.2), randf_range(-1, 1))).normalized()
				var speed := randf_range(5.0, 11.0)
				field.add_emitter({
					from = point, to = point + throw * randf_range(1.0, 2.5), radius = randf_range(0.8, 1.4),
					duration = 0.1, velocity = throw * speed, spread = 4.0, push = 0.75,
					dust = randf_range(8.0, 15.0), heat = 2.0, jitter = 7.0, expand = 4.0, seed = randf() * 100.0,
				})
			field.add_emitter({
				from = point, radius = 2.5, duration = 0.12, velocity = Vector3.UP * 1.5, spread = 7.0, push = 0.6,
				flat = 1.0, dust = 4.0, jitter = 4.0, seed = randf() * 100.0,
			})
	_scorch(world, point, normal, 1.0 if armor else 2.2)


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


## Krótki, mocny błysk światła. Rozświetla też dym w pobliżu (na żółto).
static func _flash_light(world: Node, position: Vector3, color: Color, energy: float, light_range: float,
		duration: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = light_range
	light.omni_attenuation = 1.4
	light.shadow_enabled = true
	world.add_child(light)
	light.global_position = position
	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_callback(light.queue_free)
	SmokeField.flash_all(position, color, energy * 0.25, 4.0, duration * 1.6)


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
