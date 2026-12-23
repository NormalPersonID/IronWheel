class_name Projectile
extends Node3D
## Lecący pocisk podkalibrowy (APFSDS) ze smugaczem.
##
## Lot: grawitacja + opór powietrza (spadek prędkości ok. 70 m/s na 1 km), liczony co krok
## fizyki. Trafienie: promień od poprzedniej do nowej pozycji, więc pocisk nie przelatuje przez
## cienkie przeszkody mimo prędkości 1460 m/s (ok. 12 m na krok fizyki).
## Widać go jako jasną kropkę smugacza i smugę, która po chwili zamienia się w znikający dym.

## Grupa obiektów pancernych: trafienie w nie daje iskry zamiast grud ziemi.
const ARMOR_GROUP := &"cele"
const GRAVITY := 9.81
## Po tylu sekundach lotu pocisk znika (ok. 6 km).
const MAX_FLIGHT_TIME := 6.0
## Jak długo widać smugę za pociskiem (s).
const TRAIL_LIFE := 0.6
## Jak długo świeci smugacz w smudze (s).
const TRACER_GLOW_TIME := 0.1
## Najmniejsza szerokość smugi i kropki smugacza na ekranie (piksele), żeby było je widać z daleka.
const MIN_TRAIL_PIXELS := 2.0
const MIN_TRACER_PIXELS := 5.0

static var _trail_material: ShaderMaterial
static var _tracer_material: StandardMaterial3D

## Współczynnik oporu: przyspieszenie hamujące = drag × v² (1/m).
var drag := 4.9e-5
## Czy pocisk w coś trafił.
var has_hit := false
## W co trafił (do testów i przyszłych uszkodzeń).
var hit_collider: Object
var hit_position := Vector3.ZERO

var _velocity := Vector3.ZERO
var _position := Vector3.ZERO
var _exclude: Array[RID] = []
var _flight_time := 0.0
var _clock := 0.0
var _trail: Array = []  # [pozycja, czas]
var _dart: MeshInstance3D
var _tracer: MeshInstance3D
var _ribbon: MeshInstance3D
var _ribbon_mesh := ImmediateMesh.new()


## Wystrzeliwuje pocisk. `dart_mesh` (opcjonalnie) to model lotki z Blendera.
func launch(start: Vector3, velocity: Vector3, exclude: Array[RID], dart_mesh: MeshInstance3D = null) -> void:
	top_level = true
	_position = start
	_velocity = velocity
	_exclude = exclude
	_trail.append([start, 0.0])
	if dart_mesh:
		_dart = dart_mesh.duplicate() as MeshInstance3D
		_dart.top_level = true
		_dart.visible = true
		_dart.layers = 1
		add_child(_dart)
	_tracer = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	_tracer.mesh = quad
	_tracer.material_override = _tracer_mat()
	_tracer.top_level = true
	_tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_tracer)
	_ribbon = MeshInstance3D.new()
	_ribbon.mesh = _ribbon_mesh
	_ribbon.top_level = true
	_ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ribbon)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_update_visuals(0.0)


func get_velocity() -> Vector3:
	return _velocity


## Obecne położenie pocisku w świecie.
func get_flight_position() -> Vector3:
	return _position


func _physics_process(delta: float) -> void:
	_clock += delta
	if not has_hit:
		_fly(delta)
	while not _trail.is_empty() and _clock - _trail[0][1] > TRAIL_LIFE:
		_trail.pop_front()
	if has_hit and _trail.size() <= 1:
		queue_free()


func _fly(delta: float) -> void:
	var before := _velocity
	_velocity += (Vector3.DOWN * GRAVITY - _velocity * _velocity.length() * drag) * delta
	var next := _position + (before + _velocity) * 0.5 * delta
	var query := PhysicsRayQueryParameters3D.create(_position, next)
	query.exclude = _exclude
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		_position = hit.position
		has_hit = true
		hit_collider = hit.collider
		hit_position = hit.position
		var armor: bool = hit.collider is Node and (hit.collider as Node).is_in_group(ARMOR_GROUP)
		WeaponEffects.impact(get_parent(), hit.position, hit.normal, _velocity, armor)
		if _dart:
			_dart.visible = false
		_tracer.visible = false
	else:
		_position = next
	_trail.append([_position, _clock])
	_flight_time += delta
	if _flight_time > MAX_FLIGHT_TIME:
		has_hit = true
		_tracer.visible = false


func _process(_delta: float) -> void:
	_update_visuals(Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second)


## Kropka smugacza, model lotki i smuga. `ahead` = ile sekund od ostatniego kroku fizyki.
func _update_visuals(ahead: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var head := _position if has_hit else _position + _velocity * ahead
	var direction := _velocity.normalized()
	if _dart and _dart.visible:
		var y := direction
		var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
		_dart.global_transform = Transform3D(Basis(x, y, x.cross(y)), head)
	if camera:
		var pixel := _pixel_size(camera, head)
		_tracer.global_transform = Transform3D(Basis().scaled(Vector3.ONE * maxf(0.35, pixel * MIN_TRACER_PIXELS)), head)
	_draw_ribbon(camera, head)


func _draw_ribbon(camera: Camera3D, head: Vector3) -> void:
	_ribbon_mesh.clear_surfaces()
	if camera == null or _trail.size() < 2:
		return
	var points: Array = _trail.duplicate()
	if not has_hit:
		points.append([head, _clock])
	_ribbon_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _trail_mat())
	var eye := camera.global_position
	for i in range(points.size() - 1):
		var a: Vector3 = points[i][0]
		var b: Vector3 = points[i + 1][0]
		if a.is_equal_approx(b):
			continue
		var age_a := _clock - float(points[i][1])
		var age_b := _clock - float(points[i + 1][1])
		var side := (b - a).cross(eye - a).normalized()
		_ribbon_quad(a, b, side, age_a, age_b, camera)
	_ribbon_mesh.surface_end()


func _ribbon_quad(a: Vector3, b: Vector3, side: Vector3, age_a: float, age_b: float, camera: Camera3D) -> void:
	var half_a := _half_width(age_a, camera, a)
	var half_b := _half_width(age_b, camera, b)
	var corners := [a - side * half_a, a + side * half_a, b - side * half_b, b + side * half_b]
	var u := [0.0, 1.0, 0.0, 1.0]
	var ages := [age_a, age_a, age_b, age_b]
	for index in [0, 1, 2, 2, 1, 3]:
		var age: float = ages[index]
		var life := clampf(age / TRAIL_LIFE, 0.0, 1.0)
		_ribbon_mesh.surface_set_color(Color(1, 1, 1, 0.45 * (1.0 - life) * (1.0 - life)))
		_ribbon_mesh.surface_set_uv(Vector2(u[index], clampf(1.0 - age / TRACER_GLOW_TIME, 0.0, 1.0)))
		_ribbon_mesh.surface_add_vertex(corners[index])


func _half_width(age: float, camera: Camera3D, point: Vector3) -> float:
	var grown := lerpf(0.05, 0.35, clampf(age / TRAIL_LIFE, 0.0, 1.0))
	return maxf(grown, _pixel_size(camera, point) * MIN_TRAIL_PIXELS * 0.5)


## Ile metrów w danym punkcie zajmuje jeden piksel ekranu (zależy od odległości i przybliżenia).
static func _pixel_size(camera: Camera3D, point: Vector3) -> float:
	var distance := camera.global_position.distance_to(point)
	var height := maxf(camera.get_viewport().get_visible_rect().size.y, 1.0)
	return distance * 2.0 * tan(deg_to_rad(camera.fov) * 0.5) / height


static func _trail_mat() -> ShaderMaterial:
	if _trail_material == null:
		_trail_material = ShaderMaterial.new()
		_trail_material.shader = preload("res://shaders/tracer_trail.gdshader")
	return _trail_material


static func _tracer_mat() -> StandardMaterial3D:
	if _tracer_material == null:
		_tracer_material = StandardMaterial3D.new()
		_tracer_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_tracer_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_tracer_material.billboard_keep_scale = true
		_tracer_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_tracer_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_tracer_material.albedo_color = Color(6.0, 3.0, 1.2, 1.0)
		_tracer_material.albedo_texture = WeaponEffects._soft()
	return _tracer_material
