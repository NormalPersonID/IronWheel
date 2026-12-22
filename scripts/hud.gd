extends CanvasLayer
## Prędkościomierz i podpowiedź sterowania.

@export var tank: Tank

@onready var _speed_label: Label = $Speed


func _process(_delta: float) -> void:
	if tank:
		_speed_label.text = "%d km/h" % roundi(absf(tank.speed_kmh))
