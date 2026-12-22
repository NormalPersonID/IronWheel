extends Control
## Celownik działonowego: logika (rysowanie jest w SightDisplay, obraz w shaders/sight_screen.gdshader).
##
## X: celownik / kamera za wozem. W celowniku:
## - strzałki obracają wieżę jak zwykle,
## - prawy przycisk myszy: precyzyjne celowanie (im dalej odsuniesz mysz, tym szybciej, ale powoli),
## - kółko myszy: przybliżenie (domyślnie 4x-12x),
## - N: termowizja (zielony obraz, ciepłe obiekty świecą).

## Wieża, którą steruje celownik.
@export var turret: Turret
## Kamera za wozem (wyłączana na czas patrzenia przez celownik).
@export var chase_camera: Camera3D

@export_group("Precyzyjne celowanie")
## Jak daleko (w pikselach) trzeba odsunąć mysz, żeby uzyskać największą szybkość.
@export var fine_aim_range_px := 200.0
## Kształt krzywej. Więcej = spokojniej przy małych ruchach.
@export var fine_aim_curve := 1.7

@export_group("Przybliżenie")
## Przybliżenie po włączeniu celownika.
@export var min_zoom := 4.0
## Największe przybliżenie.
@export var max_zoom := 12.0
## O ile zmienia przybliżenie jeden ruch kółka.
@export var zoom_step := 1.0
## Pole widzenia odpowiadające przybliżeniu 1x (stopnie, tyle co kamera za wozem).
@export var reference_fov_deg := 70.0

## Nazwa amunicji pokazywana na ekranie (strzelanie dojdzie w kolejnym etapie).
@export var ammo_name := "APFSDS"

var _active := false
var _holding := false
var _offset := Vector2.ZERO
var _zoom := 4.0
var _thermal := false
var _thermal_environment := _make_thermal_environment()

@onready var _screen: ColorRect = $Screen
@onready var _display: SightDisplay = $Display


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_zoom = min_zoom
	_apply_thermal()


func is_active() -> bool:
	return _active


func is_thermal() -> bool:
	return _thermal


func get_zoom() -> float:
	return _zoom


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
		_thermal = not _thermal
		_apply_thermal()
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
					_zoom = clampf(_zoom + zoom_step, min_zoom, max_zoom)
			MOUSE_BUTTON_WHEEL_DOWN:
				if button.pressed:
					_zoom = clampf(_zoom - zoom_step, min_zoom, max_zoom)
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
	camera.fov = lerpf(camera.fov, fov_for_zoom(_zoom), 1.0 - exp(-12.0 * delta))

	var rect := _display.screen_rect()
	_screen.position = rect.position
	_screen.size = rect.size
	_display.zoom = _zoom
	_display.thermal = _thermal
	_display.stabilized = turret.stabilizer_enabled
	_display.ammo = ammo_name
	_display.azimuth_deg = -rad_to_deg(turret.turret_yaw)
	_display.elevation_deg = rad_to_deg(turret.gun_pitch)
	_display.fine_aim_active = _holding
	_display.fine_aim = _offset / fine_aim_range_px
	_display.queue_redraw()


func _set_active(on: bool) -> void:
	_active = on
	visible = on
	_holding = false
	_offset = Vector2.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if turret:
		turret.fine_aim = Vector2.ZERO
		if turret.sight_camera:
			turret.sight_camera.current = on
			if on:
				turret.sight_camera.fov = fov_for_zoom(_zoom)
	if chase_camera:
		chase_camera.current = not on
		chase_camera.set("input_enabled", not on)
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
