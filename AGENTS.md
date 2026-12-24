# IronWheel: instrukcja dla agentów AI

Przeczytaj ten plik w całości, zanim cokolwiek zmienisz. Potem przeczytaj [docs/ETAPY.md](docs/ETAPY.md), gdzie jest zapisane, co już zrobiono, jakie decyzje podjęto, co jest w toku i jaki jest następny etap (etapy 1–7 scalone, teraz etap 8: dźwięki, gałąź `etap-8-dzwieki`). Dym i kurz opisuje [docs/DYM.md](docs/DYM.md).

## Projekt w skrócie

Gra o kołowych wozach bojowych w stylu War Thunder. Użytkownik projektuje własne wozy w Blenderze, a gra używa ich modeli. Silnik: **Godot 4.8**, język: **GDScript**, fizyka: **Jolt**, 120 kroków fizyki na sekundę, włączona interpolacja fizyki.

Obecny wóz to 8x8 z wieżą oscylacyjną: 33 t, 95 km/h, skręt burtowy jak w AMX-10RC.

## Użytkownik: tak z nim pracuj

- **Pisze po polsku i słabo czyta po angielsku.** Odpowiadaj po polsku. Teksty w grze, README i komentarze w kodzie też są po polsku.
- **Nie jest programistą.** Każde polecenie podawaj krok po kroku: co kliknąć, gdzie i czego się spodziewać. Pracuje na Windowsie.
- **Nie zna Gita.** Używa GitHub Desktop: **Fetch origin**, potem **Pull origin**, a gałąź zmienia przyciskiem **Current branch**. Do plików dawaj linki w postaci `https://github.com/NormalPersonID/IronWheel/blob/<gałąź>/<ścieżka>`.
- **Zna Blendera (5.x).** Model eksportuje jako glTF Binary do `models/Czolg_1.glb` i wysyła przez GitHub Desktop.
- **Chce skończonej pracy, a nie półśrodków.** Funkcja ma działać od razu po pobraniu. Jeśli coś wymaga pracy w Blenderze, najpierw sprawdź, czy da się to zrobić automatycznie w grze.
- **Nie lubi długich pobocznych analiz.** Jeśli coś zajmuje dużo czasu, a nie jest konieczne (np. wyliczanie limitów, które użytkownik ustawi sam w kilka sekund), zapytaj albo przyjmij rozsądną wartość domyślną, którą da się zmienić w Inspectorze.
- **Nie mieszaj w jednej odpowiedzi tego, co robi gra, z instrukcjami do Blendera.** To go myli. Jasno pisz, co robi gra sama, a co musi zrobić on.

## Sposób pracy: etapy

1. Każdy etap to osobna gałąź `etap-N-krotka-nazwa` od `main` i osobny Pull Request do `main`.
2. Użytkownik testuje gałąź u siebie (w GitHub Desktop: **Current branch**, potem wybór gałęzi). **Scalaj do `main` dopiero, gdy potwierdzi, że działa.**
3. Poprawka do zakończonego etapu to nowa gałąź `poprawka-<obszar>-<opis>` od `main`. Nie dopisuj jej do gałęzi innego etapu.
4. Po scaleniu etapu dopisz go w [docs/ETAPY.md](docs/ETAPY.md): co zrobiono, numer PR, wyniki testów, znane problemy.
5. Nigdy nie wysyłaj zmian prosto do `main`.
6. Przed każdym wysłaniem uruchom testy (`tools/run_tests.sh`). Wszystkie muszą przejść.

Gałąź `driving-physics` jest archiwalna, bo jej zawartość została podzielona na etapy 1–4. Nie pracuj na niej.

## Układ repozytorium

| Ścieżka | Co zawiera |
|---|---|
| `project.godot` | ustawienia projektu, mapa klawiszy (akcje niżej) |
| `models/Czolg_1.glb` | model wozu z Blendera (podmienia go użytkownik) |
| `scenes/main.tscn` | scena gry: mapa, wóz, kamera, HUD |
| `scenes/tank.tscn` | wóz: `Tank` (RigidBody3D) → `Model`, `HullCollision`, `TurretCollision`, `Paint`, `Turret` (etap 4), `MainGun` (etap 6), `SmokeLauncher` (etap 7), `VehicleAudio` (etap 8) |
| `scenes/test_track.tscn` | mapa testowa (progi, kłody, kamienie, rampy, skocznia, podjazd 22°, zbocze 15°) |
| `scripts/tank.gd` | fizyka jazdy: zawieszenie, opony, napęd, skręt burtowy |
| `scripts/chase_camera.gd` | kamera za wozem, obracana myszą |
| `scripts/vehicle_paint.gd` | malowanie części, które nie mają materiału z Blendera |
| `scripts/hud.gd` | licznik prędkości |
| `scripts/turret.gd`, `scripts/turret_grouping.gd` | wieża i samo przypinanie części do wieży (etap 4) |
| `scripts/gunner_sight.gd`, `scripts/sight_display.gd` | celownik: logika (zoom, termowizja) i rysowanie ekranu (etap 5) |
| `scenes/target_vehicle.tscn`, `shaders/heat.gdshader` | cel z ciepłem widocznym w termowizji (etap 5) |
| `scripts/weapon/main_gun.gd`, `projectile.gd`, `spent_casing.gd`, `weapon_effects.gd`, `shaders/tracer_trail.gdshader` | działo 75 mm: strzał, pocisk ze smugą, łuski, efekty (etap 6) |
| `scripts/effects/smoke_field.gd`, `scripts/effects/smoke_gpu.gd`, `shaders/smoke/smoke_sim.glsl`, `shaders/smoke/smoke_render.gdshader` | dym objętościowy: obszar dymu, jego zasoby na karcie graficznej, symulacja gazu (shader obliczeniowy) i rysowanie promieniami (etap 6, opis w [docs/DYM.md](docs/DYM.md)) |
| `scripts/weapon/smoke_launcher.gd`, `scripts/weapon/smoke_grenade.gd` | granaty dymne: wyrzutnie, tryby i salwy, lot i rozerwanie granatu, płonący fosfor (etap 7) |
| `scripts/audio/sound_library.gd`, `scripts/audio/vehicle_audio.gd`, `sounds/` | dźwięki: wczytywanie plików z `sounds/` (albo dźwięki zastępcze z kodu), szyna „Swiat” z przytłumieniem w celowniku, silnik, opony, zawieszenie, uderzenia, napędy wieży (etap 8, lista plików w `sounds/README.md`) |
| `scripts/effects/smoke_source.gd` | węzeł `SmokeSource`: dym w dowolnym miejscu sceny, ustawiany w Inspectorze |
| `shaders/effects/flash.gdshader` | błysk ognia (wylot lufy, trafienie) z kształtem z szumu, każdy inny (etap 6) |
| `scripts/environment/wind.gd` | węzeł `Wind` na mapie: wiatr dla dymu i kurzu (globalny parametr shaderów `wind_velocity`) |
| `tools/capture/effects_capture.gd` | zrzut ekranu efektów strzału, opis w „Testy” |
| `materials/*.tres`, `shaders/*.gdshader` | materiały gry (pancerz, koło, termowizja, ...), siatka ziemi |
| `tests/*.tscn` + `.gd` | automatyczne testy uruchamiane bez okna |
| `tools/run_tests.sh` | uruchamia wszystkie testy, sam pobiera Godota 4.8 |
| `tools/model_preview.py` | lista części modelu i podgląd PNG z kilku stron (do oglądania modelu bez GPU) |
| `docs/ETAPY.md` | dziennik etapów: co zrobiono, decyzje, znane problemy, następny etap, pomysły |
| `docs/DYM.md` | dym objętościowy: jak go używać (węzeł i kod) i jak działa |

`scenes/test_track.tscn` i `materials/*.tres` zostały raz wygenerowane skryptem. Teraz edytuje się je normalnie.

## Układ współrzędnych i nazwy w modelu

- W Godocie przód wozu to **+Z**, lewa burta to **+X**, góra to **+Y**. W Blenderze przód to **−Y**. Import glTF robi tę zamianę sam.
- Model jest w prawdziwych metrach: kadłub ma 7,37 m długości, koła 1,25 m średnicy.
- Kod szuka części po nazwach:
  - `Kolo L 1` … `Kolo L 4` i `Kolo R 1` … `Kolo R 4`: koła, liczone od przodu. Origin musi być w osi koła.
  - `Hull`: kadłub. Z jego otoczki powstaje bryła zderzeń.
  - `Turret 1`: dolna część wieży, obrót lewo-prawo. Origin na pionowej osi wieży, czyli w środku pierścienia (x=0, z=0,202).
  - `Turret 2`: górna część z działem, obrót góra-dół. Origin na osi czopów (y=2,142, z=0,202).
  - `Lufa`, `Peryskop gunnera` (przy nim stoi kamera celownika), `Peryskop Dowodcy`.
  - `Caly APFSDS`, `Luska`, `pocisk APFSDS`: amunicja leżąca nad wozem. W grze jest ukryta. `Luska` i `pocisk APFSDS` są kopiowane jako wyrzucana łuska i lecąca lotka (etap 6).
  - `Otwierana czescz od wyrzucania lusek`: klapa komory łusek na `Turret 2`, zawias na jej origin (przednia krawędź), obrót wokół osi X.
- Model nie ma hierarchii, wszystkie 177 części są osobno. Gra sama przypina części do wieży (`scripts/turret_grouping.gd`, etap 4).

## Jak działają systemy

**Jazda (`scripts/tank.gd`)**
- Wóz to RigidBody3D o masie 33 000 kg, środku masy (0; 0,4; 0) i stałej bezwładności. Tłumienie jest wyłączone, opór powietrza liczy skrypt.
- Koła są znajdowane po nazwie (wyrażenie `^Kolo\s*([LR])\s*(\d+)`). Każde koło to walec (promień 0,625 m, szerokość 0,36 m) przesuwany w dół od górnego ogranicznika. Daje to sprężynę 200 kN/m, tłumienie 22/32 kN·s/m i odbój. Skok koła: +15 cm / −20 cm. Na postoju koło stoi tam, gdzie w modelu.
- Opona: model poślizgu. Siła wynosi `przyczepność × nacisk × min(poślizg, 1)` i działa przeciwnie do wektora poślizgu, przy czym `ref = 0,15 + 0,08·|v|`.
- Każda burta ma jedną prędkość kół, liczoną w 12 podkrokach na krok fizyki (inaczej obliczenia są niestabilne). Moc silnika (550 kW) jest wspólna dla obu burt: hamowana burta oddaje moc zewnętrznej.
- Skręt: regulator prędkości obrotu. W miejscu i przy małej prędkości obraca się z prędkością 30°/s, przy dużej skręt jest ograniczony do 0,5 g przyspieszenia bocznego. Bez A/D wóz trzyma kierunek.
- Na postoju działa tarcie statyczne (sprężyste ugięcie opony), dzięki czemu wóz nie zsuwa się ze zbocza.
- Klawisz R stawia wóz na koła.

**Kamera (`scripts/chase_camera.gd`):** krąży wokół wozu względem kadłuba. Promień omijania przeszkód pomija warstwę fizyki 3 (drobiazgi, np. łuski). Prawy przycisk myszy obraca kamerę, kółko przybliża, C wraca za wóz. Kamera nie wchodzi pod ziemię. Właściwość `input_enabled` wyłącza celownik.

**Kolory (`scripts/vehicle_paint.gd`):**
- Materiały z Blendera zostają bez zmian.
- Materiał o nazwie `Termowizja` (albo `Kolo`) jest zamieniany na specjalny materiał gry.
- Części bez materiału (biały materiał zastępczy Godota) dostają kolor według reguł w `PART_RULES`. Jeśli w modelu jest materiał o nazwie z biblioteki (np. `Pancerz`), używają tego materiału.

**Wieża (etap 4, `scripts/turret.gd`, `scripts/turret_grouping.gd`, `scripts/gunner_sight.gd`):** opis jest w [docs/ETAPY.md](docs/ETAPY.md).

**Działo i efekty (etap 6, `scripts/weapon/`, `scripts/effects/`):** opis jest w [docs/ETAPY.md](docs/ETAPY.md), a dym w [docs/DYM.md](docs/DYM.md).
- Dym i kurz to symulacja gazu (`SmokeField`). Każdy nowy efekt z dymem (granaty, pożary, kurz spod kół) ma używać tego systemu, a nie własnych cząsteczek: węzeł `SmokeSource` albo `SmokeField.at(świat, punkt, środek_obszaru)` i `add_emitter({...})`. `at()` zwraca null bez RenderingDevice (np. testy bez okna), więc kod efektów musi to sprawdzać.
- Wszystko, co dotyka RenderingDevice, robi `SmokeGpu` przez `RenderingServer.call_on_render_thread`. Godot może renderować w osobnym wątku (u użytkownika tak było i dawało tysiące błędów `uniform_set_create`), więc: nie wywołuj RenderingDevice z głównego wątku, materiał dostaje `Texture3DRD` dopiero po `SmokeGpu.ready`, a przed zwolnieniem tekstur materiał przestaje ich używać. Sprawdzaj zmiany także z `--render-thread separate`.
- Programowy Vulkan (lavapipe) rysuje dym bardzo wolno (kilka sekund na klatkę przy kilku obszarach). Długie testy obciążeniowe z oknem rób krótkie (kilka strzałów) i z `timeout`.
- Plik `.glsl` ma kilka wersji (`#[versions]`, w kodzie potrzebna linia `#VERSION_DEFINES`). Po zmianie `.glsl` uruchom import (`godot --headless --path . --import`), bo uruchomienie ze `--script` nie importuje plików na nowo.
- Zasłona dymna z granatów ma osobne obszary `SmokeField` (`screen`, 80 × 20 × 80 m, komórka 0,55 m, najwyżej 3): zasłania termowizję (`thermal_block` w `smoke_render.gdshader`). Dym z działa w zasięgu zasłony trafia do jej obszaru (dwa nachodzące obszary rysują się jeden na drugim).
- Wiatr pochodzi z węzła `Wind` na mapie. Mapa bez tego węzła jest bezwietrzna.
- Własny ogień przy wylocie ma warstwę `Turret.OWN_VEHICLE_LAYER` (20), więc nie widać go w celowniku strzelającego.

**Akcje klawiszy (`project.godot`):**
- jazda: `drive_forward` W, `drive_backward` S, `turn_left` A, `turn_right` D, `brake` Spacja, `reset_vehicle` R,
- kamera: `camera_reset` C,
- wieża (od etapu 4): `turret_left` ←, `turret_right` →, `gun_up` ↑, `gun_down` ↓, `toggle_sight` X,
- działo (od etapu 6): `fire` F,
- granaty dymne (od etapu 7): `smoke_grenade` G (salwa), `smoke_mode` V (tryb PRZÓD/TYŁ), `smoke_range` B (zasięg 20/30/40/50 m),
- celownik (od etapu 5): `toggle_thermal` N; kółko myszy w celowniku zmienia zoom (obsługa w `gunner_sight.gd`, nie w mapie klawiszy).

## Testy

```
tools/run_tests.sh
```

Skrypt sam pobiera Godota 4.8 (do `../.ironwheel-cache`), importuje projekt i uruchamia każdy test z `tests/` bez okna. Każdy test wypisuje wyniki i na końcu `RESULT: PASS` albo `RESULT: FAIL`.

- `drive_test`: postój, przyspieszenie, prędkość maksymalna, hamowanie, jazda do tyłu, obrót w miejscu, skręty przy 30/60/90 km/h, progi, kłody, kamienie, rampa, skocznia, podjazd 22°, zbocze 15°.
- `camera_test`: obrót, przybliżenie, reset, kamera nad ziemią, kamera nie przyskakuje do łuski.
- `paint_test`: żadna część nie jest biała, reguły materiałów.
- `turret_test` (etap 4): szybkości, ogranicznik działa, stabilizacja, precyzyjne celowanie, celownik, przypięcie części.

- `gun_test` (etap 6): prędkość wylotowa, balistyka, trafienie celu, odrzut, klapa i łuski, szybkostrzelność, pusty magazynek.
- `grenade_test` (etap 7): liczba rur w każdej grupie wyrzutni, salwy w trybie PRZÓD (7, 7, 7, 5, 5, 5, 3, 3, 3, 1, 1, 1 granatów), przeładowanie 3 s, puste rury, odległość i wysokość rozerwania, tryb TYŁ (8 salw po 1 granacie, do tyłu).
- `audio_test` (etap 8): każdy dźwięk istnieje (plik albo zastępczy), silnik wyżej przy jeździe, brak uderzeń na postoju i przy hamowaniu, napęd wieży przy obrocie, uderzenie i zawieszenie po spadnięciu z 3 m, przytłumienie w celowniku.
- `smoke_test` (etap 6): bez karty graficznej `SmokeSource` i efekty trafień działają bez błędów i nie tworzą obszarów dymu.

Ważne ograniczenie: tryb bez okna (`--headless`) niczego nie rysuje i nie kompiluje shaderów. Do oglądania samego modelu służy `tools/model_preview.py` (potrzebuje `numpy` i `pillow`).

**Zrzuty ekranu bez karty graficznej.** Efekty i shadery da się obejrzeć, uruchamiając Godota z wirtualnym ekranem i programowym Vulkanem:

```
godot --path . --display-driver x11 --rendering-driver vulkan --fixed-fps 60 --resolution 640x360 \
      --script tools/capture/effects_capture.gd -- /tmp/muzzle.png muzzle
```

- **Użytkownik nie chce czekać na jedno polecenie po kilkanaście minut.** Zrzutów z dymem granatów rób jak najmniej (jeden na zmianę, mała rozdzielczość). `grenades` (5 s) trwa ok. 7 min przy 480x270 (`RES=480x270`), `grenades_front` (20 s) ok. 20 min. Zwykłe testy (`tools/run_tests.sh`) trwają ok. 1 min.
- Widoki: `grenades` (salwa granatów dymnych z tyłu i z boku wozu, 8 s), `grenades_front` (z przodu, 20 s), `grenades_thermal` (celownik w termowizji, salwa granatów przed celem), `muzzle` (bok wozu), `flash` (klatki 1–9: sam ogień), `chase` (zza wozu), `drive` (wóz wjeżdża w dym po strzale), `wind` (15 s z daleka: dym płynie z wiatrem), `orbit` (czas staje, kamera obiega dym), `source` (trzy węzły `SmokeSource`, bez strzału), `impact` (cel na 200 m), `ground` (trafienie w ziemię), `sight` (celownik, zoom 4x), `thermal` (celownik w termowizji). Wynik to jeden PNG z 6 klatkami po strzale (2, 5, 12, 30, 90, 240).
- Najpierw uruchom import (patrz wyżej), inaczej nowe shadery obliczeniowe mogą być nieaktualne.
- Potrzebny jest serwer X (Xvfb, np. `DISPLAY=:99`) i sterownik Vulkan lavapipe z Mesy (`mesa-vulkan-drivers`, `VK_ICD_FILENAMES` wskazuje jego plik `lvp_icd.json`). Jeden zrzut trwa 2–5 minut.
- Jeśli w piaskownicy nie ma roota: pobierz pakiety RPM/DEB (Xvfb, xkbcomp, mesa-vulkan-drivers i ich biblioteki), rozpakuj je do katalogu poza repo i ustaw `LD_LIBRARY_PATH`. Xvfb ma wpisaną na stałe ścieżkę do `xkbcomp`, więc trzeba mu podać `-xkbdir` i podmienić tę ścieżkę w pliku (albo zrobić dowiązanie w tym miejscu).
- Pomocnicze skrypty piaskownicy trzymaj poza repo (np. `../.tools`). Do repo nie dodawaj zrzutów ani bibliotek.
- W piaskownicy Kiro (Amazon Linux 2023) zadziałało: adresy pakietów z `dnf --setopt=logdir=/tmp --setopt=cachedir=/tmp/dnfcache repoquery -q --latest-limit 1 --location <pakiet>` (pakiety: `xorg-x11-server-Xvfb`, `mesa-vulkan-drivers`, `vulkan-loader`, `xkbcomp`, `xkeyboard-config`, `libXfont2`, `libXdmcp`, `libunwind`, `libglvnd`, `libglvnd-glx`, `libwayland-client`, `libxkbfile`, `libfontenc`, `libXcursor`, `libXinerama`), pobranie `curl`, rozpakowanie `rpm2cpio` i własnym czytnikiem cpio w Pythonie (nie ma programu `cpio`). W `lvp_icd.x86_64.json` trzeba wpisać pełną ścieżkę do `libvulkan_lvp.so`, a w pliku Xvfb podmienić `/usr/bin` na `/tmp/xkb` (z `xkbcomp` w tym katalogu). Każde polecenie działa w osobnej piaskownicy, więc Xvfb trzeba uruchamiać w tym samym poleceniu co Godota (procesy w tle giną po jego końcu).

W piaskownicy katalog domowy bywa tylko do odczytu. Skrypt ustawia dlatego `XDG_*_HOME` na katalog cache, bo bez tego Godot nie ma gdzie zapisywać danych.

## Znane problemy i drobiazgi

- Koła `Kolo R 1` i `Kolo R 2` są w modelu 19 cm dalej z przodu niż lewe. Użytkownik wie o tym i jeszcze nie zdecydował, czy to poprawi.
- `Zawieszenie 1` i `Zawieszenie 2` to jeden obiekt na burtę, więc nie ruszają się razem z kołami.
- Przy obrocie wieży do tyłu lufa przechodzi przez anteny. Prawdziwe anteny by się wtedy wygięły.
- Bryła zderzeń wieży to proste pudełko.
- Ostrzeżenie Jolt „job system exceeded the maximum number of jobs” pojawia się czasem przy starcie w trybie bez okna i jest nieszkodliwe.
