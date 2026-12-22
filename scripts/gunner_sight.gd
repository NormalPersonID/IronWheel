extends Control
## Celownik działonowego: klawisz X przełącza między kamerą za wozem a celownikiem.
##
## W celowniku: strzałki obracają wieżę jak zwykle, a przytrzymanie prawego przycisku myszy
## włącza precyzyjne celowanie. Im dalej odsuniesz mysz od miejsca, w którym ją wcisnąłeś,
## tym szybciej (ale wciąż powoli) obraca się wieża i działo.

## Wieża, którą steruje celownik.
@export var turret: Turret
## Kamera za wozem (wyłączana na czas patrzenia przez celownik).
@export var chase_camera: Camera3D
## Jak daleko (w pikselach) trzeba odsunąć mysz, żeby uzyskać największą szybkość precyzyjnego celowania.
@export var fine_aim_range_px := 200.0
## Kształt krzywej precyzyjnego celowania. Więcej = spokojniej przy małych ruchach.
@export var fine_aim_curve := 1.7
## Kolor krzyża celownika.
@export var reticle_color := Color(0.02, 0.02, 0.02, 0.9)

var _active := false
var _holding := false
var _offset := Vector2.ZERO

@onready var _info: Label = $Info


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func is_active() -> bool:
	return _active


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_sight"):
		_set_active(not _active)
		get_viewport().set_input_as_handled()
		return
	if not _active:
		return
	var button := event as InputEventMouseButton
	if button and button.button_index == MOUSE_BUTTON_RIGHT:
		_holding = button.pressed
		_offset = Vector2.ZERO
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _holding else Input.MOUSE_MODE_VISIBLE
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


func _process(_delta: float) -> void:
	if turret == null or not _active:
		return
	var amount := _offset.length() / fine_aim_range_px
	turret.fine_aim = _offset.normalized() * pow(amount, fine_aim_curve) if amount > 0.0 else Vector2.ZERO
	_info.text = "Wieża %+.1f°    Działo %+.1f°    Stabilizacja: %s" % [
			-rad_to_deg(turret.turret_yaw), rad_to_deg(turret.gun_pitch),
			"wł." if turret.stabilizer_enabled else "wył."]
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var arm := size.y * 0.3
	var gap := 10.0
	var width := 2.0
	draw_line(center + Vector2(-arm, 0), center + Vector2(-gap, 0), reticle_color, width)
	draw_line(center + Vector2(gap, 0), center + Vector2(arm, 0), reticle_color, width)
	draw_line(center + Vector2(0, -arm), center + Vector2(0, -gap), reticle_color, width)
	draw_line(center + Vector2(0, gap), center + Vector2(0, arm), reticle_color, width)
	if _holding:
		# Mały wskaźnik: jak daleko odsunąłeś mysz przy precyzyjnym celowaniu.
		var radius := 40.0
		draw_arc(center, radius, 0.0, TAU, 48, Color(1, 1, 1, 0.5), 1.5)
		draw_circle(center + _offset / fine_aim_range_px * radius, 4.0, Color(1, 0.85, 0.2, 0.9))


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
	if chase_camera:
		chase_camera.current = not on
		chase_camera.set("input_enabled", not on)
