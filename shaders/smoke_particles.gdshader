shader_type particles;
// Ruch kłębów dymu i kurzu: wylatują w stożku, szybko zwalniają (opór powietrza),
// a potem płyną z wiatrem (globalny parametr wind_velocity), lekko się unoszą i wirują.
// Rosną z czasem; kolor i przezroczystość zmieniają się według color_ramp.
// CUSTOM: x = obrót, y = wiek (0..1), z = klatka tekstury (0..1), w = wielkość początkowa.

global uniform vec3 wind_velocity;

// Połowa kąta stożka wylotu (stopnie) wokół osi +Z emitera.
uniform float spread_deg = 25.0;
uniform float speed_min = 5.0;
uniform float speed_max = 20.0;
// Jak szybko kłąb zwalnia do prędkości wiatru (1/s). Więcej = szybciej staje.
uniform float drag = 2.5;
// Ile wiatr wpływa na kłąb (1 = płynie dokładnie z wiatrem).
uniform float wind_influence = 1.0;
// Unoszenie (m/s², dodatnie = do góry; kurz ma ujemne i opada).
uniform float buoyancy = 0.3;
// Siła wirowania (m/s).
uniform float turbulence = 0.6;
uniform float size_min = 1.0;
uniform float size_max = 2.0;
// Ile razy kłąb urośnie do końca życia.
uniform float grow = 4.0;
// Promień kuli, w której rodzą się kłęby (m).
uniform float emit_radius = 0.3;
// Ile klatek ma tekstura kłębów (atlas 4x4 = 16).
uniform float frames = 16.0;
uniform sampler2D color_ramp : repeat_disable, filter_linear;

uint hash(uint x) {
	x = ((x >> uint(16)) ^ x) * uint(73244475);
	x = ((x >> uint(16)) ^ x) * uint(73244475);
	x = (x >> uint(16)) ^ x;
	return x;
}

float rand(inout uint seed) {
	seed = hash(seed + uint(2654435761));
	return float(seed % uint(65536)) / 65535.0;
}

void start() {
	uint seed = hash(NUMBER * uint(7919) + RANDOM_SEED);
	vec3 offset = (vec3(rand(seed), rand(seed), rand(seed)) * 2.0 - 1.0) * emit_radius;
	TRANSFORM = EMISSION_TRANSFORM * mat4(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.0, 1.0, 0.0, 0.0),
			vec4(0.0, 0.0, 1.0, 0.0), vec4(offset, 1.0));
	float angle = rand(seed) * 6.2831853;
	float c = mix(cos(radians(spread_deg)), 1.0, rand(seed));
	float s = sqrt(max(1.0 - c * c, 0.0));
	vec3 direction = vec3(cos(angle) * s, sin(angle) * s, c);
	VELOCITY = (EMISSION_TRANSFORM * vec4(direction, 0.0)).xyz * mix(speed_min, speed_max, rand(seed));
	CUSTOM.x = rand(seed) * 6.2831853;
	CUSTOM.y = 0.0;
	CUSTOM.z = (floor(rand(seed) * frames) + 0.5) / frames;
	CUSTOM.w = mix(size_min, size_max, rand(seed));
	COLOR = texture(color_ramp, vec2(0.0, 0.5));
}

void process() {
	// Każdy kłąb żyje trochę inaczej (od 65% do 100% czasu emitera).
	float life_rate = 1.0 / (LIFETIME * mix(0.65, 1.0, fract(CUSTOM.x * 0.1591549)));
	CUSTOM.y += DELTA * life_rate;
	float life = clamp(CUSTOM.y, 0.0, 1.0);
	vec3 position = TRANSFORM[3].xyz;
	vec3 swirl = vec3(
			sin(position.y * 0.55 + TIME * 0.8 + CUSTOM.x),
			0.5 * sin(position.z * 0.45 + TIME * 0.6 + CUSTOM.x * 2.0),
			cos(position.x * 0.5 + TIME * 0.7 + CUSTOM.x)) * turbulence;
	vec3 target = wind_velocity * wind_influence + swirl;
	VELOCITY += ((target - VELOCITY) * drag + vec3(0.0, buoyancy, 0.0)) * DELTA;
	COLOR = texture(color_ramp, vec2(life, 0.5));
	float scale = CUSTOM.w * mix(1.0, grow, 1.0 - (1.0 - life) * (1.0 - life));
	TRANSFORM[0].xyz = vec3(scale, 0.0, 0.0);
	TRANSFORM[1].xyz = vec3(0.0, scale, 0.0);
	TRANSFORM[2].xyz = vec3(0.0, 0.0, scale);
	if (CUSTOM.y >= 1.0) {
		ACTIVE = false;
	}
}
