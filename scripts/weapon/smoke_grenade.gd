class_name SmokeGrenade
extends Node3D
## Lecący granat dymny i jego rozerwanie (granat z czerwonym fosforem, jak L8 albo M76).
##
## Jak to wygląda naprawdę: granat leci 20-50 m i mały ładunek rozrywa go kilka metrów nad ziemią.
## Rozlatują się płonące kawałki fosforu, które spadają, dymią w locie i dalej dymią na ziemi.
## Zasłona od ziemi do ok. 7 m powstaje w 2-6 s i trzyma się do ok. 3 minut, płynąc z wiatrem.
##
## W grze:
## - granat leci łukiem, obracając się, i rozrywa się, gdy przeleci w poziomie `burst_distance` m
##   (SmokeLauncher dobiera prędkość tak, żeby był wtedy na zadanej wysokości),
## - błysk, pomarańczowe iskry i drobiny fosforu, mały obłoczek w miejscu rozerwania,
## - 7-9 płonących kawałków rozlatuje się na boki i w dół jak płatki kwiatu, każdy z cienką smugą, a na ziemi
##   dymi 40-70 s nierównymi kłębkami. Chmura gęstnieje stopniowo i ma nieregularny kształt (inny przy każdym granacie)
##   i sięga od miejsca rozerwania do ziemi.
## Dym trafia do obszaru zasłony dymnej (SmokeField z `screen`), więc zasłania też termowizję.
## Granat, który uderzy w coś przed rozerwaniem (ziemia, wóz), rozrywa się w miejscu uderzenia.

## Płonący fosfor: jasnopomarańczowy, potem pomarańczowy, na końcu ciemnoczerwony.
const PHOSPHORUS := [Color(12.0, 7.5, 2.5, 1.0), Color(10.0, 4.8, 1.2, 1.0), Color(7.0, 2.6, 0.5, 0.95),
		Color(2.5, 0.6, 0.08, 0.6), Color(0.5, 0.1, 0.0, 0.0)]
## Iskry ładunku rozrywającego: pomarańczowo-żółte.
const SPARKS := [Color(12.0, 8.0, 3.0, 1.0), Color(9.0, 4.2, 1.0, 1.0), Color(4.0, 1.2, 0.15, 0.7),
		Color(0.6, 0.1, 0.0, 0.0)]
const GRAVITY := 9.8
## Granat bez rozerwania (np. zgubiony nad przepaścią) znika po tym czasie (s).
const SAFETY_FUSE := 6.0

## Po ilu metrach lotu w poziomie granat się rozrywa.
var burst_distance := 30.0
## Środek obszaru zasłony dymnej (wspólny dla całej salwy).
var screen_center := Vector3.ZERO
## Czy granat już się rozerwał (do testów).
var has_burst := false
var burst_position := Vector3.ZERO
## Co trafił granat, jeśli rozerwał się przy uderzeniu (null = rozerwał się w powietrzu).
var hit_collider: Object = null

var _position := Vector3.ZERO
var _velocity := Vector3.ZERO
var _exclude: Array[RID] = []
var _mesh: MeshInstance3D
var _mesh_center := Vector3.ZERO
var _spin := Basis.IDENTITY
var _spin_axis := Vector3.RIGHT
var _spin_speed := 0.0
var _age := 0.0
var _delay := 0.0
var _launch_position := Vector3.ZERO


## Wystrzeliwuje granat. `mesh` to kopia granatu z modelu (z jego obrotem), `mesh_center` to środek jego siatki.
func launch(start: Vector3, velocity: Vector3, exclude: Array[RID], mesh: MeshInstance3D = null,
		mesh_center := Vector3.ZERO, delay := 0.0) -> void:
	name = "SmokeGrenade"
	_position = start
	_launch_position = start
	_velocity = velocity
	_exclude = exclude
	_delay = delay
	top_level = true
	global_position = start
	if mesh:
		_mesh = mesh
		_mesh_center = mesh_center
		# Kopia ma już obrót granatu w świecie (ustawia go SmokeLauncher).
		_spin = mesh.basis.orthonormalized()
		mesh.top_level = true
		mesh.layers = 1
		mesh.visible = delay <= 0.0
		add_child(mesh)
		_place_mesh(0.0)
	_spin_axis = velocity.cross(Vector3.UP).normalized() if absf(velocity.normalized().y) < 0.99 else Vector3.RIGHT
	_spin_speed = randf_range(6.0, 14.0)
	if delay <= 0.0:
		_launch_effects()


func get_flight_position() -> Vector3:
	return _position


func _physics_process(delta: float) -> void:
	if has_burst:
		return
	if _delay > 0.0:
		_delay -= delta
		if _delay <= 0.0:
			if _mesh:
				_mesh.visible = true
			_launch_effects()
		return
	_age += delta
	_velocity += Vector3.DOWN * GRAVITY * delta
	var next := _position + _velocity * delta
	var query := PhysicsRayQueryParameters3D.create(_position, next)
	query.exclude = _exclude
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		_position = hit.position + (hit.normal as Vector3) * 0.2
		hit_collider = hit.collider
		_burst()
		return
	_position = next
	_spin = Basis(_spin_axis, _spin_speed * delta) * _spin
	var travelled := Vector2(_position.x - _launch_position.x, _position.z - _launch_position.z).length()
	if travelled >= burst_distance or _age >= SAFETY_FUSE:
		_burst()


func _process(_delta: float) -> void:
	if _mesh and not has_burst:
		_place_mesh(Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second)


func _place_mesh(ahead: float) -> void:
	var at := _position + (_velocity * ahead if _delay <= 0.0 else Vector3.ZERO)
	# Siatka granatu ma środek w `_mesh_center`, a ten ma być w miejscu granatu.
	_mesh.global_transform = Transform3D(_spin, at - _spin * _mesh_center)
	global_position = at


## Ładunek wyrzucający: mały błysk i obłoczek przy wylocie rury.
func _launch_effects() -> void:
	var world := get_parent()
	var direction := _velocity.normalized()
	if not SoundLibrary.has_file("granat_salwa"):
		SoundLibrary.play_at(world, "granat_wystrzal", _position, -2.0)
	WeaponEffects._flash(world, _position, direction, 0, Vector2.ONE * randf_range(0.35, 0.55), {
		life = 0.03, tongues = 10.0, raggedness = 1.0,
	})
	var field := SmokeField.at(world, _position, _position)
	if field:
		field.add_emitter({
			from = _position, to = _position + direction * 0.6, radius = 0.35, duration = 0.1,
			velocity = direction * 6.0, push = 0.6, smoke = 6.0, heat = 3.0, jitter = 2.0, seed = randf() * 100.0,
		})
		# Cienka smuga za lecącym granatem.
		field.add_emitter({
			follow = self, from = _position, radius = 0.25, duration = 0.5, fade_out = true,
			velocity = Vector3.ZERO, push = 0.1, smoke = 2.5, heat = 1.0, seed = randf() * 100.0,
		})


func _burst() -> void:
	has_burst = true
	burst_position = _position
	if _mesh:
		_mesh.visible = false
	burst(get_parent(), _position, _velocity, screen_center, _exclude)
	# Węzeł zostaje chwilę (smuga za nim już się kończy), potem znika.
	get_tree().create_timer(5.0).timeout.connect(queue_free)
	set_physics_process(false)


## Rozerwanie granatu w `point`. Działa też bez karty graficznej (wtedy bez dymu i bez płonących kawałków).
static func burst(world: Node, point: Vector3, velocity: Vector3, center: Vector3, exclude: Array[RID] = []) -> void:
	var drift := Vector3(velocity.x, 0.0, velocity.z) * 0.2
	SoundLibrary.play_at(world, "granat_wybuch", point, 2.0)
	# Błysk ładunku rozrywającego: pomarańczowo-żółta kula ognia.
	WeaponEffects._flash(world, point, Vector3.UP, 0, Vector2.ONE * randf_range(1.4, 2.2), {
		life = randf_range(0.07, 0.1), tongues = randf_range(9.0, 14.0), raggedness = 1.0, grow = 1.7,
		core = Vector3(14.0, 11.0, 6.0), flame = Vector3(10.0, 5.0, 1.4), edge = Vector3(3.0, 1.0, 0.15),
	})
	WeaponEffects._flash_light(world, point, Color(1.0, 0.7, 0.35), 30.0, 26.0, 0.25)
	WeaponEffects._burst(world, point, Vector3.UP, {
		amount = randi_range(70, 100), lifetime = 0.55, speed = Vector2(10, 30), spread = 180.0, damping = 8.0,
		gravity = Vector3(0, -9.8, 0), size = Vector2(0.6, 1.3), streaks = true, colors = SPARKS,
	})
	# Drobiny płonącego fosforu: dużo, rozlatują się na boki, spadają łukiem i długo świecą na pomarańczowo.
	WeaponEffects._burst(world, point, Vector3.UP, {
		amount = randi_range(70, 110), lifetime = randf_range(2.4, 3.2), speed = Vector2(3, 12), spread = 110.0,
		damping = 1.0, gravity = Vector3(0, -7.0, 0), size = Vector2(0.08, 0.2), colors = PHOSPHORUS,
	})
	var field := SmokeField.at(world, point, center, Vector3.ZERO, true)
	if field == null:
		return
	# Mały, nierówny obłoczek w miejscu rozerwania (kilka kłębków w różne strony, nie jedna kula).
	for _i in randi_range(3, 5):
		var out := Vector3(randf_range(-1, 1), randf_range(-0.6, 0.6), randf_range(-1, 1)).normalized()
		field.add_emitter({
			from = point, to = point + out * randf_range(0.8, 2.0), radius = randf_range(0.5, 0.9), duration = 0.1,
			velocity = out * randf_range(4.0, 9.0) + drift, push = 0.6, smoke = randf_range(10.0, 18.0), heat = 0.5,
			jitter = 5.0, expand = randf_range(2.0, 4.0), seed = randf() * 100.0,
		})
	# Płonące kawałki rozlatują się na boki i w dół jak płatki kwiatu, każdy z inną siłą, więc chmura
	# jest za każdym razem inna: luźne smugi od miejsca rozerwania do ziemi, a potem dym z ziemi.
	var pieces := randi_range(7, 9)
	var turn := randf() * TAU
	for i in pieces:
		var angle := turn + TAU * (i + randf_range(-0.35, 0.35)) / pieces
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var piece := BurningPiece.new()
		world.add_child(piece)
		piece.start(field, point, out * randf_range(3.0, 11.0) + Vector3.UP * randf_range(-1.0, 4.0) + drift, exclude)


## Płonący kawałek fosforu: świecąca pomarańczowa kula, która spada łukiem z cienką smugą dymu,
## a na ziemi dymi nierównymi kłębkami (co chwilę w innym miejscu, z inną siłą), coraz słabiej.
class BurningPiece extends Node3D:
	var _velocity := Vector3.ZERO
	var _exclude: Array[RID] = []
	var _landed := false
	var _field: SmokeField
	var _glow: MeshInstance3D
	var _light: OmniLight3D
	var _burn_time := 0.0
	var _age := 0.0
	var _next_puff := 0.0
	var _strength := 1.0

	func start(field: SmokeField, at: Vector3, velocity: Vector3, exclude: Array[RID]) -> void:
		name = "BurningPiece"
		top_level = true
		global_position = at
		_velocity = velocity
		_exclude = exclude
		_field = field
		_burn_time = randf_range(40.0, 70.0)
		_strength = randf_range(0.6, 1.3)
		var sphere := SphereMesh.new()
		sphere.radius = 0.07
		sphere.height = 0.14
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(1.0, 0.65, 0.25)
		material.emission_enabled = true
		material.emission = Color(1.0, 0.5, 0.12)
		material.emission_energy_multiplier = 14.0
		sphere.material = material
		_glow = MeshInstance3D.new()
		_glow.mesh = sphere
		_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_glow)
		_light = OmniLight3D.new()
		_light.light_color = Color(1.0, 0.6, 0.25)
		_light.light_energy = 3.0
		_light.omni_range = 5.0
		add_child(_light)
		# Cienka smuga w locie (wąska i postrzępiona, więc wiatr i zawirowania szybko ją rozrywają).
		field.add_emitter({
			follow = self, from = at, radius = 1.0, duration = 1.6, fade_out = true, velocity = Vector3.ZERO,
			push = 0.05, smoke = randf_range(18.0, 26.0) * _strength, heat = 0.6, jitter = 2.5, seed = randf() * 100.0,
		})

	func _physics_process(delta: float) -> void:
		_age += delta
		var fade := clampf(1.0 - _age / _burn_time, 0.0, 1.0)
		_glow.scale = Vector3.ONE * (0.35 + 0.65 * fade) * randf_range(0.85, 1.15)
		# Światło tylko przez pierwsze sekundy (dużo kawałków naraz to dużo świateł).
		if _light:
			_light.light_energy = 3.0 * clampf(1.0 - _age / 5.0, 0.0, 1.0) * randf_range(0.7, 1.0)
			if _age > 5.0:
				_light.queue_free()
				_light = null
		if _age >= _burn_time:
			queue_free()
			return
		if _landed:
			_smoke_on_ground(fade)
			return
		_velocity += Vector3.DOWN * GRAVITY * delta
		_velocity -= _velocity * minf(1.0 * delta, 0.5)
		var next := global_position + _velocity * delta
		var query := PhysicsRayQueryParameters3D.create(global_position, next)
		query.exclude = _exclude
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			global_position = next
		else:
			global_position = hit.position + (hit.normal as Vector3) * 0.05
			_landed = true
			_next_puff = _age

	## Na ziemi: co 0,2-0,5 s krótki kłębek w trochę innym miejscu, z inną siłą i kierunkiem.
	## Z wielu takich kłębków powstaje luźna, nierówna chmura, a nie gładki słup.
	func _smoke_on_ground(fade: float) -> void:
		if _age < _next_puff or not is_instance_valid(_field) or _field.is_queued_for_deletion():
			return
		_next_puff = _age + randf_range(0.2, 0.5)
		# Najpierw dymi mocno, potem coraz słabiej (fosfor się dopala).
		var amount := _strength * randf_range(8.0, 16.0) * (0.25 + 0.75 * fade * fade)
		var at := global_position + Vector3(randf_range(-0.8, 0.8), randf_range(0.3, 1.2), randf_range(-0.8, 0.8))
		var drift := Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)) * 0.6
		_field.add_emitter({
			from = at, radius = randf_range(1.2, 2.0), duration = randf_range(0.25, 0.5),
			velocity = Vector3.UP * randf_range(1.5, 3.0) + drift, push = 0.25, smoke = amount * 2.0,
			heat = 0.6, jitter = 2.0, seed = randf() * 100.0,
		})
