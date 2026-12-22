extends Camera3D
## Kamera za wozem. Płynnie obraca się za kadłubem.

## Wóz, za którym jedzie kamera.
@export var target: Node3D
## Odległość kamery za wozem (m).
@export var distance := 13.0
## Wysokość kamery nad wozem (m).
@export var height := 4.5
## Wysokość punktu, w który patrzy kamera (m nad wozem).
@export var look_height := 2.0
## Jak szybko kamera dogania obrót wozu. Więcej = sztywniej.
@export var turn_follow_speed := 3.0

var _yaw := 0.0


func _ready() -> void:
	if target:
		_yaw = _target_yaw(target.global_transform)


func _process(delta: float) -> void:
	if target == null:
		return
	var target_xf := target.get_global_transform_interpolated()
	_yaw = lerp_angle(_yaw, _target_yaw(target_xf), 1.0 - exp(-turn_follow_speed * delta))
	var forward := Vector3(sin(_yaw), 0.0, cos(_yaw))
	global_position = target_xf.origin - forward * distance + Vector3.UP * height
	look_at(target_xf.origin + Vector3.UP * look_height + forward * 4.0, Vector3.UP)


func _target_yaw(xf: Transform3D) -> float:
	var forward := xf.basis.z
	if Vector2(forward.x, forward.z).length() < 0.01:
		return _yaw
	return atan2(forward.x, forward.z)
