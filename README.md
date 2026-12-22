# IronWheel

Gra o kołowych wozach bojowych, które projektujesz w Blenderze. Silnik: **Godot 4.8** (zwykła wersja, nie .NET).

Agenci AI i programiści: zacznijcie od [AGENTS.md](AGENTS.md) i [docs/ETAPY.md](docs/ETAPY.md).

## Co już działa

- Jazda wozem 8x8 z napędem na wszystkie koła: 33 t, 550 kW (ok. 750 KM), do 95 km/h do przodu i 40 km/h do tyłu.
- Skręt burtowy jak w AMX-10RC: żadne koło nie skręca, wóz obraca się różnicą prędkości lewej i prawej burty. Na postoju obraca się w miejscu (ok. 30°/s).
- Każde z 8 kół ma własną sprężynę i amortyzator. Koła podnoszą się o 15 cm i opadają o 20 cm względem pozycji z modelu, i kręcą się zgodnie z jazdą.
- Kamera jedzie za wozem. Myszą można ją obracać wokół wozu i przybliżać (np. żeby obejrzeć pracę kół z bliska).
- Kolory z Blendera są przenoszone do gry. Części bez koloru gra maluje sama (oliwkowy pancerz, czarne opony, ciemny metal).
- Mapa testowa: progi, kłody, kamienie, rampa z platformą, skocznia, podjazd 22° i zbocze 15°.

## Sterowanie

| Klawisz | Działanie |
|---|---|
| W | gaz do przodu (podczas jazdy do tyłu najpierw hamuje) |
| S | jazda do tyłu (podczas jazdy do przodu najpierw hamuje) |
| A / D | skręt w lewo / w prawo, na postoju obrót w miejscu |
| Spacja | hamulec |
| R | postawienie wozu na koła (gdy się przewróci) |
| prawy przycisk myszy + ruch myszą | obrót kamery wokół wozu |
| kółko myszy | przybliżenie / oddalenie kamery |
| C | kamera wraca za wóz |
| strzałki ← → | obrót wieży (32°/s) |
| strzałki ↑ ↓ | podnoszenie i opuszczanie działa (51°/s) |
| X | celownik działonowego / powrót do kamery za wozem |
| prawy przycisk myszy w celowniku | precyzyjne celowanie: im dalej odsuniesz mysz, tym szybciej (do 8°/s i 12°/s) |
| kółko myszy w celowniku | przybliżenie od 2x do 20x |
| N w celowniku | termowizja (zielony obraz, ciepłe cele świecą) |
| F | strzał z działa 75 mm (przytrzymanie: co 1 s), 70 nabojów APFSDS |

Działo ma stabilizację dwuosiową: trzyma kierunek, gdy kadłub skręca albo buja się na nierównościach.

## Wieża

Niczego nie trzeba łączyć w Blenderze: przy starcie gra sama przypina do dolnej części wieży (`Turret 1`) i do górnej z działem (`Turret 2`) wszystko, co ich dotyka. Środki (origin) `Turret 1` i `Turret 2` muszą leżeć na osiach obrotu (w obecnym modelu tak jest). Szybkości, kąty działa i stabilizację zmienisz w Godocie: otwórz `scenes/tank.tscn`, kliknij węzeł **Turret** i zmieniaj wartości w panelu **Inspector** (np. **Kąty działa → Max Elevation Deg**).

## Jak uruchomić (Windows)

1. Pobierz Godot 4.8 ze strony https://godotengine.org/download/windows/ (przycisk **Godot Engine**, nie **.NET**). Rozpakuj plik ZIP i uruchom `Godot_v4.8-stable_win64.exe`.
2. Pobierz projekt: na stronie repozytorium kliknij zielony przycisk **Code**, potem **Download ZIP**, i rozpakuj go.
3. W oknie Godota kliknij **Import**, wskaż plik `project.godot` w rozpakowanym folderze i kliknij **Import** (lub **Import & Edit**).
4. Gdy otworzy się edytor, naciśnij **F5** albo trójkąt ▶ w prawym górnym rogu.

## Pobieranie nowych zmian (GitHub Desktop)

Projekt jest sklonowany przez GitHub Desktop. Żeby pobrać nowe zmiany: w GitHub Desktop kliknij **Fetch origin**, a potem **Pull origin**. Godot sam zauważy zmienione pliki. Jeśli zapyta o ponowne wczytanie, wybierz **Reload**.

## Jak podmienić model czołgu

Model leży w `models/Czolg_1.glb`. Żeby go zaktualizować: wyeksportuj z Blendera nowy plik o tej samej nazwie prosto do folderu `models` w projekcie (zastąp stary). W GitHub Desktop wpisz krótki opis w polu **Summary** (np. „Nowy model”), kliknij **Commit**, a potem **Push origin**.

Gra szuka w modelu obiektów o tych nazwach:

- `Kolo L 1` … `Kolo L 4` (lewa burta) i `Kolo R 1` … `Kolo R 4` (prawa burta), licząc od przodu. Środek (origin) każdego koła musi być w jego osi.
- `Hull` – kadłub. Z jego kształtu powstaje bryła zderzeń.
- `Caly APFSDS`, `Luska`, `pocisk APFSDS` – w grze są ukryte.

Przód wozu to oś -Y w Blenderze.

## Kolory

Kolory i tekstury nadane w Blenderze trafiają do gry bez zmian.

Części, które w Blenderze nie mają żadnego materiału, gra maluje sama według nazwy, żeby nic nie zostało białe:

| Początek nazwy części | Kolor w grze |
|---|---|
| `Kolo` | czarna opona, oliwkowa felga |
| `Zawieszenie`, `Granat Dymny`, `Stacja Meteo`, `Chlodnic…`, `Haki` | ciemny metal |
| `Antena`, `Czujniki laseru`, `Dalmierz` | czarny |
| `Swiatlo rear` | czerwony |
| `Swiatlo` | szkło |
| wszystko inne | oliwkowy pancerz |

Jeśli w Blenderze nazwiesz materiał jak w tabeli poniżej, niepomalowane części tego typu dostaną ten sam materiał. Wystarczy np. pomalować sam kadłub materiałem **Pancerz**, a wieża, lufa, włazy i felgi kół dostaną ten sam kolor.

| Nazwa materiału w Blenderze | Gdzie trafia sama |
|---|---|
| **Pancerz** | wszystkie części spoza listy niżej + felgi kół |
| **Guma** | opony kół |
| **Metal** | zawieszenie, granaty dymne, stacja meteo, chłodnice, haki |
| **Czarny** | anteny, czujniki laseru, dalmierz |
| **Szklo** | światła przednie |
| **Czerwony** | światła tylne |

Materiał z Blendera o nazwie **Termowizja** gra zamienia na swoje szkło kamery termowizyjnej (ciemne, lustrzane, z fioletowo-zielonym połyskiem). Tego efektu nie da się przenieść z Blendera.

## Ustawienia jazdy

Wszystkie liczby (moc, prędkości, sztywność sprężyn, tłumienie, przyczepność, szybkość skrętu) da się zmienić bez programowania: w Godocie otwórz `scenes/tank.tscn`, kliknij węzeł **Tank** i zmieniaj wartości w panelu **Inspector** po prawej. Po najechaniu myszką na nazwę pojawia się opis po polsku.

## Pliki

| Plik | Co zawiera |
|---|---|
| `scripts/tank.gd` | fizyka wozu: zawieszenie, napęd, opony, skręt burtowy |
| `scripts/chase_camera.gd` | kamera za wozem |
| `scripts/hud.gd` | licznik prędkości |
| `scripts/turret.gd` | wieża, działo i stabilizacja |
| `scripts/weapon/` | strzelanie: działo, pocisk ze smugą, łuski, efekty |
| `scripts/turret_grouping.gd` | samo przypinanie części do wieży |
| `scripts/gunner_sight.gd` | celownik działonowego |
| `scripts/vehicle_paint.gd` | malowanie części, które nie mają koloru z Blendera |
| `materials/` | materiały (kolory) wozu |
| `scenes/main.tscn` | główna scena gry |
| `scenes/tank.tscn` | wóz (model + fizyka) |
| `scenes/test_track.tscn` | mapa testowa |
| `tests/drive_test.gd` | automatyczny test jazdy (dla programisty) |
| `tests/camera_test.gd` | automatyczny test kamery (dla programisty) |
| `tests/paint_test.gd` | automatyczny test malowania (dla programisty) |
| `tests/turret_test.gd` | automatyczny test wieży i celownika (dla programisty) |

Testy uruchamia się bez okna:

```
godot --headless --path . --fixed-fps 120 res://tests/drive_test.tscn
godot --headless --path . --fixed-fps 60 res://tests/camera_test.tscn
godot --headless --path . res://tests/paint_test.tscn
godot --headless --path . --fixed-fps 120 res://tests/turret_test.tscn
```
