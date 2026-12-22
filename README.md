# IronWheel

Gra o kołowych wozach bojowych, które projektujesz w Blenderze. Silnik: **Godot 4.8** (zwykła wersja, nie .NET).

## Co już działa

- Jazda wozem 8x8 z napędem na wszystkie koła: 33 t, 550 kW (ok. 750 KM), do 95 km/h do przodu i 40 km/h do tyłu.
- Skręt burtowy jak w AMX-10RC: żadne koło nie skręca, wóz obraca się różnicą prędkości lewej i prawej burty. Na postoju obraca się w miejscu (ok. 30°/s).
- Każde z 8 kół ma własną sprężynę i amortyzator. Koła podnoszą się o 15 cm i opadają o 20 cm względem pozycji z modelu, i kręcą się zgodnie z jazdą.
- Kamera jedzie za wozem.
- Mapa testowa: progi, kłody, kamienie, rampa z platformą, skocznia, podjazd 22° i zbocze 15°.

## Sterowanie

| Klawisz | Działanie |
|---|---|
| W | gaz do przodu (podczas jazdy do tyłu najpierw hamuje) |
| S | jazda do tyłu (podczas jazdy do przodu najpierw hamuje) |
| A / D | skręt w lewo / w prawo, na postoju obrót w miejscu |
| Spacja | hamulec |
| R | postawienie wozu na koła (gdy się przewróci) |

Strzałki są zarezerwowane dla wieży (następny etap).

## Jak uruchomić (Windows)

1. Pobierz Godot 4.8 ze strony https://godotengine.org/download/windows/ (przycisk **Godot Engine**, nie **.NET**). Rozpakuj plik ZIP i uruchom `Godot_v4.8-stable_win64.exe`.
2. Pobierz projekt: na stronie repozytorium kliknij zielony przycisk **Code**, potem **Download ZIP**, i rozpakuj go.
3. W oknie Godota kliknij **Import**, wskaż plik `project.godot` w rozpakowanym folderze i kliknij **Import** (lub **Import & Edit**).
4. Gdy otworzy się edytor, naciśnij **F5** albo trójkąt ▶ w prawym górnym rogu.

## Jak podmienić model czołgu

Model leży w `models/Czolg_1.glb`. Żeby go zaktualizować: na GitHubie wejdź do folderu `models`, kliknij **Add file → Upload files**, przeciągnij nowy plik o tej samej nazwie i kliknij **Commit changes**.

Gra szuka w modelu obiektów o tych nazwach:

- `Kolo L 1` … `Kolo L 4` (lewa burta) i `Kolo R 1` … `Kolo R 4` (prawa burta), licząc od przodu. Środek (origin) każdego koła musi być w jego osi.
- `Hull` – kadłub. Z jego kształtu powstaje bryła zderzeń.
- `Caly APFSDS`, `Luska`, `pocisk APFSDS` – w grze są ukryte.

Przód wozu to oś -Y w Blenderze.

## Ustawienia jazdy

Wszystkie liczby (moc, prędkości, sztywność sprężyn, tłumienie, przyczepność, szybkość skrętu) da się zmienić bez programowania: w Godocie otwórz `scenes/tank.tscn`, kliknij węzeł **Tank** i zmieniaj wartości w panelu **Inspector** po prawej. Po najechaniu myszką na nazwę pojawia się opis po polsku.

## Pliki

| Plik | Co zawiera |
|---|---|
| `scripts/tank.gd` | fizyka wozu: zawieszenie, napęd, opony, skręt burtowy |
| `scripts/chase_camera.gd` | kamera za wozem |
| `scripts/hud.gd` | licznik prędkości |
| `scenes/main.tscn` | główna scena gry |
| `scenes/tank.tscn` | wóz (model + fizyka) |
| `scenes/test_track.tscn` | mapa testowa |
| `tests/drive_test.gd` | automatyczny test jazdy (dla programisty) |

Test jazdy uruchamia się bez okna:

```
godot --headless --path . --fixed-fps 120 res://tests/drive_test.tscn
```
