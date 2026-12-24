extends Node
## Automatyczny test wieży i celownika (dla programisty, nie jest częścią gry).
##
## Uruchomienie (z folderu projektu):
##   godot --headless --path . --fixed-fps 120 res://tests/turret_test.tscn

const MAIN := preload("res://scenes/main.tscn")
const TANK := preload("res://scenes/tank.tscn")
const TICKS := 120

var failures: Array[String] = []
var tank: Tank
var turret: Turret


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var main := MAIN.instantiate()
	add_child(main)
	tank = main.get_node("Tank")
	tank.global_position = Vector3(0, 1, -300)
	turret = tank.get_node("Turret")
	await _wait(2.0)

	# Części przypięte automatycznie (model nie ma hierarchii z Blendera).
	var model: Node3D = tank.get_node("Model")
	var lower: Node3D = model.find_child("Turret 1", true, false)
	var upper: Node3D = model.find_child("Turret 2", true, false)
	var expect := {
		"Turret 2": lower, "Lufa": upper, "Klapa na wiezy 2": upper, "Czujniki laseru": upper,
		"Montowanie Granatow dymnych_001": upper, "Montowanie Granatow dymnych_012": upper,
		"Peryskop gunnera": lower, "Peryskop Dowodcy": lower, "Stacja Meteorologiczna": lower,
		"Montowanie Granatow dymnych_010": model, "Antena 1": model, "Kolo L 1": model,
	}
	var wrong := 0
	for part_name in expect:
		var part := model.find_child(part_name, true, false)
		if part == null or part.get_parent() != expect[part_name]:
			wrong += 1
			_check(false, "%s jest pod %s" % [part_name, part.get_parent().name if part else "?"])
	var on_upper := upper.get_child_count()
	var on_lower := lower.get_child_count()
	print("== Automatyczne przypięcie: pod górną wieżą %d części, pod dolną %d, błędów w próbce: %d" % [on_upper, on_lower, wrong])

	Input.action_press("turret_left")
	await _wait(2.0)
	Input.action_release("turret_left")
	await _wait(0.3)
	var yaw := rad_to_deg(turret.turret_yaw)
	# Szybkości i kąty bierzemy z Inspectora (użytkownik je zmienia), a nie wpisujemy na stałe.
	var speed := turret.traverse_speed_deg
	var top := turret.max_elevation_deg
	print("== Strzałka w lewo przez 2 s: wieża obrócona o %.1f° (%.0f°/s)" % [yaw, speed])
	_check(yaw > speed * 1.8 and yaw < speed * 2.15, "obrót wieży strzałkami %.1f°" % yaw)

	Input.action_press("gun_up")
	await _wait(1.0)
	Input.action_release("gun_up")
	await _wait(0.2)
	print("== Strzałka w górę przez 1 s: działo %.1f° (ogranicznik %+.1f°)" % [rad_to_deg(turret.gun_pitch), top])
	_check(absf(rad_to_deg(turret.gun_pitch) - top) < 0.2, "ogranicznik podniesienia działa")
	Input.action_press("gun_down")
	await _wait(0.2)
	Input.action_release("gun_down")
	await _wait(0.3)
	var pitch_after := rad_to_deg(turret.gun_pitch)
	var expected := top - turret.elevation_speed_deg * 0.2
	print("   po 0,2 s w dół: %.1f° (oczekiwane ok. %.1f°)" % [pitch_after, expected])
	_check(absf(pitch_after - expected) < 2.5, "opuszczanie działa nie działa z ogranicznika")

	Input.action_press("gun_down")
	await _wait(1.5)
	Input.action_release("gun_down")
	await _wait(0.2)
	print("== Strzałka w dół przez 1,5 s: działo %.1f° (ogranicznik %+.1f°)" % [rad_to_deg(turret.gun_pitch),
			turret.max_depression_deg])
	_check(absf(rad_to_deg(turret.gun_pitch) - turret.max_depression_deg) < 0.2, "ogranicznik opuszczenia działa")
	Input.action_press("gun_up")
	await _wait(-turret.max_depression_deg / turret.elevation_speed_deg + 0.2)
	Input.action_release("gun_up")
	await _wait(0.3)

	var aim := turret.get_gun_direction()
	Input.action_press("turn_right")
	var worst := 0.0
	for i in 4 * TICKS:
		await get_tree().physics_frame
		if i > TICKS:
			worst = maxf(worst, rad_to_deg(aim.angle_to(turret.get_gun_direction())))
	Input.action_release("turn_right")
	await _wait(1.0)
	var final_error := rad_to_deg(aim.angle_to(turret.get_gun_direction()))
	print("== Stabilizacja: kadłub obraca się w miejscu, działo zbacza najwyżej o %.2f°, po zatrzymaniu %.2f°" % [worst, final_error])
	_check(worst < 3.0 and final_error < 0.5, "stabilizacja nie trzyma kierunku")

	var before := turret.turret_yaw
	turret.fine_aim = Vector2(1, 0)
	await _wait(2.0)
	turret.fine_aim = Vector2.ZERO
	await _wait(0.3)
	var fine := rad_to_deg(wrapf(turret.turret_yaw - before, -PI, PI))
	print("== Precyzyjne celowanie (mysz maksymalnie w prawo) przez 2 s: %.1f° (8°/s)" % fine)
	_check(fine < -14.0 and fine > -18.0, "precyzyjne celowanie %.1f°" % fine)

	var sight: Control = main.get_node("HUD/GunnerSight")
	var toggle := InputEventAction.new()
	toggle.action = &"toggle_sight"
	toggle.pressed = true
	Input.parse_input_event(toggle)
	await _wait(0.1)
	var on := turret.sight_camera.current and sight.visible
	var forward := -turret.sight_camera.global_basis.z
	var along := rad_to_deg(forward.angle_to(turret.get_gun_direction()))
	print("== X: celownik włączony: %s, kamera patrzy wzdłuż lufy (różnica %.2f°)" % [on, along])
	_check(on and along < 0.5, "celownik nie włącza się albo nie patrzy wzdłuż lufy")
	var hull_mesh: VisualInstance3D = tank.get_node("Model").find_child("Hull", true, false)
	var hidden_in_sight := (turret.sight_camera.cull_mask & hull_mesh.layers) == 0
	var chase_sees := ((main.get_node("ChaseCamera") as Camera3D).cull_mask & hull_mesh.layers) != 0
	print("   własny wóz ukryty w celowniku: %s, widoczny z kamery za wozem: %s" % [hidden_in_sight, chase_sees])
	_check(hidden_in_sight and chase_sees, "własny wóz zasłania widok w celowniku")

	for i in 20:
		_mouse_button(MOUSE_BUTTON_WHEEL_UP)
	await _wait(1.5)
	var fov_max := turret.sight_camera.fov
	for i in 20:
		_mouse_button(MOUSE_BUTTON_WHEEL_DOWN)
	await _wait(1.5)
	var fov_min := turret.sight_camera.fov
	print("== Zoom kółkiem: 20x -> pole widzenia %.2f° (oczekiwane %.2f°), 2x -> %.2f° (oczekiwane %.2f°)"
			% [fov_max, sight.fov_for_zoom(20.0), fov_min, sight.fov_for_zoom(2.0)])
	_check(absf(fov_max - sight.fov_for_zoom(20.0)) < 0.1 and absf(fov_min - sight.fov_for_zoom(2.0)) < 0.1, "zoom 2x-20x nie działa")

	var thermal := InputEventAction.new()
	thermal.action = &"toggle_thermal"
	thermal.pressed = true
	Input.parse_input_event(thermal)
	var screen_material: ShaderMaterial = main.get_node("HUD/GunnerSight/Screen").material
	await _wait(0.1)
	var glitch_rising: float = screen_material.get_shader_parameter("glitch")
	await _wait(0.35)
	var glitch_peak: float = screen_material.get_shader_parameter("glitch")
	var switched_at_peak: bool = sight.is_thermal()
	await _wait(0.7)
	var glitch_end: float = screen_material.get_shader_parameter("glitch")
	print("== Zakłócenia przy przełączaniu: %.2f po 0,1 s, %.2f po 0,45 s (przełączone: %s), %.2f po 1,15 s"
			% [glitch_rising, glitch_peak, switched_at_peak, glitch_end])
	_check(glitch_rising > 0.05 and glitch_rising < glitch_peak and glitch_peak > 0.9 and switched_at_peak
			and glitch_end == 0.0, "przełączanie termowizji bez płynnych zakłóceń")
	var thermal_on: bool = sight.is_thermal() and turret.sight_camera.environment != null
	Input.parse_input_event(thermal)
	await _wait(1.2)
	var thermal_off: bool = not sight.is_thermal() and turret.sight_camera.environment == null
	print("== N: termowizja włącza się: %s, wyłącza się: %s" % [thermal_on, thermal_off])
	_check(thermal_on and thermal_off, "przełączanie termowizji nie działa")
	var targets := main.get_node("TestTrack/Targets").get_child_count()
	print("== Cele z ciepłem na mapie: %d" % targets)
	_check(targets == 4, "brak celów na mapie")
	Input.parse_input_event(toggle)
	await _wait(0.1)
	var chase: Camera3D = main.get_node("ChaseCamera")
	_check(chase.current and not sight.visible, "drugie X nie wraca do kamery za wozem")

	await _test_partial_blender_hierarchy()

	print("")
	print("RESULT: ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	for failure in failures:
		print("  FAIL: ", failure)
	get_tree().quit(0 if failures.is_empty() else 1)


func _wait(seconds: float) -> void:
	for i in int(seconds * TICKS):
		await get_tree().physics_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		print("    !! ", message)



## Część wieży połączona w Blenderze, reszta luźna: luźne części mają się przypiąć do tych połączonych.
func _test_partial_blender_hierarchy() -> void:
	TurretGrouping._cache.clear()
	var tank2 := TANK.instantiate()
	var model: Node3D = tank2.get_node("Model")
	_reparent_in_model(model, "Turret 2", "Turret 1")
	for part_name in ["Lufa", "Przeciwwybuchowa klapa", "Klapa na wiezy 2", "Czujniki laseru"]:
		_reparent_in_model(model, part_name, "Turret 2")
	_reparent_in_model(model, "Granat Dymny_037", "Montowanie Granatow dymnych_013")
	tank2.position = Vector3(60, 1, -300)
	add_child(tank2)
	await _wait(1.0)
	var upper := model.find_child("Turret 2", true, false)
	var mount := model.find_child("Montowanie Granatow dymnych_013", true, false)
	var ok := true
	for part_name in ["Montowanie Granatow dymnych_012", "Montowanie Granatow dymnych_013", "Montowanie Granatow dymnych_014",
			"Oslona Granatu Dymnego_034", "Granat Dymny_035", "Granat Dymny_050", "Montowanie Granatow dymnych_001"]:
		var part := model.find_child(part_name, true, false)
		if not upper.is_ancestor_of(part):
			ok = false
			_check(false, "część połączona częściowo w Blenderze: %s nie jedzie z górną wieżą" % part_name)
	var grenade := model.find_child("Granat Dymny_037", true, false)
	_check(grenade.get_parent() == mount, "granat połączony w Blenderze z wyrzutnią stracił rodzica")
	var hull_grenade := model.find_child("Granat Dymny_030", true, false)
	_check(not upper.is_ancestor_of(hull_grenade), "granat z kadłuba trafił na wieżę")
	print("== Model częściowo połączony w Blenderze: górne wyrzutnie granatów na wieży: %s" % ok)
	tank2.queue_free()


## Przenosi część pod innego rodzica w modelu, zachowując jej położenie (jak Ctrl+P w Blenderze).
func _reparent_in_model(model: Node3D, part_name: String, parent_name: String) -> void:
	var part: Node3D = model.find_child(part_name, true, false)
	var parent: Node3D = model.find_child(parent_name, true, false)
	var world := _in_model(model, part)
	part.get_parent().remove_child(part)
	part.owner = null
	parent.add_child(part)
	part.transform = _in_model(model, parent).affine_inverse() * world


func _in_model(model: Node3D, node: Node3D) -> Transform3D:
	var result := node.transform
	var current := node.get_parent() as Node3D
	while current != model:
		result = current.transform * result
		current = current.get_parent() as Node3D
	return result


func _mouse_button(button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	Input.parse_input_event(event)
