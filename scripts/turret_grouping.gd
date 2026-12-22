class_name TurretGrouping
extends RefCounted
## Sam przypina części modelu do wieży, jeśli w Blenderze nie są jej dziećmi.
##
## Zasada: część należy do tej bryły (kadłub / dolna wieża / górna wieża z działem), do której
## prowadzi najkrótszy łańcuch stykających się części. Styk sprawdza silnik fizyki: otoczka
## wypukła części, powiększona o mały margines, kontra dokładne kształty (trimesh) pozostałych.
## Części, które niczego nie dotykają, są sprawdzane ponownie z większym marginesem.
## Części, które już są dziećmi wieży w Blenderze, zostają bez zmian.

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
	var parts: Array[MeshInstance3D] = []
	for child in model.get_children():
		if child is MeshInstance3D and child != hull and child != lower and child != upper and child.mesh:
			parts.append(child)
	var key := model.scene_file_path
	if key.is_empty() or not _cache.has(key):
		var groups := await _compute(model, hull, lower, upper, parts, hull_prefixes)
		if key.is_empty():
			_move(parts, groups, lower, upper)
			return
		_cache[key] = groups
	_move(parts, _cache[key], lower, upper)


func _move(parts: Array[MeshInstance3D], groups: Dictionary, lower: Node3D, upper: Node3D) -> void:
	for part in parts:
		match groups.get(String(part.name), Group.HULL):
			Group.LOWER:
				part.reparent(lower, true)
				part.reset_physics_interpolation()
			Group.UPPER:
				part.reparent(upper, true)
				part.reset_physics_interpolation()


func _compute(model: Node3D, hull: Node3D, lower: Node3D, upper: Node3D,
		parts: Array[MeshInstance3D], hull_prefixes: PackedStringArray) -> Dictionary:
	var group := {}
	var steps := {}
	for body in [[hull, Group.HULL], [lower, Group.LOWER], [upper, Group.UPPER]]:
		if body[0] is MeshInstance3D:
			group[body[0]] = body[1]
			steps[body[0]] = 0
	var open: Array[MeshInstance3D] = []
	for part in parts:
		var lower_name := String(part.name).to_lower()
		var fixed := false
		for prefix in hull_prefixes:
			fixed = fixed or lower_name.begins_with(prefix)
		if fixed:
			group[part] = Group.HULL
			steps[part] = 0
		else:
			open.append(part)

	# Tymczasowe nieruchome bryły z dokładnym kształtem każdej części (i samych brył).
	var space := model.get_world_3d().space
	var bodies := {}
	var shapes: Array[Shape3D] = []
	var nodes: Array = []
	nodes.append_array(parts)
	nodes.append_array([hull, lower, upper])
	for node in nodes:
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
	var result := {}
	for part in parts:
		result[String(part.name)] = group.get(part, Group.HULL)
	return result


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
