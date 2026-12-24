class_name SmokeSource
extends Node3D
## Źródło dymu do postawienia w dowolnej scenie: dymiący wrak, komin, pożar, kurz, zasłona dymna.
## Używa tego samego dymu objętościowego co działo (SmokeField): dym kłębi się, unosi, płynie z wiatrem
## i opływa wozy. Każdy kłąb jest trochę inny.
##
## W Godocie: kliknij prawym przyciskiem węzeł w panelu Scene → Add Child Node → wpisz SmokeSource → Create.
## Ustaw rodzaj, siłę i kierunek w panelu Inspector. Dym leci wzdłuż zielonej osi węzła (lokalne +Y),
## więc obracając węzeł, zmieniasz kierunek dymu.
##
## W kodzie: `start()`, `stop()`, `puff(sekundy)`. Bez karty graficznej (testy bez okna) dymu nie ma
## i nic się nie psuje.

enum Kind {
	## Jasnoszary dym (prochowy, z komina, z silnika).
	SMOKE,
	## Brązowy kurz z ziemi.
	DUST,
	## Czarny dym (pożar, płonący wrak, trafienie).
	BLACK,
}

## Co dymi.
@export var kind := Kind.SMOKE
## Ile dymu na sekundę (1 = rzadka smużka, 5 = gęsty słup, 20 = ściana dymu).
@export_range(0.0, 40.0, 0.1) var amount := 6.0
## Wielkość miejsca, z którego wychodzi dym (m).
@export_range(0.1, 5.0, 0.05) var radius := 0.5
## Prędkość wylotu dymu wzdłuż osi +Y węzła (m/s).
@export_range(0.0, 30.0, 0.1) var speed := 2.0
## Ciepło: ciepły dym unosi się wyżej i świeci w termowizji. 0 = zimny (np. kurz).
@export_range(0.0, 10.0, 0.1) var heat := 4.0
## Losowe zawirowania przy wylocie (m/s): więcej = bardziej poszarpany dym.
@export_range(0.0, 10.0, 0.1) var jitter := 1.0
## Czy dymi od razu po starcie sceny.
@export var autostart := true
## Ile sekund dymi po `start()`. 0 = bez końca (do `stop()`).
@export_range(0.0, 600.0, 0.5) var duration := 0.0

## Co ile sekund źródło dokłada kolejny kłąb (krótkie kłęby z innym losem dają nieregularny dym).
const PUFF_INTERVAL := 0.25

var _active := false
var _left := 0.0
var _next_puff := 0.0


func _ready() -> void:
	if autostart:
		start()


## Zaczyna dymić (na `duration` sekund albo bez końca, gdy `duration` = 0).
func start() -> void:
	_active = true
	_left = duration
	_next_puff = 0.0


## Przestaje dymić. Dym, który już jest w powietrzu, rozwiewa się sam.
func stop() -> void:
	_active = false


## Jednorazowy kłąb dymu trwający `seconds` sekund (np. wystrzał z wyrzutni).
func puff(seconds: float) -> void:
	_emit(seconds)


func is_smoking() -> bool:
	return _active


func _process(delta: float) -> void:
	if not _active or delta <= 0.0:
		return
	if duration > 0.0:
		_left -= delta
		if _left <= 0.0:
			_active = false
			return
	_next_puff -= delta
	if _next_puff <= 0.0:
		_next_puff = PUFF_INTERVAL
		# Kłąb trwa trochę dłużej niż przerwa, więc dym jest ciągły.
		_emit(PUFF_INTERVAL * 1.3)


func _emit(seconds: float) -> void:
	if not is_inside_tree():
		return
	var at := global_position
	var world: Node = get_tree().current_scene if get_tree().current_scene else get_parent()
	var field := SmokeField.at(world, at, at)
	if field == null:
		return
	var along := global_basis.y.normalized()
	var settings := {
		follow = self, from = at, to = at + along * radius, radius = radius, duration = seconds,
		velocity = along * speed, push = 0.4, heat = heat, jitter = jitter, seed = randf() * 100.0,
	}
	match kind:
		Kind.DUST:
			settings.dust = amount
		Kind.BLACK:
			settings.soot = amount * 0.6
			settings.smoke = amount * 0.2
		_:
			settings.smoke = amount
	field.add_emitter(settings)
