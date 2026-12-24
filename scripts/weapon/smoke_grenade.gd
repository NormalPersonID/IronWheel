class_name SmokeGrenade
extends Node3D
## Lecący granat dymny i jego rozerwanie (granat z czerwonym fosforem, jak L8 albo M76).
##
## Granat leci łukiem, obracając się. Po `fuse_time` s albo gdy opadając zejdzie na `burst_height` m nad ziemię,
## mały ładunek rozrywa go w powietrzu:
## - krótki błysk ognia i światła (oświetla też dym), trzask iskier,
## - kula dymu, która w ciągu 1-3 s rośnie i opada w gęstą białoszarą chmurę,
## - płonące kawałki fosforu spadają łukiem, ciągną za sobą dym i dymią jeszcze na ziemi.
## Dym trafia do obszaru zasłony dymnej (SmokeField z `screen`), więc zasłania też termowizję i trzyma się kilka minut.
## Granat, który uderzy w coś przed rozerwaniem (ziemia, wóz), rozrywa się w miejscu uderzenia.

## Kolory płonącego fosforu: biało-żółty, potem pomarańczowy, na końcu ciemnoczerwony.
const PHOSPHORUS := [Color(10.0, 9.0, 7.0, 1.0), Color(8.0, 5.5, 2.5, 1.0), Color(5.0, 2.2, 0.6, 0.9),
		Color(1.6, 0.4, 0.05, 0.6), Color(0.4, 0.08, 0.0, 0.0)]
const GRAVITY := 9.8
## Opór powietrza granatu (1/m): tępy walec szybko zwalnia.
const DRAG := 0.004

var fuse_time := 2.3
var burst_height := 5.0
## Środek obszaru zasłony dymnej (wspólny dla całej salwy).
var screen_center := Vector3.ZERO
## Czy granat już się rozerwał (do testów).
var has_burst := false
var burst_position := Vector3.ZERO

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
	_velocity -= _velocity * minf(DRAG * _velocity.length() * delta, 0.5)
	var next := _position + _velocity * delta
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(_position, next)
	query.exclude = _exclude
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		_position = hit.position + (hit.normal as Vector3) * 0.2
		_burst()
		return
	_position = next
	_spin = Basis(_spin_axis, _spin_speed * delta) * _spin
	if _age >= fuse_time:
		_burst()
		return
	if _velocity.y < 0.0 and _height_above_ground() < burst_height:
		_burst()


func _process(_delta: float) -> void:
	if _mesh and not has_burst:
		_place_mesh(Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second)


func _place_mesh(ahead: float) -> void:
	var at := _position + (_velocity * ahead if _delay <= 0.0 else Vector3.ZERO)
	# Siatka granatu ma środek w `_mesh_center`, a ten ma być w miejscu granatu.
	_mesh.global_transform = Transform3D(_spin, at - _spin * _mesh_center)
	global_position = at


func _height_above_ground() -> float:
	var query := PhysicsRayQueryParameters3D.create(_position, _position + Vector3.DOWN * 50.0)
	query.exclude = _exclude
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return 50.0 if hit.is_empty() else _position.y - (hit.position as Vector3).y


## Ładunek wyrzucający: mały błysk i obłoczek przy wylocie rury.
func _launch_effects() -> void:
	var world := get_parent()
	var direction := _velocity.normalized()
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


## Rozerwanie granatu w `point`. Działa też bez karty graficznej (wtedy bez dymu).
static func burst(world: Node, point: Vector3, velocity: Vector3, center: Vector3, exclude: Array[RID] = []) -> void:
	var drift := velocity * 0.25
	# Błysk ładunku rozrywającego: biało-żółta kula ognia i trzask iskier.
	WeaponEffects._flash(world, point, Vector3.UP, 0, Vector2.ONE * randf_range(1.6, 2.6), {
		life = randf_range(0.06, 0.09), tongues = randf_range(9.0, 14.0), raggedness = 1.0, grow = 1.6,
		core = Vector3(14.0, 13.0, 10.0), flame = Vector3(9.0, 6.0, 2.5), edge = Vector3(2.5, 1.0, 0.2),
	})
	WeaponEffects._flash_light(world, point, Color(1.0, 0.86, 0.65), 25.0, 24.0, 0.15)
	WeaponEffects._burst(world, point, Vector3.UP, {
		amount = randi_range(60, 90), lifetime = 0.35, speed = Vector2(12, 35), spread = 180.0, damping = 12.0,
		gravity = Vector3(0, -9.8, 0), size = Vector2(0.4, 1.0), streaks = true, colors = WeaponEffects.SPARKS,
	})
	# Płonące drobiny fosforu: dużo małych, spadają łukiem i długo świecą.
	WeaponEffects._burst(world, point, (Vector3.UP + drift.normalized() * 0.3).normalized(), {
		amount = randi_range(50, 80), lifetime = randf_range(2.0, 2.8), speed = Vector2(3, 11), spread = 120.0,
		damping = 1.2, gravity = Vector3(0, -6.0, 0), size = Vector2(0.05, 0.14), colors = PHOSPHORUS,
	})
	var field := SmokeField.at(world, point, center, Vector3.ZERO, true)
	if field == null:
		return
	var seed := randf() * 100.0
	# Rozrywająca się kula dymu: szybko rośnie na boki i trochę w dół...
	field.add_emitter({
		from = point, radius = randf_range(1.4, 1.9), duration = 0.15, velocity = drift, spread = randf_range(8.0, 12.0),
		push = 0.8, smoke = randf_range(60.0, 80.0), heat = 6.0, jitter = 8.0, expand = randf_range(10.0, 16.0),
		seed = seed,
	})
	# ...potem chmura gęstnieje i opada za spadającymi kawałkami fosforu (1-3 s).
	var below := point + Vector3.DOWN * randf_range(2.0, 3.5) + drift * 0.5
	field.add_emitter({
		delay = 0.1, from = point, to = below, radius = randf_range(2.2, 2.9), duration = randf_range(2.0, 3.0),
		fade_out = true, velocity = Vector3.DOWN * 1.5 + drift * 0.3, spread = 2.0, push = 0.25,
		smoke = randf_range(14.0, 20.0), heat = 1.5, jitter = 3.0, expand = 1.5, seed = seed + 1.0,
	})
	# Kilka większych płonących kawałków: lecą łukiem, dymią w locie i jeszcze długo na ziemi.
	for _i in 2:
		var piece := BurningPiece.new()
		world.add_child(piece)
		var throw := Vector3(randf_range(-1, 1), randf_range(0.2, 1.0), randf_range(-1, 1)).normalized()
		piece.start(field, point, throw * randf_range(4.0, 9.0) + drift, exclude)


## Płonący kawałek fosforu: świecąca kropka z dymem, która spada i dymi na ziemi.
class BurningPiece extends Node3D:
	var _velocity := Vector3.ZERO
	var _exclude: Array[RID] = []
	var _landed := false
	var _field: SmokeField
	var _glow: MeshInstance3D
	var _light: OmniLight3D
	var _burn_time := 0.0
	var _age := 0.0

	func start(field: SmokeField, at: Vector3, velocity: Vector3, exclude: Array[RID]) -> void:
		name = "BurningPiece"
		top_level = true
		global_position = at
		_velocity = velocity
		_exclude = exclude
		_field = field
		_burn_time = randf_range(25.0, 45.0)
		var sphere := SphereMesh.new()
		sphere.radius = 0.06
		sphere.height = 0.12
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(1.0, 0.85, 0.6)
		material.emission_enabled = true
		material.emission = Color(1.0, 0.7, 0.35)
		material.emission_energy_multiplier = 8.0
		sphere.material = material
		_glow = MeshInstance3D.new()
		_glow.mesh = sphere
		_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_glow)
		_light = OmniLight3D.new()
		_light.light_color = Color(1.0, 0.75, 0.45)
		_light.light_energy = 1.5
		_light.omni_range = 3.0
		add_child(_light)
		# Dym w locie i potem słup dymu z ziemi (słabnie, gdy fosfor się dopala).
		field.add_emitter({
			follow = self, from = at, radius = 0.7, duration = _burn_time, fade_out = true,
			velocity = Vector3.UP * 0.6, push = 0.15, smoke = randf_range(5.0, 7.0), heat = 1.2, jitter = 1.2,
			seed = randf() * 100.0,
		})

	func _physics_process(delta: float) -> void:
		_age += delta
		var fade := clampf(1.0 - _age / _burn_time, 0.0, 1.0)
		# Światło tylko przez pierwsze sekundy (dużo kawałków naraz to dużo świateł).
		if _light:
			_light.light_energy = 1.5 * clampf(1.0 - _age / 4.0, 0.0, 1.0) * randf_range(0.7, 1.0)
			if _age > 4.0:
				_light.queue_free()
				_light = null
		_glow.scale = Vector3.ONE * (0.4 + 0.6 * fade)
		if _age >= _burn_time:
			queue_free()
			return
		if _landed:
			return
		_velocity += Vector3.DOWN * 9.8 * delta
		_velocity -= _velocity * minf(1.5 * delta, 0.5)
		var next := global_position + _velocity * delta
		var query := PhysicsRayQueryParameters3D.create(global_position, next)
		query.exclude = _exclude
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			global_position = next
		else:
			global_position = hit.position + (hit.normal as Vector3) * 0.05
			_landed = true
