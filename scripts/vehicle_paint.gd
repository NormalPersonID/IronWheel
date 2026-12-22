class_name VehiclePaint
extends Node
## Maluje model wozu: każda część dostaje materiał z folderu res://materials.
##
## Wybór materiału dla każdej części (i każdej grupy ścian w niej):
## 1. Jeśli w Blenderze ściany mają materiał o nazwie z biblioteki (np. "Termowizja",
##    "Pancerz", "Guma"), dostają materiał z gry o tej nazwie.
## 2. W przeciwnym razie materiał wynika z nazwy części (PART_RULES).
##    Jeśli żadna reguła nie pasuje, część dostaje "Pancerz".

## Biblioteka materiałów. Nazwy (bez polskich znaków, małymi literami) to te,
## których można używać w Blenderze.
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
		var library_name := _normalize(original.resource_name) if original else ""
		part.set_surface_override_material(surface, LIBRARY.get(library_name, by_name))


func _material_for_part(part_name: String) -> Material:
	for rule in PART_RULES:
		if part_name.begins_with(rule[0]):
			return LIBRARY[rule[1]]
	return LIBRARY[DEFAULT_MATERIAL]


## Małe litery, bez polskich znaków i bez końcówek typu ".001" / "_001".
static func _normalize(text: String) -> String:
	var result := text.to_lower()
	for pair in [["ą", "a"], ["ć", "c"], ["ę", "e"], ["ł", "l"], ["ń", "n"], ["ó", "o"], ["ś", "s"], ["ź", "z"], ["ż", "z"]]:
		result = result.replace(pair[0], pair[1])
	var suffix := RegEx.create_from_string("[._]\\d+$")
	return suffix.sub(result, "").strip_edges()
