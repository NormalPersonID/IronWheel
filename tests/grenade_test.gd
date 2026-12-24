extends Node
## Automatyczny test granatów dymnych (dla programisty, nie jest częścią gry).
## Bez okna nie ma dymu (brak karty graficznej), więc test sprawdza wyrzutnie, salwy, lot i rozerwanie.
##
## Uruchomienie (z folderu projektu):
##   godot --headless --path . --fixed-fps 120 res://tests/grenade_test.tscn

const MAIN := preload("res://scenes/main.tscn")
const TICKS := 120
const EXPECTED := {
	"dach_przod": 12, "dach_tyl": 8, "wieza_lewa": 9, "wieza_prawa": 9,
	"kadlub_przod_lewy": 3, "kadlub_przod_prawy": 3, "kadlub_tyl_lewy": 6, "kadlub_tyl_prawy": 6,
}

var failures: Array[String] = []
var main: Node
var tank: Tank
var launcher: SmokeLauncher


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	main = MAIN.instantiate()
	add_child(main)
	tank = main.get_node("Tank")
	launcher = tank.get_node("SmokeLauncher")
	await _wait(2.0)

	print("== Wyrzutnie:")
	for group in EXPECTED:
		print("   %s: %d (powinno być %d)" % [group, launcher.grenades_in(group), EXPECTED[group]])
		_check(launcher.grenades_in(group) == EXPECTED[group], "zła liczba rur w grupie %s" % group)
	_check(launcher.group_names().size() == EXPECTED.size(), "nieznane grupy wyrzutni: %s" % [launcher.group_names()])

	await _test_ranges()
	await _test_front_mode()
	await _test_rear_mode()

	print("")
	print("RESULT: ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	for failure in failures:
		print("  FAIL: ", failure)
	get_tree().quit(0 if failures.is_empty() else 1)


## Każdy zasięg z listy (B): granaty rozrywają się mniej więcej w tej odległości i 4-13 m nad ziemią.
## Strzela z gotowych kopii rur, żeby nie zużywać granatów z wyrzutni.
func _test_ranges() -> void:
	_check(launcher.burst_range() == 30.0, "zasięg na start to nie 30 m")
	for k in launcher.burst_ranges.size():
		var wanted := launcher.burst_range()
		var tubes: Array = launcher._groups["dach_przod"].slice(0, 1) + launcher._groups["kadlub_tyl_lewy"].slice(0, 1) \
				+ launcher._groups["wieza_prawa"].slice(0, 1)
		var before := _grenades()
		for tube in tubes:
			var was_visible: bool = tube.node.visible
			launcher._launch(main, tank, tube, tank.global_position, launcher._ground_below(tank), 0.0)
			tube.node.visible = was_visible
		await _wait(4.0)
		for item in _grenades().filter(func(grenade) -> bool: return not before.has(grenade)):
			var grenade := item as SmokeGrenade
			var offset := grenade.burst_position - tank.global_position
			var distance := Vector2(offset.x, offset.z).length()
			print("== Zasięg %d m: granat rozerwany %.1f m od wozu, %.1f m nad ziemią" % [wanted, distance,
					grenade.burst_position.y])
			_check(grenade.has_burst, "granat nie rozerwał się")
			_check(absf(distance - wanted) < wanted * 0.15 + 1.5, "zasięg %d m: rozerwanie w %.1f m" % [wanted, distance])
			_check(grenade.burst_position.y > 4.0 and grenade.burst_position.y < 13.0,
					"zasięg %d m: rozerwanie na wysokości %.1f m" % [wanted, grenade.burst_position.y])
		launcher.cycle_range()
	_check(launcher.burst_range() == 30.0, "B nie wraca po kolei do 30 m")


func _test_front_mode() -> void:
	_check(launcher.mode == SmokeLauncher.Mode.FRONT, "na start tryb nie jest PRZÓD")
	_check(launcher.salvos_left() == 12, "tryb PRZÓD nie ma 12 salw (%d)" % launcher.salvos_left())
	var first_side: MeshInstance3D = _first_tube("wieza_lewa")
	var count := launcher.fire()
	print("== Salwa 1 (PRZÓD): %d granatów" % count)
	_check(count == 7, "pierwsza salwa w trybie PRZÓD to nie 7 granatów (%d)" % count)
	_check(not first_side.visible, "rura po strzale nie jest pusta")
	_check(first_side.name.ends_with("003"), "boczna wyrzutnia wieży nie zaczyna od przedniej rury (%s)" % first_side.name)
	_check(launcher.fire() == 0, "druga salwa przed przeładowaniem")
	_check(launcher.status_text() == "ŁADOWANIE", "brak stanu ŁADOWANIE")

	# Lot: granaty rozrywają się w powietrzu, przed wozem, kilkadziesiąt metrów dalej.
	var grenades := _grenades()
	await _wait(2.9)
	_check(not launcher.is_ready_to_fire() or launcher.status_text() == "GOTOWE", "stan wyrzutni")
	var forward := tank.global_basis.z
	for item in grenades:
		if not is_instance_valid(item):
			continue
		var grenade := item as SmokeGrenade
		var offset := grenade.burst_position - tank.global_position
		var ahead := offset.dot(forward)
		var distance := Vector2(offset.x, offset.z).length()
		print("   granat: rozerwany %s, %.1f m od wozu (%.1f m do przodu), %.1f m nad ziemią%s" % [grenade.has_burst,
				distance, ahead, grenade.burst_position.y,
				", uderzył w %s" % (grenade.hit_collider as Node).name if grenade.hit_collider else ""])
		_check(grenade.has_burst, "granat nie rozerwał się")
		_check(grenade.hit_collider == null or not (grenade.hit_collider as Node).name.begins_with("Ground"),
				"granat spadł na ziemię przed rozerwaniem")
		if grenade.hit_collider:
			# Uderzył po drodze w przeszkodę na mapie (rampa, kłoda): wtedy rozrywa się wcześniej.
			continue
		_check(distance > 24.0 and distance < 36.0, "granat rozerwał się w złej odległości (%.1f m)" % distance)
		_check(ahead > 0.0, "granat w trybie PRZÓD rozerwał się za wozem")
		_check(grenade.burst_position.y > 4.0 and grenade.burst_position.y < 13.0,
				"granat rozerwał się na złej wysokości (%.1f m)" % grenade.burst_position.y)
	await _wait(0.2)
	_check(launcher.is_ready_to_fire(), "po 3 s wyrzutnie nie są gotowe")

	# Kolejne salwy: przód kadłuba kończy się po 3, tył kadłuba po 6, boki wieży po 9, dach po 12.
	var counts: Array[int] = [count]
	for i in 11:
		counts.append(launcher.fire())
		await _wait(3.05)
	print("== Granaty w salwach (PRZÓD): ", counts)
	_check(counts == [7, 7, 7, 5, 5, 5, 3, 3, 3, 1, 1, 1], "zły przebieg salw w trybie PRZÓD: %s" % [counts])
	_check(launcher.salvos_left() == 0 and launcher.status_text() == "PUSTE", "po 12 salwach tryb PRZÓD nie jest pusty")
	_check(launcher.fire() == 0, "salwa z pustych wyrzutni")
	_check(launcher.grenades_in("dach_tyl") == 8, "tryb PRZÓD użył rur z tyłu dachu")


func _test_rear_mode() -> void:
	launcher.toggle_mode()
	_check(launcher.mode == SmokeLauncher.Mode.REAR and launcher.mode_name() == "TYŁ", "V nie zmienia trybu na TYŁ")
	_check(launcher.salvos_left() == 8, "tryb TYŁ nie ma 8 salw (%d)" % launcher.salvos_left())
	var before := _grenades()
	var count := launcher.fire()
	_check(count == 1, "salwa w trybie TYŁ to nie 1 granat (%d)" % count)
	var grenades := _grenades().filter(func(grenade) -> bool: return not before.has(grenade))
	_check(grenades.size() == 1, "w trybie TYŁ poleciało %d granatów" % grenades.size())
	await _wait(3.05)
	for item in grenades:
		var grenade := item as SmokeGrenade if is_instance_valid(item) else null
		if grenade and grenade.has_burst:
			var ahead := (grenade.burst_position - tank.global_position).dot(tank.global_basis.z)
			print("== Tryb TYŁ: granat rozerwany %.1f m za wozem" % -ahead)
			_check(ahead < -22.0 and ahead > -36.0, "granat w trybie TYŁ nie poleciał ok. 30 m do tyłu (%.1f m)" % ahead)
	for i in 7:
		launcher.fire()
		await _wait(3.05)
	_check(launcher.grenades_in("dach_tyl") == 0 and launcher.status_text() == "PUSTE", "tryb TYŁ nie opróżnił się po 8 salwach")


func _first_tube(group: String) -> MeshInstance3D:
	return (launcher._groups[group] as Array)[0].node


func _grenades() -> Array:
	return main.find_children("SmokeGrenade*", "SmokeGrenade", false, false)


func _wait(seconds: float) -> void:
	for i in int(seconds * TICKS):
		await get_tree().physics_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
