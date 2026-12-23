// Błysk ognia (wylot lufy, trafienie): kwadrat obrócony do kamery, na którym kształt płomienia powstaje z szumu.
// Każdy błysk dostaje inny `seed`, więc ma inne języki ognia. Tryby:
//   0 = kula ognia / gwiazda (zwykły billboard),
//   1 = strumień ognia wzdłuż `axis` (obraca się tylko wokół tej osi, zaczyna się w punkcie węzła).
// Rozmiar: skala węzła (x = długość albo średnica, y = szerokość strumienia).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D noise_texture : repeat_enable, filter_linear;
uniform int mode = 0;
uniform vec3 axis = vec3(0.0, 0.0, 1.0);
uniform float seed = 0.0;
// Jasność całego błysku (skrypt gasi ją w ciągu kilku klatek).
uniform float intensity = 1.0;
// Ile języków ognia dookoła (tryb 0) i jak bardzo poszarpany jest brzeg.
uniform float tongues = 7.0;
uniform float raggedness = 0.7;
// Kolor środka (biało-żółty), płomienia i brzegu (czerwono-pomarańczowy), w HDR.
uniform vec3 core_color = vec3(9.0, 7.5, 4.5);
uniform vec3 flame_color = vec3(5.0, 2.4, 0.6);
uniform vec3 edge_color = vec3(1.4, 0.35, 0.05);

varying vec2 local_uv;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float size_x = length(MODEL_MATRIX[0].xyz);
	float size_y = length(MODEL_MATRIX[1].xyz);
	vec3 to_camera = normalize(CAMERA_POSITION_WORLD - origin);
	vec3 x_axis;
	vec3 y_axis;
	if (mode == 1) {
		x_axis = normalize(axis);
		y_axis = cross(x_axis, to_camera);
		y_axis = length(y_axis) > 1e-3 ? normalize(y_axis) : vec3(0.0, 1.0, 0.0);
		VERTEX.x += 0.5;
	} else {
		x_axis = INV_VIEW_MATRIX[0].xyz;
		y_axis = INV_VIEW_MATRIX[1].xyz;
		size_y = size_x;
	}
	vec3 world = origin + x_axis * VERTEX.x * size_x + y_axis * VERTEX.y * size_y;
	local_uv = vec2(VERTEX.x, VERTEX.y * 2.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

float noise(vec2 p) {
	return texture(noise_texture, p).r;
}

void fragment() {
	float heat;
	float body;
	if (mode == 1) {
		// Strumień: najszerszy i najjaśniejszy blisko wylotu, potem się zwęża i rwie.
		float u = clamp(local_uv.x, 0.0, 1.0);
		float v = local_uv.y;
		float n = noise(vec2(u * 1.3 + seed, v * 0.35 + seed * 0.61));
		float n2 = noise(vec2(u * 3.1 - seed * 0.7, v * 0.9 + seed));
		float width = (0.35 + 0.65 * sin(3.14159 * pow(u, 0.55))) * (1.0 - raggedness * 0.5 + raggedness * n);
		float across = abs(v) / max(width, 0.05);
		body = (1.0 - smoothstep(0.55, 1.0, across)) * (1.0 - smoothstep(0.7, 1.0, u)) * (0.6 + 0.8 * n2);
		heat = (1.0 - u) * (1.0 - across * 0.7) + n2 * 0.25;
	} else {
		// Kula ognia: brzeg w kształcie języków ognia (szum po kącie), jasny środek.
		vec2 p = local_uv * vec2(2.0, 1.0);
		float r = length(p);
		float angle = atan(p.y, p.x) / 6.28318;
		float n = noise(vec2(angle * tongues / 7.0 + seed, r * 0.45 + seed * 0.37));
		float n2 = noise(vec2(p.x * 0.8 + seed * 1.3, p.y * 0.8 - seed));
		float radius = 0.38 + 0.6 * pow(n, 1.0 + raggedness) * (0.6 + 0.4 * n2);
		body = (1.0 - smoothstep(radius * 0.55, radius, r)) * (0.55 + 0.9 * n2);
		heat = 1.0 - r / max(radius, 0.05) + 0.3 * n2;
	}
	heat = clamp(heat, 0.0, 1.0);
	vec3 color = mix(edge_color, flame_color, smoothstep(0.0, 0.45, heat));
	color = mix(color, core_color, smoothstep(0.55, 0.95, heat));
	ALBEDO = color * max(body, 0.0) * intensity;
}
