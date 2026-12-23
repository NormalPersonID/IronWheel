extends SceneTree
## Zrzuty ekranu efektów strzału (dla agentów: pozwala zobaczyć efekty bez karty graficznej).
## Wymaga ekranu (np. Xvfb) i Vulkana (np. lavapipe), patrz AGENTS.md.
##
## Uruchomienie: godot --path . --fixed-fps 60 --resolution 960x540 --script tools/capture/effects_capture.gd -- <plik.png> [widok]
## Widoki: muzzle (bok wozu przy strzale), impact (cel na 200 m), ground (trafienie w ziemię 120 m przed wozem),
## sight (celownik działonowego, zoom 4x, strzał w cel na 200 m), thermal (to samo w termowizji).

const FRAMES := [2, 5, 12, 30, 90, 240]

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
		_:
			camera.fov = 50
			var muzzle: Vector3 = gun.get_muzzle_position()
			camera.global_position = muzzle + Vector3(-17, 1.0, 3)
			camera.look_at(muzzle + Vector3(0, 0, 7))
	camera.current = true
	if view == "sight" or view == "thermal":
		var sight = main.get_node("HUD/GunnerSight")
		main.get_node("HUD").visible = true
		sight._zoom_index = 2
		sight._set_active(true)
		if view == "thermal":
			sight._thermal = true
			sight._thermal_target = true
			sight._apply_thermal()
	for i in 30:
		await process_frame
	gun.fire()
	var frame := 0
	var shots: Array[Image] = []
	while shots.size() < FRAMES.size():
		await RenderingServer.frame_post_draw
		frame += 1
		if frame in FRAMES:
			shots.append(root.get_texture().get_image())
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	var sheet := Image.create(w * 3, h * 2, false, shots[0].get_format())
	for i in shots.size():
		sheet.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i((i % 3) * w, (i / 3) * h))
	sheet.save_png(out)
	print("ZAPISANO ", out)
	quit()
