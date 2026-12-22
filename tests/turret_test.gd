extends Node
## Automatyczny test wieży i celownika (dla programisty, nie jest częścią gry).
##
## Uruchomienie (z folderu projektu):
##   godot --headless --path . --fixed-fps 120 res://tests/turret_test.tscn

const MAIN := preload("res://scenes/main.tscn")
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
	print("== Strzałka w lewo przez 2 s: wieża obrócona o %.1f° (32°/s)" % yaw)
	_check(yaw > 58.0 and yaw < 68.0, "obrót wieży strzałkami %.1f°" % yaw)

	Input.action_press("gun_up")
	await _wait(1.0)
	Input.action_release("gun_up")
	await _wait(0.2)
	print("== Strzałka w górę przez 1 s: działo %.1f° (ogranicznik +12°)" % rad_to_deg(turret.gun_pitch))
	_check(absf(rad_to_deg(turret.gun_pitch) - 12.0) < 0.2, "ogranicznik podniesienia działa")
	Input.action_press("gun_down")
	await _wait(0.2)
	Input.action_release("gun_down")
	await _wait(0.3)
	var pitch_after := rad_to_deg(turret.gun_pitch)
	print("   po 0,2 s w dół: %.1f° (oczekiwane ok. %.1f°)" % [pitch_after, 12.0 - 51.0 * 0.2])
	_check(pitch_after < 4.0 and pitch_after > -1.0, "opuszczanie działa nie działa z ogranicznika")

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
	Input.parse_input_event(toggle)
	await _wait(0.1)
	var chase: Camera3D = main.get_node("ChaseCamera")
	_check(chase.current and not sight.visible, "drugie X nie wraca do kamery za wozem")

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
