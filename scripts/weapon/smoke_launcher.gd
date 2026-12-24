class_name SmokeLauncher
extends Node
## Wyrzutnie granatów dymnych (56 rur `Granat Dymny` w modelu).
##
## G: salwa, V: zmiana trybu, B: zasięg rozerwania (20, 30, 40, 50 m). Po każdej salwie wyrzutnie ładują się `reload_time` s.
## Każda grupa wyrzutni wystrzeliwuje w jednej salwie jeden granat, najpierw z rur najbliżej przodu wozu.
## - Tryb 1 (PRZÓD): dach wieży z przodu (12 rur), boki wieży (9 z każdej strony), przód kadłuba
##   (3 z każdej strony), tył kadłuba (6 z każdej strony). Jedna salwa to do 7 granatów.
## - Tryb 2 (TYŁ): dach wieży z tyłu (8 rur), jeden granat na salwę.
## Po strzale rura jest pusta (granat z modelu znika i leci, patrz SmokeGrenade).
## Grupy są rozpoznawane z położenia i kierunku rur w modelu, więc działają też po przesunięciu rur w Blenderze.

## Wysyłany po każdej salwie z liczbą wystrzelonych granatów.
signal salvo_fired(count: int)

enum Mode { FRONT, REAR }

## Model wozu.
@export var model: Node3D
## Wieża (część granatów jest na niej i obraca się z nią).
@export var turret: Turret

@export_group("Salwa")
## Czas ładowania między salwami (s).
@export var reload_time := 3.0
## Zasięgi rozerwania do wyboru klawiszem B (m od wozu). L8/M76: zasłona 20-50 m od wozu.
@export var burst_ranges: Array[float] = [20.0, 30.0, 40.0, 50.0]
## Który zasięg jest wybrany na start (0 = pierwszy z listy).
@export var range_index := 1
## Wysokość rozerwania nad ziemią (m). Prawdziwe granaty: ok. 7-10 m, kawałki fosforu spadają i dymią na ziemi.
@export var burst_altitude := 8.0
## Najwyższa prędkość wylotowa (m/s): płaskie rury nie dorzucą dalej, rozerwą się wtedy niżej.
@export var max_launch_speed := 45.0
## Kolejne granaty salwy wylatują co tyle sekund (prawdziwe wyrzutnie odpalają je prawie razem).
@export var salvo_spread_time := 0.06

@export_group("Części modelu")
@export var grenade_part_name := "Granat Dymny"

## Obecny tryb.
var mode := Mode.FRONT

## Grupy wyrzutni: nazwa -> rury (słowniki: node, local_center, local_axis), w kolejności strzału.
var _groups := {}
var _cooldown := 0.0
var _ready_to_use := false


func _ready() -> void:
	if turret and not turret.is_parts_ready:
		await turret.parts_ready
	_find_tubes()
	_ready_to_use = true


func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	if Input.is_action_just_pressed("smoke_mode"):
		toggle_mode()
	if Input.is_action_just_pressed("smoke_range"):
		cycle_range()
	if Input.is_action_just_pressed("smoke_grenade"):
		fire()


## Następny zasięg rozerwania z listy `burst_ranges`.
func cycle_range() -> void:
	range_index = (range_index + 1) % burst_ranges.size()


## Wybrany zasięg rozerwania (m).
func burst_range() -> float:
	return burst_ranges[clampi(range_index, 0, burst_ranges.size() - 1)]


func toggle_mode() -> void:
	mode = Mode.REAR if mode == Mode.FRONT else Mode.FRONT


## Nazwa trybu na ekranach.
func mode_name() -> String:
	return "PRZÓD" if mode == Mode.FRONT else "TYŁ"


## Ile salw zostało w obecnym trybie (salwa trwa, dopóki choć jedna grupa ma granat).
func salvos_left() -> int:
	var most := 0
	for group in _mode_groups():
		most = maxi(most, (_groups.get(group, []) as Array).size())
	return most


## Ile granatów zostało w grupie wyrzutni (do testów i podglądu).
func grenades_in(group: String) -> int:
	return (_groups.get(group, []) as Array).size()


func group_names() -> Array:
	return _groups.keys()


func is_ready_to_fire() -> bool:
	return _ready_to_use and _cooldown <= 0.0 and salvos_left() > 0


## Stan do wyświetlenia: GOTOWE, ŁADOWANIE albo PUSTE.
func status_text() -> String:
	if _ready_to_use and salvos_left() <= 0:
		return "PUSTE"
	return "GOTOWE" if is_ready_to_fire() else "ŁADOWANIE"


## Salwa w obecnym trybie. Zwraca liczbę wystrzelonych granatów.
func fire() -> int:
	if not is_ready_to_fire():
		return 0
	_cooldown = reload_time
	var body := get_parent() as RigidBody3D
	var world := body.get_parent()
	var forward := Vector3(body.global_basis.z.x, 0.0, body.global_basis.z.z).normalized()
	if turret and turret.get_gun_node():
		var gun_forward := turret.get_gun_node().global_basis.z
		forward = Vector3(gun_forward.x, 0.0, gun_forward.z).normalized()
	if mode == Mode.REAR:
		forward = -forward
	# Środek obszaru zasłony: tam, gdzie mniej więcej rozerwą się granaty.
	var screen_center := body.global_position + forward * burst_range() * 0.6
	var ground_y := _ground_below(body)
	var count := 0
	for group in _mode_groups():
		var tubes: Array = _groups.get(group, [])
		if tubes.is_empty():
			continue
		var tube: Dictionary = tubes.pop_front()
		_launch(world, body, tube, screen_center, ground_y, count * salvo_spread_time)
		count += 1
	# Nagranie całej salwy (kilka wystrzałów naraz) gra raz; bez niego każdy granat ma swój wystrzał.
	if count > 0 and SoundLibrary.has_file("granat_salwa"):
		SoundLibrary.play_at(world, "granat_salwa", body.global_position + Vector3.UP * 2.0, 2.0)
	salvo_fired.emit(count)
	return count


func _mode_groups() -> Array:
	if mode == Mode.REAR:
		return ["dach_tyl"]
	return ["dach_przod", "wieza_lewa", "wieza_prawa", "kadlub_przod_lewy", "kadlub_przod_prawy",
			"kadlub_tyl_lewy", "kadlub_tyl_prawy"]


func _launch(world: Node, body: RigidBody3D, tube: Dictionary, screen_center: Vector3, ground_y: float,
		delay: float) -> void:
	var node: MeshInstance3D = tube.node
	var from: Vector3 = node.global_transform * (tube.local_center as Vector3)
	var axis: Vector3 = (node.global_basis * (tube.local_axis as Vector3)).normalized()
	var flat := Vector3(axis.x, 0.0, axis.z)
	var flat_length := maxf(flat.length(), 0.05)
	flat /= flat_length
	# Droga w poziomie od rury, tak żeby granat rozerwał się ok. `burst_range()` od środka wozu
	# (każdy trochę inaczej, więc zasłona nie jest równym łukiem).
	var from_center := Vector3(from.x - body.global_position.x, 0.0, from.z - body.global_position.z)
	var distance := maxf(burst_range() * randf_range(0.92, 1.08) - from_center.dot(flat), 6.0)
	var rise := ground_y + burst_altitude * randf_range(0.85, 1.2) - from.y
	var speed := launch_speed_for(distance, rise, axis.y / flat_length)
	var velocity := axis * speed + MainGun._point_velocity(body, from)
	var grenade := SmokeGrenade.new()
	grenade.burst_distance = distance
	grenade.screen_center = screen_center
	# Pusta rura: granat z modelu znika, a z rury leci jego kopia.
	var flying := node.duplicate() as MeshInstance3D
	flying.top_level = true
	flying.transform = node.global_transform
	node.visible = false
	world.add_child(grenade)
	grenade.launch(from, velocity, [body.get_rid()], flying, tube.local_center, delay)


## Prędkość wylotowa, przy której granat wystrzelony pod kątem o tangensie `slope` przeleci w poziomie
## `distance` m i będzie wtedy `rise` m wyżej niż rura (rzut ukośny). Gdy rura jest za płaska, granat
## rozerwie się niżej (najwyżej `max_launch_speed`).
func launch_speed_for(distance: float, rise: float, slope: float) -> float:
	var cos2 := 1.0 / (1.0 + slope * slope)
	var climb := maxf(distance * slope - rise, distance * 0.08)
	return minf(sqrt(SmokeGrenade.GRAVITY * distance * distance / (2.0 * cos2 * climb)), max_launch_speed)


func _ground_below(body: Node3D) -> float:
	var query := PhysicsRayQueryParameters3D.create(body.global_position + Vector3.UP, body.global_position + Vector3.DOWN * 10.0)
	query.exclude = [(body as CollisionObject3D).get_rid()]
	var hit := body.get_world_3d().direct_space_state.intersect_ray(query)
	return body.global_position.y - 1.0 if hit.is_empty() else (hit.position as Vector3).y


# --- Rozpoznawanie rur ---

func _find_tubes() -> void:
	_groups.clear()
	var body := get_parent() as Node3D
	var upper := turret.get_gun_node() if turret else null
	var lower := upper.get_parent() as Node3D if upper else null
	var to_body := body.global_transform.affine_inverse()
	for node in model.find_children(grenade_part_name + "*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		var on_turret := lower != null and (lower.is_ancestor_of(mesh_instance) or upper.is_ancestor_of(mesh_instance))
		var local_center := mesh_instance.mesh.get_aabb().get_center()
		var local_axis := _tube_axis(mesh_instance.mesh)
		var center := to_body * (mesh_instance.global_transform * local_center)
		var axis := (to_body.basis * mesh_instance.global_basis * local_axis).normalized()
		# Wylot rury jest tam, gdzie patrzy granat: oś musi wskazywać na zewnątrz wozu i w górę.
		var outward := Vector3(center.x, 0.0, center.z - 0.2)
		if axis.dot(outward.normalized() + Vector3.UP) < 0.0:
			axis = -axis
			local_axis = -local_axis
		var group := _group_of(on_turret, center, axis)
		if not _groups.has(group):
			_groups[group] = []
		_groups[group].append({node = mesh_instance, local_center = local_center, local_axis = local_axis,
				center = center})
	for group in _groups:
		# Najpierw rury najbliżej przodu wozu, potem wyższe, na końcu od zewnątrz do środka.
		(_groups[group] as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var pa: Vector3 = a.center
			var pb: Vector3 = b.center
			if absf(pa.z - pb.z) > 0.05:
				return pa.z > pb.z
			if absf(pa.y - pb.y) > 0.05:
				return pa.y > pb.y
			if absf(absf(pa.x) - absf(pb.x)) > 0.05:
				return absf(pa.x) > absf(pb.x)
			return pa.x > pb.x)
	var summary := PackedStringArray()
	for group in _groups:
		summary.append("%s %d" % [group, (_groups[group] as Array).size()])
	print("SmokeLauncher: wyrzutnie granatów dymnych: ", ", ".join(summary))


## Grupa wyrzutni z położenia rury w układzie wozu (+X lewa burta, +Z przód).
static func _group_of(on_turret: bool, center: Vector3, axis: Vector3) -> String:
	var side := "lewa" if center.x > 0.0 else "prawa"
	if on_turret:
		if absf(center.x) < 0.5:
			return "dach_przod" if axis.z > 0.0 else "dach_tyl"
		return "wieza_" + side
	var hull_side := "lewy" if center.x > 0.0 else "prawy"
	return ("kadlub_przod_" if center.z > 0.0 else "kadlub_tyl_") + hull_side


## Oś rury: kierunek największej płaskiej ściany granatu (jego dna widocznego w wylocie rury).
static func _tube_axis(mesh: Mesh) -> Vector3:
	var faces := mesh.get_faces()
	var normals: Array[Vector3] = []
	var areas: Array[float] = []
	for i in range(0, faces.size(), 3):
		var n := (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i])
		var area := n.length()
		if area > 1e-12:
			normals.append(n / area)
			areas.append(area)
	# Kandydaci to największe trójkąty (dno granatu to kilka dużych trójkątów o tej samej normalnej).
	var order := range(normals.size())
	order.sort_custom(func(a: int, b: int) -> bool: return areas[a] > areas[b])
	var best := Vector3.FORWARD
	var best_area := -1.0
	for i: int in order.slice(0, 24):
		var total := 0.0
		for j in normals.size():
			if normals[i].dot(normals[j]) > 0.98:
				total += areas[j]
		if total > best_area:
			best_area = total
			best = normals[i]
	return best
