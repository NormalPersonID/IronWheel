# IronWheel: zasady dla agenta

Zanim zaczniesz, przeczytaj `AGENTS.md` (w katalogu głównym repozytorium) i `docs/ETAPY.md`. Najważniejsze zasady:

- Odpowiadaj po polsku. Użytkownik nie jest programistą i nie zna Gita (używa GitHub Desktop na Windowsie), więc każde polecenie podawaj krok po kroku.
- Pracuj etapami: osobna gałąź `etap-N-nazwa` od `main` i osobny PR. Scalaj dopiero, gdy użytkownik potwierdzi, że działa. Poprawki do zakończonych etapów rób na osobnej gałęzi `poprawka-...` od `main`.
- Przed wysłaniem uruchom `tools/run_tests.sh`. Wszystkie testy muszą przejść.
- Kończ funkcje tak, żeby działały od razu po pobraniu. Jeśli da się coś zrobić automatycznie w grze zamiast w Blenderze, zrób to w grze.
- Nie rób długich pobocznych analiz, o które nikt nie prosił. Daj wartość domyślną, którą użytkownik może zmienić sam.
- Po każdym etapie uzupełnij `docs/ETAPY.md`.
