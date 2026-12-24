class_name WeaponEffects
extends RefCounted
## Efekty strzału i trafienia:
## - dym i kurz: dym objętościowy z symulacji powietrza (SmokeField, scripts/effects/smoke_field.gd).
##   Wylatuje z lufy, rozpręża się, kłębi, unosi, płynie z wiatrem (węzeł Wind) i opływa wozy.
##   Gorący gaz przez chwilę sam świeci (ogień w chmurze),
## - błyski ognia z kształtem z szumu (shaders/effects/flash.gdshader), każdy inny,
## - iskry, płonące odłamki, grudy i bryzgi ziemi, płatki sabotu (cząsteczki),
## - błyski światła (oświetlają też dym) i ślady po trafieniach (dziura w pancerzu przez chwilę się żarzy).
## Każdy element sam się usuwa, gdy się skończy. Wszystko jest losowane, więc żadne dwa strzały nie są takie same.

## Ile śladów po trafieniach zostaje na mapie (najstarsze znikają).
const MAX_DECALS := 40
const FLASH_SHADER := preload("res://shaders/effects/flash.gdshader")

## Iskry z pancerza: biało-żółte, szybko stygną do czerwieni.
const SPARKS := [Color(7.0, 6.0, 4.0, 1.0), Color(5.0, 2.6, 0.8, 1.0), Color(1.8, 0.45, 0.05, 0.7), Color(0.3, 0.05, 0.0, 0.0)]
## Płonące odłamki penetratora (wolfram sam się zapala): długo świecą i migoczą.
const BURNING := [Color(9.0, 8.0, 6.0, 1.0), Color(6.0, 4.0, 1.6, 1.0), Color(7.0, 3.6, 1.0, 1.0), Color(2.5, 0.8, 0.1, 0.8),
		Color(0.6, 0.1, 0.0, 0.0)]
## Ziarna prochu wylatujące z lufy.
const POWDER := [Color(6.0, 4.0, 1.6, 1.0), Color(3.0, 1.2, 0.3, 0.8), Color(0.6, 0.15, 0.02, 0.0)]
## Bryzgi ziemi (oświetlone, nie świecą).
const DIRT := [Color(0.22, 0.18, 0.13, 1.0), Color(0.25, 0.21, 0.16, 0.9), Color(0.3, 0.26, 0.2, 0.0)]

static var _soft_texture: Texture2D
static var _flash_noise: NoiseTexture2D
static var _quad: QuadMesh
static var _materials := {}
static var _decals: Array = []


## Strzał. Kolejność jak w prawdziwym działie:
## 1. błysk przy samym wylocie, strumień ognia i kula ognia przed lufą (2-4 klatki),
## 2. gorący gaz, który przez chwilę świeci, potem rozpręża się w szarobiały kłąb i unosi,
## 3. fala podmuchu podrywa kurz z ziemi przed wozem,
## 4. po chwili z lufy wylatuje jeszcze kłąb gazu, a lufa dymi (`barrel` = wylot lufy).
## Siła ładunku, kierunki kłębów, kurz i kształt ognia są losowane przy każdym strzale.
## `hidden_layers` (warstwa własnego wozu): ognia nie widać w celowniku strzelającego,
## bo zamiast niego ekran celownika sam błyska.
static func muzzle_blast(world: Node, muzzle: Vector3, direction: Vector3, ground: Variant, barrel: Node3D = null,
		hidden_layers := 0) -> void:
	var charge := randf_range(0.8, 1.2)
	var flat := Vector3(direction.x, 0.0, direction.z)
	flat = flat.normalized() if flat.length() > 0.1 else Vector3.FORWARD
	var side := flat.cross(Vector3.UP)
	var field := SmokeField.at(world, muzzle, muzzle + flat * 6.0)
	_muzzle_fire(world, muzzle, direction, charge, hidden_layers)
	_flash_light(world, muzzle + direction * 2.0, Color(1.0, 0.72, 0.4), 30.0 * charge, 30.0, 0.09)
	if field == null:
		if barrel:
			smoulder(barrel, 4.0, 1.0)
		return
	# Gaz prochowy: szybki strumień wzdłuż lufy...
	field.add_emitter({
		from = muzzle, to = muzzle + direction * randf_range(2.5, 4.5), radius = randf_range(0.7, 1.0),
		duration = 0.05, velocity = direction * randf_range(30.0, 50.0) * charge, spread = randf_range(3.0, 7.0),
		push = 0.8, smoke = randf_range(10.0, 18.0) * charge, heat = 30.0, jitter = 12.0, expand = 3.0,
		seed = randf() * 100.0,
	})
	# ...kłęby, które rozchodzą się za wylotem w losowych kierunkach (gorące, więc idą w górę)...
	for _i in randi_range(2, 6):
		var heading := (direction + side * randf_range(-0.8, 0.8) + Vector3.UP * randf_range(-0.15, 0.6)).normalized()
		var start := muzzle + direction * randf_range(0.5, 3.5)
		field.add_emitter({
			from = start, to = start + heading * randf_range(1.0, 3.0), radius = randf_range(0.8, 1.8),
			duration = randf_range(0.03, 0.08), velocity = heading * randf_range(6.0, 24.0) + Vector3.UP * randf_range(0.0, 3.0),
			spread = randf_range(1.0, 8.0), push = 0.7, smoke = randf_range(8.0, 20.0) * charge,
			heat = randf_range(10.0, 22.0), jitter = 10.0, expand = randf_range(1.0, 5.0), seed = randf() * 100.0,
		})
	# ...czasem pierścień gazu dookoła lufy (gaz wychodzi za pociskiem i zawija się na boki)...
	if randf() < 0.45:
		var ring_at := muzzle + direction * randf_range(1.2, 2.5)
		var up := side.cross(direction).normalized()
		var tilt := randf() * TAU
		for k in 6:
			var angle := tilt + TAU * k / 6.0
			var radial := side * cos(angle) + up * sin(angle)
			field.add_emitter({
				from = ring_at + radial * 0.8, radius = randf_range(0.6, 0.9), duration = 0.05,
				velocity = radial * randf_range(5.0, 10.0) + direction * 4.0, push = 0.7,
				smoke = randf_range(5.0, 10.0) * charge, heat = 10.0, jitter = 5.0, seed = randf() * 100.0,
			})
	# ...i chwilę później kłąb z lufy, gdy gaz z przewodu lufy uchodzi za pociskiem. Wychodzi z lufy
	# tam, gdzie lufa jest w tej chwili (wóz mógł odjechać, a wieża się obrócić).
	var puff := {
		delay = randf_range(0.25, 0.6), from = muzzle, to = muzzle + direction * 1.5, radius = 0.6,
		duration = randf_range(0.3, 0.6), fade_out = true, velocity = direction * randf_range(4.0, 9.0), push = 0.5,
		smoke = randf_range(5.0, 9.0), heat = 6.0, jitter = 3.0, seed = randf() * 100.0,
	}
	if barrel:
		puff.follow = barrel
	field.add_emitter(puff)
	# Fala podmuchu uderza w ziemię przed wozem i rozdmuchuje kurz na boki tuż nad ziemią: kurz zaczyna
	# się nisko, rozpełza się i dopiero potem unosi (im niżej lufa, tym więcej kurzu).
	if ground is Dictionary and not ground.is_empty():
		var at: Vector3 = ground.position + Vector3.UP * 0.15
		var strength := clampf(1.3 - (muzzle.y - at.y) / 5.0, 0.3, 1.0) * charge * randf_range(0.6, 1.3)
		var center := at + flat * randf_range(1.0, 3.0)
		for _i in randi_range(6, 10):
			var angle := randf_range(-1.8, 1.8)
			var out := (flat * cos(angle) + side * sin(angle)).normalized()
			var spot := center + out * randf_range(0.5, 3.5)
			field.add_emitter({
				from = spot, to = spot + out * randf_range(0.5, 1.5), radius = randf_range(0.5, 0.9),
				duration = randf_range(0.06, 0.12), velocity = out * randf_range(7.0, 14.0) + Vector3.UP * randf_range(0.5, 2.0),
				spread = randf_range(1.0, 3.0), push = 0.7, flat = 1.0, dust = randf_range(6.0, 16.0) * strength,
				heat = 2.0, jitter = 5.0, expand = randf_range(4.0, 8.0), seed = randf() * 100.0,
			})
	if barrel:
		smoulder(barrel, randf_range(3.0, 5.0), 1.0)


## Ogień z wylotu: gwiazda przy samej lufie (najjaśniejsza), strumień ognia wzdłuż lufy i 1-2 kule ognia
## przed nią. Trwa 3-4 klatki. Do tego kilka ziaren prochu, które wylatują jako iskry.
static func _muzzle_fire(world: Node, muzzle: Vector3, direction: Vector3, charge: float, layers: int) -> void:
	_flash(world, muzzle, direction, 1, Vector2(randf_range(2.5, 5.0) * charge, randf_range(0.8, 1.4) * charge), {
		life = randf_range(0.04, 0.065), tongues = 6.0, raggedness = randf_range(0.5, 0.9),
	}, layers)
	for _i in randi_range(1, 2):
		var at := muzzle + direction * randf_range(1.0, 3.2) + Vector3(randf_range(-0.3, 0.3), randf_range(-0.2, 0.4),
				randf_range(-0.3, 0.3))
		_flash(world, at, direction, 0, Vector2.ONE * randf_range(1.8, 3.4) * charge, {
			life = randf_range(0.04, 0.075), tongues = randf_range(5.0, 9.0), raggedness = randf_range(0.5, 1.0),
			grow = randf_range(1.2, 1.6),
		}, layers)
	_flash(world, muzzle + direction * 0.25, direction, 0, Vector2.ONE * randf_range(1.0, 1.6), {
		life = 0.035, tongues = randf_range(9.0, 14.0), raggedness = 1.0,
		core = Vector3(14.0, 12.0, 8.0), flame = Vector3(8.0, 5.0, 1.8),
	}, layers)
	var grains := _burst(world, muzzle + direction * 0.5, direction, {
		amount = randi_range(8, 20), lifetime = 0.3, speed = Vector2(25, 70), spread = 10.0, damping = 30.0,
		gravity = Vector3(0, -9.8, 0), size = Vector2(0.4, 0.9), streaks = true, colors = POWDER,
	})
	if layers != 0:
		grains.layers = layers


## Jeden błysk ognia (shaders/effects/flash.gdshader). `mode` 0 = kula ognia, 1 = strumień wzdłuż `axis`.
## `size`: średnica (kula) albo długość i szerokość (strumień). Klucze `settings`: life (s), tongues,
## raggedness, grow (ile razy urośnie), core, flame, edge (kolory HDR jako Vector3).
static func _flash(world: Node, at: Vector3, axis: Vector3, mode: int, size: Vector2, settings: Dictionary,
		layers := 0) -> void:
	var material := ShaderMaterial.new()
	material.shader = FLASH_SHADER
	material.set_shader_parameter(&"noise_texture", _noise_texture())
	material.set_shader_parameter(&"mode", mode)
	material.set_shader_parameter(&"axis", axis.normalized())
	material.set_shader_parameter(&"seed", randf() * 50.0)
	material.set_shader_parameter(&"tongues", settings.get("tongues", 7.0))
	material.set_shader_parameter(&"raggedness", settings.get("raggedness", 0.7))
	for key in ["core", "flame", "edge"]:
		if settings.has(key):
			material.set_shader_parameter(StringName(key + "_color"), settings[key])
	var sprite := MeshInstance3D.new()
	sprite.mesh = _quad_mesh()
	sprite.material_override = material
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# Shader sam obraca kwadrat do kamery, więc węzeł nie może zniknąć, gdy patrzy się z boku.
	sprite.extra_cull_margin = maxf(size.x, size.y) * 2.0
	if layers != 0:
		sprite.layers = layers
	world.add_child(sprite)
	var start := Basis.from_scale(Vector3(size.x, size.y, 1.0))
	sprite.global_transform = Transform3D(start, at)
	var life: float = settings.get("life", 0.05)
	var tween := sprite.create_tween()
	# Pełna jasność przez pierwszą klatkę, potem szybkie gaśnięcie, a kula w tym czasie rośnie.
	tween.tween_interval(0.012)
	tween.tween_method(func(value: float) -> void: material.set_shader_parameter(&"intensity", value), 1.0, 0.0, life) \
			.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	var grow: float = settings.get("grow", 1.25)
	tween.parallel().tween_property(sprite, "scale", Vector3(size.x * grow, size.y * grow, 1.0), life)
	tween.tween_callback(sprite.queue_free)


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


## Dym z komory łusek przy wyrzucie łuski. `follow`: część wieży z komorą (dym jedzie z wozem).
static func casing_puff(world: Node, at: Vector3, up: Vector3, follow: Node3D = null) -> void:
	var field := SmokeField.at(world, at, at)
	if field == null:
		return
	var puff := {
		from = at, radius = 0.5, duration = 0.3, velocity = up * 3.0, push = 0.6, smoke = 5.0, heat = 3.0,
	}
	if follow:
		puff.follow = follow
	field.add_emitter(puff)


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


## Trafienie pocisku lecącego z prędkością `velocity`.
## - Pancerz: oślepiający biały błysk, snop iskier odbity od pancerza, płonące odłamki penetratora,
##   które spadają łukiem, kawałki metalu, kłąb ciemnego dymu i żarząca się dziura, z której potem leci dym.
## - Ziemia: pocisk pod małym kątem wyrzuca ziemię do przodu (w kierunku lotu), więc bryzgi, grudy
##   i kurz tworzą wydłużony pióropusz zamiast równego słupa. Kurz płynie potem z wiatrem.
static func impact(world: Node, point: Vector3, normal: Vector3, velocity: Vector3, armor: bool) -> void:
	var direction := velocity.normalized() if velocity.length() > 1.0 else -normal
	var field := SmokeField.at(world, point, point, Vector3(30, 16, 30))
	SoundLibrary.play_at(world, "trafienie_pancerz" if armor else "trafienie_ziemia", point, 4.0)
	if armor:
		_armor_hit(world, field, point, normal, direction)
	else:
		_ground_hit(world, field, point, normal, direction)


static func _armor_hit(world: Node, field: SmokeField, point: Vector3, normal: Vector3, direction: Vector3) -> void:
	var bounce := direction.bounce(normal).normalized()
	var spray := (normal * 0.7 + bounce).normalized()
	_flash(world, point + normal * 0.2, normal, 0, Vector2.ONE * randf_range(2.2, 3.4), {
		life = 0.06, tongues = randf_range(10.0, 16.0), raggedness = 1.0, grow = 1.4,
		core = Vector3(16.0, 15.0, 12.0), flame = Vector3(9.0, 6.5, 3.0), edge = Vector3(2.5, 1.0, 0.2),
	})
	_flash(world, point + spray * 0.6, spray, 1, Vector2(randf_range(2.0, 3.5), randf_range(0.8, 1.2)), {
		life = 0.05, raggedness = 1.0, core = Vector3(12.0, 10.0, 7.0), flame = Vector3(7.0, 4.0, 1.4),
	})
	_flash_light(world, point + normal * 0.6, Color(1.0, 0.88, 0.7), 40.0, 22.0, 0.12)
	# Snop iskier: szybkie, krótkie, odbite od pancerza.
	_burst(world, point, spray, {
		amount = randi_range(180, 260), lifetime = randf_range(0.3, 0.45), speed = Vector2(20, 70), spread = 60.0,
		damping = 10.0, gravity = Vector3(0, -9.8, 0), size = Vector2(0.5, 1.5), streaks = true, colors = SPARKS,
	})
	# Płonące odłamki: wolniejsze, długo świecą i spadają łukiem.
	_burst(world, point, (normal + Vector3.UP * 0.5).normalized(), {
		amount = randi_range(30, 50), lifetime = 1.4, speed = Vector2(4, 16), spread = 75.0, damping = 1.0,
		gravity = Vector3(0, -9.8, 0), size = Vector2(0.06, 0.16), colors = BURNING,
	})
	var shard := BoxMesh.new()
	shard.size = Vector3(0.08, 0.03, 0.11)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.2, 0.19, 0.18)
	metal.metallic = 0.6
	metal.roughness = 0.5
	shard.material = metal
	_burst(world, point, spray, {
		amount = randi_range(8, 16), lifetime = 1.6, speed = Vector2(5, 15), spread = 60.0, damping = 0.3,
		gravity = Vector3(0, -9.8, 0), mesh = shard, spin = 900.0,
	})
	if field:
		for _i in randi_range(2, 3):
			var heading := (spray + Vector3(randf_range(-0.5, 0.5), randf_range(-0.1, 0.6), randf_range(-0.5, 0.5))).normalized()
			field.add_emitter({
				from = point, to = point + heading * randf_range(1.0, 2.2), radius = randf_range(0.8, 1.3),
				duration = 0.08, velocity = heading * randf_range(6.0, 14.0), spread = randf_range(3.0, 8.0), push = 0.8,
				soot = randf_range(12.0, 20.0), smoke = randf_range(4.0, 8.0), dust = randf_range(3.0, 7.0),
				heat = randf_range(20.0, 32.0), jitter = 8.0, expand = randf_range(6.0, 12.0), seed = randf() * 100.0,
			})
		field.add_emitter({
			from = point + normal * 0.25, radius = 0.45, duration = randf_range(5.0, 9.0), fade_out = true,
			velocity = normal * 0.8 + Vector3.UP * 0.8, push = 0.2, soot = randf_range(2.5, 3.5), heat = 4.0,
			jitter = 1.5, seed = randf() * 100.0,
		})
	_scorch(world, point, normal, direction, randf_range(0.7, 1.0), true)


static func _ground_hit(world: Node, field: SmokeField, point: Vector3, normal: Vector3, direction: Vector3) -> void:
	var along := direction - normal * direction.dot(normal)
	along = along.normalized() if along.length() > 0.05 else normal.cross(Vector3.RIGHT).normalized()
	# 1 = pocisk leci prawie po ziemi (długi pióropusz do przodu), 0 = spada z góry (wyrzut na boki).
	var grazing := clampf(1.0 - absf(direction.dot(normal)) * 1.5, 0.0, 1.0)
	var throw := (along * (0.4 + 1.4 * grazing) + normal).normalized()
	_flash(world, point + normal * 0.3, normal, 0, Vector2.ONE * randf_range(0.6, 1.1), {
		life = 0.03, tongues = 12.0, raggedness = 1.0, core = Vector3(6.0, 4.5, 2.5), flame = Vector3(3.0, 1.5, 0.4),
	})
	_flash_light(world, point + normal * 0.5, Color(1.0, 0.8, 0.55), 6.0, 10.0, 0.05)
	# Bryzgi ziemi: chmura drobnych grudek wyrzucona do przodu, spada łukiem.
	_burst(world, point, throw, {
		amount = randi_range(90, 150), lifetime = 1.6, speed = Vector2(5, 22), spread = 24.0, damping = 0.8,
		gravity = Vector3(0, -9.8, 0), size = Vector2(0.1, 0.35), colors = DIRT, lit = true,
	})
	var clod := BoxMesh.new()
	clod.size = Vector3(0.14, 0.1, 0.12)
	var dirt := StandardMaterial3D.new()
	dirt.albedo_color = Color(0.24, 0.2, 0.15)
	clod.material = dirt
	_burst(world, point, throw, {
		amount = randi_range(25, 45), lifetime = 2.0, speed = Vector2(4, 14), spread = 32.0, damping = 0.4,
		gravity = Vector3(0, -9.8, 0), mesh = clod, spin = 700.0,
	})
	if field:
		# Pióropusz kurzu wzdłuż drogi pocisku: kilka nierównych wyrzutów w kierunku lotu.
		var reach := 1.0 + 6.0 * grazing
		for _i in randi_range(3, 6):
			var start := point + along * randf_range(0.0, reach) + normal * 0.2
			var heading := (throw + Vector3(randf_range(-0.35, 0.35), randf_range(-0.1, 0.4), randf_range(-0.35, 0.35))).normalized()
			field.add_emitter({
				from = start, to = start + heading * randf_range(0.8, 2.5), radius = randf_range(0.7, 1.5),
				duration = randf_range(0.06, 0.12), velocity = heading * randf_range(4.0, 10.0), spread = randf_range(2.0, 6.0),
				push = 0.75, dust = randf_range(7.0, 16.0), jitter = 7.0, expand = randf_range(3.0, 7.0),
				seed = randf() * 100.0,
			})
		field.add_emitter({
			from = point, to = point + along * reach, radius = randf_range(1.8, 2.8), duration = 0.12,
			velocity = Vector3.UP * 1.2 + along * 2.0, spread = randf_range(4.0, 8.0), push = 0.6, flat = 1.0,
			dust = randf_range(3.0, 6.0), jitter = 4.0, seed = randf() * 100.0,
		})
	_scorch(world, point, normal, direction, randf_range(1.6, 2.4) * (1.0 + grazing), false)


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
## streaks (świecąca kreska wzdłuż lotu), lit (oświetlona plamka, np. ziemia; bez tego plamka świeci),
## mesh (własna bryła zamiast plamki), spin (obrót w stopniach na sekundę).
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
	elif settings.get("lit", false):
		var blob := QuadMesh.new()
		blob.material = _dirt_material()
		particles.draw_pass_1 = blob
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


## Oświetlona plamka ziemi (bryzgi przy trafieniu w ziemię).
static func _dirt_material() -> StandardMaterial3D:
	if _materials.has("dirt"):
		return _materials["dirt"]
	var material := StandardMaterial3D.new()
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = _soft()
	material.roughness = 1.0
	_materials["dirt"] = material
	return material


## Kwadrat 1 x 1 m dla błysków (shader sam go obraca i skaluje).
static func _quad_mesh() -> QuadMesh:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE
	return _quad


## Szum, z którego shader błysku robi języki ognia.
static func _noise_texture() -> NoiseTexture2D:
	if _flash_noise == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 1.0 / 24.0
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = 4
		_flash_noise = NoiseTexture2D.new()
		_flash_noise.width = 128
		_flash_noise.height = 128
		_flash_noise.seamless = true
		_flash_noise.normalize = true
		_flash_noise.noise = noise
	return _flash_noise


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
	# Ten sam błysk rozświetla dym w pobliżu (gaśnie trochę wolniej, bo dym pojawia się klatkę później).
	SmokeField.flash_all(position, color, energy * 0.15, light_range * 0.25, duration * 1.5)


## Ciemny ślad po trafieniu, wydłużony w kierunku lotu pocisku. `glow`: dziura przez kilka sekund
## żarzy się na pomarańczowo (trafienie w pancerz).
static func _scorch(world: Node, point: Vector3, normal: Vector3, direction: Vector3, size: float, glow: bool) -> void:
	var decal := Decal.new()
	decal.texture_albedo = _radial(Color(0.05, 0.045, 0.04, 0.95), Color(0.1, 0.09, 0.08, 0.0))
	var along := direction - normal * direction.dot(normal)
	var stretch := clampf(along.length() * 1.5, 0.0, 1.0)
	decal.size = Vector3(size, 0.6, size * (1.0 + stretch))
	if glow:
		# Żarzy się tylko środek (dziura), brzeg emisji musi być czarny, inaczej świeci cały kwadrat.
		decal.texture_emission = _radial(Color(1.0, 0.6, 0.2, 1.0), Color(0.0, 0.0, 0.0, 1.0), 0.18, Color(0.7, 0.12, 0.0, 1.0))
		decal.emission_energy = 6.0
	world.add_child(decal)
	# Decal rzutuje wzdłuż swojej osi -Y, więc oś Y ustawiamy na normalną powierzchni, a Z wzdłuż lotu.
	var y := normal.normalized()
	var z := along.normalized() if along.length() > 0.05 else y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.FORWARD).normalized()
	decal.global_transform = Transform3D(Basis(y.cross(z), y, z), point)
	if glow:
		var tween := decal.create_tween()
		tween.tween_property(decal, "emission_energy", 0.0, randf_range(2.5, 4.0)).set_ease(Tween.EASE_IN)
	_decals = _decals.filter(is_instance_valid)
	_decals.append(decal)
	while _decals.size() > MAX_DECALS:
		var oldest: Object = _decals.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()


## Okrągły gradient od `inner` (środek) do `outer` (brzeg), opcjonalnie z kolorem `middle` w odległości `middle_at`.
static func _radial(inner: Color, outer: Color, middle_at := 0.0, middle := Color.BLACK) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, inner)
	gradient.set_color(1, outer)
	if middle_at > 0.0:
		gradient.add_point(middle_at, middle)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	return texture


## Obrót, w którym oś +Z wskazuje `direction`.
static func _basis_facing(direction: Vector3) -> Basis:
	var z := direction.normalized()
	var helper := Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT
	var x := helper.cross(z).normalized()
	return Basis(x, z.cross(x), z)
