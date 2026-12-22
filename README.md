# IronWheel

Gra o kołowych wozach bojowych, które projektujesz w Blenderze. Silnik: **Godot 4.8** (zwykła wersja, nie .NET).

## Co już działa

- Jazda wozem 8x8 z napędem na wszystkie koła: 33 t, 550 kW (ok. 750 KM), do 95 km/h do przodu i 40 km/h do tyłu.
- Skręt burtowy jak w AMX-10RC: żadne koło nie skręca, wóz obraca się różnicą prędkości lewej i prawej burty. Na postoju obraca się w miejscu (ok. 30°/s).
- Każde z 8 kół ma własną sprężynę i amortyzator. Koła podnoszą się o 15 cm i opadają o 20 cm względem pozycji z modelu, i kręcą się zgodnie z jazdą.
- Kamera jedzie za wozem. Myszą można ją obracać wokół wozu i przybliżać (np. żeby obejrzeć pracę kół z bliska).
- Kolory wozu: oliwkowy pancerz, czarne opony z oliwkowymi felgami, ciemne metalowe części, szkło świateł, czerwone światła tylne. Szyby termowizji (fioletowe) po zaznaczeniu ich w Blenderze.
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

Strzałki są zarezerwowane dla wieży (następny etap).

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

Gra maluje wóz sama, według nazw części w modelu:

| Początek nazwy części | Materiał |
|---|---|
| `Kolo` | Kolo (czarna opona, oliwkowa felga) |
| `Zawieszenie`, `Granat Dymny`, `Stacja Meteo`, `Chlodnic…`, `Haki` | Metal |
| `Antena`, `Czujniki laseru`, `Dalmierz` | Czarny |
| `Swiatlo rear` | Czerwony |
| `Swiatlo` | Szklo |
| wszystko inne | Pancerz |

Żeby pomalować tylko wybrane ściany (np. szybę peryskopu), nadaj im w Blenderze materiał o jednej z nazw: **Pancerz**, **Metal**, **Czarny**, **Guma**, **Szklo**, **Czerwony**, **Termowizja**, **Kolo**. Gra podmieni go na swój materiał o tej nazwie. Materiały o innych nazwach gra pomija.

Kolor każdego materiału zmienisz w Godocie: otwórz plik z folderu `materials` (np. `pancerz.tres`) i zmień kolor w panelu **Inspector** (**Albedo → Color** albo **Shader Parameters**).

## Ustawienia jazdy

Wszystkie liczby (moc, prędkości, sztywność sprężyn, tłumienie, przyczepność, szybkość skrętu) da się zmienić bez programowania: w Godocie otwórz `scenes/tank.tscn`, kliknij węzeł **Tank** i zmieniaj wartości w panelu **Inspector** po prawej. Po najechaniu myszką na nazwę pojawia się opis po polsku.

## Pliki

| Plik | Co zawiera |
|---|---|
| `scripts/tank.gd` | fizyka wozu: zawieszenie, napęd, opony, skręt burtowy |
| `scripts/chase_camera.gd` | kamera za wozem |
| `scripts/hud.gd` | licznik prędkości |
| `scripts/vehicle_paint.gd` | malowanie wozu według nazw części |
| `materials/` | materiały (kolory) wozu |
| `scenes/main.tscn` | główna scena gry |
| `scenes/tank.tscn` | wóz (model + fizyka) |
| `scenes/test_track.tscn` | mapa testowa |
| `tests/drive_test.gd` | automatyczny test jazdy (dla programisty) |
| `tests/camera_test.gd` | automatyczny test kamery (dla programisty) |
| `tests/paint_test.gd` | automatyczny test malowania (dla programisty) |

Testy uruchamia się bez okna:

```
godot --headless --path . --fixed-fps 120 res://tests/drive_test.tscn
godot --headless --path . --fixed-fps 60 res://tests/camera_test.tscn
godot --headless --path . res://tests/paint_test.tscn
```
