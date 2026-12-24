class_name VehicleAudio
extends Node3D
## Dźwięki wozu: silnik, opony, zawieszenie, uderzenia, napędy wieży i działa.
##
## - Silnik: dwie pętle, „jałowy” i „praca”. Wysokość dźwięku rośnie z prędkością (jak obroty),
##   a przy gazie słychać głównie „pracę”. Przy zmianie biegu obroty na chwilę spadają.
## - Opony: szum toczenia, głośniejszy i wyższy przy większej prędkości.
## - Zawieszenie: stuknięcie, gdy koło szybko się ugina (próg, kamień), głośniej przy mocniejszym.
## - Uderzenie: gdy wóz nagle traci prędkość (spadnięcie z wysokości, zderzenie), głośność z siły uderzenia.
## - Wieża i działo: pętle napędów, słychać je, gdy się obracają.
## Dźwięk dochodzi z wozu, więc z daleka jest cichszy, a przy kamerze blisko głośniejszy.
## Pliki dźwięków i ich nazwy: sounds/README.md.

@export var tank: Tank
@export var turret: Turret

@export_group("Silnik")
## Wysokość dźwięku silnika na postoju i przy prędkości maksymalnej (1 = jak w pliku).
@export var engine_pitch_idle := 1.0
@export var engine_pitch_max := 1.5
## O ile wyżej gra nagranie pracy silnika (gdy praca to to samo nagranie co jałowy, brzmi jak wyższe obroty).
@export var load_pitch_boost := 1.04
## Jak szybko obroty silnika nadążają (1/s). Mniej = płynniej, więcej = szybsza reakcja na gaz.
@export var engine_response := 5.0
## Głośność wycia skrzyni biegów na wstecznym (przy pełnej prędkości do tyłu).
@export var reverse_whine_volume_db := -6.0
## Przy jakich prędkościach (km/h) zmienia się bieg (obroty na chwilę spadają).
@export var gear_shifts_kmh: Array[float] = [18.0, 35.0, 55.0, 75.0]
@export var engine_volume_db := -2.0

@export_group("Zawieszenie i uderzenia")
## Od jakiej prędkości ugięcia koła (m/s) słychać stuknięcie zawieszenia.
@export var suspension_threshold := 0.7
## Od jakiej nagłej zmiany prędkości (m/s w ciągu ok. 0,08 s) słychać uderzenie wozu.
## Zawieszenie łagodzi lądowanie: 2,2 m/s to mniej więcej spadnięcie z ok. 2 m albo mocny wjazd w przeszkodę.
@export var impact_threshold := 2.2

@export_group("Wieża")
## Głośność napędów wieży i działa przy pełnej prędkości obrotu.
@export var turret_volume_db := -3.0

var _idle: AudioStreamPlayer3D
var _load: AudioStreamPlayer3D
var _tires: AudioStreamPlayer3D
var _traverse: AudioStreamPlayer3D
var _elevation: AudioStreamPlayer3D
var _whine: AudioStreamPlayer3D
var _last_compression: Array[float] = []
var _wheel_cooldown: Array[float] = []
var _last_velocity := Vector3.ZERO
## Prędkości wozu z ostatnich kroków fizyki (ok. 0,08 s).
var _velocity_history: Array[Vector3] = []
var _impact_cooldown := 0.0
var _last_yaw := 0.0
var _last_pitch := 0.0
var _load_level := 0.0
var _gear_dip := 0.0
var _last_gear := 0
## Ostatnie wartości (do testów): wysokość silnika, głośność napędu wieży, liczba stuknięć i uderzeń.
var engine_pitch := 1.0
var traverse_level := 0.0
var reverse_whine := 0.0
var suspension_hits := 0
var impacts := 0
var last_impact_speed := 0.0


func _ready() -> void:
	SoundLibrary.ensure_bus()
	_idle = _loop("silnik_jalowy", engine_volume_db)
	_load = _loop("silnik_praca", -80.0)
	_tires = _loop("opony", -80.0)
	_traverse = _loop("wieza", -80.0)
	_elevation = _loop("dzialo_naped", -80.0)
	_whine = _loop("skrzynia_wsteczny", -80.0)
	if tank:
		_last_velocity = tank.linear_velocity
	if turret:
		_last_yaw = turret.turret_yaw
		_last_pitch = turret.gun_pitch


func _loop(sound_name: String, volume_db: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = sound_name
	player.stream = SoundLibrary.pick(sound_name)
	player.bus = SoundLibrary.BUS
	player.volume_db = volume_db
	player.unit_size = 10.0
	player.max_distance = 600.0
	player.autoplay = true
	add_child(player)
	player.play()
	return player


func _physics_process(delta: float) -> void:
	if tank == null:
		return
	_update_engine(delta)
	_update_suspension(delta)
	_update_impacts(delta)
	_update_turret(delta)


func _update_engine(delta: float) -> void:
	var forward_speed := tank.speed_kmh
	var speed := absf(forward_speed)
	var throttle := absf(tank.throttle_input)
	# Gaz działa od razu (wciśnięcie: 0,1 s), puszczenie trochę wolniej.
	_load_level = lerpf(_load_level, throttle, 1.0 - exp(-(14.0 if throttle > _load_level else 6.0) * delta))
	var reversing := forward_speed < -1.0 or (tank.throttle_input < -0.1 and forward_speed < 3.0)
	var rpm := 0.0
	if reversing:
		# Wsteczny: jeden bieg, obroty rosną z prędkością do tyłu, słychać wycie przekładni.
		rpm = 0.1 + 0.55 * clampf(speed / maxf(tank.max_speed_reverse_kmh, 1.0), 0.0, 1.0) + 0.25 * _load_level
		_last_gear = 0
	else:
		# Biegi: w każdym biegu obroty rosną od dołu do góry, przy zmianie biegu lekko spadają.
		var gear := 0
		for shift in gear_shifts_kmh:
			if speed > shift:
				gear += 1
		if gear != _last_gear:
			_gear_dip = 0.07 if gear > _last_gear else -0.04
			_last_gear = gear
		var low := 0.0 if gear == 0 else gear_shifts_kmh[gear - 1]
		var high := tank.max_speed_forward_kmh if gear >= gear_shifts_kmh.size() else gear_shifts_kmh[gear]
		var in_gear := clampf((speed - low) / maxf(high - low, 1.0), 0.0, 1.0)
		rpm = 0.1 + 0.4 * in_gear + 0.3 * float(gear) / maxf(gear_shifts_kmh.size(), 1.0) + 0.25 * _load_level
	_gear_dip = lerpf(_gear_dip, 0.0, 1.0 - exp(-3.0 * delta))
	rpm = clampf(rpm - _gear_dip, 0.0, 1.0)
	# Obroty idą w górę szybko (gaz), w dół wolniej (bezwładność silnika).
	var target := lerpf(engine_pitch_idle, engine_pitch_max, rpm)
	var response := engine_response * (2.5 if target > engine_pitch else 1.0)
	engine_pitch = lerpf(engine_pitch, target, 1.0 - exp(-response * delta))
	_idle.pitch_scale = engine_pitch
	_load.pitch_scale = engine_pitch * load_pitch_boost
	_idle.volume_db = engine_volume_db + linear_to_db(maxf(1.0 - _load_level * 0.6, 0.0001))
	_load.volume_db = engine_volume_db + linear_to_db(maxf(_load_level, 0.0001)) + 1.0
	var roll := clampf(speed / 60.0, 0.0, 1.0)
	_tires.volume_db = linear_to_db(maxf(roll * _grounded_share(), 0.0001)) - 3.0
	_tires.pitch_scale = 0.7 + 0.6 * roll
	# Wycie skrzyni na wstecznym: wyższe i głośniejsze im szybciej do tyłu.
	var whine := clampf(speed / maxf(tank.max_speed_reverse_kmh, 1.0), 0.0, 1.0) if reversing else 0.0
	reverse_whine = lerpf(reverse_whine, whine, 1.0 - exp(-8.0 * delta))
	_whine.volume_db = reverse_whine_volume_db + linear_to_db(maxf(sqrt(reverse_whine), 0.0001))
	_whine.pitch_scale = 0.55 + 0.9 * reverse_whine


func _grounded_share() -> float:
	var count := tank.get_wheel_count()
	if count == 0:
		return 0.0
	var grounded := 0
	for i in count:
		if tank.is_wheel_grounded(i):
			grounded += 1
	return float(grounded) / count


## Stuknięcie, gdy koło szybko ugina się do góry (wjazd na próg, kamień, lądowanie).
func _update_suspension(delta: float) -> void:
	var count := tank.get_wheel_count()
	if _last_compression.size() != count:
		_last_compression.resize(count)
		_wheel_cooldown.resize(count)
		for i in count:
			_last_compression[i] = tank.get_wheel_compression(i)
			_wheel_cooldown[i] = 0.0
		return
	var travel := tank.bump_travel + tank.droop_travel
	for i in count:
		var compression := tank.get_wheel_compression(i)
		var rate := (compression - _last_compression[i]) * travel / delta
		_last_compression[i] = compression
		_wheel_cooldown[i] = maxf(0.0, _wheel_cooldown[i] - delta)
		if rate > suspension_threshold and _wheel_cooldown[i] <= 0.0 and tank.is_wheel_grounded(i):
			_wheel_cooldown[i] = 0.25
			suspension_hits += 1
			var strength := clampf(rate / (suspension_threshold * 4.0), 0.0, 1.0)
			# Ugięcie do ogranicznika brzmi głośniej i twardziej.
			if compression > 0.95:
				strength = minf(1.0, strength + 0.3)
			SoundLibrary.play_at(tank.get_parent(), "zawieszenie", tank.get_wheel_position(i),
					linear_to_db(0.2 + 0.8 * strength) - 2.0, randf_range(0.85, 1.15))


## Uderzenie: wóz nagle traci dużo prędkości (lądowanie z wysokości, wjazd w przeszkodę).
func _update_impacts(delta: float) -> void:
	_impact_cooldown = maxf(0.0, _impact_cooldown - delta)
	var velocity := tank.linear_velocity
	_velocity_history.append(velocity)
	var window := maxi(2, int(0.08 / delta))
	while _velocity_history.size() > window:
		_velocity_history.pop_front()
	# R (postawienie wozu na koła) też zmienia prędkość skokowo, ale to nie jest uderzenie.
	if Input.is_action_just_pressed("reset_vehicle"):
		_velocity_history.clear()
		return
	var change := (velocity - _velocity_history[0]).length()
	# Odejmujemy to, co daje zwykła jazda (napęd, hamulce, grawitacja: do ok. 1,2 g).
	var sudden := change - 12.0 * delta * (_velocity_history.size() - 1)
	_last_velocity = velocity
	if sudden > impact_threshold and _impact_cooldown <= 0.0:
		_impact_cooldown = 0.5
		impacts += 1
		last_impact_speed = sudden
		var strength := clampf(sudden / (impact_threshold * 4.0), 0.0, 1.0)
		SoundLibrary.play_at(tank.get_parent(), "uderzenie", tank.global_position,
				linear_to_db(0.3 + 0.7 * strength) + 2.0, randf_range(0.85, 1.05))


func _update_turret(delta: float) -> void:
	if turret == null:
		return
	var yaw_rate := absf(wrapf(turret.turret_yaw - _last_yaw, -PI, PI)) / delta
	var pitch_rate := absf(turret.gun_pitch - _last_pitch) / delta
	_last_yaw = turret.turret_yaw
	_last_pitch = turret.gun_pitch
	var yaw_level := clampf(yaw_rate / deg_to_rad(maxf(turret.traverse_speed_deg, 1.0)), 0.0, 1.0)
	var pitch_level := clampf(pitch_rate / deg_to_rad(maxf(turret.elevation_speed_deg, 1.0)), 0.0, 1.0)
	traverse_level = lerpf(traverse_level, yaw_level, 1.0 - exp(-15.0 * delta))
	_traverse.volume_db = turret_volume_db + linear_to_db(maxf(traverse_level, 0.0001))
	_traverse.pitch_scale = 0.7 + 0.4 * traverse_level
	_elevation.volume_db = turret_volume_db - 3.0 + linear_to_db(maxf(pitch_level, 0.0001))
	_elevation.pitch_scale = 0.8 + 0.3 * pitch_level
	if turret.get_gun_node():
		_traverse.global_position = turret.get_gun_node().global_position
		_elevation.global_position = turret.get_gun_node().global_position
