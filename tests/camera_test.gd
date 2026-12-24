extends Node
## Automatyczny test kamery bez okna gry (dla programisty, nie jest częścią gry).
##
## Uruchomienie (z folderu projektu):
##   godot --headless --path . --fixed-fps 60 res://tests/camera_test.tscn

const MAIN := preload("res://scenes/main.tscn")

var failures: Array[String] = []
var main: Node
var camera: Camera3D
var tank: Tank


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	main = MAIN.instantiate()
	add_child(main)
	camera = main.get_node("ChaseCamera")
	tank = main.get_node("Tank")
	await _frames(120)

	var offset := _offset_in_hull_space()
	print("== Start: kamera %.1f m od wozu, z tyłu: %s, nad wozem: %s" % [offset.length(), offset.z < 0.0, offset.y > 0.0])
	_check(offset.z < -5.0 and offset.y > 2.0, "kamera nie stoi za wozem na starcie")

	var start_distance := _distance()
	for i in 12:
		_wheel(MOUSE_BUTTON_WHEEL_UP)
	await _frames(90)
	print("== Przybliżenie: z %.1f m do %.1f m" % [start_distance, _distance()])
	_check(_distance() < 4.5, "kółko nie przybliża (%.1f m)" % _distance())

	_drag(Vector2(360, 0))   # 90° w prawo
	await _frames(30)
	offset = _offset_in_hull_space()
	print("== Obrót myszą o 90°: kamera po %s stronie wozu (x = %.2f)" % ["lewej" if offset.x > 0.0 else "prawej", offset.x])
	_check(offset.x > 3.0 and absf(offset.z) < 1.0, "obrót myszą nie przesuwa kamery na bok")

	Input.action_press("turn_right")
	await _frames(180)
	Input.action_release("turn_right")
	await _frames(60)
	offset = _offset_in_hull_space()
	print("== Po obrocie wozu w miejscu kamera dalej z boku: x = %.2f, z = %.2f" % [offset.x, offset.z])
	_check(offset.x > 3.0 and absf(offset.z) < 1.5, "kamera nie zostaje z boku, gdy wóz się obraca")

	_drag(Vector2(0, -2000))   # mysz w górę = kamera nisko
	for i in 20:
		_wheel(MOUSE_BUTTON_WHEEL_DOWN)
	await _frames(120)
	print("== Kamera najniżej i najdalej: wysokość nad ziemią %.2f m, odległość %.1f m" % [camera.global_position.y, _distance()])
	_check(camera.global_position.y > 0.2, "kamera weszła pod ziemię")

	var reset := InputEventAction.new()
	reset.action = &"camera_reset"
	reset.pressed = true
	Input.parse_input_event(reset)
	await _frames(120)
	offset = _offset_in_hull_space()
	print("== Klawisz C: kamera z tyłu: %s, odległość %.1f m" % [offset.z < 0.0, offset.length()])
	_check(offset.z < -5.0 and absf(offset.x) < 1.0, "C nie przywraca kamery za wóz")

	# Łuska zawieszona między wozem a kamerą: kamera nie może się do niej przybliżyć.
	var before := _distance()
	var casing := SpentCasing.eject(main, null, null, Transform3D(Basis(), (tank.global_position + Vector3.UP * 1.6
			+ camera.global_position) * 0.5), Vector3.ZERO, Vector3.ZERO)
	casing.freeze = true
	await _frames(10)
	print("== Łuska między wozem a kamerą: odległość %.1f m (przed: %.1f m)" % [_distance(), before])
	_check(absf(_distance() - before) < 0.5, "kamera przyskoczyła do łuski")
	casing.queue_free()

	print("")
	print("RESULT: ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	for failure in failures:
		print("  FAIL: ", failure)
	get_tree().quit(0 if failures.is_empty() else 1)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _distance() -> float:
	return camera.global_position.distance_to(tank.global_position + Vector3.UP * 1.6)


## Położenie kamery względem wozu, w osiach wozu (x = lewa burta, z = przód).
func _offset_in_hull_space() -> Vector3:
	return tank.global_transform.affine_inverse() * camera.global_position


func _wheel(button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	Input.parse_input_event(event)


func _drag(amount: Vector2) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_RIGHT
	press.pressed = true
	Input.parse_input_event(press)
	var motion := InputEventMouseMotion.new()
	motion.relative = amount
	Input.parse_input_event(motion)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_RIGHT
	release.pressed = false
	Input.parse_input_event(release)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		print("    !! ", message)
