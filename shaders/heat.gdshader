shader_type spatial;
// Ciepło obiektu dla termowizji. Używane jako "material_overlay": dodaje jasność tylko wtedy,
// gdy globalny parametr thermal_view = 1 (celownik w trybie termowizji). W dzień nic nie zmienia.
// Materiał musi mieć render_priority = -2 (mniej niż dym, -1): wtedy dym rysuje się później i zakrywa ciepło.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_back;

global uniform float thermal_view;
// Jak gorący jest obiekt: 0 = temperatura otoczenia, 1 = bardzo gorący (silnik).
uniform float heat : hint_range(0.0, 2.0) = 0.5;

void fragment() {
	ALBEDO = vec3(heat * thermal_view);
}
