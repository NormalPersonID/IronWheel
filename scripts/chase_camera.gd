extends Camera3D
## Kamera wokół wozu.
##
## Prawy przycisk myszy + ruch myszą: obracanie kamery wokół wozu.
## Kółko myszy: przybliżanie i oddalanie. Klawisz C: kamera wraca za wóz.
## Kamera obraca się razem z kadłubem, więc ustawiona z boku zostaje z boku podczas jazdy.

## Wóz, wokół którego krąży kamera.
@export var target: Node3D
## Wysokość punktu nad środkiem wozu, wokół którego obraca się kamera (m).
@export var pivot_height := 1.6
## Odległość kamery od wozu na starcie (m).
@export var distance := 13.0
## Najmniejsza odległość przy przybliżaniu (m).
@export var min_distance := 3.5
## Największa odległość przy oddalaniu (m).
@export var max_distance := 40.0
## O ile zmienia się odległość przy jednym ruchu kółka (0,1 = o 10%).
@export var zoom_step := 0.12
## Czułość myszy (stopnie na piksel).
@export var mouse_sensitivity := 0.25
## Kąt patrzenia z góry na starcie (stopnie).
@export var start_pitch_deg := 15.0
## Najniżej, jak może zejść kamera (stopnie, ujemne = spod wozu w górę).
@export var min_pitch_deg := -15.0
## Najwyżej, jak może wejść kamera (stopnie).
@export var max_pitch_deg := 85.0
## Jak szybko kamera dogania obrót kadłuba.
@export var turn_follow_speed := 3.0
## Jak płynnie działa przybliżanie. Więcej = szybciej.
@export var zoom_speed := 10.0

## Odstęp kamery od ziemi i przeszkód (m), żeby nie wchodziła w nie.
const OBSTACLE_MARGIN := 0.3

var _hull_yaw := 0.0
## Obrót kamery względem kadłuba (radiany). 0 = za wozem.
var _orbit_yaw := 0.0
var _pitch := 0.0
var _distance := 0.0
var _target_distance := 0.0
var _rotating := false
## Wyłączane, gdy patrzysz przez celownik (wtedy mysz steruje wieżą).
var input_enabled := true:
	set(value):
		input_enabled = value
		if not value:
			_set_rotating(false)


func _ready() -> void:
	_pitch = deg_to_rad(start_pitch_deg)
	_distance = distance
	_target_distance = distance
	if target:
		_hull_yaw = _heading(target.global_transform)


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	var button := event as InputEventMouseButton
	if button:
		match button.button_index:
			MOUSE_BUTTON_RIGHT:
				_set_rotating(button.pressed)
			MOUSE_BUTTON_WHEEL_UP:
				if button.pressed:
					_target_distance = clampf(_target_distance * (1.0 - zoom_step), min_distance, max_distance)
			MOUSE_BUTTON_WHEEL_DOWN:
				if button.pressed:
					_target_distance = clampf(_target_distance * (1.0 + zoom_step), min_distance, max_distance)
		return
	var motion := event as InputEventMouseMotion
	if motion and _rotating:
		_orbit_yaw = wrapf(_orbit_yaw - deg_to_rad(motion.relative.x * mouse_sensitivity), -PI, PI)
		_pitch = clampf(_pitch + deg_to_rad(motion.relative.y * mouse_sensitivity),
				deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
		return
	if event.is_action_pressed("camera_reset"):
		_orbit_yaw = 0.0
		_pitch = deg_to_rad(start_pitch_deg)
		_target_distance = distance


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_set_rotating(false)


func _process(delta: float) -> void:
	if target == null:
		return
	var target_xf := target.get_global_transform_interpolated()
	_hull_yaw = lerp_angle(_hull_yaw, _heading(target_xf), 1.0 - exp(-turn_follow_speed * delta))
	_distance = lerpf(_distance, _target_distance, 1.0 - exp(-zoom_speed * delta))

	var yaw := _hull_yaw + _orbit_yaw
	var pivot := target_xf.origin + Vector3.UP * pivot_height
	# Kierunek od kamery do wozu: kamera stoi z tyłu (dla yaw = 0) i nad wozem (dla pitch > 0).
	var look_dir := Vector3(sin(yaw) * cos(_pitch), -sin(_pitch), cos(yaw) * cos(_pitch))
	var camera_pos := pivot - look_dir * _distance

	# Kamera nie wchodzi pod ziemię ani w przeszkody (sam wóz i drobiazgi, np. łuski, są pomijane,
	# inaczej przelatująca łuska na chwilę przyciągała kamerę do wozu).
	var query := PhysicsRayQueryParameters3D.create(pivot, camera_pos,
			~(1 << (SpentCasing.DEBRIS_LAYER - 1)) & 0xFFFFFFFF)
	var body := target as CollisionObject3D
	if body:
		query.exclude = [body.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		camera_pos = hit.position + hit.normal * OBSTACLE_MARGIN

	global_position = camera_pos
	look_at(pivot, Vector3.UP)


func _set_rotating(on: bool) -> void:
	_rotating = on
	# Na czas obracania kursor znika i nie ucieka z okna.
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE


## Kierunek, w który patrzy kadłub (radiany wokół osi pionowej).
func _heading(xf: Transform3D) -> float:
	var forward := xf.basis.z
	if Vector2(forward.x, forward.z).length() < 0.01:
		return _hull_yaw
	return atan2(forward.x, forward.z)
