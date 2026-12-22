class_name Turret
extends Node
## Wieża oscylacyjna: dolna część obraca się lewo-prawo, górna (z działem) kiwa się góra-dół.
##
## Strzałki: obrót wieży i podnoszenie działa. Precyzyjne celowanie (prawy przycisk myszy
## w celowniku) ustawia `fine_aim`. Stabilizacja dwuosiowa trzyma kierunek działa,
## gdy kadłub skręca lub buja się na nierównościach.
##
## Części wieży nie muszą być połączone w Blenderze: przy starcie gra sama przypina do wieży
## wszystko, co jej dotyka (TurretGrouping). Środki (origin) "Turret 1" i "Turret 2"
## muszą leżeć na osiach obrotu (pionowa oś wieży i oś czopów działa).

## Wysyłany, gdy części są przypięte do wieży i wieża jest gotowa do pracy.
signal parts_ready

## Jak mocno napędy poprawiają różnicę między zadanym a prawdziwym kierunkiem (na sekundę).
const SERVO_GAIN := 12.0
## Warstwa obrazu (1-20), na której jest własny wóz. Kamera celownika jej nie pokazuje,
## więc przy opuszczonym dziale nic nie zasłania widoku (jak w War Thunder). Cień zostaje.
const OWN_VEHICLE_LAYER := 20

## Model wozu.
@export var model: Node3D
## Bryła zderzeń wieży, obracana razem z wieżą.
@export var turret_collision: CollisionShape3D
## Nazwa części, która obraca się lewo-prawo.
@export var traverse_part_name := "Turret 1"
## Nazwa części z działem, która kiwa się góra-dół.
@export var gun_part_name := "Turret 2"
## Nazwa lufy. Kamera celownika stoi na osi lufy, tuż przed wieżą, więc krzyż pokazuje
## dokładnie kierunek strzału (własny wóz jest w celowniku niewidoczny).
@export var barrel_part_name := "Lufa"
## Nazwa kadłuba w modelu.
@export var hull_part_name := "Hull"
## Sam przypina do wieży części, które w Blenderze nie są jej dziećmi.
@export var auto_group_parts := true
## Części, które zawsze zostają przy kadłubie (początek nazwy, małe litery bez polskich znaków).
@export var hull_only_parts := PackedStringArray(["kolo", "zawieszenie"])

@export_group("Szybkość")
## Obrót wieży strzałkami (stopnie na sekundę).
@export var traverse_speed_deg := 32.0
## Podnoszenie działa strzałkami (stopnie na sekundę).
@export var elevation_speed_deg := 51.0
## Największy obrót wieży przy precyzyjnym celowaniu myszą (stopnie na sekundę).
@export var fine_traverse_speed_deg := 8.0
## Największe podnoszenie działa przy precyzyjnym celowaniu myszą (stopnie na sekundę).
@export var fine_elevation_speed_deg := 12.0
## Ile sekund napęd rozpędza się do pełnej szybkości.
@export var drive_spin_up_time := 0.2

@export_group("Kąty działa")
## Najwyższe podniesienie działa (stopnie).
@export var max_elevation_deg := 12.0
## Najniższe opuszczenie działa (stopnie, ujemne).
@export var max_depression_deg := -8.0

@export_group("Celownik i stabilizacja")
## Stabilizacja dwuosiowa: działo trzyma kierunek, gdy kadłub się rusza.
@export var stabilizer_enabled := true

## Precyzyjne celowanie: x > 0 w prawo, y > 0 w dół, długość 0..1. Ustawia celownik.
var fine_aim := Vector2.ZERO
## Kamera celownika działonowego (tworzona przy starcie, jedzie razem z działem).
var sight_camera: Camera3D
## Obrót wieży względem kadłuba (radiany, dodatni = w lewo).
var turret_yaw := 0.0
## Podniesienie działa względem wieży (radiany, dodatnie = w górę).
var gun_pitch := 0.0
## Czy części są już przypięte (po sygnale parts_ready).
var is_parts_ready := false

var _traverse_node: Node3D
var _gun_node: Node3D
var _traverse_rest: Transform3D
var _gun_rest: Transform3D
var _collision_rest: Transform3D
## Oś obrotu wieży we współrzędnych wozu.
var _ring_center := Vector3.ZERO
var _rate := Vector2.ZERO
var _target_yaw := 0.0
var _target_pitch := 0.0
var _previous_target := Vector2.ZERO
## Kierunek, w który ma patrzeć działo (w świecie), pamiętany przez stabilizację.
var _aim := Vector3.FORWARD


func _ready() -> void:
	set_physics_process(false)
	_traverse_node = model.find_child(traverse_part_name, true, false) as Node3D
	_gun_node = model.find_child(gun_part_name, true, false) as Node3D
	if _traverse_node == null or _gun_node == null:
		push_error("Turret: brak części \"%s\" albo \"%s\" w modelu." % [traverse_part_name, gun_part_name])
		return
	if auto_group_parts:
		var hull := model.find_child(hull_part_name, true, false) as Node3D
		await TurretGrouping.new().apply(model, hull, _traverse_node, _gun_node, hull_only_parts)
	elif not _traverse_node.is_ancestor_of(_gun_node):
		push_warning("Turret: \"%s\" nie jest dzieckiem \"%s\", działo nie obróci się z wieżą."
				% [gun_part_name, traverse_part_name])
	_traverse_rest = _traverse_node.transform
	_gun_rest = _gun_node.transform
	_ring_center = (get_parent() as Node3D).to_local(_traverse_node.global_position)
	if turret_collision:
		_collision_rest = turret_collision.transform
	_aim = _hull_basis() * Vector3.BACK
	_create_sight_camera()
	set_physics_process(true)
	is_parts_ready = true
	parts_ready.emit()


func _physics_process(delta: float) -> void:
	var arrows := Vector2(Input.get_axis("turret_right", "turret_left"), Input.get_axis("gun_down", "gun_up"))
	var wanted := Vector2(arrows.x * deg_to_rad(traverse_speed_deg), arrows.y * deg_to_rad(elevation_speed_deg))
	wanted += Vector2(-fine_aim.x * deg_to_rad(fine_traverse_speed_deg), -fine_aim.y * deg_to_rad(fine_elevation_speed_deg))
	var max_rate := Vector2(deg_to_rad(traverse_speed_deg), deg_to_rad(elevation_speed_deg))
	_rate = _rate.move_toward(wanted, max_rate.length() / maxf(drive_spin_up_time, 0.01) * delta)

	var hull := _hull_basis()
	if stabilizer_enabled:
		# Zadany kierunek jest w świecie: kadłub może się ruszać, a cel zostaje w miejscu.
		var yaw := atan2(_aim.x, _aim.z) + _rate.x * delta
		var pitch := asin(clampf(_aim.y, -1.0, 1.0)) + _rate.y * delta
		var local := hull.inverse() * _direction(yaw, pitch)
		_target_yaw = atan2(local.x, local.z)
		var in_turret := Basis(Vector3.UP, -_target_yaw) * local
		_target_pitch = atan2(in_turret.y, in_turret.z)
	else:
		_target_yaw = wrapf(_target_yaw + _rate.x * delta, -PI, PI)
		_target_pitch += _rate.y * delta
	_target_pitch = clampf(_target_pitch, deg_to_rad(max_depression_deg), deg_to_rad(max_elevation_deg))
	# Po przycięciu do zakresu działa zadany kierunek też jest przycinany (nie "ucieka" za ogranicznik).
	_aim = hull * (Basis(Vector3.UP, _target_yaw) * _direction(0.0, _target_pitch))

	# Napędy wieży i działa: gonią zadany kierunek, ale nie szybciej niż pozwalają silniki.
	var target_change := Vector2(wrapf(_target_yaw - _previous_target.x, -PI, PI), _target_pitch - _previous_target.y) / delta
	_previous_target = Vector2(_target_yaw, _target_pitch)
	var yaw_rate := clampf(target_change.x + SERVO_GAIN * wrapf(_target_yaw - turret_yaw, -PI, PI), -max_rate.x, max_rate.x)
	var pitch_rate := clampf(target_change.y + SERVO_GAIN * (_target_pitch - gun_pitch), -max_rate.y, max_rate.y)
	turret_yaw = wrapf(turret_yaw + yaw_rate * delta, -PI, PI)
	gun_pitch = clampf(gun_pitch + pitch_rate * delta, deg_to_rad(max_depression_deg), deg_to_rad(max_elevation_deg))

	_traverse_node.transform = _traverse_rest * Transform3D(Basis(Vector3.UP, turret_yaw))
	_gun_node.transform = _gun_rest * Transform3D(Basis(Vector3.RIGHT, -gun_pitch))
	if turret_collision:
		var spin := Transform3D(Basis(Vector3.UP, turret_yaw), _ring_center) * Transform3D(Basis(), -_ring_center)
		turret_collision.transform = spin * _collision_rest


## Ustawia zadany kierunek działa na punkt w świecie (wieża i działo same tam dojadą).
func aim_at(point: Vector3) -> void:
	if _gun_node == null:
		return
	_aim = (point - _gun_node.global_position).normalized()
	var local := _hull_basis().inverse() * _aim
	_target_yaw = atan2(local.x, local.z)
	_target_pitch = atan2((Basis(Vector3.UP, -_target_yaw) * local).y, (Basis(Vector3.UP, -_target_yaw) * local).z)


## Część z działem (Turret 2), do której przypięte są lufa i reszta górnej wieży.
func get_gun_node() -> Node3D:
	return _gun_node


## Kierunek lufy w świecie (z prawdziwych kątów wieży i działa).
func get_gun_direction() -> Vector3:
	return _hull_basis() * (Basis(Vector3.UP, turret_yaw) * _direction(0.0, gun_pitch))


func _hull_basis() -> Basis:
	return model.global_basis.orthonormalized()


## Kierunek z kątów: obrót wokół pionu (od osi +Z) i podniesienie.
static func _direction(yaw: float, pitch: float) -> Vector3:
	return Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))


func _create_sight_camera() -> void:
	sight_camera = Camera3D.new()
	sight_camera.name = "GunnerSight"
	sight_camera.fov = 20.0  # Właściwe przybliżenie ustawia GunnerSight (kółko myszy).
	sight_camera.near = 0.05
	var own_layer := 1 << (OWN_VEHICLE_LAYER - 1)
	sight_camera.cull_mask &= ~own_layer
	for node in model.find_children("*", "VisualInstance3D", true, false):
		(node as VisualInstance3D).layers = own_layer
	_gun_node.add_child(sight_camera)
	var local_position := Vector3.ZERO
	var barrel := model.find_child(barrel_part_name, true, false) as MeshInstance3D
	if barrel and barrel.mesh and _gun_node is MeshInstance3D:
		var in_gun := _gun_node.global_transform.affine_inverse() * barrel.global_transform
		var axis := (in_gun * barrel.mesh.get_aabb()).get_center()
		var front := ((_gun_node as MeshInstance3D).mesh.get_aabb()).end.z
		local_position = Vector3(axis.x, axis.y, front + 0.05)
	# Kamera patrzy wzdłuż działa (przód modelu to +Z, a kamera patrzy w swoje -Z).
	sight_camera.transform = Transform3D(Basis(Vector3.UP, PI), local_position)
