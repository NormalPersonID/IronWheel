shader_type spatial;
// Smuga za pociskiem: świeża część świeci jak smugacz (pomarańczowo, bardzo jasno),
// starsza zamienia się w cienki, jasnoszary dym i znika.
// UV.x: 0..1 w poprzek wstęgi (miękkie brzegi), UV.y: 1 = świeci, 0 = sam dym.
// Przezroczystość wstęgi niesie kolor wierzchołków (COLOR.a).
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 tracer_color : source_color = vec3(1.0, 0.42, 0.12);
uniform vec3 smoke_color : source_color = vec3(0.78, 0.78, 0.75);
// Jasność smugacza ponad zwykłą biel (żeby świecił i dawał poświatę).
uniform float tracer_glow = 9.0;

void fragment() {
	float glow = clamp(UV.y, 0.0, 1.0);
	float edge = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = mix(smoke_color, tracer_color * tracer_glow, glow);
	ALPHA = COLOR.a * smoothstep(0.0, 0.7, edge);
}
