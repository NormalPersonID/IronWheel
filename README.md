# IronWheel

Gra o kołowych wozach bojowych, które projektujesz w Blenderze. Silnik: **Godot 4.8** (zwykła wersja, nie .NET).

Agenci AI i programiści: zacznijcie od [AGENTS.md](AGENTS.md) i [docs/ETAPY.md](docs/ETAPY.md).

## Co już działa

- Jazda wozem 8x8 z napędem na wszystkie koła: 33 t, 550 kW (ok. 750 KM), do 95 km/h do przodu i 40 km/h do tyłu.
- Skręt burtowy jak w AMX-10RC: żadne koło nie skręca, wóz obraca się różnicą prędkości lewej i prawej burty. Na postoju obraca się w miejscu (ok. 30°/s).
- Każde z 8 kół ma własną sprężynę i amortyzator. Koła podnoszą się o 15 cm i opadają o 20 cm względem pozycji z modelu, i kręcą się zgodnie z jazdą.
- Kamera jedzie za wozem. Myszą można ją obracać wokół wozu i przybliżać (np. żeby obejrzeć pracę kół z bliska).
- Kolory z Blendera są przenoszone do gry. Części bez koloru gra maluje sama (oliwkowy pancerz, czarne opony, ciemny metal).
- Mapa testowa: progi, kłody, kamienie, rampa z platformą, skocznia, podjazd 22° i zbocze 15°, 4 cele na 200–900 m.
- Wieża (32°/s) i działo (51°/s) ze stabilizacją dwuosiową. Gra sama przypina części modelu do wieży.
- Celownik działonowego z ekranem jak w prawdziwym wozie: zoom 2x–20x, termowizja (zielony obraz, ciepłe cele świecą), precyzyjne celowanie myszą.
- Strzelanie z działa 75 mm pociskami APFSDS: prawdziwy lot pocisku ze smugą, odrzut, wyrzut łuski przez klapę na wieży, 70 nabojów.
- Realistyczne efekty: ogień z lufy, dym objętościowy (kłębi się, unosi, płynie z wiatrem, opływa wozy), kurz z ziemi, iskry i dym przy trafieniu w pancerz, ziemia przy trafieniu w grunt. Każdy strzał wygląda inaczej.
- Dym można postawić w dowolnym miejscu na mapie (węzeł **SmokeSource**, opis w [docs/DYM.md](docs/DYM.md)).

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

Projekt jest sklonowany przez GitHub Desktop. Żeby pobrać nowe zmiany:

1. Zamknij Godota (inaczej może nadpisać pobrane pliki swoimi).
2. W GitHub Desktop kliknij **Fetch origin**, a potem **Pull origin**.
3. Otwórz Godota. Jeśli zapyta o ponowne wczytanie plików, wybierz **Reload**.

Jeśli GitHub Desktop pokaże błąd „Unable to pull when changes are present” (Godot sam zmienił jakieś pliki), wybierz w menu **Branch** → **Discard all changes...**, potwierdź przyciskiem **Discard changes** i kliknij **Pull origin** jeszcze raz. Używaj Godota **4.8**: starsza wersja zmienia pliki projektu przy każdym otwarciu.

## Jak podmienić model czołgu

Model leży w `models/Czolg_1.glb`. Żeby go zaktualizować: wyeksportuj z Blendera nowy plik o tej samej nazwie prosto do folderu `models` w projekcie (zastąp stary). W GitHub Desktop wpisz krótki opis w polu **Summary** (np. „Nowy model”), kliknij **Commit**, a potem **Push origin**.

Gra szuka w modelu obiektów o tych nazwach:

- `Kolo L 1` … `Kolo L 4` (lewa burta) i `Kolo R 1` … `Kolo R 4` (prawa burta), licząc od przodu. Środek (origin) każdego koła musi być w jego osi.
- `Hull` – kadłub. Z jego kształtu powstaje bryła zderzeń.
- `Turret 1` – dolna część wieży (obrót w lewo i prawo), origin w środku pierścienia wieży.
- `Turret 2` – górna część z działem (obrót w górę i w dół), origin na osi czopów działa.
- `Lufa`, `Peryskop gunnera`, `Peryskop Dowodcy`.
- `Otwierana czescz od wyrzucania lusek` – klapa komory łusek, origin na zawiasie.
- `Caly APFSDS`, `Luska`, `pocisk APFSDS` – w grze są ukryte. `Luska` i `pocisk APFSDS` są kopiowane jako wyrzucana łuska i lecący pocisk.
- `Granat Dymny` – granaty w wyrzutniach (będą strzelać w etapie 7).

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

## Wiatr i dym

Wiatr ustawiasz w `scenes/test_track.tscn`: kliknij węzeł **Wind** i zmień w panelu **Inspector** **Speed Mps** (siła w m/s, 0 = bez wiatru) i **Direction Deg** (kierunek, w który wieje). Dym, kurz i dym ze strzałów płyną z tym wiatrem. Jak postawić własny dym (np. dymiący wrak), opisuje [docs/DYM.md](docs/DYM.md).

## Ustawienia jazdy

Wszystkie liczby (moc, prędkości, sztywność sprężyn, tłumienie, przyczepność, szybkość skrętu) da się zmienić bez programowania: w Godocie otwórz `scenes/tank.tscn`, kliknij węzeł **Tank** i zmieniaj wartości w panelu **Inspector** po prawej. Po najechaniu myszką na nazwę pojawia się opis po polsku.

## Pliki

| Plik | Co zawiera |
|---|---|
| `scripts/tank.gd` | fizyka wozu: zawieszenie, napęd, opony, skręt burtowy |
| `scripts/chase_camera.gd` | kamera za wozem |
| `scripts/hud.gd` | licznik prędkości i stan działa |
| `scripts/turret.gd`, `scripts/turret_grouping.gd` | wieża, działo, stabilizacja i samo przypinanie części do wieży |
| `scripts/gunner_sight.gd`, `scripts/sight_display.gd` | celownik działonowego: zoom, termowizja, ekran |
| `scripts/weapon/` | strzelanie: działo, pocisk ze smugą, łuski, efekty strzału i trafienia |
| `scripts/effects/` | dym objętościowy i węzeł **SmokeSource** ([docs/DYM.md](docs/DYM.md)) |
| `scripts/environment/wind.gd` | wiatr (węzeł **Wind** na mapie) |
| `scripts/vehicle_paint.gd` | malowanie części, które nie mają koloru z Blendera |
| `materials/`, `shaders/` | materiały i shadery (wóz, termowizja, dym, ogień, ziemia) |
| `scenes/main.tscn` | główna scena gry |
| `scenes/tank.tscn` | wóz (model, fizyka, wieża, działo) |
| `scenes/test_track.tscn` | mapa testowa z celami i wiatrem |
| `tests/` | automatyczne testy (dla programisty): jazda, kamera, kolory, wieża i celownik, strzelanie, dym |
| `docs/ETAPY.md` | co zrobiono w każdym etapie i co dalej |

Testy uruchamia programista albo agent poleceniem `tools/run_tests.sh` (Linux, bez okna gry). Opis jest w [AGENTS.md](AGENTS.md).
