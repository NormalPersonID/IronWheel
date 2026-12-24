#!/usr/bin/env bash
# Uruchamia wszystkie automatyczne testy z folderu tests/ bez okna gry (Linux).
# Jeśli Godota 4.8 nie ma w katalogu cache, sam go pobiera.
#
# Użycie:   tools/run_tests.sh
# Cache:    zmienna IRONWHEEL_CACHE (domyślnie ../.ironwheel-cache obok repozytorium)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CACHE="${IRONWHEEL_CACHE:-$ROOT/../.ironwheel-cache}"
GODOT_VERSION="4.8-stable"
GODOT="$CACHE/godot/Godot_v${GODOT_VERSION}_linux.x86_64"

if [ ! -x "$GODOT" ]; then
	echo "Pobieram Godot $GODOT_VERSION..."
	mkdir -p "$CACHE/godot"
	url="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip"
	curl -sSL -o "$CACHE/godot/godot.zip" "$url" || { echo "Nie udało się pobrać $url"; exit 2; }
	(cd "$CACHE/godot" && unzip -o -q godot.zip && rm godot.zip)
fi

# Godot zapisuje dane użytkownika w katalogu domowym. W piaskownicy bywa on tylko do odczytu.
export XDG_DATA_HOME="$CACHE/xdg/data" XDG_CONFIG_HOME="$CACHE/xdg/config" XDG_CACHE_HOME="$CACHE/xdg/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"

cd "$ROOT"
"$GODOT" --headless --path . --import >/dev/null 2>&1

failed=0
for scene in tests/*_test.tscn; do
	name="$(basename "$scene" .tscn)"
	case "$name" in
		paint_test) fps=() ;;
		camera_test) fps=(--fixed-fps 60) ;;
		*) fps=(--fixed-fps 120) ;;
	esac
	echo "=== $name"
	# Limit czasu: test z błędem w skrypcie nie kończy się sam i wisiałby w nieskończoność.
	output="$(timeout 300 "$GODOT" --headless --path . "${fps[@]}" "res://$scene" 2>&1)"
	[ $? -eq 124 ] && echo "PRZEKROCZONY CZAS (sprawdź SCRIPT ERROR powyżej)"
	# Pomijamy szum silnika, zostawiamy wyniki testu i błędy skryptów.
	echo "$output" | grep -v -E 'leaked at exit|^\s+at: |^$|^Godot Engine|Jolt Physics job system|GDScript backtrace|^\s+\[[0-9]+\] '
	if ! echo "$output" | grep -q 'RESULT: PASS'; then
		failed=1
	fi
	# Błąd skryptu albo silnika też jest błędem testu, nawet jeśli test doszedł do końca.
	if echo "$output" | grep -E '^(SCRIPT ERROR|ERROR):' | grep -v -q -E 'leaked at exit'; then
		echo "BŁĄD SKRYPTU LUB SILNIKA W TRAKCIE TESTU (patrz wyżej)"
		failed=1
	fi
done

if [ "$failed" -eq 0 ]; then
	echo "WSZYSTKIE TESTY PRZESZŁY"
else
	echo "SĄ BŁĘDY W TESTACH"
fi
exit "$failed"
