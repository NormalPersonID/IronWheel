extends Node
## Automatyczny test jazdy bez okna gry. Służy do sprawdzania fizyki po zmianach,
## nie jest częścią samej gry.
##
## Uruchomienie (z folderu projektu):
##   godot --headless --path . --fixed-fps 120 res://tests/drive_test.tscn

const TRACK := preload("res://scenes/test_track.tscn")
const TANK := preload("res://scenes/tank.tscn")
const TICKS_PER_SECOND := 120
const ACTIONS: Array[StringName] = [&"drive_forward", &"drive_backward", &"turn_left", &"turn_right", &"brake"]

var tank: Tank
var world: Node3D
var failures: Array[String] = []


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_settle_and_park()
	await _test_acceleration_coast_brake()
	await _test_reverse()
	await _test_pivot(&"turn_right", -1.0)
	await _test_pivot(&"turn_left", 1.0)
	await _test_turn_at_speed(30.0)
	await _test_turn_at_speed(60.0)
	await _test_turn_at_speed(90.0)
	await _test_bumps_and_logs()
	await _test_rough_patch()
	await _test_ramp_and_plateau()
	await _test_jump()
	await _test_steep_climb()
	await _test_side_slope()
	print("")
	print("RESULT: ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	for failure in failures:
		print("  FAIL: ", failure)
	get_tree().quit(0 if failures.is_empty() else 1)


# --- helpers -----------------------------------------------------------------

func _spawn(pos: Vector3, yaw_deg := 0.0, settle_seconds := 2.0) -> void:
	_release_all()
	if world:
		world.queue_free()
		await get_tree().process_frame
	world = Node3D.new()
	add_child(world)
	world.add_child(TRACK.instantiate())
	tank = TANK.instantiate()
	tank.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), pos)
	world.add_child(tank)
	await _wait(settle_seconds)


func _wait(seconds: float) -> void:
	for i in int(seconds * TICKS_PER_SECOND):
		await get_tree().physics_frame


func _hold(actions: Array[StringName]) -> void:
	for action in ACTIONS:
		if action in actions:
			Input.action_press(action)
		else:
			Input.action_release(action)


func _release_all() -> void:
	_hold([])


## Trzyma prędkość około `kmh` (gaz włączany i wyłączany), plus dodatkowe klawisze.
func _cruise_tick(kmh: float, extra: Array[StringName] = []) -> void:
	var actions := extra.duplicate()
	if tank.speed_kmh < kmh:
		actions.append(&"drive_forward")
	_hold(actions)


func _upright() -> float:
	return tank.global_basis.y.dot(Vector3.UP)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		print("    !! ", message)


func _max_angular_speed_during(seconds: float, per_tick: Callable) -> float:
	var worst := 0.0
	for i in int(seconds * TICKS_PER_SECOND):
		per_tick.call()
		await get_tree().physics_frame
		worst = maxf(worst, tank.angular_velocity.length())
	return worst


# --- tests -------------------------------------------------------------------

func _test_settle_and_park() -> void:
	print("== Postój i ugięcie zawieszenia")
	await _spawn(Vector3(0, 1, -300), 0.0, 3.0)
	var comp := 0.0
	for i in tank.get_wheel_count():
		comp += tank.get_wheel_compression(i)
	comp /= tank.get_wheel_count()
	var pos_before := tank.global_position
	await _wait(5.0)
	var drift := tank.global_position.distance_to(pos_before)
	print("    wysokość środka wozu: %.3f m, średnie ugięcie: %.0f%%, przesunięcie przez 5 s: %.4f m, pochylenie: %.4f"
			% [tank.global_position.y, comp * 100.0, drift, _upright()])
	_check(comp > 0.35 and comp < 0.75, "ugięcie zawieszenia na postoju poza zakresem: %.2f" % comp)
	_check(drift < 0.02, "wóz pełza na postoju: %.3f m" % drift)
	_check(tank.linear_velocity.length() < 0.02, "wóz nie stoi spokojnie")


func _test_acceleration_coast_brake() -> void:
	print("== Przyspieszenie, toczenie się, hamowanie")
	await _spawn(Vector3(0, 1, -700))
	_hold([&"drive_forward"])
	var t := 0.0
	var t50 := -1.0
	var t80 := -1.0
	while t < 45.0:
		await get_tree().physics_frame
		t += 1.0 / TICKS_PER_SECOND
		if t50 < 0.0 and tank.speed_kmh >= 50.0:
			t50 = t
		if t80 < 0.0 and tank.speed_kmh >= 80.0:
			t80 = t
	var top := tank.speed_kmh
	var x_drift := absf(tank.global_position.x)
	print("    0-50 km/h: %.1f s, 0-80 km/h: %.1f s, prędkość po 45 s: %.1f km/h, zjechanie w bok: %.2f m"
			% [t50, t80, top, x_drift])
	_check(t50 > 3.0 and t50 < 12.0, "0-50 km/h w %.1f s" % t50)
	_check(top > 90.0 and top < 97.0, "prędkość maksymalna %.1f km/h" % top)
	_check(x_drift < 1.0, "wóz nie jedzie prosto (%.2f m w bok)" % x_drift)

	_release_all()
	var v0 := tank.speed_kmh
	await _wait(5.0)
	print("    toczenie bez gazu: z %.0f do %.0f km/h w 5 s" % [v0, tank.speed_kmh])
	_check(tank.speed_kmh < v0 - 10.0 and tank.speed_kmh > v0 - 50.0, "dziwne toczenie bez gazu")

	_hold([&"drive_forward"])
	await _wait(10.0)
	_hold([&"brake"])
	var start := tank.global_position
	var v_brake := tank.speed_kmh
	var stop_time := 0.0
	var max_pitch := 0.0
	while tank.speed_kmh > 0.5 and stop_time < 15.0:
		await get_tree().physics_frame
		stop_time += 1.0 / TICKS_PER_SECOND
		max_pitch = maxf(max_pitch, rad_to_deg(asin(clampf(-tank.global_basis.z.y, -1.0, 1.0))))
	var dist := tank.global_position.distance_to(start)
	print("    hamowanie z %.0f km/h: %.1f m, %.1f s, największe pochylenie do przodu: %.1f°"
			% [v_brake, dist, stop_time, max_pitch])
	_check(dist > 20.0 and dist < 80.0, "droga hamowania %.1f m" % dist)
	_check(_upright() > 0.95, "wóz przechylony po hamowaniu")


func _test_reverse() -> void:
	print("== Jazda do tyłu")
	await _spawn(Vector3(0, 1, -300))
	_hold([&"drive_backward"])
	await _wait(12.0)
	print("    prędkość do tyłu: %.1f km/h" % tank.speed_kmh)
	_check(tank.speed_kmh < -35.0 and tank.speed_kmh > -42.0, "prędkość do tyłu %.1f" % tank.speed_kmh)
	_hold([&"drive_forward"])
	await _wait(3.0)
	print("    po 3 s z W: %.1f km/h" % tank.speed_kmh)
	_check(tank.speed_kmh > 0.0, "W nie zatrzymuje jazdy do tyłu")


func _test_pivot(action: StringName, expected_sign: float) -> void:
	print("== Obrót w miejscu (%s)" % action)
	await _spawn(Vector3(0, 1, -300))
	var start := tank.global_position
	var yaw_start := tank.global_rotation.y
	_hold([action])
	await _wait(1.0)
	var unwrapped := 0.0
	var last := tank.global_rotation.y
	for i in 6 * TICKS_PER_SECOND:
		await get_tree().physics_frame
		unwrapped += wrapf(tank.global_rotation.y - last, -PI, PI)
		last = tank.global_rotation.y
	var rate := rad_to_deg(unwrapped) / 6.0
	var drift := Vector2(tank.global_position.x - start.x, tank.global_position.z - start.z).length()
	_release_all()
	await _wait(1.5)
	var after := rad_to_deg(tank.angular_velocity.y)
	print("    prędkość obrotu: %.1f °/s, przesunięcie środka: %.2f m, obrót 1,5 s po puszczeniu: %.2f °/s"
			% [rate, drift, after])
	_check(signf(rate) == expected_sign, "obrót w złą stronę")
	_check(absf(rate) > 15.0 and absf(rate) < 70.0, "prędkość obrotu w miejscu %.1f °/s" % rate)
	_check(drift < 2.5, "obrót w miejscu przesuwa wóz o %.2f m" % drift)
	_check(absf(after) < 1.0, "wóz kręci się dalej po puszczeniu klawisza")
	var _unused := yaw_start


func _test_turn_at_speed(kmh: float) -> void:
	print("== Skręt przy %.0f km/h (W + D)" % kmh)
	await _spawn(Vector3(0, 1, -700))
	for i in 40 * TICKS_PER_SECOND:
		_cruise_tick(kmh)
		await get_tree().physics_frame
		if tank.speed_kmh >= kmh - 1.0:
			break
	var max_roll := 0.0
	var rates := 0.0
	var speeds := 0.0
	var max_slip_angle := 0.0
	var samples := 0
	for i in 8 * TICKS_PER_SECOND:
		_cruise_tick(kmh, [&"turn_right"])
		await get_tree().physics_frame
		if i < 2 * TICKS_PER_SECOND:
			continue
		var right := tank.global_basis.x
		max_roll = maxf(max_roll, absf(rad_to_deg(asin(clampf(right.y, -1.0, 1.0)))))
		rates += tank.angular_velocity.y
		speeds += tank.linear_velocity.length()
		var v := tank.linear_velocity
		if v.length() > 1.0:
			var fwd := tank.global_basis.z
			max_slip_angle = maxf(max_slip_angle, absf(rad_to_deg(Vector2(fwd.x, fwd.z).angle_to(Vector2(v.x, v.z)))))
		samples += 1
	var rate := rates / samples
	var speed := speeds / samples
	var radius := speed / maxf(absf(rate), 0.001)
	print("    prędkość w zakręcie: %.0f km/h, obrót: %.1f °/s, promień: %.0f m, przyspieszenie boczne: %.2f g, przechył: %.1f°, znoszenie: %.1f°"
			% [speed * 3.6, rad_to_deg(rate), radius, speed * absf(rate) / 9.81, max_roll, absf(max_slip_angle)])
	_check(rate < 0.0, "D nie skręca w prawo")
	_check(_upright() > 0.9, "wóz się przewrócił w zakręcie")
	_check(absf(max_slip_angle) < 25.0, "wóz wpada w poślizg (%.0f°)" % max_slip_angle)
	_release_all()


func _test_bumps_and_logs() -> void:
	print("== Progi zwalniające (25 cm) i kłody (40 cm) przy 30 km/h")
	await _spawn(Vector3(25, 1, -5))
	var max_comp := 0.0
	var min_comp := 1.0
	var worst_bumps := 0.0
	var worst_logs := 0.0
	while tank.global_position.z < 105.0:
		_cruise_tick(30.0)
		await get_tree().physics_frame
		for i in tank.get_wheel_count():
			max_comp = maxf(max_comp, tank.get_wheel_compression(i))
			min_comp = minf(min_comp, tank.get_wheel_compression(i))
		if tank.global_position.z < 60.0:
			worst_bumps = maxf(worst_bumps, tank.angular_velocity.length())
		else:
			worst_logs = maxf(worst_logs, tank.angular_velocity.length())
		if tank.global_position.z < -20.0 or _upright() < 0.5:
			break
	print("    ugięcie kół od %.0f%% do %.0f%%, największa prędkość kątowa: progi %.2f rad/s, kłody %.2f rad/s, zjechanie w bok %.2f m"
			% [min_comp * 100.0, max_comp * 100.0, worst_bumps, worst_logs, tank.global_position.x - 25.0])
	_check(_upright() > 0.95, "wóz przechylony po progach")
	_check(tank.global_position.z >= 105.0, "wóz nie przejechał przez progi")
	_check(worst_bumps < 1.0, "zbyt gwałtowne bujanie na progach: %.2f rad/s" % worst_bumps)
	_check(worst_logs < 3.0, "niestabilne zachowanie na kłodach: %.2f rad/s" % worst_logs)
	_check(max_comp > 0.7, "zawieszenie prawie nie pracuje (max %.0f%%)" % (max_comp * 100.0))


func _test_rough_patch() -> void:
	print("== Teren z kamieniami przy 20 km/h")
	await _spawn(Vector3(27, 1, -55))
	var worst := 0.0
	while tank.global_position.z < -5.0:
		_cruise_tick(20.0)
		await get_tree().physics_frame
		worst = maxf(worst, tank.angular_velocity.length())
		if _upright() < 0.5:
			break
	print("    największa prędkość kątowa: %.2f rad/s" % worst)
	_check(_upright() > 0.95 and tank.global_position.z >= -5.0, "problem na kamieniach")


func _test_ramp_and_plateau() -> void:
	print("== Rampa 12°, platforma, zjazd")
	await _spawn(Vector3(-25, 1, 0))
	var max_y := 0.0
	var t := 0.0
	while tank.global_position.z < 75.0 and t < 30.0:
		_cruise_tick(25.0)
		await get_tree().physics_frame
		t += 1.0 / TICKS_PER_SECOND
		max_y = maxf(max_y, tank.global_position.y)
	print("    najwyżej: %.2f m, koniec z=%.1f po %.1f s" % [max_y, tank.global_position.z, t])
	_check(max_y > 3.0 and tank.global_position.z >= 75.0 and _upright() > 0.95, "problem na rampie")


func _test_jump() -> void:
	print("== Skocznia 10° przy pełnym gazie")
	await _spawn(Vector3(-45, 1, -30))
	var airborne_ticks := 0
	var longest_air := 0
	var min_vy := 0.0
	var landing_worst := 0.0
	_hold([&"drive_forward"])
	while tank.global_position.z < 90.0:
		await get_tree().physics_frame
		var any_grounded := false
		for i in tank.get_wheel_count():
			any_grounded = any_grounded or tank.is_wheel_grounded(i)
		if any_grounded:
			if airborne_ticks > 0:
				landing_worst = maxf(landing_worst, tank.angular_velocity.length())
			airborne_ticks = 0
		else:
			airborne_ticks += 1
			longest_air = maxi(longest_air, airborne_ticks)
		min_vy = minf(min_vy, tank.linear_velocity.y)
		if _upright() < 0.3:
			break
	_release_all()
	await _wait(3.0)
	print("    lot: %.2f s, prędkość opadania: %.1f m/s, stoi prosto: %.3f"
			% [float(longest_air) / TICKS_PER_SECOND, -min_vy, _upright()])
	_check(_upright() > 0.95, "wóz przewrócił się po skoku")


func _test_steep_climb() -> void:
	print("== Podjazd 22°")
	await _spawn(Vector3(-65, 1, 5))
	var t := 0.0
	_hold([&"drive_forward"])
	while tank.global_position.y < 5.0 and t < 20.0:
		await get_tree().physics_frame
		t += 1.0 / TICKS_PER_SECOND
	print("    wysokość %.2f m po %.1f s" % [tank.global_position.y, t])
	_check(tank.global_position.y >= 5.0, "wóz nie wjechał na 22°")
	_release_all()


func _test_side_slope() -> void:
	print("== Postój i jazda w poprzek zbocza 15°")
	var surface_y := (54.0 - 48.0) * tan(deg_to_rad(15.0))
	await _spawn(Vector3(54, surface_y + 1.2, 25), 0.0, 3.0)
	var start := tank.global_position
	await _wait(5.0)
	var slide := tank.global_position.distance_to(start)
	_hold([&"drive_forward"])
	var x0 := tank.global_position.x
	await _wait(4.0)
	_release_all()
	var side := tank.global_position.x - x0
	print("    zsuwanie na postoju przez 5 s: %.3f m, zjechanie w dół przy jeździe 4 s: %.2f m, przechył: %.1f°"
			% [slide, side, rad_to_deg(asin(clampf(tank.global_basis.x.y, -1.0, 1.0)))])
	_check(slide < 0.1, "wóz zsuwa się ze zbocza na postoju (%.2f m)" % slide)
	_check(absf(side) < 1.5, "wóz mocno zjeżdża w dół zbocza (%.2f m)" % side)
