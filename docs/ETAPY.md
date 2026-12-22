# Dziennik etapów

Każdy etap to osobna gałąź i osobny Pull Request do `main`. Etap scala się dopiero po potwierdzeniu użytkownika (zasady pracy są w [AGENTS.md](../AGENTS.md)).

| Etap | Stan | Gałąź | PR |
|---|---|---|---|
| 1. Jazda 8x8 i zawieszenie | scalony | `etap-1-jazda` | #2 |
| 2. Kamera obracana myszą | scalony | `etap-2-kamera` | #3 |
| 3. Kolory | scalony | `etap-3-kolory` | #4 |
| 4. Wieża, celownik, stabilizacja | **czeka na test użytkownika** | `etap-4-wieza` | #5 |
| 5. Ekran celownika, termowizja, zoom, cele | **czeka na test użytkownika** (zbudowany na etapie 4) | `etap-5-celownik` | #7 |

---

## Etap 1: jazda 8x8 i zawieszenie (PR #2)

**Wymagania użytkownika:** 33 t, 95 km/h, napęd na 8 kół, obrót w miejscu jak w AMX-10RC (żadne koło nie skręca), praca kół góra-dół z amortyzacją. Przód modelu to −Y w Blenderze.

**Decyzje:**
- Moc 550 kW (ok. 750 KM). Użytkownik jej nie podał, więc to założenie.
- Prędkość do tyłu 40 km/h.
- Fizyka jest własna, na RigidBody3D, a nie na VehicleBody3D, bo VehicleBody3D słabo radzi sobie z obrotem w miejscu.
- Koło to walec przesuwany w dół (a nie cienki promień), dzięki czemu łagodnie wjeżdża na przeszkody.
- Skok koła: +15 cm / −20 cm. Nad oponą jest w modelu 16,4 cm wolnego miejsca do kadłuba, więc koło nie zahacza.
- Bryłą zderzeń kadłuba jest otoczka siatki `Hull` (ze skośnym przodem). Z pudełkiem wóz zatrzymywał się na kłodach.

**Wyniki testu (`tests/drive_test.tscn`):**
- 0–50 km/h w 8,1 s, prędkość maksymalna 94,8 km/h, do tyłu 40 km/h,
- hamowanie z 90 km/h na 51 m,
- obrót w miejscu 29°/s,
- skręt przy 60 km/h po promieniu 48 m, przy 90 km/h po promieniu 126 m,
- wjeżdża na podjazd 22°, nie zsuwa się na postoju na zboczu 15°.

---

## Etap 2: kamera obracana myszą (PR #3)

- Prawy przycisk myszy + ruch obraca kamerę wokół wozu (względem kadłuba, więc ustawiona z boku zostaje z boku podczas jazdy). Kółko przybliża i oddala (3,5–40 m), C wraca za wóz.
- Kamera nie wchodzi pod ziemię ani w przeszkody (promień od wozu do kamery).
- Test: `tests/camera_test.tscn`.

---

## Etap 3: kolory (PR #4)

- Użytkownik maluje wóz w Blenderze materiałami (bez UV, jednolite kolory). Kolory z Blendera trafiają do gry bez zmian.
- Części bez materiału gra maluje według nazw (`PART_RULES` w `scripts/vehicle_paint.gd`).
- Materiał `Termowizja` z Blendera jest zamieniany na shader szkła kamery termowizyjnej (`shaders/thermal_glass.gdshader`): ciemny, lustrzany, fioletowy, a pod kątem zielonkawy.
- Rozpoznawanie biało-zastępczego materiału Godota: biały, bez tekstury, nazwa `<nazwa siatki>_<liczba>` (`VehiclePaint._is_placeholder`).
- Wskazówki dla użytkownika do malowania w Blenderze: materiał na cały obiekt, potem **Ctrl+L** i **Link Materials** na wiele obiektów, a dla fragmentu w trybie edycji klawisz **L** nad kawałkiem i przycisk **Assign**. Szybki peryskopów to osobne kawałki siatki.
- Test: `tests/paint_test.tscn`.

---

## Etap 4: wieża, celownik działonowego i stabilizacja (PR #5, w toku)

**Wymagania użytkownika:**
- Strzałki ← → obracają wieżę z prędkością 32°/s, a ↑ ↓ podnoszą działo z prędkością 51°/s. Sterowanie ma być celowo „niedokładne”, jak w prawdziwym wozie.
- X przełącza na celownik działonowego z dużym „+”.
- W celowniku przytrzymanie prawego przycisku myszy daje precyzyjne celowanie: im dalej odsunięta mysz, tym szybciej, ale wciąż wolniej niż strzałkami.
- Stabilizacja dwuosiowa.

**Jak to działa:**
- `scripts/turret.gd` (węzeł `Turret` w `scenes/tank.tscn`) obraca `Turret 1` wokół lokalnej osi Y, a `Turret 2` wokół lokalnej osi X. Origin obu części leży już w modelu na osiach.
- Strzałki rozpędzają napęd w 0,2 s, przez co sterowanie jest mniej dokładne. Kąty działa wynoszą +12°/−8° i użytkownik może je zmienić w Inspectorze.
- Stabilizacja: zadany kierunek jest w świecie i serwo z ograniczeniem prędkości napędów goni go (sprzężenie w przód plus wzmocnienie 12/s). Po przycięciu do zakresu działa zadany kierunek też jest przycinany, więc nie ucieka za ogranicznik.
- `scripts/turret_grouping.gd` przy starcie sam przypina części do wieży: łańcuch stykających się części, styk sprawdzany przez Jolt (otoczka części kontra trimesh pozostałych), margines rosnący od 2 do 25 cm. Wynik zgadza się z analizą geometrii modelu: 92 części na górnej wieży, 3 na dolnej (peryskopy i maszt meteo). Części połączone już w Blenderze zostają bez zmian.
- `scripts/gunner_sight.gd` (węzeł `HUD/GunnerSight` w `scenes/main.tscn`) obsługuje przełączanie X, rysuje krzyż i wskaźnik odsunięcia myszy i ustawia `Turret.fine_aim`. Kamera celownika jest tworzona w kodzie jako dziecko `Turret 2`, przy przodzie `Peryskop gunnera`, i patrzy wzdłuż lufy. Własny wóz jest na warstwie obrazu 20, której kamera celownika nie pokazuje, więc przy opuszczonym dziale nic nie zasłania widoku (zgłoszenie użytkownika). Cień wozu zostaje.

**Wyniki testu (`tests/turret_test.tscn`):**
- 2 s strzałki to obrót o 64,0°,
- ogranicznik +12° działa,
- przy obrocie kadłuba w miejscu działo zbacza najwyżej o 0,04°,
- precyzyjne celowanie przez 2 s daje 16,0°,
- celownik patrzy wzdłuż lufy.

**Historia:**
- Pierwsza wersja wymagała ręcznego łączenia części w Blenderze i użytkownik zgłosił, że wieża nie obraca się razem z górną częścią. Dlatego powstało automatyczne przypinanie.
- Użytkownik zgłosił, że górne wyrzutnie granatów nie jadą z wieżą. Na modelu z GitHuba były przypięte poprawnie, więc problem był prawdopodobnie w modelu częściowo połączonym w Blenderze (zostały po pierwszej instrukcji). Poprawka: części połączone już w Blenderze też służą za „zaczep” dla luźnych części, a luźna część wisząca nad kadłubem w zasięgu wieży trafia do wieży. Gra wypisuje w panelu Output, ile części przypięła (dla obecnego modelu: 92 do górnej, 3 do dolnej).

---

## Etap 5: ekran celownika, termowizja, zoom i cele (PR #7, w toku)

**Wymagania użytkownika:** bardziej zaawansowany krzyż w stylu Abramsa, ale z „+” zamiast kwadratu. Czarna obudowa ekranu z przyciskami-wskaźnikami (amunicja, stabilizacja, termowizja, zoom). Termowizja zielona, w gorszej jakości, z poziomymi liniami. Na mapie cele, które w termowizji świecą ciepłem. Zoom kółkiem myszy (najpierw 4x–12x, potem na prośbę użytkownika 2x–20x).

**Jak to działa:**
- `scripts/gunner_sight.gd` zawiera logikę: X włącza celownik, N termowizję, kółko zmienia zoom według listy `zoom_levels` (2, 3, 4, 5, 6, 8, 10, 12, 14, 16, 18, 20x, płynnie; 4x–12x było za mocno przybliżone na start), prawy przycisk włącza precyzyjne celowanie. Przybliżenie M oznacza pole widzenia `2·atan(tan(70°/2)/M)`.
- Przełączanie termowizji trwa ok. 1 s (parametr `glitch` w shaderze ekranu, przebieg w `GunnerSight._update_thermal_switch`). Przez 0,25 s płynnie narastają zakłócenia, przy pełnych zakłóceniach obraz się przełącza, a od 0,6 s zakłócenia płynnie znikają. Zakłócenia to śnieżenie z jaśniejszymi pasami szumu, jak w FNAF. Użytkownik nie chce, żeby obraz się trząsł ani przesuwał, więc w efekcie nie ma przesunięć obrazu.
- `scripts/sight_display.gd` rysuje ekran: obudowę, przyciski (u góry amunicja, stabilizacja, termowizja i zoom, z prawej kąty wieży i działa oraz odległość), krzyż (+, poziome linie z podziałką, pionowe słupki, 4 narożniki) i odczyty. Ekran ma proporcje 4:3 i zajmuje 80% wysokości okna.
- `shaders/sight_screen.gdshader` (węzeł `HUD/GunnerSight/Screen`, ColorRect na `SCREEN_TEXTURE`) obrabia obraz. W dzień przyciemnia tylko brzegi. W termowizji daje zielony obraz z grubszymi pikselami, lekkim rozmyciem, liniami poziomymi, przesuwającymi się pasami i szumem.
- Ciepło: `shaders/heat.gdshader` jest nakładany jako `material_overlay` i dodaje jasność tylko wtedy, gdy globalny parametr `thermal_view` = 1 (zdefiniowany w `project.godot`, sekcja `[shader_globals]`). Termowizja podmienia też środowisko kamery celownika na ciemne, „zimne” tło z poświatą (glow).
- Cele: `scenes/target_vehicle.tscn` to prosta sylwetka wozu (kadłub, gąsienice, wieża, lufa i gorący silnik). Na mapie stoją 4 cele w `TestTrack/Targets`: 200, 400, 650 i 900 m przed startem.
- Amunicja na ekranie to na razie tylko napis „APFSDS”, a odległość pokazuje „----”. Strzelanie i dalmierz to przyszłe etapy.

**Test (`tests/turret_test.tscn`):** zoom 20x daje pole widzenia 4,01°, a 2x daje 38,6°. Zakłócenia narastają, przy szczycie obraz jest przełączony, po ok. 1 s znikają. N włącza i wyłącza termowizję. Na mapie są 4 cele. Shadery nie są kompilowane w trybie bez okna, więc wygląd sprawdza użytkownik.

---

## Pomysły na kolejne etapy (do ustalenia z użytkownikiem)

- Strzał APFSDS: modele pocisku, łuski i całego naboju są już w `Czolg_1.glb`. Do zrobienia balistyka, odrzut i wyrzut łuski.
- Kamera: użytkownik zapowiedział, że do kamery jeszcze wrócimy.
- Tekstury (kamuflaż, brud, przetarcia): wymaga UV w Blenderze albo programu typu InstaMAT.
- Kolejne wozy, mapa, dźwięki.
