class_name Tank
extends RigidBody3D
## Kołowy wóz bojowy 8x8 ze skrętem burtowym, jak w AMX-10RC.
##
## Żadne koło nie skręca. Wóz obraca się dzięki różnicy prędkości kół lewej
## i prawej burty, a w miejscu: lewa burta jedzie do przodu, prawa do tyłu.
## Każde koło ma własną sprężynę i amortyzator (walec koła przesuwany w dół).
##
## Przód wozu to oś +Z sceny (w Blenderze -Y). Lewa burta to +X.
## Koła są szukane w modelu po nazwach "Kolo L 1" ... "Kolo R 4".

const LEFT := 0
const RIGHT := 1

## Na ile mniejszych kroków dzielimy jeden krok fizyki przy liczeniu obrotów kół.
## Koła są lekkie w porównaniu z wozem, więc bez tego obliczenia by się rozjeżdżały.
const WHEEL_SUBSTEPS := 12
## Zastępcza masa kół i układu napędowego jednej burty (kg).
const DRIVETRAIN_MASS_PER_SIDE := 1600.0
## Jak mocno silnik reaguje na różnicę między zadaną a obecną prędkością kół (N na 1 m/s).
const GOVERNOR_GAIN := 240000.0
## Poślizg (jako ułamek prędkości), przy którym opona daje pełną siłę.
const PEAK_SLIP_RATIO := 0.08
## Ile razy twardszy od sprężyny jest odbój, gdy koło dojdzie do końca skoku.
const BUMP_STOP_FACTOR := 10.0
## Poniżej tej prędkości (m/s) klawisz przeciwny do kierunku jazdy przestaje hamować i zmienia kierunek.
const DIRECTION_CHANGE_SPEED := 1.0
## Poniżej tej prędkości (m/s), bez gazu i skrętu, włącza się hamulec postojowy.
const PARKING_SPEED := 0.5
## Jak szybko ugięcie opony buduje siłę na postoju (s). Dzięki temu wóz nie pełza po zboczu.
const STATIC_GRIP_TIME := 0.1
## Ile różnicy prędkości burt (m/s) potrzeba na 1 rad/s obrotu. Koła ślizgają się w skręcie,
## więc to około 4 razy więcej niż wynika z samego rozstawu kół.
const SKID_STEER_FACTOR := 5.75
## Jak mocno skręt koryguje różnicę między zadanym a prawdziwym obrotem.
const YAW_RATE_GAIN := 4.0
## Największa różnica prędkości między burtą a średnią (m/s).
const MAX_HALF_SPEED_DIFFERENCE := 5.0
## Zapas ponad górnym ogranicznikiem koła, żeby wykryć dobicie zawieszenia (m).
const CAST_EXTRA_HEIGHT := 0.3
## Gęstość powietrza (kg/m³).
const AIR_DENSITY := 1.225

@export_group("Silnik i napęd")
## Moc silnika w kW (550 kW to około 750 KM).
@export var engine_power_kw := 550.0
## Prędkość maksymalna do przodu (km/h).
@export var max_speed_forward_kmh := 95.0
## Prędkość maksymalna do tyłu (km/h).
@export var max_speed_reverse_kmh := 40.0
## Największa siła napędu jednej burty przy ruszaniu (N).
@export var max_drive_force_per_side := 110000.0
## Największa siła, jaką napęd może dać jednej burcie przy skręcie i obrocie w miejscu (N).
@export var max_steer_force_per_side := 150000.0
## Hamowanie silnikiem po puszczeniu gazu, na jedną burtę (N).
@export var engine_braking_force_per_side := 15000.0
## Siła hamulców jednej burty (N).
@export var brake_force_per_side := 110000.0

@export_group("Skręt burtowy")
## Prędkość obrotu w miejscu i przy małej prędkości (stopnie na sekundę).
@export var pivot_turn_rate_deg := 30.0
## Jak ostro wóz skręca w szybkiej jeździe: przyspieszenie boczne w g (0,5 = ostro, 0,3 = łagodnie).
@export var max_turn_lateral_g := 0.5

@export_group("Zawieszenie")
## Promień koła (m). W modelu koło ma 1,25 m średnicy.
@export var wheel_radius := 0.625
## Szerokość walca, którym sprawdzamy, czego dotyka koło (m). Trochę węższa niż opona.
@export var wheel_contact_width := 0.36
## Ile koło może się podnieść ponad pozycję z modelu (m).
@export var bump_travel := 0.15
## Ile koło może opaść poniżej pozycji z modelu (m).
@export var droop_travel := 0.2
## Sztywność sprężyny jednego koła (N/m). Większa = twardsze zawieszenie, wóz stoi wyżej.
@export var spring_stiffness := 200000.0
## Tłumienie amortyzatora przy ściskaniu (N·s/m).
@export var damping_bump := 22000.0
## Tłumienie amortyzatora przy odbiciu (N·s/m). Większe = mniej bujania.
@export var damping_rebound := 32000.0

@export_group("Opony")
## Przyczepność opon (0,9 = sucha nawierzchnia, 0,5 = błoto).
@export var tire_grip := 0.9
## Poślizg (m/s), przy którym opona trzyma z pełną siłą przy małej prędkości.
@export var slip_for_full_grip := 0.15
## Opór toczenia jako ułamek nacisku koła.
@export var rolling_resistance := 0.02

@export_group("Model")
## Opór powietrza: współczynnik oporu razy powierzchnia czołowa (m²).
@export var drag_area := 6.0
## Nazwa obiektu kadłuba w modelu. Z jego kształtu powstaje bryła zderzeń wozu.
@export var hull_part_name := "Hull"
## Obiekty z modelu, które mają być niewidoczne (amunicja leżąca obok wozu).
@export var hidden_model_parts := PackedStringArray(["Caly APFSDS", "Luska", "pocisk APFSDS"])

## Prędkość wzdłuż kadłuba w km/h (ujemna = jazda do tyłu).
var speed_kmh: float:
	get:
		return linear_velocity.dot(global_basis.z) * 3.6

## Gaz i skręt z klawiszy (-1..1), np. dla dźwięku silnika.
var throttle_input := 0.0
var steer_input := 0.0
var _wheels: Array[Wheel] = []
## Prędkość obwodowa kół lewej i prawej burty (m/s).
var _side_speed: Array[float] = [0.0, 0.0]
var _wheel_cast := PhysicsShapeQueryParameters3D.new()

@onready var _model: Node3D = $Model


class Wheel:
	var node: Node3D
	var side: int
	## Położenie koła w modelu (względem rodzica w modelu).
	var rest_transform: Transform3D
	## Środek koła z modelu we współrzędnych wozu.
	var rest_center: Vector3
	## Kierunek "w górę" i oś koła we współrzędnych rodzica w modelu.
	var up_in_parent: Vector3
	var axle_in_parent: Vector3
	var spin := 0.0
	var grounded := false
	## Odległość środka koła od górnego ogranicznika (0 = koło maksymalnie podniesione).
	var center_offset := 0.0
	var visual_offset := 0.0
	## Nacisk koła na ziemię (N).
	var tire_load := 0.0
	var contact_point := Vector3.ZERO
	var dir_long := Vector3.ZERO
	var dir_lat := Vector3.ZERO
	var v_long := 0.0
	var v_lat := 0.0
	var force_long_sum := 0.0
	var force_lat_sum := 0.0
	## Sprężyste ugięcie opony na postoju (m), daje tarcie statyczne.
	var static_deflection := Vector2.ZERO


func _ready() -> void:
	for part_name in hidden_model_parts:
		var part := _model.find_child(part_name, true, false) as Node3D
		if part:
			part.visible = false
	_find_wheels()
	_build_hull_collision()
	var wheel_shape := CylinderShape3D.new()
	wheel_shape.radius = wheel_radius
	wheel_shape.height = wheel_contact_width
	_wheel_cast.shape = wheel_shape
	_wheel_cast.collision_mask = collision_mask
	_wheel_cast.exclude = [get_rid()]


func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("reset_vehicle"):
		_reset_upright()
		return
	var throttle := Input.get_axis("drive_backward", "drive_forward")
	var steer := Input.get_axis("turn_left", "turn_right")
	var handbrake := Input.is_action_pressed("brake")
	throttle_input = throttle
	steer_input = steer
	_update_suspension()
	_update_drive(delta, throttle, steer, handbrake)
	_apply_air_drag()
	_update_wheel_visuals(delta)


## Ugięcie zawieszenia koła: 0 = w pełni opuszczone, 1 = w pełni ściśnięte.
func get_wheel_compression(index: int) -> float:
	var travel := bump_travel + droop_travel
	return clampf((travel - _wheels[index].center_offset) / travel, 0.0, 1.0)


## Środek koła w świecie (np. skąd dochodzi dźwięk zawieszenia).
func get_wheel_position(index: int) -> Vector3:
	return _wheels[index].node.global_position


func get_wheel_count() -> int:
	return _wheels.size()


func is_wheel_grounded(index: int) -> bool:
	return _wheels[index].grounded


func _find_wheels() -> void:
	var name_pattern := RegEx.create_from_string("^Kolo\\s*([LRlr])\\s*(\\d+)")
	for node in _model.find_children("*", "Node3D", true, false):
		var found := name_pattern.search(node.name)
		if found == null:
			continue
		var wheel := Wheel.new()
		wheel.node = node
		wheel.side = LEFT if found.get_string(1).to_upper() == "L" else RIGHT
		wheel.rest_transform = node.transform
		wheel.rest_center = to_local(node.global_position)
		var parent_basis_inv := (node.get_parent() as Node3D).global_basis.inverse()
		wheel.up_in_parent = (parent_basis_inv * global_basis.y).normalized()
		wheel.axle_in_parent = (parent_basis_inv * global_basis.x).normalized()
		wheel.center_offset = bump_travel
		wheel.visual_offset = bump_travel
		_wheels.append(wheel)
	if _wheels.is_empty():
		push_error("Nie znaleziono kół w modelu. Koła muszą się nazywać np. \"Kolo L 1\" i \"Kolo R 1\".")


## Kadłub dostaje bryłę zderzeń o kształcie z modelu (ze skośnym przodem), zamiast prostego pudełka.
func _build_hull_collision() -> void:
	var hull := _model.find_child(hull_part_name, true, false) as MeshInstance3D
	if hull == null or hull.mesh == null:
		return
	var collision := $HullCollision as CollisionShape3D
	collision.shape = hull.mesh.create_convex_shape(true, false)
	collision.transform = global_transform.affine_inverse() * hull.global_transform


## Każde koło to walec przesuwany w dół: sprężyna + amortyzator, nacisk na ziemię.
## Walec (a nie cienki promień) sprawia, że koło wjeżdża na przeszkodę, gdy jej dotknie przodem.
func _update_suspension() -> void:
	var space := get_world_3d().direct_space_state
	var xf := global_transform
	var up := xf.basis.y.normalized()
	var forward := xf.basis.z.normalized()
	var com := xf * center_of_mass
	var travel := bump_travel + droop_travel
	var cast_length := CAST_EXTRA_HEIGHT + travel
	# Walec w Godocie stoi pionowo, obracamy go tak, by jego oś była osią koła.
	var wheel_basis := xf.basis * Basis(Vector3.BACK, PI * 0.5)
	for wheel in _wheels:
		var top := xf * (wheel.rest_center + Vector3.UP * bump_travel)
		var start := top + up * CAST_EXTRA_HEIGHT
		_wheel_cast.transform = Transform3D(wheel_basis, start)
		_wheel_cast.motion = -up * cast_length
		var fractions := space.cast_motion(_wheel_cast)
		var info := {}
		if fractions[1] < 1.0:
			_wheel_cast.transform.origin = start - up * (cast_length * fractions[1])
			_wheel_cast.motion = Vector3.ZERO
			info = space.get_rest_info(_wheel_cast)
		if info.is_empty():
			wheel.grounded = false
			wheel.tire_load = 0.0
			wheel.center_offset = travel
			continue

		var contact: Vector3 = info.point
		var normal: Vector3 = info.normal
		# Odległość środka koła od górnego ogranicznika (ujemna = dobicie).
		var offset := cast_length * fractions[0] - CAST_EXTRA_HEIGHT
		var compression := travel - offset
		var center := top - up * offset
		var compression_speed := -(linear_velocity + angular_velocity.cross(center - com)).dot(up)
		var point_velocity := linear_velocity + angular_velocity.cross(contact - com)

		var force := spring_stiffness * compression
		if compression > travel:
			force += spring_stiffness * BUMP_STOP_FACTOR * (compression - travel)
		force += compression_speed * (damping_bump if compression_speed > 0.0 else damping_rebound)
		force = maxf(force, 0.0)

		wheel.grounded = true
		wheel.tire_load = force
		wheel.center_offset = clampf(offset, 0.0, travel)
		wheel.contact_point = contact
		wheel.dir_long = (forward - normal * forward.dot(normal)).normalized()
		wheel.dir_lat = normal.cross(wheel.dir_long)
		wheel.v_long = point_velocity.dot(wheel.dir_long)
		wheel.v_lat = point_velocity.dot(wheel.dir_lat)
		apply_force(up * force, contact - global_position)


## Silnik, hamulce i siły opon. Każda burta ma jedną prędkość kół (napęd 8x8, skręt burtowy).
func _update_drive(delta: float, throttle: float, steer: float, handbrake: bool) -> void:
	var forward_speed := linear_velocity.dot(global_basis.z)
	var max_forward := max_speed_forward_kmh / 3.6
	var max_reverse := max_speed_reverse_kmh / 3.6

	var braking := handbrake
	var mean_target := 0.0
	var mean_force_cap := engine_braking_force_per_side
	if throttle > 0.0:
		if forward_speed < -DIRECTION_CHANGE_SPEED:
			braking = true
		else:
			mean_target = throttle * max_forward
			mean_force_cap = max_drive_force_per_side
	elif throttle < 0.0:
		if forward_speed > DIRECTION_CHANGE_SPEED:
			braking = true
		else:
			mean_target = throttle * max_reverse
			mean_force_cap = max_drive_force_per_side
	elif is_zero_approx(steer) and absf(forward_speed) < PARKING_SPEED:
		braking = true
	# Na postoju z hamulcem opony trzymają "na sztywno" (tarcie statyczne).
	var static_hold := braking and absf(forward_speed) < PARKING_SPEED

	# Zadana prędkość obrotu: w miejscu stała, w szybkiej jeździe ograniczona przyspieszeniem bocznym.
	# Bez A/D zadany obrót to zero, więc wóz sam trzyma kierunek po najechaniu na przeszkodę.
	var max_yaw_rate := minf(deg_to_rad(pivot_turn_rate_deg),
			max_turn_lateral_g * 9.81 / maxf(absf(forward_speed), 0.1))
	var yaw_target := -steer * max_yaw_rate
	var yaw_rate := angular_velocity.dot(global_basis.y)
	# Połowa różnicy prędkości burt: dodatnia = lewa szybsza = skręt w prawo (obrót ujemny).
	var half_diff_target := clampf(-SKID_STEER_FACTOR * yaw_target - YAW_RATE_GAIN * (yaw_target - yaw_rate),
			-MAX_HALF_SPEED_DIFFERENCE, MAX_HALF_SPEED_DIFFERENCE)
	var engine_power := engine_power_kw * 1000.0
	var brake_force := brake_force_per_side if braking else 0.0

	var rolling_force: Array[float] = [0.0, 0.0]
	for wheel in _wheels:
		rolling_force[wheel.side] += rolling_resistance * wheel.tire_load
		wheel.force_long_sum = 0.0
		wheel.force_lat_sum = 0.0
		if not static_hold or not wheel.grounded:
			wheel.static_deflection = Vector2.ZERO

	var dt := delta / WHEEL_SUBSTEPS
	var drive: Array[float] = [0.0, 0.0]
	var tire: Array[float] = [0.0, 0.0]
	for step in WHEEL_SUBSTEPS:
		drive[LEFT] = 0.0
		drive[RIGHT] = 0.0
		if not braking:
			var speed_sum := _side_speed[LEFT] + _side_speed[RIGHT]
			var speed_dif := _side_speed[LEFT] - _side_speed[RIGHT]
			var f_mean := clampf(GOVERNOR_GAIN * (mean_target - 0.5 * speed_sum), -mean_force_cap, mean_force_cap)
			var f_diff := clampf(GOVERNOR_GAIN * (half_diff_target - 0.5 * speed_dif),
					-max_steer_force_per_side, max_steer_force_per_side)
			# Moc silnika jest wspólna: hamowana burta w skręcie oddaje moc burcie zewnętrznej.
			var steer_power := f_diff * speed_dif
			if f_mean * speed_sum + steer_power > engine_power:
				if steer_power >= engine_power:
					f_mean = 0.0
					f_diff *= engine_power / steer_power
				else:
					f_mean = (engine_power - steer_power) / speed_sum
			drive[LEFT] = clampf(f_mean + f_diff, -max_steer_force_per_side, max_steer_force_per_side)
			drive[RIGHT] = clampf(f_mean - f_diff, -max_steer_force_per_side, max_steer_force_per_side)

		tire[LEFT] = 0.0
		tire[RIGHT] = 0.0
		for wheel in _wheels:
			if not wheel.grounded:
				continue
			var wheel_speed := _side_speed[wheel.side]
			var max_force := tire_grip * wheel.tire_load
			var slip_ref := slip_for_full_grip + PEAK_SLIP_RATIO * maxf(absf(wheel.v_long), absf(wheel_speed))
			var slip_velocity := Vector2(wheel.v_long - wheel_speed, wheel.v_lat)
			var slip := slip_velocity / slip_ref
			var slip_amount := slip.length()
			var force := Vector2.ZERO
			if slip_amount > 1e-6:
				force = -slip / slip_amount * (max_force * minf(slip_amount, 1.0))
			if static_hold:
				var static_stiffness := max_force / slip_ref / STATIC_GRIP_TIME
				wheel.static_deflection += slip_velocity * dt
				if static_stiffness * wheel.static_deflection.length() > max_force:
					wheel.static_deflection = wheel.static_deflection.normalized() * (max_force / static_stiffness)
				force = (force - wheel.static_deflection * static_stiffness).limit_length(max_force)
			wheel.force_long_sum += force.x
			wheel.force_lat_sum += force.y
			tire[wheel.side] += force.x

		for side in 2:
			var speed := _side_speed[side] + (drive[side] - tire[side]) / DRIVETRAIN_MASS_PER_SIDE * dt
			var resist := (brake_force + rolling_force[side]) / DRIVETRAIN_MASS_PER_SIDE * dt
			if absf(speed) <= resist:
				speed = 0.0
			else:
				speed -= signf(speed) * resist
			_side_speed[side] = speed

	for wheel in _wheels:
		if wheel.grounded:
			var force := (wheel.dir_long * wheel.force_long_sum + wheel.dir_lat * wheel.force_lat_sum) / WHEEL_SUBSTEPS
			apply_force(force, wheel.contact_point - global_position)


func _apply_air_drag() -> void:
	var speed := linear_velocity.length()
	apply_central_force(-0.5 * AIR_DENSITY * drag_area * speed * linear_velocity)


func _update_wheel_visuals(delta: float) -> void:
	for wheel in _wheels:
		if wheel.grounded:
			wheel.visual_offset = wheel.center_offset
		else:
			# W powietrzu koło opada płynnie zamiast skakać.
			wheel.visual_offset = move_toward(wheel.visual_offset, wheel.center_offset, 2.0 * delta)
		wheel.spin = fmod(wheel.spin + _side_speed[wheel.side] / wheel_radius * delta, TAU)
		var xf := wheel.rest_transform
		xf.origin += wheel.up_in_parent * (bump_travel - wheel.visual_offset)
		xf.basis = Basis(wheel.axle_in_parent, wheel.spin) * wheel.rest_transform.basis
		wheel.node.transform = xf


## Klawisz R: stawia wóz na kołach 1,5 m wyżej, z zachowaniem kierunku.
func _reset_upright() -> void:
	var forward := global_basis.z
	var yaw := atan2(forward.x, forward.z)
	global_transform = Transform3D(Basis(Vector3.UP, yaw), global_position + Vector3.UP * 1.5)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_side_speed[LEFT] = 0.0
	_side_speed[RIGHT] = 0.0
	reset_physics_interpolation()
