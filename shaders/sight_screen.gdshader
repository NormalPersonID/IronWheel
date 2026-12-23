shader_type canvas_item;
// Obraz w celowniku. Dzień: obraz optyczny z lekkim przyciemnieniem brzegów.
// Termowizja: zielony monochromatyczny obraz o gorszej jakości: grubsze piksele, lekkie
// rozmycie, poziome linie, wolno przesuwające się pasy i szum.
// Zakłócenia (glitch) przy przełączaniu termowizji: obraz płynnie przykrywa śnieżenie
// z jaśniejszymi pasami szumu, jak przy zmianie kamery w FNAF. Obraz się nie przesuwa.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
// 0 = dzień, 1 = termowizja.
uniform float thermal : hint_range(0.0, 1.0) = 0.0;
uniform vec3 phosphor : source_color = vec3(0.35, 1.0, 0.4);
// Wielkość "piksela" obrazu termowizyjnego (w pikselach ekranu).
uniform float thermal_pixel = 2.0;
// Siła zakłóceń: 0 = czysty obraz, 1 = prawie sam szum (ustawia GunnerSight).
uniform float glitch : hint_range(0.0, 1.0) = 0.0;
// Błysk własnego strzału: 1 tuż po strzale, potem szybko gaśnie (ustawia GunnerSight).
uniform float shot_flash : hint_range(0.0, 1.0) = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 day = textureLod(screen_texture, uv, 0.0).rgb;

	vec2 cell = SCREEN_PIXEL_SIZE * thermal_pixel;
	vec2 coarse_uv = (floor(uv / cell) + 0.5) * cell;
	vec3 seen = textureLod(screen_texture, coarse_uv, 1.0).rgb;
	float heat = dot(seen, vec3(0.299, 0.587, 0.114));
	float scan_lines = 0.82 + 0.18 * sin(FRAGCOORD.y * 3.14159);
	float rolling = 0.92 + 0.08 * sin((uv.y + TIME * 0.12) * 37.0);
	float noise = hash(floor(FRAGCOORD.xy / thermal_pixel) + vec2(TIME * 61.0, TIME * 17.0)) - 0.5;
	vec3 green = phosphor * (pow(clamp(heat, 0.0, 1.5), 0.85) * scan_lines * rolling + noise * 0.07);

	vec3 color = mix(day, green, thermal);
	// Błysk strzału rozjaśnia obraz na ciepło, najmocniej w środku (tam jest wylot lufy).
	float flash_spot = 1.0 - smoothstep(0.0, 0.7, distance(uv, vec2(0.5)));
	color = mix(color, mix(vec3(1.0, 0.86, 0.6), phosphor * 1.4, thermal), shot_flash * (0.35 + 0.45 * flash_spot));
	float vignette = 1.0 - smoothstep(0.4, 0.95, distance(uv, vec2(0.5)));
	color *= mix(1.0, vignette, 0.45 + 0.25 * thermal);
	if (glitch > 0.0) {
		float frame = floor(TIME * 60.0);
		float snow = hash(floor(FRAGCOORD.xy / 2.0) + vec2(frame * 13.0, frame * 7.0));
		float streak = step(0.85, hash(vec2(floor(FRAGCOORD.y / 3.0), floor(TIME * 24.0))));
		vec3 static_color = vec3(mix(snow, 1.0, streak * 0.6) * 0.8) * mix(vec3(1.0), phosphor, thermal);
		color = mix(color, static_color, clamp(glitch, 0.0, 1.0) * 0.95);
	}
	COLOR = vec4(color, 1.0);
}
