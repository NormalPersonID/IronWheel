class_name SpentCasing
extends RigidBody3D
## Wyrzucona łuska: wylatuje z komory na wieży, odbija się od wozu i ziemi, po chwili znika.
## Przez pierwszy moment nie zderza się z własnym wozem, bo startuje wewnątrz jego bryły zderzeń.

## Po ilu sekundach łuska znika.
## Warstwa fizyki drobnych przedmiotów (łuski). Kamera za wozem ich nie omija.
const DEBRIS_LAYER := 3
const LIFETIME := 15.0
## Ile łusek może leżeć naraz (najstarsze znikają).
const MAX_CASINGS := 25
## Jak długo łuska ignoruje własny wóz po wyrzuceniu (s).
const IGNORE_TANK_TIME := 0.3

## Leżące łuski (bez typu, bo mogą tu być już usunięte łuski, które znikły same po czasie).
static var _alive: Array = []

var _last_clink := -1.0


## Tworzy łuskę z modelem `mesh_source` (łuska z Blendera) i wyrzuca ją z daną prędkością.
static func eject(world: Node, mesh_source: MeshInstance3D, tank: PhysicsBody3D, at: Transform3D,
		velocity: Vector3, spin: Vector3) -> SpentCasing:
	var casing := SpentCasing.new()
	# Warstwa drobnych przedmiotów: łuska odbija się od ziemi i wozów, ale kamera jej nie omija.
	casing.collision_layer = 1 << (DEBRIS_LAYER - 1)
	casing.mass = 4.0
	var material := PhysicsMaterial.new()
	material.bounce = 0.35
	material.friction = 0.6
	casing.physics_material_override = material
	# Brzęk przy uderzeniu o ziemię albo wóz (głośność z prędkości, nie częściej niż co 0,12 s).
	casing.contact_monitor = true
	casing.max_contacts_reported = 2
	casing.body_entered.connect(casing._on_hit)
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	var box := mesh_source.mesh.get_aabb() if mesh_source and mesh_source.mesh else AABB(Vector3(-0.04, 0, -0.04), Vector3(0.08, 0.7, 0.08))
	cylinder.radius = maxf(box.size.x, box.size.z) * 0.5
	cylinder.height = box.size.y
	shape.shape = cylinder
	casing.add_child(shape)
	if mesh_source:
		var mesh := mesh_source.duplicate() as MeshInstance3D
		mesh.visible = true
		mesh.layers = 1
		# Oś łuski w modelu to lokalne +Y; środek bryły jest w połowie długości.
		mesh.transform = Transform3D(Basis(), -box.get_center())
		mesh.material_overlay = preload("res://materials/heat_casing.tres")
		casing.add_child(mesh)
	world.add_child(casing)
	casing.global_transform = at
	casing.linear_velocity = velocity
	casing.angular_velocity = spin
	if tank:
		casing.add_collision_exception_with(tank)
		casing.get_tree().create_timer(IGNORE_TANK_TIME).timeout.connect(func() -> void:
			if is_instance_valid(casing) and is_instance_valid(tank):
				casing.remove_collision_exception_with(tank))
	casing.get_tree().create_timer(LIFETIME).timeout.connect(func() -> void:
		if is_instance_valid(casing):
			casing.queue_free())
	_alive = _alive.filter(is_instance_valid)
	_alive.append(casing)
	while _alive.size() > MAX_CASINGS:
		var oldest: Object = _alive.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()
	return casing


func _on_hit(_body: Node) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var speed := linear_velocity.length()
	if speed < 0.6 or now - _last_clink < 0.12:
		return
	_last_clink = now
	SoundLibrary.play_at(get_parent(), "luska", global_position, linear_to_db(clampf(speed / 6.0, 0.1, 1.0)) - 4.0,
			randf_range(0.9, 1.15))
