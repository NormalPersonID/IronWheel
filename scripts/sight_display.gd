class_name SightDisplay
extends Control
## Rysuje ekran celownika: czarną obudowę z przyciskami-wskaźnikami i krzyż w stylu Abramsa
## (zamiast kwadratu w środku jest "+"). Stan ustawia GunnerSight co klatkę.

## Ile wysokości okna zajmuje ekran celownika.
const SCREEN_HEIGHT := 0.8
## Proporcje ekranu (szerokość / wysokość), jak w monitorze działonowego.
const SCREEN_ASPECT := 4.0 / 3.0

const BEZEL_COLOR := Color(0.025, 0.025, 0.028)
const FRAME_COLOR := Color(0.16, 0.16, 0.17)
const LABEL_COLOR := Color(0.55, 0.57, 0.55)
const ON_COLOR := Color(0.45, 1.0, 0.45)
const OFF_COLOR := Color(0.38, 0.38, 0.38)
const DAY_RETICLE := Color(0.03, 0.03, 0.03, 0.95)
const THERMAL_RETICLE := Color(0.8, 1.0, 0.8, 0.95)

var zoom := 4.0
var thermal := false
var stabilized := true
var ammo := "APFSDS"
## Stan działa: GOTOWY / ŁADOWANIE / BRAK AMUNICJI.
var gun_status := ""
## Granaty dymne: tryb i liczba salw (pusty napis = brak wyrzutni).
var smoke := ""
var smoke_ready := true
var azimuth_deg := 0.0
var elevation_deg := 0.0
var fine_aim_active := false
## Odsunięcie myszy przy precyzyjnym celowaniu, długość 0..1.
var fine_aim := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Prostokąt ekranu celownika (w środku obudowy).
func screen_rect() -> Rect2:
	var height := size.y * SCREEN_HEIGHT
	var width := minf(height * SCREEN_ASPECT, size.x * 0.84)
	return Rect2((size - Vector2(width, height)) * 0.5, Vector2(width, height))


func _draw() -> void:
	var screen := screen_rect()
	var scale_factor := screen.size.y / 720.0
	_draw_bezel(screen, scale_factor)
	_draw_reticle(screen, scale_factor)
	_draw_readouts(screen, scale_factor)


func _draw_bezel(screen: Rect2, s: float) -> void:
	draw_rect(Rect2(0, 0, size.x, screen.position.y), BEZEL_COLOR)
	draw_rect(Rect2(0, screen.end.y, size.x, size.y - screen.end.y), BEZEL_COLOR)
	draw_rect(Rect2(0, screen.position.y, screen.position.x, screen.size.y), BEZEL_COLOR)
	draw_rect(Rect2(screen.end.x, screen.position.y, size.x - screen.end.x, screen.size.y), BEZEL_COLOR)
	draw_rect(screen.grow(3 * s), FRAME_COLOR, false, 6 * s)

	var top := [
		["AMUNICJA", ammo, true],
		["STABILIZACJA", "WŁ" if stabilized else "WYŁ", stabilized],
		["TERMOWIZJA [N]", "WŁ" if thermal else "WYŁ", thermal],
		["ZOOM [kółko]", "%.0fx" % zoom, true],
	]
	var button_size := Vector2(screen.size.x / top.size() - 16 * s, screen.position.y * 0.62)
	for i in top.size():
		var x := screen.position.x + 8 * s + i * (button_size.x + 16 * s)
		_draw_button(Rect2(Vector2(x, screen.position.y * 0.2), button_size), top[i][0], top[i][1], top[i][2], s)

	var side := [
		["WIEŻA", "%+06.1f°" % azimuth_deg, true],
		["DZIAŁO", "%+05.1f°" % elevation_deg, true],
		["ODLEGŁOŚĆ", "----", false],
	]
	if not smoke.is_empty():
		side.append(["DYM [G/V/B]", smoke, smoke_ready])
	var side_width := minf(size.x - screen.end.x - 28 * s, 190 * s)
	if side_width > 60 * s:
		var side_size := Vector2(side_width, 70 * s)
		for i in side.size():
			var y := screen.position.y + 20 * s + i * (side_size.y + 18 * s)
			_draw_button(Rect2(Vector2(screen.end.x + 16 * s, y), side_size), side[i][0], side[i][1], side[i][2], s)

	var hints := "[X] wyjście     [PPM] precyzyjne celowanie     [N] termowizja     [kółko] zoom"
	draw_string(get_theme_default_font(), Vector2(0, screen.end.y + (size.y - screen.end.y) * 0.62), hints,
			HORIZONTAL_ALIGNMENT_CENTER, size.x, int(18 * s), LABEL_COLOR)


func _draw_button(rect: Rect2, label: String, value: String, on: bool, s: float) -> void:
	var font := get_theme_default_font()
	draw_rect(rect, Color(0.07, 0.07, 0.075))
	draw_rect(rect, FRAME_COLOR, false, 2 * s)
	draw_string(font, rect.position + Vector2(0, rect.size.y * 0.38), label,
			HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, int(15 * s), LABEL_COLOR)
	draw_string(font, rect.position + Vector2(0, rect.size.y * 0.82), value,
			HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, int(22 * s), ON_COLOR if on else OFF_COLOR)


## Krzyż: "+" w środku, długie poziome linie z podziałką, pionowy słupek w dół,
## krótki w górę i cztery narożniki wokół celu (jak w Abramsie).
func _draw_reticle(screen: Rect2, s: float) -> void:
	var color := THERMAL_RETICLE if thermal else DAY_RETICLE
	var c := screen.get_center()
	var w := screen.size.x
	var h := screen.size.y
	var thin := 1.6 * s
	var thick := 2.4 * s

	var arm := 22.0 * s
	var gap := 5.0 * s
	draw_line(c + Vector2(-arm, 0), c + Vector2(-gap, 0), color, thick)
	draw_line(c + Vector2(gap, 0), c + Vector2(arm, 0), color, thick)
	draw_line(c + Vector2(0, -arm), c + Vector2(0, -gap), color, thick)
	draw_line(c + Vector2(0, gap), c + Vector2(0, arm), color, thick)

	var inner := 60.0 * s
	var outer := w * 0.45
	for side in [-1.0, 1.0]:
		draw_line(c + Vector2(side * inner, 0), c + Vector2(side * outer, 0), color, thin)
		var tick := inner + w * 0.05
		while tick < outer:
			draw_line(c + Vector2(side * tick, 0), c + Vector2(side * tick, -7 * s), color, thin)
			tick += w * 0.05
	draw_line(c + Vector2(0, inner), c + Vector2(0, h * 0.4), color, thin)
	draw_line(c + Vector2(0, -inner), c + Vector2(0, -h * 0.17), color, thin)

	var half := Vector2(w * 0.2, h * 0.17)
	var corner := w * 0.06
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var p := c + Vector2(sx * half.x, sy * half.y)
			draw_line(p, p - Vector2(sx * corner, 0), color, thick)
			draw_line(p, p - Vector2(0, sy * corner), color, thick)

	if fine_aim_active:
		var radius := 40.0 * s
		draw_arc(c, radius, 0.0, TAU, 48, Color(color, 0.5), 1.5 * s)
		draw_circle(c + fine_aim * radius, 4.0 * s, Color(1, 0.85, 0.2, 0.9))


func _draw_readouts(screen: Rect2, s: float) -> void:
	var font := get_theme_default_font()
	var color := THERMAL_RETICLE if thermal else DAY_RETICLE
	draw_string(font, Vector2(screen.position.x, screen.end.y - 30 * s), "----",
			HORIZONTAL_ALIGNMENT_CENTER, screen.size.x, int(34 * s), color)
	var corner := screen.position + Vector2(16 * s, 30 * s)
	draw_string(font, corner, "%s   %.0fx" % ["TERMO" if thermal else "DZIEŃ", zoom],
			HORIZONTAL_ALIGNMENT_LEFT, -1, int(18 * s), color)
	if stabilized:
		draw_string(font, Vector2(screen.end.x - 140 * s, screen.position.y + 30 * s), "STAB",
				HORIZONTAL_ALIGNMENT_RIGHT, 124 * s, int(18 * s), color)
	draw_string(font, Vector2(screen.position.x + 16 * s, screen.end.y - 22 * s), gun_status,
			HORIZONTAL_ALIGNMENT_LEFT, -1, int(20 * s), color)
