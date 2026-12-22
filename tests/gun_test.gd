extends Node
## Automatyczny test strzelania (dla programisty, nie jest częścią gry).
##
## Uruchomienie (z folderu projektu):
##   godot --headless --path . --fixed-fps 120 res://tests/gun_test.tscn

const MAIN := preload("res://scenes/main.tscn")
const TICKS := 120

var failures: Array[String] = []
var main: Node
var tank: Tank
var turret: Turret
var gun: MainGun


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	main = MAIN.instantiate()
	add_child(main)
	tank = main.get_node("Tank")
	turret = tank.get_node("Turret")
	gun = tank.get_node("MainGun")
	await _wait(2.0)
	_check(gun.rounds == 70, "magazynek nie ma 70 nabojów (%d)" % gun.rounds)

	await _test_ballistics()
	await _test_hit_on_target()
	await _test_hold_to_fire()
	await _test_empty_magazine()
	await _test_many_casings()

	print("")
	print("RESULT: ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	for failure in failures:
		print("  FAIL: ", failure)
	get_tree().quit(0 if failures.is_empty() else 1)


## Lot w pustym powietrzu wysoko nad mapą: prędkość i opad pocisku po 1 km.
func _test_ballistics() -> void:
	var projectile := Projectile.new()
	main.add_child(projectile)
	projectile.launch(Vector3(0, 800, -900), Vector3(0, 0, 1460), [])
	var time := 0.0
	while projectile.get_flight_position().z < 100.0 and not projectile.has_hit and time < 3.0:
		await get_tree().physics_frame
		time += 1.0 / TICKS
	var speed := projectile.get_velocity().length()
	var drop := 800.0 - projectile.get_flight_position().y
	print("== Balistyka po 1 km: prędkość %.0f m/s, czas lotu %.2f s, opad %.2f m" % [speed, time, drop])
	_check(speed > 1370 and speed < 1410, "spadek prędkości po 1 km poza zakresem (%.0f m/s)" % speed)
	_check(drop > 2.0 and drop < 2.8, "opad po 1 km poza zakresem (%.2f m)" % drop)


func _test_hit_on_target() -> void:
	var target: Node3D = main.get_node("TestTrack/Targets/Target200m")
	turret.aim_at(target.global_position + Vector3.UP * 1.3)
	await _wait(2.0)
	var effects_before := _count(main, "GPUParticles3D")
	gun.fire()
	var rounds_after := gun.rounds
	var projectile: Projectile
	for child in main.get_children():
		if child is Projectile:
			projectile = child
	_check(projectile != null, "strzał nie wypuścił pocisku")
	if projectile == null:
		return
	var start_speed := projectile.get_velocity().length()
	var max_recoil := 0.0
	var max_hatch := 0.0
	var casing: SpentCasing
	var hit_time := -1.0
	for i in int(1.2 * TICKS):
		await get_tree().physics_frame
		max_recoil = maxf(max_recoil, gun.get_recoil())
		max_hatch = maxf(max_hatch, gun.get_hatch_angle())
		if hit_time < 0.0 and is_instance_valid(projectile) and projectile.has_hit:
			hit_time = float(i) / TICKS
			var hit_armor := projectile.hit_collider is Node and (projectile.hit_collider as Node).is_in_group(&"cele")
			print("== Trafienie celu na 200 m po %.2f s, w pancerz: %s" % [hit_time, hit_armor])
			_check(hit_armor, "pocisk nie trafił celu na 200 m")
		if casing == null:
			for child in main.get_children():
				if child is SpentCasing:
					casing = child
	var effects := _count(main, "GPUParticles3D") - effects_before
	print("== Strzał: naboje %d, prędkość wylotowa %.0f m/s, odrzut lufy %.2f m, klapa do %.0f°, łuska: %s, efekty: %d"
			% [rounds_after, start_speed, max_recoil, max_hatch, casing != null, effects])
	_check(rounds_after == 69, "strzał nie zużył naboju")
	_check(absf(start_speed - 1460.0) < 5.0, "zła prędkość wylotowa")
	_check(max_recoil > 0.2, "lufa się nie cofa")
	_check(max_hatch > 120.0, "klapa komory łusek się nie otwiera")
	_check(absf(gun.get_hatch_angle()) < 0.5 and gun.get_recoil() < 0.01, "lufa albo klapa nie wraca na miejsce")
	_check(hit_time > 0.0 and hit_time < 0.3, "pocisk nie doleciał w czasie")
	if casing:
		var casing_y := casing.global_position.y
		print("   łuska: wysokość %.2f m, prędkość %.1f m/s" % [casing_y, casing.linear_velocity.length()])
		_check(casing.linear_velocity.length() < 20.0, "łuska wylatuje za szybko (wystrzeliła z bryły wozu)")
	_check(casing != null, "nie wyrzucono łuski")


func _test_hold_to_fire() -> void:
	await _wait(1.0)
	var before := gun.rounds
	Input.action_press("fire")
	await _wait(3.2)
	Input.action_release("fire")
	var shots := before - gun.rounds
	print("== Trzymanie F przez 3,2 s: %d strzały (co 1 s)" % shots)
	_check(shots == 4, "trzymanie F: %d strzałów zamiast 4" % shots)


func _test_empty_magazine() -> void:
	await _wait(1.2)
	gun.rounds = 0
	gun.fire()
	print("== Pusty magazynek: naboje %d, stan: %s" % [gun.rounds, gun.status_text()])
	_check(gun.rounds == 0 and gun.status_text() == "BRAK AMUNICJI", "strzał bez amunicji")


## Łuski, które znikły same (po czasie), nie mogą psuć wyrzucania kolejnych (zgłoszenie użytkownika).
func _test_many_casings() -> void:
	for casing in main.find_children("*", "SpentCasing", true, false):
		casing.free()
	var at := Transform3D(Basis(), Vector3(0, 30, -300))
	for i in SpentCasing.MAX_CASINGS + 10:
		var casing := SpentCasing.eject(main, null, null, at, Vector3.ZERO, Vector3.ZERO)
		if i % 3 == 0:
			casing.free()
	await _wait(0.2)
	var alive := main.find_children("*", "SpentCasing", true, false).size()
	print("== Wiele łusek (część znikła sama): leży %d (najwyżej %d)" % [alive, SpentCasing.MAX_CASINGS])
	_check(alive <= SpentCasing.MAX_CASINGS, "za dużo łusek")


func _count(root: Node, type_name: String) -> int:
	return root.find_children("*", type_name, true, false).size()


func _wait(seconds: float) -> void:
	for i in int(seconds * TICKS):
		await get_tree().physics_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		print("    !! ", message)
