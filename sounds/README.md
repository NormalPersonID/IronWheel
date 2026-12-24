# Dźwięki gry

Wrzuć plik do tego folderu (`sounds/`) pod jedną z nazw z tabeli, a gra użyje go zamiast dźwięku
zastępczego. Nic więcej nie trzeba ustawiać.

- Format: `.wav` (najlepiej), `.ogg` albo `.mp3`. Najlepiej **mono**, 44 100 Hz albo 48 000 Hz.
  Dźwięk mono gra może ustawić w przestrzeni (słychać, z której strony dochodzi).
- Kilka wersji jednego dźwięku (gra losuje jedną za każdym razem, mniej monotonnie):
  `strzal.wav`, `strzal_2.wav`, `strzal_3.wav`, ... (do 8 wersji).
- Dźwięki **zapętlone** muszą się płynnie łączyć: koniec ma przechodzić w początek bez trzasku i bez
  ciszy na początku ani na końcu. Gra sama ustawia je w pętli.
- Wysokość i głośność zmienia gra (np. silnik jest wyżej przy większej prędkości), więc nagraj
  dźwięk w jednym, średnim stanie.

| Plik | Pętla | Co to ma być | Długość |
|---|---|---|---|
| `silnik_jalowy` | tak | silnik diesla na wolnych obrotach (bez gazu) | 1–4 s |
| `silnik_praca` | tak | ten sam silnik pod obciążeniem, średnie obroty (przy gazie). Bez tego pliku gra gra `silnik_jalowy` wyżej i głośniej | 1–4 s |
| `opony` | tak | szum dużych opon toczących się po ziemi lub asfalcie | 2–5 s |
| `wieza` | tak | elektryczny lub hydrauliczny napęd obrotu wieży (buczenie, wycie) | 1–3 s |
| `skrzynia_wsteczny` | tak | wycie skrzyni biegów na wstecznym (czysty, wysoki ton) | 1–3 s |
| `dzialo_naped` | tak | napęd podnoszenia działa (może być podobny do wieży, wyższy) | 1–3 s |
| `strzal` | nie | wystrzał armaty (huk, bez długiego echa) | 1–3 s |
| `strzal_daleko` | nie | ten sam rodzaj strzału nagrany z daleka (huk z pogłosem); im dalej kamera, tym bardziej go słychać | 2–5 s |
| `strzal_echo` | nie | zastępcze echo, gdy nie ma `strzal_daleko` | 2–5 s |
| `zawieszenie` | nie | stuknięcie i skrzypnięcie zawieszenia (wjazd na próg, kamień) | 0,2–0,8 s |
| `uderzenie` | nie | ciężkie metaliczne uderzenie wozu (lądowanie, zderzenie) | 0,5–2 s |
| `luska` | nie | metalowa łuska spadająca na ziemię (brzęk) | 0,2–1 s |
| `trafienie_pancerz` | nie | pocisk trafia w pancerz (metaliczne uderzenie) | 0,5–2 s |
| `trafienie_ziemia` | nie | pocisk trafia w ziemię (głuche uderzenie, ziemia) | 0,5–2 s |
| `granat_wystrzal` | nie | wystrzał jednego granatu dymnego (gdy nie ma `granat_salwa`) | 0,2–0,6 s |
| `granat_salwa` | nie | wystrzał całej salwy granatów dymnych (gra puszcza go raz na salwę) | 0,5–1,5 s |
| `granat_wybuch` | nie | rozerwanie granatu dymnego w powietrzu (krótki huk) | 0,5–1,5 s |

Pasują też nazwy z FL Studio: `SilnikJalowy`, `SilnikPraca`.

## Jak gra używa dźwięków

- Dźwięk dochodzi z miejsca, w którym coś się dzieje. Im bliżej kamera, tym głośniej.
- Daleki dźwięk przychodzi później niż obraz (prędkość dźwięku 343 m/s): trafienie na 900 m słychać po ok. 2,6 s.
- W celowniku działonowego (X) cały dźwięk świata jest przytłumiony, jak z wnętrza wozu.

## Skąd brać dźwięki

Szukaj dźwięków z licencją **CC0** (wolno ich używać za darmo bez podawania autora):

- https://freesound.org (wpisz np. `tank engine idle`, `diesel engine loop`, `cannon shot`, `shell casing`,
  `metal impact heavy`, `hydraulic motor`). Po lewej zaznacz filtr licencji **Creative Commons 0**.
  Pobranie wymaga darmowego konta.
- https://sonniss.com/gameaudiogdc (darmowe paczki dźwięków do gier, licencja pozwala używać w grach).

Dźwięki z licencją „Attribution” (CC BY) też można, ale wtedy trzeba podać autora. Zapisz wtedy
nazwę autora i link w pliku `sounds/AUTORZY.md`.

## FL Studio: zapis dźwięku dla gry

1. Ułóż dźwięk w Playliście (np. połącz kilka nagrań silnika, dodaj EQ).
2. Dla pętli: zaznacz na linijce czasu dokładny fragment (od początku do końca pętli), żeby eksport
   nie dodał ciszy na końcu.
3. **File → Export → Wave file...**, wpisz nazwę z tabeli (np. `silnik_jalowy`) i zapisz.
4. W oknie eksportu: **Mode: Full song** (albo zaznaczony fragment), **Tail: Cut remainder** (dla pętli),
   format **16-bit**, **44 100 Hz**. Kliknij **Start**.
5. Przenieś plik do folderu `sounds` w projekcie (ten sam folder co ten plik) i wyślij go przez
   GitHub Desktop.

## Skąd są obecne pliki

- `strzal.wav`, `strzal_2.wav`, `strzal_3.wav`: trzy strzały armaty 105 mm wozu Stryker MGS (kołowy 8x8),
  wycięte z nagrania armii USA (DVIDS, domena publiczna):
  https://www.dvidshub.net/video/159904/mobile-gun-system-b-roll-orient-shield-12 (90,1 s, 142,2 s i 166,4 s).
  Echo jest w nagraniu, więc gra nie dodaje zastępczego echa, dopóki nie ma pliku `strzal_echo`.
- Z freesound.org (podgląd HQ, wycięte, przycięte do pętli, znormalizowane):
  `wieza` (lorefold 607311), `dzialo_naped` (qubodup 171657), `opony` (tim.kahn 848759, 30–37 s),
  `zawieszenie` (F.M.Audio 616199), `zawieszenie_2` (klankbeeld 396940), `uderzenie` (Speedenza 167841),
  `trafienie_pancerz` (Artninja 703595), `trafienie_pancerz_2` (OGsoundFX 423107),
  `luska`…`luska_4` (GrayJoy 210102 mocno obniżone i zmieszane z głuchym uderzeniem ciężkiego metalu
  Speedenza 167841, żeby brzmiały jak duża łuska), `trafienie_ziemia`, `trafienie_ziemia_2` (KVV_Audio 800710).
- `granat_salwa`, `granat_wystrzal`, `granat_wybuch`…`granat_wybuch_3`: prawdziwe granaty dymne Strykerów
  (DVIDS, domena publiczna): https://www.dvidshub.net/video/928479 (salwa 63,1 s, wystrzał 75,0 s, rozerwania 75,6 s, 76,3 s, 64,8 s). Strona dźwięku: `https://freesound.org/s/<numer>/`.
- Z archiwum BBC Sound Effects (prawdziwe nagrania brytyjskiej armii, https://sound-effects.bbcrewind.co.uk,
  w wyszukiwarce wpisz numer albo nazwę):
  `luska`…`luska_6`: 07034221 „Tank Guns, shell cases thrown on to ground.”,
  `trafienie_pancerz`: 07043209 „Chieftain Tank, firing armour piercing round. (Recorded close to recieving end.)”,
  `trafienie_ziemia`: 07034220 „Tank Guns, 120mm gun fired three times. (Recorded at target end.)”,
  `trafienie_ziemia_2`, `_3`: 07034213 „Tank Guns, 76mm high explosive shells fired three times. (Recorded at target end.)”,
  `strzal_daleko`: 07043207 „Chieftain Tank, firing two rounds of 105mm shells. (Middle-distant perspective.)”,
  `strzal_daleko_2`: 07034224 „Tank Guns, single shot with distant blast.”
- `skrzynia_wsteczny`: na razie dźwięk z kodu (czysty ton przekładni).
