class_name Wind
extends Node
## Wiatr na mapie. Unosi dym i kurz ze strzałów i trafień (globalny parametr shaderów wind_velocity).
## Postaw ten węzeł na mapie i ustaw w Inspectorze siłę i kierunek.

## Średnia prędkość wiatru (m/s). 0 = bezwietrznie, 4 = lekki wiatr, 10 = silny.
@export var speed_mps := 4.0
## Kierunek, w który wieje wiatr (stopnie): 0 = do przodu mapy (+Z), 90 = w lewo (+X), 180 = do tyłu.
@export var direction_deg := 60.0
## Siła podmuchów (część średniej prędkości). 0 = równy wiatr.
@export var gust_strength := 0.35
## Jak często zmieniają się podmuchy (s).
@export var gust_period := 7.0

static var _current: Wind


## Obecna prędkość wiatru (m/s, w świecie). Bez węzła Wind na mapie: bezwietrznie.
static func velocity() -> Vector3:
	return _current._velocity_now() if is_instance_valid(_current) else Vector3.ZERO


func _enter_tree() -> void:
	_current = self


func _exit_tree() -> void:
	if _current == self:
		_current = null
		RenderingServer.global_shader_parameter_set(&"wind_velocity", Vector3.ZERO)


func _process(_delta: float) -> void:
	RenderingServer.global_shader_parameter_set(&"wind_velocity", _velocity_now())


func _velocity_now() -> Vector3:
	var t := Time.get_ticks_msec() / 1000.0
	var phase := TAU * t / maxf(gust_period, 0.1)
	var gust := 1.0 + gust_strength * (0.6 * sin(phase) + 0.4 * sin(phase * 2.3 + 1.7))
	var turn := deg_to_rad(direction_deg + 12.0 * gust_strength * sin(phase * 0.7 + 0.4))
	return Vector3(sin(turn), 0.0, cos(turn)) * speed_mps * maxf(gust, 0.0)
