extends Control
## Celownik działonowego: logika (rysowanie jest w SightDisplay, obraz w shaders/sight_screen.gdshader).
##
## X: celownik / kamera za wozem. W celowniku:
## - strzałki obracają wieżę jak zwykle,
## - prawy przycisk myszy: precyzyjne celowanie (im dalej odsuniesz mysz, tym szybciej, ale powoli),
## - kółko myszy: przybliżenie (domyślnie 2x-20x),
## - N: termowizja (zielony obraz, ciepłe obiekty świecą). Przełączenie trwa ok. 1 s:
##   obraz płynnie znika w zakłóceniach, przełącza się i płynnie wraca (jak w FNAF).

## Wieża, którą steruje celownik.
@export var turret: Turret
## Kamera za wozem (wyłączana na czas patrzenia przez celownik).
@export var chase_camera: Camera3D
## Działo (amunicja i stan ładowania na ekranie).
@export var gun: MainGun

@export_group("Precyzyjne celowanie")
## Jak daleko (w pikselach) trzeba odsunąć mysz, żeby uzyskać największą szybkość.
@export var fine_aim_range_px := 200.0
## Kształt krzywej. Więcej = spokojniej przy małych ruchach.
@export var fine_aim_curve := 1.7

@export_group("Przybliżenie")
## Kolejne przybliżenia pod kółkiem myszy. Pierwsze jest ustawiane po włączeniu gry.
@export var zoom_levels := PackedFloat32Array([2, 3, 4, 5, 6, 8, 10, 12, 14, 16, 18, 20])
## Pole widzenia odpowiadające przybliżeniu 1x (stopnie, tyle co kamera za wozem).
@export var reference_fov_deg := 70.0

@export_group("Termowizja")
## Ile sekund trwa całe przełączenie termowizji (zakłócenia narastają, trzymają, znikają).
@export var thermal_switch_time := 1.0
## Część czasu przełączenia, w której zakłócenia narastają. Na jej końcu obraz się przełącza.
@export var thermal_switch_fade_in := 0.25
## Część czasu przełączenia, od której zakłócenia znikają.
@export var thermal_switch_fade_out := 0.6


var _active := false
var _holding := false
var _offset := Vector2.ZERO
var _zoom_index := 0
var _thermal := false
## Termowizja, na którą trwa przełączanie, i czas od jego początku (-1 = nic się nie dzieje).
var _thermal_target := false
var _switch_elapsed := -1.0
var _thermal_environment := _make_thermal_environment()
## Błysk strzału na ekranie celownika (1 tuż po strzale, potem szybko gaśnie).
var _shot_flash := 0.0

@onready var _screen: ColorRect = $Screen
@onready var _display: SightDisplay = $Display


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_apply_thermal()
	if gun:
		gun.fired.connect(func() -> void: _shot_flash = 1.0)


func is_active() -> bool:
	return _active


func is_thermal() -> bool:
	return _thermal


func get_zoom() -> float:
	return zoom_levels[_zoom_index] if not zoom_levels.is_empty() else 1.0


## Pole widzenia kamery dla danego przybliżenia.
func fov_for_zoom(zoom: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(reference_fov_deg) * 0.5) / zoom))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_sight"):
		_set_active(not _active)
		get_viewport().set_input_as_handled()
		return
	if not _active:
		return
	if event.is_action_pressed("toggle_thermal"):
		if _switch_elapsed < 0.0:
			_thermal_target = not _thermal
			_switch_elapsed = 0.0
		get_viewport().set_input_as_handled()
		return
	var button := event as InputEventMouseButton
	if button:
		match button.button_index:
			MOUSE_BUTTON_RIGHT:
				_holding = button.pressed
				_offset = Vector2.ZERO
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _holding else Input.MOUSE_MODE_VISIBLE
			MOUSE_BUTTON_WHEEL_UP:
				if button.pressed:
					_zoom_index = mini(_zoom_index + 1, zoom_levels.size() - 1)
			MOUSE_BUTTON_WHEEL_DOWN:
				if button.pressed:
					_zoom_index = maxi(_zoom_index - 1, 0)
		get_viewport().set_input_as_handled()
		return
	var motion := event as InputEventMouseMotion
	if motion and _holding:
		_offset = (_offset + motion.relative).limit_length(fine_aim_range_px)
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _holding:
		_holding = false
		_offset = Vector2.ZERO
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	if turret == null or not _active or turret.sight_camera == null:
		return
	var amount := _offset.length() / fine_aim_range_px
	turret.fine_aim = _offset.normalized() * pow(amount, fine_aim_curve) if amount > 0.0 else Vector2.ZERO
	var camera := turret.sight_camera
	camera.fov = lerpf(camera.fov, fov_for_zoom(get_zoom()), 1.0 - exp(-12.0 * delta))
	(_screen.material as ShaderMaterial).set_shader_parameter(&"glitch", _update_thermal_switch(delta))
	_shot_flash = maxf(0.0, _shot_flash - delta / 0.09)
	(_screen.material as ShaderMaterial).set_shader_parameter(&"shot_flash", _shot_flash * _shot_flash)

	var rect := _display.screen_rect()
	_screen.position = rect.position
	_screen.size = rect.size
	_display.zoom = get_zoom()
	_display.thermal = _thermal
	_display.stabilized = turret.stabilizer_enabled
	_display.ammo = "%s %d" % [gun.ammo_name, gun.rounds] if gun else "-"
	_display.gun_status = gun.status_text() if gun else ""
	var smoke := turret.get_parent().get_node_or_null("SmokeLauncher") as SmokeLauncher
	if smoke:
		_display.smoke = "%s %d  %d m" % [smoke.mode_name(), smoke.salvos_left(), roundi(smoke.burst_range())]
		_display.smoke_ready = smoke.is_ready_to_fire()
	_display.azimuth_deg = -rad_to_deg(turret.turret_yaw)
	_display.elevation_deg = rad_to_deg(turret.gun_pitch)
	_display.fine_aim_active = _holding
	_display.fine_aim = _offset / fine_aim_range_px
	_display.queue_redraw()


## Prowadzi przełączanie termowizji i zwraca siłę zakłóceń (0..1).
func _update_thermal_switch(delta: float) -> float:
	if _switch_elapsed < 0.0:
		return 0.0
	_switch_elapsed += delta
	var t := _switch_elapsed / maxf(thermal_switch_time, 0.01)
	if t >= thermal_switch_fade_in and _thermal != _thermal_target:
		_thermal = _thermal_target
		_apply_thermal()
	if t >= 1.0:
		_switch_elapsed = -1.0
		return 0.0
	return smoothstep(0.0, thermal_switch_fade_in, t) * (1.0 - smoothstep(thermal_switch_fade_out, 1.0, t))


func _set_active(on: bool) -> void:
	if _switch_elapsed >= 0.0:
		_thermal = _thermal_target
		_switch_elapsed = -1.0
		(_screen.material as ShaderMaterial).set_shader_parameter(&"glitch", 0.0)
	_active = on
	visible = on
	# W celowniku słychać świat jak z wnętrza wozu (przytłumiony).
	SoundLibrary.set_inside(on)
	_holding = false
	_offset = Vector2.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if turret:
		turret.fine_aim = Vector2.ZERO
		if turret.sight_camera:
			turret.sight_camera.current = on
			if on:
				turret.sight_camera.fov = fov_for_zoom(get_zoom())
	if chase_camera:
		chase_camera.current = not on
		chase_camera.set("input_enabled", not on)
	# Napisy HUD (prędkość, amunicja, podpowiedzi) chowają się za ekranem celownika.
	for label in get_parent().get_children():
		if label is Label:
			label.visible = not on
	_apply_thermal()


## Termowizja działa tylko w celowniku: ciemne, "zimne" otoczenie, a ciepłe obiekty
## (materiał shaders/heat.gdshader) świecą dzięki globalnemu parametrowi thermal_view.
func _apply_thermal() -> void:
	var on := _thermal and _active
	RenderingServer.global_shader_parameter_set(&"thermal_view", 1.0 if on else 0.0)
	if _screen:
		(_screen.material as ShaderMaterial).set_shader_parameter(&"thermal", 1.0 if on else 0.0)
	if turret and turret.sight_camera:
		turret.sight_camera.environment = _thermal_environment if on else null


static func _make_thermal_environment() -> Environment:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.03, 0.03, 0.03)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.3, 0.3, 0.3)
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.glow_enabled = true
	environment.glow_intensity = 1.2
	environment.glow_bloom = 0.15
	return environment
