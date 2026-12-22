extends Node
## Automatyczny test malowania wozu (dla programisty, nie jest częścią gry).
##
## Uruchomienie (z folderu projektu):
##   godot --headless --path . res://tests/paint_test.tscn

const TANK := preload("res://scenes/tank.tscn")

var failures: Array[String] = []


func _ready() -> void:
	var tank := TANK.instantiate()
	add_child(tank)
	var model: Node3D = tank.get_node("Model")
	var expected := {
		"Hull": "pancerz", "Turret 1": "pancerz", "Lufa": "pancerz", "Peryskop gunnera": "pancerz",
		"Kolo L 1": "kolo", "Kolo R 4": "kolo", "Zawieszenie 1": "metal", "Antena 1": "czarny",
		"Swiatlo front 1": "szklo", "Swiatlo rear 2": "czerwony", "Chłodnice silnika 1": "metal",
		"Granat Dymny_003": "metal", "Oslona Granatu Dymnego": "pancerz", "Czujniki laseru_004": "czarny",
	}
	for part_name in expected:
		var part := model.find_child(part_name, true, false) as MeshInstance3D
		if part == null:
			_fail("brak części %s w modelu" % part_name)
			continue
		var got := part.get_active_material(0)
		var want: Material = VehiclePaint.LIBRARY[expected[part_name]]
		print("  %-26s -> %s" % [part_name, got.resource_name if got else "brak"])
		if got != want:
			_fail("%s: jest %s, powinno być %s" % [part_name, got.resource_name if got else "brak", want.resource_name])

	# Materiały z Blendera: "Termowizja" jest podmieniana, własne kolory zostają,
	# a zastępczy biały materiał Godota dostaje kolor według nazwy części.
	var fake_model := Node3D.new()
	var part := MeshInstance3D.new()
	part.name = "Peryskop testowy"
	var mesh := ArrayMesh.new()
	mesh.resource_name = "Czolg_1_Box"
	for material_name in ["Termowizja.001", "MojaZielen", "Box_4"]:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, BoxMesh.new().get_mesh_arrays())
		var material := StandardMaterial3D.new()
		material.resource_name = material_name
		if material_name == "MojaZielen":
			material.albedo_color = Color(0.2, 0.3, 0.1)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	part.mesh = mesh
	fake_model.add_child(part)
	var painter := VehiclePaint.new()
	painter.model = fake_model
	add_child(fake_model)
	fake_model.add_child(painter)
	var results := [part.get_active_material(0), part.get_active_material(1), part.get_active_material(2)]
	print("  Blender: Termowizja.001 -> %s, MojaZielen -> %s, (brak materiału) Box_4 -> %s"
			% [results[0].resource_name, results[1].resource_name, results[2].resource_name])
	if results[0] != VehiclePaint.LIBRARY["termowizja"]:
		_fail("materiał Termowizja z Blendera nie został podmieniony")
	if results[1] != mesh.surface_get_material(1):
		_fail("własny materiał z Blendera nie został zachowany")
	if results[2] != VehiclePaint.LIBRARY["pancerz"]:
		_fail("część bez materiału nie dostała koloru według nazwy")

	print("")
	print("RESULT: ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	for failure in failures:
		print("  FAIL: ", failure)
	get_tree().quit(0 if failures.is_empty() else 1)


func _fail(message: String) -> void:
	failures.append(message)
	print("    !! ", message)
