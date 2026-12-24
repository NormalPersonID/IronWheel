class_name MainGun
extends Node
## Działo 75 mm strzelające pociskami APFSDS (wzorowane na XM274 z RDF/LT).
##
## F: strzał. Przytrzymanie F strzela dalej co `fire_interval` (działo z automatem ładowania).
## Strzał to:
## - pocisk z prędkością wylotową 1460 m/s, ze smugaczem i smugą,
## - błysk, płomień, dym i kurz spod lufy,
## - odpadające płatki sabotu,
## - odrzut lufy i całego wozu,
## - otwarcie klapy na górze wieży, wyrzut łuski i zamknięcie klapy.

## Wysyłany po każdym strzale.
signal fired

## Model wozu.
@export var model: Node3D
## Wieża (działo jest przypięte do jej górnej części).
@export var turret: Turret

@export_group("Działo i amunicja")
## Prędkość wylotowa pocisku APFSDS (m/s). XM885 do XM274: ok. 1460 m/s.
@export var muzzle_velocity := 1460.0
## Ile nabojów mieści magazynek na wieży.
@export var magazine_capacity := 70
## Najkrótszy czas między strzałami (s). XM274 strzelał bojowo 1 pociskiem na sekundę.
@export var fire_interval := 1.0
## Opór powietrza pocisku (spadek prędkości ok. 70 m/s na każdy 1 km lotu).
@export var projectile_drag := 4.9e-5
## Nazwa amunicji na ekranach.
@export var ammo_name := "APFSDS"

@export_group("Odrzut")
## Pęd odrzutu przekazany wozowi (N·s).
@export var recoil_impulse := 9000.0
## Jak daleko cofa się lufa przy strzale (m).
@export var barrel_recoil_distance := 0.28
## Czas powrotu lufy na miejsce (s).
@export var barrel_return_time := 0.45

@export_group("Wyrzut łuski")
## Kąt otwarcia klapy komory łusek (stopnie). Ujemny = otwiera się w drugą stronę.
@export var hatch_open_deg := 125.0
## Prędkość wyrzucanej łuski w górę (m/s).
@export var casing_up_speed := 6.0
## Prędkość wyrzucanej łuski do tyłu (m/s).
@export var casing_back_speed := 1.2

@export_group("Części modelu")
@export var barrel_part_name := "Lufa"
@export var hatch_part_name := "Otwierana czescz od wyrzucania lusek"
@export var casing_part_name := "Luska"
@export var dart_part_name := "pocisk APFSDS"

## Ile nabojów zostało.
var rounds := 70

var _gun: Node3D
var _barrel: Node3D
var _barrel_rest := Transform3D()
var _hatch: Node3D
var _hatch_rest := Transform3D()
## Wylot lufy i środek komory łusek we współrzędnych górnej wieży.
var _muzzle_local := Vector3.ZERO
var _casing_spawn_local := Vector3.ZERO
var _casing_mesh: MeshInstance3D
## Punkt na wylocie lufy (dziecko górnej wieży), z którego unosi się dym po strzale.
var _muzzle_point: Node3D
var _dart_mesh: MeshInstance3D
var _cooldown := 0.0
var _ready_to_use := false
var _recoil := 0.0
var _hatch_angle := 0.0


func _ready() -> void:
	rounds = magazine_capacity
	if turret and not turret.is_parts_ready:
		await turret.parts_ready
	_gun = turret.get_gun_node() if turret else null
	if _gun == null:
		push_error("MainGun: brak wieży z działem.")
		return
	_barrel = model.find_child(barrel_part_name, true, false) as Node3D
	_hatch = model.find_child(hatch_part_name, true, false) as Node3D
	_casing_mesh = model.find_child(casing_part_name, true, false) as MeshInstance3D
	_dart_mesh = model.find_child(dart_part_name, true, false) as MeshInstance3D
	var to_gun := _gun.global_transform.affine_inverse()
	if _barrel:
		_barrel_rest = _barrel.transform
		var box := _box_in(to_gun, _barrel)
		_muzzle_local = Vector3(box.get_center().x, box.get_center().y, box.end.z)
	if _hatch:
		_hatch_rest = _hatch.transform
		var hatch_box := _box_in(to_gun, _hatch)
		_casing_spawn_local = hatch_box.get_center() - Vector3(0, 0.08, 0)
	_muzzle_point = Node3D.new()
	_muzzle_point.name = "MuzzlePoint"
	_gun.add_child(_muzzle_point)
	_muzzle_point.position = _muzzle_local
	_ready_to_use = true


func is_ready_to_fire() -> bool:
	return _ready_to_use and rounds > 0 and _cooldown <= 0.0


## Stan działa do wyświetlenia: GOTOWY, ŁADOWANIE albo BRAK AMUNICJI.
func status_text() -> String:
	if rounds <= 0:
		return "BRAK AMUNICJI"
	return "GOTOWY" if is_ready_to_fire() else "ŁADOWANIE"


func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	if Input.is_action_pressed("fire") and is_ready_to_fire():
		fire()


## Wylot lufy w świecie.
func get_muzzle_position() -> Vector3:
	return _gun.global_transform * _muzzle_local if _gun else Vector3.ZERO


func fire() -> void:
	if not is_ready_to_fire():
		return
	rounds -= 1
	_cooldown = fire_interval
	var body := get_parent() as RigidBody3D
	var world := body.get_parent()
	var direction := _gun.global_basis.z.normalized()
	var muzzle := get_muzzle_position()

	var projectile := Projectile.new()
	projectile.drag = projectile_drag
	world.add_child(projectile)
	projectile.launch(muzzle, direction * muzzle_velocity + _point_velocity(body, muzzle), [body.get_rid()], _dart_mesh)

	var down := PhysicsRayQueryParameters3D.create(muzzle, muzzle + Vector3.DOWN * 4.0)
	down.exclude = [body.get_rid()]
	WeaponEffects.muzzle_blast(world, muzzle, direction, body.get_world_3d().direct_space_state.intersect_ray(down),
			_muzzle_point, 1 << (Turret.OWN_VEHICLE_LAYER - 1))
	WeaponEffects.sabot_discard(world, muzzle, direction * muzzle_velocity)

	SoundLibrary.play_at(world, "strzal", muzzle, 6.0)
	# Strzał z daleka (huk z pogłosem od otoczenia): słychać go razem z bliskim, a im dalej kamera,
	# tym bardziej przeważa, bo cichnie wolniej. Bez tego nagrania gra dodaje zastępcze echo.
	if SoundLibrary.has_file("strzal_daleko"):
		SoundLibrary.play_at(world, "strzal_daleko", muzzle, 4.0)
	else:
		get_tree().create_timer(randf_range(0.25, 0.45)).timeout.connect(func() -> void:
			if is_instance_valid(world):
				SoundLibrary.play_at(world, "strzal_echo", muzzle + direction * 40.0, -4.0))
	body.apply_impulse(-direction * recoil_impulse, _gun.global_position - body.global_position)
	_animate_recoil()
	_animate_casing_ejection()
	fired.emit()


func _animate_recoil() -> void:
	if _barrel == null:
		return
	var tween := create_tween()
	tween.tween_method(_set_recoil, 0.0, barrel_recoil_distance, 0.04)
	tween.tween_method(_set_recoil, barrel_recoil_distance, 0.0, barrel_return_time) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _animate_casing_ejection() -> void:
	var tween := create_tween()
	tween.tween_interval(0.05)
	if _hatch:
		tween.tween_method(_set_hatch, 0.0, hatch_open_deg, 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(_eject_casing)
	tween.tween_interval(0.35)
	if _hatch:
		tween.tween_method(_set_hatch, hatch_open_deg, 0.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)


func _eject_casing() -> void:
	var body := get_parent() as RigidBody3D
	var basis := _gun.global_basis.orthonormalized()
	var at := Transform3D(basis, _gun.global_transform * _casing_spawn_local)
	var velocity := basis.y * casing_up_speed - basis.z * casing_back_speed \
			+ basis.x * randf_range(-0.4, 0.4) + _point_velocity(body, at.origin)
	var spin := basis.x * randf_range(-14.0, -8.0) + basis.z * randf_range(-3.0, 3.0)
	var casing := SpentCasing.eject(body.get_parent(), _casing_mesh, body, at, velocity, spin)
	WeaponEffects.casing_puff(body.get_parent(), at.origin + basis.y * 0.25, basis.y, _gun)
	WeaponEffects.smoulder(casing, 3.0, 0.5)


func _set_recoil(distance: float) -> void:
	_recoil = distance
	_barrel.transform = Transform3D(_barrel_rest.basis, _barrel_rest.origin - Vector3.BACK * distance)


## Obrót klapy wokół jej zawiasu (origin części w Blenderze) i osi X wieży.
func _set_hatch(degrees: float) -> void:
	_hatch_angle = degrees
	_hatch.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(degrees)) * _hatch_rest.basis, _hatch_rest.origin)


## Obecne położenie lufy (cofnięcie przy odrzucie, m) i kąt klapy (stopnie), do testów.
func get_recoil() -> float:
	return _recoil


func get_hatch_angle() -> float:
	return _hatch_angle


static func _point_velocity(body: RigidBody3D, point: Vector3) -> Vector3:
	var center := body.global_transform * body.center_of_mass
	return body.linear_velocity + body.angular_velocity.cross(point - center)


static func _box_in(to_space: Transform3D, part: Node3D) -> AABB:
	var mesh_instance := part as MeshInstance3D
	if mesh_instance == null or mesh_instance.mesh == null:
		return AABB(to_space * part.global_position, Vector3.ZERO)
	return to_space * mesh_instance.global_transform * mesh_instance.mesh.get_aabb()
