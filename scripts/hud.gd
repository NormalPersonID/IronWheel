extends CanvasLayer
## Prędkościomierz i podpowiedź sterowania.

@export var tank: Tank

@onready var _speed_label: Label = $Speed
@onready var _ammo_label: Label = $Ammo
@onready var _gun: MainGun = tank.get_node_or_null("MainGun") if tank else null
@onready var _smoke: SmokeLauncher = tank.get_node_or_null("SmokeLauncher") if tank else null


func _process(_delta: float) -> void:
	if tank:
		_speed_label.text = "%d km/h" % roundi(absf(tank.speed_kmh))
	if _gun:
		_ammo_label.text = "%s %d   %s" % [_gun.ammo_name, _gun.rounds, _gun.status_text()]
	if _smoke:
		_ammo_label.text += "\nDYM [V]: %s, salw %d, zasięg [B] %d m   %s" % [_smoke.mode_name(), _smoke.salvos_left(),
				roundi(_smoke.burst_range()), _smoke.status_text()]
