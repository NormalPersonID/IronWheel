class_name VehiclePaint
extends Node
## Dokańcza malowanie modelu wozu.
##
## Dla każdej części (i każdej grupy ścian w niej):
## 1. Materiał z Blendera o nazwie "Termowizja" albo "Kolo" jest zamieniany na specjalny
##    materiał z gry (efekty, których Blender nie przenosi do gry).
## 2. Każdy inny materiał z Blendera zostaje bez zmian, z kolorem i teksturami z Blendera.
## 3. Część bez materiału w Blenderze dostaje kolor według nazwy części (PART_RULES),
##    a jeśli żadna reguła nie pasuje, "Pancerz". Dzięki temu nic nie zostaje białe.

## Materiały z gry używane dla części bez materiału z Blendera.
const LIBRARY := {
	"pancerz": preload("res://materials/pancerz.tres"),
	"metal": preload("res://materials/metal.tres"),
	"czarny": preload("res://materials/czarny.tres"),
	"guma": preload("res://materials/guma.tres"),
	"szklo": preload("res://materials/szklo.tres"),
	"czerwony": preload("res://materials/czerwony.tres"),
	"termowizja": preload("res://materials/termowizja.tres"),
	"kolo": preload("res://materials/kolo.tres"),
}

## Reguły: początek nazwy części w modelu -> materiał. Sprawdzane po kolei, pierwsza pasująca wygrywa.
const PART_RULES := [
	["kolo", "kolo"],
	["zawieszenie", "metal"],
	["granat dymny", "metal"],
	["antena", "czarny"],
	["czujniki laseru", "czarny"],
	["dalmierz", "czarny"],
	["stacja meteo", "metal"],
	["chlodnic", "metal"],
	["haki", "metal"],
	["swiatlo rear", "czerwony"],
	["swiatlo", "szklo"],
]
const DEFAULT_MATERIAL := "pancerz"
## Nazwy materiałów z Blendera, które gra zamienia na swoje specjalne materiały.
const SPECIAL_MATERIALS := ["termowizja", "kolo"]

## Model wozu do pomalowania.
@export var model: Node3D


func _ready() -> void:
	if model == null:
		push_error("VehiclePaint: nie ustawiono modelu do pomalowania.")
		return
	for node in model.find_children("*", "MeshInstance3D", true, false):
		_paint(node as MeshInstance3D)


func _paint(part: MeshInstance3D) -> void:
	if part.mesh == null:
		return
	var by_name := _material_for_part(_normalize(part.name))
	for surface in part.mesh.get_surface_count():
		var original := part.mesh.surface_get_material(surface)
		var key := _normalize(original.resource_name) if original else ""
		if key in SPECIAL_MATERIALS:
			part.set_surface_override_material(surface, LIBRARY[key])
		elif original == null or _is_placeholder(original, part.mesh):
			part.set_surface_override_material(surface, by_name)
		# W pozostałych przypadkach zostaje materiał z Blendera.


func _material_for_part(part_name: String) -> Material:
	for rule in PART_RULES:
		if part_name.begins_with(rule[0]):
			return LIBRARY[rule[1]]
	return LIBRARY[DEFAULT_MATERIAL]


## Czy to zastępczy materiał, który Godot tworzy dla części bez materiału w Blenderze:
## biały, bez tekstury, z nazwą od siatki (np. "Cube_001_1" dla siatki "Czolg_1_Cube_001").
static func _is_placeholder(material: Material, mesh: Mesh) -> bool:
	var standard := material as StandardMaterial3D
	if standard == null or standard.albedo_texture != null or standard.albedo_color != Color.WHITE:
		return false
	var name_parts := String(material.resource_name).rsplit("_", true, 1)
	return name_parts.size() == 2 and name_parts[1].is_valid_int() \
			and String(mesh.resource_name).ends_with(name_parts[0])


## Małe litery, bez polskich znaków i bez końcówek typu ".001" / "_001".
static func _normalize(text: String) -> String:
	var result := text.to_lower()
	for pair in [["ą", "a"], ["ć", "c"], ["ę", "e"], ["ł", "l"], ["ń", "n"], ["ó", "o"], ["ś", "s"], ["ź", "z"], ["ż", "z"]]:
		result = result.replace(pair[0], pair[1])
	var suffix := RegEx.create_from_string("[._]\\d+$")
	return suffix.sub(result, "").strip_edges()
