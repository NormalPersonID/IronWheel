extends Node
## Automatyczny test dźwięków (dla programisty, nie jest częścią gry). Bez okna dźwięku nie słychać
## (sterownik dźwięku „dummy”), ale test sprawdza, kiedy i jak gra je odtwarza.
##
## Uruchomienie (z folderu projektu):
##   godot --headless --path . --fixed-fps 120 res://tests/audio_test.tscn

const MAIN := preload("res://scenes/main.tscn")
const TICKS := 120

var failures: Array[String] = []
var main: Node
var tank: Tank
var audio: VehicleAudio


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	for sound_name in SoundLibrary.LOOPS + SoundLibrary.ONE_SHOTS:
		var stream := SoundLibrary.pick(sound_name)
		var length := stream.get_length() if stream else 0.0
		print("== Dźwięk %s: %s, %.2f s" % [sound_name, "plik" if SoundLibrary.has_file(sound_name) else "zastępczy", length])
		_check(stream != null and length > 0.05, "brak dźwięku %s" % sound_name)

	main = MAIN.instantiate()
	add_child(main)
	tank = main.get_node("Tank")
	audio = tank.get_node("VehicleAudio")
	await _wait(2.0)
	var idle_pitch := audio.engine_pitch
	var impacts_at_rest := audio.impacts
	print("== Na postoju: silnik %.2f, uderzeń %d" % [idle_pitch, impacts_at_rest])
	_check(impacts_at_rest == 0, "uderzenie słychać na postoju")

	Input.action_press("drive_forward")
	await _wait(5.0)
	Input.action_release("drive_forward")
	print("== Po 5 s gazu (%.0f km/h): silnik %.2f" % [tank.speed_kmh, audio.engine_pitch])
	_check(audio.engine_pitch > idle_pitch + 0.15, "silnik nie brzmi wyżej przy jeździe")
	Input.action_press("brake")
	await _wait(4.0)
	Input.action_release("brake")
	print("== Hamowanie: uderzeń %d (powinno być 0)" % audio.impacts)
	_check(audio.impacts == 0, "zwykłe hamowanie słychać jako uderzenie")

	var throttle_start := audio.engine_pitch
	Input.action_press("drive_forward")
	await _wait(0.3)
	Input.action_release("drive_forward")
	print("== Gaz na 0,3 s: silnik z %.2f do %.2f" % [throttle_start, audio.engine_pitch])
	_check(audio.engine_pitch > throttle_start + 0.05, "silnik nie reaguje od razu na gaz")
	await _wait(2.0)
	Input.action_press("drive_backward")
	await _wait(4.0)
	print("== Do tyłu (%.0f km/h): wycie skrzyni %.2f, silnik %.2f" % [tank.speed_kmh, audio.reverse_whine, audio.engine_pitch])
	_check(audio.reverse_whine > 0.4, "nie słychać skrzyni na wstecznym")
	Input.action_release("drive_backward")
	Input.action_press("brake")
	await _wait(3.0)
	Input.action_release("brake")
	_check(audio.reverse_whine < 0.1, "skrzynia wyje po zatrzymaniu")

	Input.action_press("turret_left")
	await _wait(1.0)
	var turning := audio.traverse_level
	Input.action_release("turret_left")
	await _wait(1.0)
	print("== Napęd wieży: przy obrocie %.2f, po zatrzymaniu %.2f" % [turning, audio.traverse_level])
	_check(turning > 0.6 and audio.traverse_level < 0.1, "napęd wieży nie słychać przy obrocie albo słychać po nim")

	# Spadnięcie z 3 m: uderzenie i stuknięcia zawieszenia.
	var hits := audio.suspension_hits
	tank.global_position += Vector3.UP * 3.0
	tank.linear_velocity = Vector3.ZERO
	await _wait(2.0)
	print("== Spadnięcie z 3 m: uderzeń %d (prędkość %.1f m/s), stuknięć zawieszenia %d" % [audio.impacts,
			audio.last_impact_speed, audio.suspension_hits - hits])
	_check(audio.impacts >= 1, "nie słychać uderzenia po spadnięciu z 3 m")
	_check(audio.suspension_hits > hits, "nie słychać zawieszenia po spadnięciu")

	SoundLibrary.set_inside(true)
	var bus := AudioServer.get_bus_index(SoundLibrary.BUS)
	_check(AudioServer.is_bus_effect_enabled(bus, 0), "w celowniku dźwięk nie jest przytłumiony")
	SoundLibrary.set_inside(false)
	_check(not AudioServer.is_bus_effect_enabled(bus, 0), "po wyjściu z celownika dźwięk dalej przytłumiony")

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
