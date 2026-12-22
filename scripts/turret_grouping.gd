class_name TurretGrouping
extends RefCounted
## Sam przypina części modelu do wieży, jeśli w Blenderze nie są jej dziećmi.
##
## Zasada: część należy do tej bryły (kadłub / dolna wieża / górna wieża z działem), do której
## prowadzi najkrótszy łańcuch stykających się części. Styk sprawdza silnik fizyki: otoczka
## wypukła części, powiększona o mały margines, kontra dokładne kształty (trimesh) pozostałych.
## Części, które niczego nie dotykają, są sprawdzane ponownie z większym marginesem.
## Części, które już są dziećmi wieży w Blenderze, zostają bez zmian i same też służą
## za "zaczep" dla pozostałych (np. granat w rurze połączonej z wieżą w Blenderze).

enum Group { HULL, LOWER, UPPER }

## Warstwa fizyki używana tylko przez tymczasowe kształty podczas grupowania.
const TEMP_LAYER := 1 << 30
## Kolejne odległości "styku" (m). Większość części styka się przy 2 cm, wiszące w powietrzu potrzebują więcej.
const MARGINS: Array[float] = [0.02, 0.05, 0.1, 0.25]
## Gdy część ma równie blisko do dwóch brył, wygrywa wcześniejsza na tej liście.
const TIE_ORDER: Array[int] = [Group.HULL, Group.LOWER, Group.UPPER]
## Tymczasowe kształty stoją daleko pod mapą, w układzie modelu, więc nie przeszkadza im ruch wozu.
const WORK_ORIGIN := Vector3(0, -5000, 0)

## Zapamiętany wynik dla pliku modelu: {nazwa części: Group}. Liczone raz na uruchomienie gry.
static var _cache := {}


## Przepina części `model` pod `lower` / `upper`. Czeka dwie klatki fizyki (trzeba użyć await).
func apply(model: Node3D, hull: Node3D, lower: Node3D, upper: Node3D, hull_prefixes: PackedStringArray) -> void:
	if not lower.is_ancestor_of(upper):
		upper.reparent(lower, true)
	var meshes: Array[MeshInstance3D] = []
	for node in model.find_children("*", "MeshInstance3D", true, false):
		if (node as MeshInstance3D).mesh:
			meshes.append(node)
	var key := model.scene_file_path
	if key.is_empty() or not _cache.has(key):
		var groups := await _compute(model, hull, lower, upper, meshes, hull_prefixes)
		if key.is_empty():
			_move(model, meshes, groups, lower, upper)
			return
		_cache[key] = groups
	_move(model, meshes, _cache[key], lower, upper)


## Grupa wynikająca z hierarchii z Blendera albo -1, jeśli część jest "luźna".
static func _fixed_group(part: Node, hull: Node, lower: Node, upper: Node, hull_prefixes: PackedStringArray) -> int:
	if part == upper or upper.is_ancestor_of(part):
		return Group.UPPER
	if part == lower or lower.is_ancestor_of(part):
		return Group.LOWER
	if hull and (part == hull or hull.is_ancestor_of(part)):
		return Group.HULL
	var lower_name := String(part.name).to_lower()
	for prefix in hull_prefixes:
		if lower_name.begins_with(prefix):
			return Group.HULL
	return -1


func _move(model: Node3D, meshes: Array[MeshInstance3D], groups: Dictionary, lower: Node3D, upper: Node3D) -> void:
	var counts := [0, 0]
	for part in meshes:
		if lower.is_ancestor_of(part) or part == lower:
			continue
		var group: int = groups.get(String(part.name), Group.HULL)
		# Część jedzie z rodzicem, jeśli ten też trafia do tej samej grupy (zostaje hierarchia z Blendera).
		var parent := part.get_parent()
		var follows_parent := false
		while parent != model and parent != null:
			if groups.get(String(parent.name), -1) == group:
				follows_parent = true
			parent = parent.get_parent()
		if follows_parent:
			continue
		match group:
			Group.LOWER:
				part.reparent(lower, true)
				part.reset_physics_interpolation()
				counts[0] += 1
			Group.UPPER:
				part.reparent(upper, true)
				part.reset_physics_interpolation()
				counts[1] += 1
	print("Wieża: przypięto automatycznie %d części do górnej (z działem) i %d do dolnej." % [counts[1], counts[0]])


func _compute(model: Node3D, hull: Node3D, lower: Node3D, upper: Node3D,
		meshes: Array[MeshInstance3D], hull_prefixes: PackedStringArray) -> Dictionary:
	var group := {}
	var steps := {}
	var open: Array[MeshInstance3D] = []
	for part in meshes:
		var fixed := _fixed_group(part, hull, lower, upper, hull_prefixes)
		if fixed >= 0:
			group[part] = fixed
			steps[part] = 0
		else:
			open.append(part)

	# Tymczasowe nieruchome bryły z dokładnym kształtem każdej części (i samych brył).
	var space := model.get_world_3d().space
	var bodies := {}
	var shapes: Array[Shape3D] = []
	for node in meshes:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var shape := mesh_instance.mesh.create_trimesh_shape()
		shapes.append(shape)
		var rid := PhysicsServer3D.body_create()
		PhysicsServer3D.body_set_mode(rid, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_add_shape(rid, shape.get_rid())
		PhysicsServer3D.body_set_collision_layer(rid, TEMP_LAYER)
		PhysicsServer3D.body_set_collision_mask(rid, 0)
		PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, _work_transform(model, mesh_instance))
		PhysicsServer3D.body_set_space(rid, space)
		bodies[rid] = mesh_instance
	# Silnik fizyki potrzebuje jednego kroku, zanim nowe bryły będą widoczne dla zapytań.
	await model.get_tree().physics_frame
	await model.get_tree().physics_frame

	var state := model.get_world_3d().direct_space_state
	var rid_of := {}
	for rid in bodies:
		rid_of[bodies[rid]] = rid
	for margin in MARGINS:
		if open.is_empty():
			break
		var touching := {}
		for part in open:
			touching[part] = []
		for part in open:
			for other in _touching(model, part, margin, state, rid_of, bodies):
				if not touching[part].has(other):
					touching[part].append(other)
				if touching.has(other) and not touching[other].has(part):
					touching[other].append(part)
		# Wszerz: każda runda przypisuje części o jeden krok dalej od brył.
		var progress := true
		while progress:
			progress = false
			var assigned := {}
			for part in open:
				var best_steps := 1 << 30
				var best_group := -1
				for other in touching[part]:
					if not group.has(other):
						continue
					var candidate: int = steps[other] + 1
					var other_group: int = group[other]
					if candidate < best_steps or (candidate == best_steps
							and TIE_ORDER.find(other_group) < TIE_ORDER.find(best_group)):
						best_steps = candidate
						best_group = other_group
				if best_group >= 0:
					assigned[part] = [best_group, best_steps]
			for part in assigned:
				group[part] = assigned[part][0]
				steps[part] = assigned[part][1]
				open.erase(part)
				progress = true

	for rid in bodies:
		PhysicsServer3D.free_rid(rid)
	shapes.clear()
	_floating_parts_rule(model, hull, lower, upper, open, group)
	var result := {}
	for part in meshes:
		result[String(part.name)] = group.get(part, Group.HULL)
	return result


## Zabezpieczenie: luźna część, która niczego nie dotyka, a wisi nad kadłubem w zasięgu wieży,
## należy do wieży (górnej, jeśli jest na wysokości górnej części, inaczej dolnej).
func _floating_parts_rule(model: Node3D, hull: Node3D, lower: Node3D, upper: Node3D,
		leftovers: Array[MeshInstance3D], group: Dictionary) -> void:
	if hull == null or not (hull is MeshInstance3D) or not (upper is MeshInstance3D):
		return
	var hull_top := _box_in_model(model, hull as MeshInstance3D).end.y
	var upper_box := _box_in_model(model, upper as MeshInstance3D)
	var axis := model.global_transform.affine_inverse() * lower.global_position
	var reach := 0.0
	for corner in [Vector2(upper_box.position.x, upper_box.position.z), Vector2(upper_box.end.x, upper_box.position.z),
			Vector2(upper_box.position.x, upper_box.end.z), Vector2(upper_box.end.x, upper_box.end.z)]:
		reach = maxf(reach, corner.distance_to(Vector2(axis.x, axis.z)))
	for part in leftovers:
		var box := _box_in_model(model, part)
		var closest := Vector2(clampf(axis.x, box.position.x, box.end.x), clampf(axis.z, box.position.z, box.end.z))
		if box.position.y > hull_top + 0.05 and closest.distance_to(Vector2(axis.x, axis.z)) < reach + 0.3:
			group[part] = Group.UPPER if box.position.y >= upper_box.position.y - 0.05 else Group.LOWER


## Prostopadłościan otaczający część, w układzie modelu.
static func _box_in_model(model: Node3D, part: MeshInstance3D) -> AABB:
	return model.global_transform.affine_inverse() * part.global_transform * part.mesh.get_aabb()


## Położenie części względem modelu, przeniesione w miejsce robocze pod mapą.
static func _work_transform(model: Node3D, part: Node3D) -> Transform3D:
	return Transform3D(Basis(), WORK_ORIGIN) * model.global_transform.affine_inverse() * part.global_transform


func _touching(model: Node3D, part: MeshInstance3D, margin: float, state: PhysicsDirectSpaceState3D,
		rid_of: Dictionary, bodies: Dictionary) -> Array:
	var hull := part.mesh.create_convex_shape(true, false)
	var points := hull.points
	if points.is_empty():
		return []
	var center := Vector3.ZERO
	for point in points:
		center += point
	center /= points.size()
	var grown := PackedVector3Array()
	for point in points:
		var away := point - center
		grown.append(point + (away.normalized() * margin if away.length() > 1e-5 else Vector3.ZERO))
	hull.points = grown
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = hull
	query.transform = _work_transform(model, part)
	query.collision_mask = TEMP_LAYER
	query.exclude = [rid_of[part]]
	var result := []
	for hit in state.intersect_shape(query, 128):
		if bodies.has(hit.rid):
			result.append(bodies[hit.rid])
	return result
