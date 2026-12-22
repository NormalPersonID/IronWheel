shader_type spatial;
// Ziemia z siatką co 1 m i grubszą linią co 10 m, żeby było widać ruch.

uniform vec3 ground_color : source_color = vec3(0.42, 0.44, 0.36);
uniform vec3 line_color : source_color = vec3(0.30, 0.32, 0.26);

varying vec3 world_position;

float grid_line(vec2 coord, vec2 coord_width, float width) {
	vec2 g = abs(fract(coord - 0.5) - 0.5) / coord_width;
	return 1.0 - clamp(min(g.x, g.y) / width, 0.0, 1.0);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 fine_coord = world_position.xz;
	vec2 coarse_coord = world_position.xz / 10.0;
	float fine = grid_line(fine_coord, fwidth(fine_coord), 1.0) * 0.5;
	float coarse = grid_line(coarse_coord, fwidth(coarse_coord), 1.5);
	ALBEDO = mix(ground_color, line_color, max(fine, coarse));
	ROUGHNESS = 0.95;
}
