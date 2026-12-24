extends SceneTree
## Zrzuty ekranu efektów strzału (dla agentów: pozwala zobaczyć efekty bez karty graficznej).
## Wymaga ekranu (np. Xvfb) i Vulkana (np. lavapipe), patrz AGENTS.md.
##
## Uruchomienie: godot --path . --fixed-fps 60 --resolution 960x540 --script tools/capture/effects_capture.gd -- <plik.png> [widok]
## Widoki: muzzle (bok wozu przy strzale), impact (cel na 200 m), ground (trafienie w ziemię 120 m przed wozem),
## sight (celownik działonowego, zoom 4x, strzał w cel na 200 m), thermal (to samo w termowizji),
## chase (zza wozu, jak kamera w grze), drive (strzał do przodu, potem wóz wjeżdża w dym),
## wind (z daleka przez 15 s: dym płynie z wiatrem i unosi się), flash (bok wozu, klatki 1-9: sam ogień),
## orbit (1 s po strzale czas staje, a kamera obiega dym: wygląd nie może zależeć od strony),
## source (bez strzału: trzy węzły SmokeSource, jasny dym, kurz i czarny dym, przez 5 s),
## grenades (salwa granatów dymnych w trybie PRZÓD, widok z tyłu i z boku wozu, przez 8 s),
## grenades_front (salwa, widok z przodu jak od wroga, 70 m przed wozem, przez 20 s: czy zasłona zakrywa wóz),
## grenades_thermal (celownik w termowizji na cel 200 m, salwa granatów: zasłona ma zasłonić cel).

const FRAMES := [2, 5, 12, 30, 90, 240]
const DRIVE_FRAMES := [10, 50, 90, 130, 180, 240]
const WIND_FRAMES := [5, 60, 180, 360, 600, 900]
const FLASH_FRAMES := [1, 2, 3, 4, 6, 9]
const SOURCE_FRAMES := [20, 60, 120, 180, 240, 300]
const GRENADE_FRAMES := [20, 70, 110, 160, 280, 480]
const GRENADE_FRONT_FRAMES := [30, 150, 300, 600, 900, 1200]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "res://capture.png"
	var view: String = args[1] if args.size() > 1 else "muzzle"
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.get_node("HUD").visible = false
	var tank: Node3D = main.get_node("Tank")
	var gun = tank.get_node("MainGun")
	var camera := Camera3D.new()
	main.add_child(camera)
	for i in 120:
		await process_frame
	var target: Node3D = main.get_node("TestTrack/Targets/Target200m")
	var aim_point := target.global_position + Vector3.UP * 1.3
	if view == "ground":
		aim_point = Vector3(8, 0, 120)
	elif view == "drive":
		aim_point = tank.global_position + tank.global_basis.z * 300.0 + Vector3.UP * 2.0
	tank.get_node("Turret").aim_at(aim_point)
	for i in 90:
		await process_frame
	match view:
		"impact":
			camera.fov = 30
			camera.global_position = target.global_position + Vector3(-25, 6, -30)
			camera.look_at(target.global_position + Vector3.UP * 1.5)
		"ground":
			camera.fov = 35
			camera.global_position = aim_point + Vector3(-30, 7, -22)
			camera.look_at(aim_point + Vector3.UP * 3.0)
		"chase":
			camera.fov = 60
			camera.global_position = tank.global_position - tank.global_basis.z * 13.0 + Vector3.UP * 5.5
			camera.look_at(tank.global_position + tank.global_basis.z * 12.0 + Vector3.UP * 1.5)
		"wind":
			camera.fov = 60
			camera.global_position = tank.global_position - tank.global_basis.z * 30.0 + Vector3.UP * 9.0
			camera.look_at(tank.global_position + tank.global_basis.z * 10.0 + Vector3.UP * 4.0)
		"drive":
			camera.fov = 55
			var muzzle: Vector3 = gun.get_muzzle_position()
			camera.global_position = muzzle + tank.global_basis.x * -24.0 + tank.global_basis.z * 6.0 + Vector3.UP * 2.0
			camera.look_at(muzzle + tank.global_basis.z * 6.0)
		_:
			camera.fov = 50
			var muzzle: Vector3 = gun.get_muzzle_position()
			camera.global_position = muzzle + Vector3(-17, 1.0, 3)
			camera.look_at(muzzle + Vector3(0, 0, 7))
	camera.current = true
	if view == "grenades":
		camera.fov = 65
		camera.global_position = tank.global_position - tank.global_basis.z * 22.0 + tank.global_basis.x * 14.0 \
				+ Vector3.UP * 9.0
		camera.look_at(tank.global_position + tank.global_basis.z * 22.0 + Vector3.UP * 4.0)
	if view == "grenades_front":
		camera.fov = 50
		camera.global_position = tank.global_position + tank.global_basis.z * 70.0 + tank.global_basis.x * 12.0 \
				+ Vector3.UP * 3.0
		camera.look_at(tank.global_position + Vector3.UP * 3.0)
	if view == "sight" or view == "thermal" or view == "grenades_thermal":
		var sight = main.get_node("HUD/GunnerSight")
		main.get_node("HUD").visible = true
		sight._zoom_index = 2
		sight._set_active(true)
		if view == "thermal" or view == "grenades_thermal":
			sight._thermal = true
			sight._thermal_target = true
			sight._apply_thermal()
	for i in 30:
		await process_frame
	if view == "source":
		await _sources(main, tank, camera, out)
		return
	if view.begins_with("grenades"):
		tank.get_node("SmokeLauncher").fire()
	else:
		gun.fire()
	if view == "orbit":
		await _orbit(gun.get_muzzle_position() + tank.global_basis.z * 6.0 + Vector3.UP * 1.0, camera, out)
		return
	var frames: Array = FRAMES
	match view:
		"drive":
			frames = DRIVE_FRAMES
		"wind":
			frames = WIND_FRAMES
		"flash":
			frames = FLASH_FRAMES
		"grenades", "grenades_thermal":
			frames = GRENADE_FRAMES
		"grenades_front":
			frames = GRENADE_FRONT_FRAMES
	var frame := 0
	var shots: Array[Image] = []
	while shots.size() < frames.size():
		await RenderingServer.frame_post_draw
		frame += 1
		if view == "drive" and frame == 20:
			Input.action_press(&"drive_forward")
		if frame in frames:
			shots.append(root.get_texture().get_image())
	_save_sheet(shots, out)
	quit()


## Czas staje 1 s po strzale, a kamera robi 6 zdjęć dookoła dymu z odległości 16 m.
func _orbit(center: Vector3, camera: Camera3D, out: String) -> void:
	for i in 60:
		await process_frame
	Engine.time_scale = 0.0
	var shots: Array[Image] = []
	for k in 6:
		var angle := TAU * k / 6.0
		camera.global_position = center + Vector3(sin(angle), 0.0, cos(angle)) * 16.0 + Vector3.UP * 3.0
		camera.look_at(center + Vector3.UP * 1.5)
		for i in 3:
			await RenderingServer.frame_post_draw
		shots.append(root.get_texture().get_image())
	_save_sheet(shots, out)
	quit()


func _save_sheet(shots: Array[Image], out: String) -> void:
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	var sheet := Image.create(w * 3, h * 2, false, shots[0].get_format())
	for i in shots.size():
		sheet.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i((i % 3) * w, (i / 3) * h))
	sheet.save_png(out)
	print("ZAPISANO ", out)


## Trzy źródła dymu obok siebie przed wozem (jasny dym, kurz, czarny dym), bez strzału.
func _sources(main: Node, tank: Node3D, camera: Camera3D, out: String) -> void:
	var center := tank.global_position + tank.global_basis.z * 20.0
	var kinds := [SmokeSource.Kind.SMOKE, SmokeSource.Kind.DUST, SmokeSource.Kind.BLACK]
	for i in kinds.size():
		var source := SmokeSource.new()
		source.kind = kinds[i]
		source.amount = 4.0
		source.heat = 0.0 if kinds[i] == SmokeSource.Kind.DUST else 3.0
		main.add_child(source)
		source.global_position = center + tank.global_basis.x * (float(i) - 1.0) * 4.0 + Vector3.UP * 0.3
	camera.fov = 55
	camera.global_position = center - tank.global_basis.z * 16.0 + Vector3.UP * 3.0
	camera.look_at(center + Vector3.UP * 3.0)
	camera.current = true
	var frame := 0
	var shots: Array[Image] = []
	while shots.size() < SOURCE_FRAMES.size():
		await RenderingServer.frame_post_draw
		frame += 1
		if frame in SOURCE_FRAMES:
			shots.append(root.get_texture().get_image())
	_save_sheet(shots, out)
	quit()
