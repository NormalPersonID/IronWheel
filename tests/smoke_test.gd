extends Node
## Automatyczny test dymu (dla programisty, nie jest częścią gry).
## Bez okna nie ma karty graficznej, więc dymu nie widać. Test sprawdza, że wtedy nic się nie psuje:
## SmokeSource, efekty strzału i trafienia działają bez błędów, a obszary dymu nie powstają.
##
## Uruchomienie (z folderu projektu):
##   godot --headless --path . --fixed-fps 120 res://tests/smoke_test.tscn

const MAIN := preload("res://scenes/main.tscn")

var failures: Array[String] = []


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var main := MAIN.instantiate()
	add_child(main)
	for i in 30:
		await get_tree().physics_frame
	var sources: Array[SmokeSource] = []
	for kind in [SmokeSource.Kind.SMOKE, SmokeSource.Kind.DUST, SmokeSource.Kind.BLACK]:
		var source := SmokeSource.new()
		source.kind = kind
		source.duration = 0.5
		main.add_child(source)
		source.global_position = Vector3(kind * 3.0, 0.5, 15.0)
		sources.append(source)
	_check(sources.all(func(source: SmokeSource) -> bool: return source.is_smoking()), "SmokeSource nie zaczął dymić")
	sources[0].puff(1.0)
	WeaponEffects.impact(main, Vector3(0, 0, 30), Vector3.UP, Vector3(0, -50, 1400), false)
	WeaponEffects.impact(main, Vector3(0, 1, 40), Vector3.BACK, Vector3(0, 0, 1400), true)
	for i in 120:
		await get_tree().physics_frame
	_check(sources.all(func(source: SmokeSource) -> bool: return not source.is_smoking()), "SmokeSource nie przestał dymić po czasie")
	var fields := main.find_children("SmokeField*", "", true, false).size()
	print("== Bez karty graficznej: obszarów dymu %d (powinno być 0)" % fields)
	_check(fields == 0, "bez karty graficznej powstał obszar dymu")
	_test_emitter_overflow()
	print("")
	print("RESULT: ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	for failure in failures:
		print("  FAIL: ", failure)
	get_tree().quit(0 if failures.is_empty() else 1)


## Gdy źródeł jest za dużo, wypadają te, którym zostało najmniej czasu, a długie (np. dymiące
## miejsce trafienia) zostają, nawet jeśli są najstarsze.
func _test_emitter_overflow() -> void:
	var field := SmokeField.new()
	field.add_emitter({from = Vector3.ZERO, duration = 60.0, smoke = 1.0, seed = -1.0})
	for i in SmokeGpu.MAX_EMITTERS + 20:
		field.add_emitter({from = Vector3.ZERO, duration = 0.1, smoke = 1.0})
	var emitters: Array = field._emitters
	var long_kept := emitters.any(func(emitter: Dictionary) -> bool: return emitter.get("seed", 0.0) == -1.0)
	print("== Za dużo źródeł: zostało %d (najwięcej %d), długie źródło zostało: %s" % [emitters.size(),
			SmokeGpu.MAX_EMITTERS, long_kept])
	_check(emitters.size() == SmokeGpu.MAX_EMITTERS, "za dużo źródeł w obszarze")
	_check(long_kept, "przy nadmiarze źródeł wypadło długie źródło zamiast krótkiego")
	field.free()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
