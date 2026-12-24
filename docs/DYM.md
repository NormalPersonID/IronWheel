# Dym objętościowy: jak go używać

Cały dym i kurz w grze (strzał, trafienia, dymiąca lufa, granaty dymne) to jeden system: symulacja powietrza na karcie graficznej. Dym kłębi się, unosi, gdy jest ciepły, płynie z wiatrem i opływa wozy, a jadący wóz go rozgarnia. Każdy kłąb wychodzi trochę inaczej.

## Dla użytkownika: dym w dowolnym miejscu (węzeł SmokeSource)

Przykład: dymiący wrak na mapie.

1. W Godocie, w panelu **FileSystem** (lewy dolny róg), kliknij dwa razy scenę, np. `scenes/test_track.tscn`.
2. W panelu **Scene** (lewy górny róg) kliknij prawym przyciskiem węzeł, pod którym ma być dym (np. `TestTrack` albo cel w `Targets`), i wybierz **Add Child Node**.
3. W polu wyszukiwania wpisz `SmokeSource`, zaznacz go i kliknij **Create**.
4. Przesuń węzeł w miejsce dymu: na górze widoku 3D wybierz narzędzie przesuwania (klawisz **W**) i przeciągnij strzałki. Dym leci wzdłuż zielonej strzałki (oś Y), więc obracając węzeł (klawisz **E**), zmieniasz kierunek dymu.
5. W panelu **Inspector** (po prawej) ustaw:

| Ustawienie | Co robi |
|---|---|
| **Kind** | rodzaj: `SMOKE` jasnoszary dym, `DUST` brązowy kurz, `BLACK` czarny dym (pożar) |
| **Amount** | ile dymu na sekundę: 1 = smużka, 6 = gęsty słup, 20 = ściana dymu |
| **Radius** | wielkość miejsca, z którego wychodzi dym (m) |
| **Speed** | prędkość wylotu wzdłuż zielonej osi (m/s) |
| **Heat** | ciepło: ciepły dym unosi się wyżej i świeci w termowizji, 0 = zimny |
| **Jitter** | jak bardzo poszarpany jest dym przy wylocie |
| **Autostart** | czy dymi od razu po uruchomieniu gry |
| **Duration** | ile sekund dymi, 0 = bez końca |

6. Naciśnij **Ctrl+S** (zapis) i **F5** (gra).

Węzeł może też jechać z wozem: wystarczy dodać go jako dziecko wozu. Dym zostaje wtedy w powietrzu, a wóz z niego wyjeżdża.

Wiatr ustawiasz w węźle **Wind** na mapie (`scenes/test_track.tscn`): **Speed Mps** (siła w m/s) i **Direction Deg** (kierunek, w który wieje: 0 = do przodu mapy, 90 = w lewo). Przy silnym wietrze dym leci nisko i daleko z wiatrem, a przy słabym idzie w górę.

## Dla agentów: dym z kodu

- **Węzeł:** `SmokeSource` (`scripts/effects/smoke_source.gd`), metody `start()`, `stop()`, `puff(sekundy)`, `is_smoking()`.
- **Jednorazowe źródło:** `SmokeField.at(świat, punkt, środek_nowego_obszaru)` zwraca obszar dymu, który obejmuje `punkt`, albo tworzy nowy. Bez RenderingDevice (testy bez okna, renderer Compatibility) zwraca `null`, więc kod musi to sprawdzić. Potem `field.add_emitter({...})`. Klucze są opisane w `smoke_field.gd` przy `add_emitter`:
  - `from`, `to` (odcinek w świecie), `radius`, `duration`, `delay`,
  - `velocity`, `spread` (rozchodzenie na boki od osi), `push` (0–1, jak mocno źródło narzuca prędkość), `flat` (1 = rozchodzi się tylko poziomo),
  - `smoke`, `dust`, `soot`, `heat` (ile na sekundę),
  - `expand` (rozprężanie gazu, np. wybuch: bez tego ciśnienie wygasza ruch na boki), `jitter`, `seed` (losowa liczba: inny układ kłębów), `fade_out`, `follow` (źródło jedzie z węzłem).
- **Zasłona dymna:** `SmokeField.at(świat, punkt, środek, Vector3.ZERO, true)` daje obszar zasłony (patrz niżej). Przykład: `SmokeGrenade.burst` w `scripts/weapon/smoke_grenade.gd`.
- **Błysk w dymie:** `SmokeField.flash_all(pozycja, kolor, jasność, zasięg, czas)`. `WeaponEffects._flash_light` robi to sam przy każdym błysku światła.
- **Ogień:** `WeaponEffects._flash(...)` z `shaders/effects/flash.gdshader`: kula ognia albo strumień, kształt z szumu, inny przy każdym wywołaniu.
- Przykłady użycia są w `scripts/weapon/weapon_effects.gd` (`muzzle_blast`, `_armor_hit`, `_ground_hit`, `smoulder`).

## Jak to działa w środku

| Plik | Co robi |
|---|---|
| `scripts/effects/smoke_field.gd` | obszar dymu (siatka ok. 34 × 17 × 34 m, komórka 0,35 m): źródła, bryły zderzeń, wiatr, parametry, usuwanie |
| `scripts/effects/smoke_gpu.gd` | tekstury i przejścia na karcie graficznej, wyłącznie w wątku renderowania |
| `shaders/smoke/smoke_sim.glsl` | symulacja: przeszkody, wirowość, przenoszenie, ciśnienie, dym, światło, zajętość |
| `shaders/smoke/smoke_render.gdshader` | rysowanie promieniami: światło słońca z cieniami w chmurze, niebo, ziemia, błysk, żar gorącego gazu, termowizja |
| `scripts/effects/smoke_source.gd` | węzeł `SmokeSource` do stawiania w scenach |

- Kanały dymu: `r` jasny dym, `g` kurz (opada), `b` sadza (ciemna, mocno zasłania), `a` ciepło (unosi, świeci powyżej ok. 1,2, w termowizji jasne).
- Obszar płynie z wiatrem o całe komórki, więc dym nie trafia na ścianę obszaru. Najwięcej 6 obszarów naraz; gdy trzeba nowego, łagodnie (5 s) znika ten, w którym najmniej się dzieje. Źródło z `follow`, które wyjedzie z obszaru, przechodzi do obszaru, w którym jest. Obszar bez źródeł znika po 30 s.
- Parametry fizyki są na górze `smoke_field.gd`: `buoyancy` (wypór), `vorticity` (kłębienie), `turbulence`, `mixing` (rozmywanie z powietrzem), zanikanie każdego kanału, `cooling`, `dust_settling`.
- Wydajność: koszt zależy od liczby obszarów, nie od ilości dymu. Puste bloki 1,4 m promień przeskakuje. Jeśli będzie za wolno: większe `cell_size` albo mniej `pressure_iterations`.
- Najwięcej 160 źródeł naraz w obszarze (`SmokeGpu.MAX_EMITTERS`), najstarsze wypadają pierwsze.
- **Obszary zasłony dymnej** (granaty, etap 7) są osobne od zwykłych: 80 × 20 × 80 m, komórka 0,55 m, najwyżej 3 naraz (`MAX_SCREEN_FIELDS`). Zasłonę podtrzymują dymiące kawałki fosforu na ziemi; dym, który odpłynie, rzednie (`smoke_fade` 0,03). Obszar czeka 120 s po zgaśnięciu źródeł. Przy ścianach dym zanika nierówno w pasie 16 m (`wall_fade`, `wall_soft`). Zwykły dym (strzał, kurz) w zasięgu zasłony trafia do jej obszaru, żeby nie prześwitywał. W termowizji zasłania tak jak w dzień (`thermal_block` = 1 w materiale) i wygląda jak szara ściana. Zwykły dym (prochowy, kurz) jest w termowizji prawie przezroczysty.
- Ograniczenia, o których trzeba pamiętać:
  - Każda zmiana w RenderingDevice musi działać także przy renderowaniu w osobnym wątku (`--render-thread separate`), patrz [AGENTS.md](../AGENTS.md).

Podgląd bez karty graficznej: `tools/capture/effects_capture.gd`, widoki `grenades`, `grenades_thermal`, `muzzle`, `flash`, `chase`, `drive`, `wind`, `orbit`, `impact`, `ground`, `sight`, `thermal`, `source` (opis w [AGENTS.md](../AGENTS.md), część „Testy”).
