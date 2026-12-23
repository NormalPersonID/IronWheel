# Dziennik etapów

Każdy etap to osobna gałąź i osobny Pull Request do `main`. Etap scala się dopiero po potwierdzeniu użytkownika (zasady pracy są w [AGENTS.md](../AGENTS.md)).

| Etap | Stan | Gałąź | PR |
|---|---|---|---|
| 1. Jazda 8x8 i zawieszenie | scalony | `etap-1-jazda` | #2 |
| 2. Kamera obracana myszą | scalony | `etap-2-kamera` | #3 |
| 3. Kolory | scalony | `etap-3-kolory` | #4 |
| 4. Wieża, celownik, stabilizacja | scalony | `etap-4-wieza` | #5 |
| 5. Ekran celownika, termowizja, zoom, cele | scalony | `etap-5-celownik` | #7 |
| 6. Strzelanie APFSDS 75 mm | **czeka na test użytkownika** | `etap-6-strzelanie` | #8 |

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

## Etap 4: wieża, celownik działonowego i stabilizacja (PR #5)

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

## Etap 5: ekran celownika, termowizja, zoom i cele (PR #7)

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

## Etap 6: strzelanie z działa 75 mm pociskami APFSDS (PR #8, w toku)

**Wymagania użytkownika:**
- strzał klawiszem F, pociski APFSDS z działa 75 mm z prędkością wylotową jak w RDF/LT,
- smuga za pociskiem, prawdziwa trajektoria i dobre efekty,
- 70 nabojów w magazynku na wieży,
- wyrzut łusek z komory na górze `Turret 2`: klapa (`Otwierana czescz od wyrzucania lusek`) otwiera się o 120–130°.

**Decyzje:**
- Prędkość wylotowa 1460 m/s, jak XM885 z XM274; źródła podają 1400–1600 m/s, a War Thunder używa 1463.
- Opór dobrany tak, że prędkość spada o ok. 70 m/s na 1 km.
- Szybkostrzelność 1 strzał/s, jak bojowo w XM274. Przytrzymanie F strzela dalej co sekundę.
- Klapa otwiera się o 125°.
- Pęd odrzutu wozu 9000 N·s, cofnięcie lufy 0,28 m.

**Jak to działa (`scripts/weapon/`):**
- `main_gun.gd` (węzeł `MainGun` w `scenes/tank.tscn`) czeka na sygnał `Turret.parts_ready` (części wieży są już przypięte), potem zapamiętuje wylot lufy i środek komory łusek w układzie `Turret 2`. Strzał:
  - wypuszcza pocisk z prędkością 1460 m/s plus prędkość wozu w punkcie wylotu,
  - uruchamia efekty wylotu i sabotu,
  - daje impuls odrzutu wozowi,
  - animuje cofnięcie lufy oraz klapę (otwarcie, wyrzut łuski, zamknięcie).
- `projectile.gd`: lot z grawitacją i oporem `drag·v²`, w każdym kroku fizyki promień od starej do nowej pozycji, więc pocisk nie przelatuje przez przeszkody. Widać go jako kropkę smugacza (stała wielkość na ekranie, zależna od odległości i zoomu) i smugę (wstęga z `ImmediateMesh` i `shaders/tracer_trail.gdshader`): świeży ślad świeci na pomarańczowo, starszy przechodzi w dym i znika po 0,6 s. Model lotki z Blendera (`pocisk APFSDS`) leci z pociskiem.
- `weapon_effects.gd`: jednorazowe efekty (szczegóły niżej, w „Efekty strzału”):
  - przy wylocie: stożek ognia, kula ognia, błysk światła, dym objętościowy z lufy, kurz poderwany podmuchem, potem dymiąca lufa,
  - płatki sabotu, dymek z komory łusek, dymiąca łuska,
  - trafienie w pancerz (grupa `cele`): smugi iskier, ogień i ciemny dym,
  - trafienie w ziemię: grudy i kurz,
  - przy każdym trafieniu: ślad (Decal) i błysk światła.
- `spent_casing.gd`: łuska jako bryła fizyczna (model `Luska` z Blendera). Przez 0,3 s ignoruje własny wóz, bo startuje w jego bryle zderzeń. W termowizji jest ciepła (`materials/heat_casing.tres`). Znika po 15 s, a naraz może leżeć najwyżej 25 łusek.
- Kamera celownika stoi teraz na osi lufy, tuż przed wieżą, więc krzyż pokazuje dokładnie kierunek strzału (bez przesunięcia na bok). Zostaje tylko opad pocisku.
- Amunicja i stan („GOTOWY”, „ŁADOWANIE”, „BRAK AMUNICJI”) są widoczne w HUD i na ekranie celownika.

**Wyniki testu (`tests/gun_test.tscn`):**
- prędkość wylotowa 1460 m/s,
- po 1 km: 1390 m/s, czas lotu 0,71 s, opad 2,42 m,
- cel na 200 m trafiony po 0,12 s,
- lufa cofa się o 0,28 m i wraca, klapa otwiera się do 125° i zamyka, łuska wylatuje,
- trzymanie F przez 3,2 s daje 4 strzały,
- przy pustym magazynku działo nie strzela.

**Efekty strzału (poprawka w etapie 6):**

Użytkownik chciał efektów „jak najbardziej realistycznych”: dym objętościowy, który reaguje z otoczeniem (nie tylko z wiatrem), mocno okrywa wóz i przesuwa się, gdy wóz w niego wjeżdża. Do tego błysk, który rozjaśnia dym na żółto, i dym z lufy. Ma RX 9070 XT i Ryzen 7 7800X3D. Smuga za pociskiem mu się podobała i została bez zmian.

Pierwsza wersja (kłęby z tekstury i obłoki mgły objętościowej Godota) wyglądała według niego „mega sztucznie” (płaska ściana z pomiętą teksturą), więc dym jest teraz symulowany jako gaz:

- **Symulacja (`scripts/effects/smoke_field.gd`, `shaders/smoke/smoke_sim.glsl`):** siatka 3D (komórka 0,5 m, obszar 48 × 24 × 48 m) liczona shaderem obliczeniowym na karcie graficznej w każdej klatce. Dym, kurz, ciemny dym (sadza) i ciepło płyną w polu prędkości powietrza. Ciśnienie (24 iteracje) sprawia, że powietrze opływa przeszkody, a wirowość jest podtrzymywana (kłęby). Ciepły gaz się unosi przez kilka sekund, kurz powoli opada, wszystko płynie z wiatrem (`Wind`). Przenoszenie MacCormacka nie rozmywa kłębów, a mieszanie z powietrzem (`mixing`) sprawia, że chmura rośnie, rzednie i ma miękkie brzegi. Zawirowania z szumu (`turbulence`) psują gładkie kształty.
- **Obszar płynie z wiatrem:** siatka przesuwa się o całe komórki razem z wiatrem (shader czyta poprzedni krok z przesunięciem), więc dym nie dochodzi do ściany obszaru. Działające źródła (np. dymiąca lufa) zostają co najmniej 6 m od ściany. Niepotrzebny obszar znika łagodnie przez 2 s.
- **Każdy strzał inny:** gaz z lufy to strumień i 3–5 kłębów w losowych kierunkach, kurz to 2–4 wyrzuty w losowych miejscach przed wozem. Każde źródło ma własny los (`seed`), a każdy obszar własny wycinek szumu.
- **Wiatr:** węzeł `Wind` w `scenes/test_track.tscn` (`scripts/environment/wind.gd`). W Inspectorze: `Speed Mps` (domyślnie 4 m/s), `Direction Deg` (60°, kierunek, w którym wieje: 0 = do przodu mapy, 90 = w lewo), `Gust Strength`, `Gust Period`. Kod bierze wiatr z `Wind.velocity()`, shadery z globalnego parametru `wind_velocity`.
- **Otoczenie:** bryły zderzeń w obszarze (wozy, cele, przeszkody) są w siatce ścianą z prędkością bryły, więc jadący wóz pcha dym i ciągnie go za sobą, a dym opływa wóz. Ziemia to dno obszaru.
- **Rysowanie (`shaders/smoke/smoke_render.gdshader`):** promień z kamery przez siatkę, światło słońca z cieniami wewnątrz chmury (osobne przejście symulacji liczy, ile słońca i nieba dociera do każdej komórki), światło nieba i ziemi, rozpraszanie do przodu (jasna obwódka pod słońce), błysk strzału (żółte rozświetlenie), żar gorącego gazu przy wylocie. Dwa szumy 3D dodają drobne kłęby i postrzępione brzegi, których siatka nie ma. Obiekty ucinają promień według bufora głębi. W termowizji dym jest prawie przezroczysty, a widać ciepło.
- **Źródła dymu (`weapon_effects.gd`):** strumień gazu z lufy i kula, która rozpręża się za wylotem, fala podmuchu, która podrywa kurz wokół przodu wozu, dymiąca lufa i łuska (źródło jedzie z przedmiotem), dymek z komory łusek, przy trafieniu w pancerz ciemny dym, który potem się tli, a przy trafieniu w ziemię kilka nierównych wyrzutów kurzu.
- **Wątek renderowania:** zasobami na karcie graficznej zajmuje się `scripts/effects/smoke_gpu.gd` i robi to tylko w wątku renderowania. Pierwsza wersja zakładała, że Godot renderuje w głównym wątku, i u użytkownika sypała tysiącami błędów `uniform_set_create` (tekstura 2D zamiast 3D, nieistniejąca tekstura). Teraz sprawdzone w obu trybach (`--render-thread safe` i `separate`) przy 14 strzałach z jazdą i usuwaniem obszarów: bez błędów.
- **Obszary:** `SmokeField.at()` dokłada dym do obszaru, który obejmuje dane miejsce, albo tworzy nowy (najwyżej 4 naraz). Obszar stoi w świecie i usuwa się sam 40 s po ostatnim źródle. Bez RenderingDevice (testy bez okna, renderer Compatibility) dymu nie ma i nic się nie psuje.
- **Wydajność:** symulacja to ok. 35 przejść po ok. 440 tys. komórek na obszar. Przejście `occupancy` zapisuje zgrubną siatkę (bloki 2 m), a promień przeskakuje puste bloki. Szacunek (nie zmierzony na prawdziwej karcie): kilka milisekund na klatkę na RX 9070 XT przy dymie na cały ekran. Bez dymu obszarów nie ma, więc nic nie kosztuje. Jeśli będzie za wolno: większa komórka (`cell_size`) albo mniej iteracji ciśnienia (`pressure_iterations`) w `smoke_field.gd`.
- **Celownik:** dym z własnego strzału zasłania celownik na ok. 1,5–2 s (tak jest w prawdziwych wozach, dlatego trafienie często obserwuje dowódca). Ogień przy wylocie jest ukryty w celowniku (warstwa 20), a ekran celownika krótko błyska (`shot_flash`). Jeśli to będzie przeszkadzać w grze, można dym w celowniku pocienić.
- **Uwagi użytkownika do drugiej wersji i co zmieniono:** „za dużo dymu” (kurzu było ok. 10 razy więcej niż dymu, teraz podobnie), „leci tylko do boku” (to wiatr 60°, ale dym się nie unosił: teraz ciepły gaz idzie w górę), „niewidzialna ściana” (dym niesiony wiatrem znikał przy ścianie obszaru: teraz obszar płynie z wiatrem), „każdy strzał taki sam” (teraz losowy).
- **Czwarta poprawka (uwagi: strzały identyczne, dym nie świeci przy strzale, dziwnie się obraca przy obracaniu kamerą, pomarańczowe kule zamiast ognia, słabe trafienia):**
  - Błąd „obracania”: szum drobnych kłębów przesuwał się o `TIME × wiatr`, więc przy zmiennym wietrze po kilku minutach gry pędził coraz szybciej. Teraz płynie o rzeczywistą drogę wiatru (`noise_drift`). Obszar dymu nie ma już wygładzania ruchu (rozjeżdżało się z danymi na karcie), a słabsze rozpraszanie do przodu nie zmienia wyglądu przy obracaniu kamery. Sprawdzone widokiem `orbit`.
  - Ogień: zamiast pomarańczowych kul błysk z kształtem z szumu (`shaders/effects/flash.gdshader`): gwiazda przy wylocie, strumień ognia wzdłuż lufy i 1–2 kule ognia, 3–4 klatki. Gorący gaz w chmurze sam świeci (biało-żółty, potem pomarańczowy, ok. 0,1 s) i oświetla dym, a błysk rozświetla dym w promieniu ok. 7 m.
  - Każdy strzał inny: losowa siła ładunku, 2–6 kłębów, czasem pierścień gazu, kłąb z lufy po 0,25–0,6 s, 6–10 źródeł kurzu, losowy kształt ognia.
  - Siatka drobniejsza (komórka 0,35 m zamiast 0,5 m, obszar ok. 34 × 17 × 34 m, tyle samo komórek).
  - Trafienie w pancerz: biały błysk, snop 180–260 iskier odbity od pancerza, płonące odłamki spadające łukiem, kawałki metalu, ciemny dym, dziura żarząca się 2,5–4 s i dym z niej przez 5–9 s.
  - Trafienie w ziemię: pióropusz bryzg, grud i kurzu wyrzucony w kierunku lotu pocisku (`impact()` dostaje prędkość pocisku), ślad wydłużony wzdłuż lotu.
- Odrzucone: dym z cząsteczek z teksturą (sztuczny), mgła objętościowa Godota (`FogVolume`, rozmyta plama w niskiej rozdzielczości), przesuwanie obszaru razem z wozem (dym ma zostać w powietrzu, a wóz z niego wyjeżdża).

**Podgląd efektów bez karty graficznej (dla agentów):** `tools/capture/effects_capture.gd` robi zrzut 6 klatek po strzale (2, 5, 12, 30, 90 i 240) w jednym PNG. Widoki: `muzzle`, `flash` (klatki 1–9), `chase`, `drive`, `wind` (15 s z daleka), `orbit` (czas staje, kamera obiega dym), `impact`, `ground`, `sight`, `thermal`. Jak go uruchomić, opisuje [AGENTS.md](../AGENTS.md) w części „Testy”.

**Na później:** dalmierz i przelicznik balistyczny (poprawka na opad), dźwięk, uszkodzenia celów, uzupełnianie amunicji.

---

## Pomysły na kolejne etapy (do ustalenia z użytkownikiem)

- Dalmierz laserowy i przelicznik balistyczny (poprawka na opad pocisku).
- Kamera: użytkownik zapowiedział, że do kamery jeszcze wrócimy.
- Tekstury (kamuflaż, brud, przetarcia): wymaga UV w Blenderze albo programu typu InstaMAT.
- Kolejne wozy, mapa, dźwięki.
