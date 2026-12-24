// Rysowanie dymu objętościowego: promień z kamery przechodzi przez siatkę symulacji (scripts/effects/smoke_field.gd)
// i zbiera światło słońca, nieba, ziemi i błysku strzału. Cienie wewnątrz chmury pochodzą z przejścia "light"
// symulacji. Gorący gaz sam świeci (od białożółtego przez pomarańczowy do ciemnoczerwonego).
// Pudełko jest rysowane od środka (cull_front), więc dym widać także, gdy kamera jest w chmurze.
// Nieprzezroczyste obiekty (wóz, ziemia) ucinają promień według bufora głębi.
// Puste bloki (zgrubna siatka zajętości z symulacji) promień przeskakuje, więc pusty obszar prawie nic nie kosztuje.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, blend_premul_alpha, fog_disabled, shadows_disabled;

global uniform float thermal_view;

// Kanały: r = jasny dym prochowy, g = kurz, b = ciemny dym (sadza), a = ciepło.
uniform sampler3D scalars : filter_linear, repeat_disable;
// x = ile światła słońca dociera do komórki, y = ile światła nieba.
uniform sampler3D light : filter_linear, repeat_disable;
// Największa gęstość dymu (albo ciepła) w bloku 4 x 4 x 4 komórki.
uniform sampler3D occupancy : filter_nearest, repeat_disable;
// Drobne kłęby (szum komórkowy) i postrzępione pasma (szum gładki), oba powtarzalne.
uniform sampler3D billow_noise : filter_linear, repeat_enable;
uniform sampler3D wisp_noise : filter_linear, repeat_enable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

// Róg siatki w świecie. Skrypt ustawia go w tej samej klatce, w której siatka przesuwa się z wiatrem.
uniform vec3 corner = vec3(0.0);
uniform vec3 domain_size = vec3(33.6, 16.8, 33.6);
// Bok bloku zgrubnej siatki zajętości (m).
uniform float occupancy_block = 1.4;
// Znikanie całego obszaru (1 = widoczny, 0 = zniknął).
uniform float fade : hint_range(0.0, 1.0) = 1.0;
// Jak daleko wiatr przesunął powietrze (m): drobne kłęby płyną razem z dymem.
uniform vec3 noise_drift = vec3(0.0);
uniform float extinction = 1.5;
uniform float step_length = 0.2;
uniform int max_steps = 256;
uniform float detail_strength = 0.85;
// Ile razy na metr powtarza się szum kłębów i pasm.
uniform float billow_scale = 0.08;
uniform float wisp_scale = 0.26;

uniform vec3 sun_direction = vec3(0.3, 0.77, 0.56);
uniform vec3 sun_color : source_color = vec3(1.0, 0.96, 0.9);
uniform float sun_energy = 1.0;
uniform vec3 sky_color : source_color = vec3(0.5, 0.56, 0.64);
uniform vec3 ground_color : source_color = vec3(0.34, 0.34, 0.3);
uniform vec3 smoke_albedo : source_color = vec3(0.7, 0.68, 0.64);
uniform vec3 dust_albedo : source_color = vec3(0.62, 0.55, 0.45);
uniform vec3 soot_albedo : source_color = vec3(0.1, 0.095, 0.09);
// Błysk strzału: xyz pozycja, w zasięg (m). Kolor zawiera już jasność.
uniform vec4 flash_position = vec4(0.0, -1000.0, 0.0, 1.0);
uniform vec3 flash_color = vec3(0.0);
// Jasność świecenia gorącego gazu.
uniform float glow_strength = 1.0;
// 1 = dym zasłonowy z granatów (wielospektralny): w termowizji zasłania tak samo jak w dzień
// i widać go jako szarą ścianę. 0 = dym prochowy i kurz: w termowizji prawie przezroczyste.
uniform float thermal_block : hint_range(0.0, 1.0) = 0.0;
// Pas przy bocznych ścianach obszaru (m), w którym dym łagodnie i nierówno zanika (bez prostej krawędzi).
uniform float wall_soft = 2.0;

float henyey_greenstein(float cos_angle, float g) {
	float g2 = g * g;
	return (1.0 - g2) / pow(1.0 + g2 - 2.0 * g * cos_angle, 1.5);
}

vec2 box_hit(vec3 origin, vec3 direction, vec3 box_min, vec3 box_max) {
	vec3 inv = 1.0 / direction;
	vec3 t0 = (box_min - origin) * inv;
	vec3 t1 = (box_max - origin) * inv;
	vec3 near = min(t0, t1);
	vec3 far = max(t0, t1);
	return vec2(max(max(near.x, near.y), near.z), min(min(far.x, far.y), far.z));
}

// Kolor żaru gazu: ciemnoczerwony (ledwo ciepły), pomarańczowy, żółty, biało-żółty (najgorętszy).
vec3 incandescence(float heat) {
	vec3 color = mix(vec3(1.0, 0.16, 0.03), vec3(1.0, 0.5, 0.12), smoothstep(1.0, 2.0, heat));
	color = mix(color, vec3(1.0, 0.8, 0.45), smoothstep(2.0, 3.2, heat));
	return color * (0.8 + 5.5 * smoothstep(1.2, 3.5, heat));
}

void fragment() {
	vec3 world_vertex = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 ray_origin = CAMERA_POSITION_WORLD - corner;
	vec3 ray = normalize(world_vertex - CAMERA_POSITION_WORLD);
	vec3 safe_ray = ray + vec3(equal(ray, vec3(0.0))) * 1e-6;

	vec2 hit = box_hit(ray_origin, safe_ray, vec3(0.0), domain_size);
	float t_start = max(hit.x, 0.0);
	float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 scene = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float t_end = min(hit.y, length(scene.xyz / scene.w));
	if (t_end <= t_start) {
		discard;
	}

	float dt = max(step_length, (t_end - t_start) / float(max_steps));
	// Stałe (nie zmienia się w czasie) przesunięcie startu o ułamek kroku usuwa prążki bez migotania.
	float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float t = t_start + dt * jitter;

	float cos_sun = dot(ray, normalize(sun_direction));
	// Dym rozprasza światło trochę mocniej do przodu (jaśniejsza obwódka pod słońce), ale umiarkowanie,
	// żeby chmura nie zmieniała wyglądu przy obracaniu kamery.
	float phase = 0.5 + 0.5 * henyey_greenstein(cos_sun, 0.3);
	vec3 sun_light = sun_color * sun_energy * phase * 1.3;
	vec3 sky_light = sky_color * 0.75;
	vec3 ground_light = ground_color * 0.6;
	vec3 inv_size = 1.0 / domain_size;
	float thermal = clamp(thermal_view, 0.0, 1.0);

	vec3 color = vec3(0.0);
	float transmittance = 1.0;
	for (int i = 0; i < max_steps; i++) {
		if (t >= t_end || transmittance < 0.01) {
			break;
		}
		vec3 local = ray_origin + ray * t;
		// Pusty blok: skok do jego końca (plus ułamek kroku, żeby nie było prążków).
		if (textureLod(occupancy, local * inv_size, 0.0).r < 0.003) {
			vec3 block_min = floor(local / occupancy_block) * occupancy_block;
			vec3 exits = (block_min + step(0.0, ray) * occupancy_block - local) / safe_ray;
			t += max(min(min(exits.x, exits.y), exits.z), 0.0) + dt * (0.1 + jitter);
			continue;
		}
		vec4 s = textureLod(scalars, local * inv_size, 0.0) * fade;
		float raw = s.r + s.g * 1.25 + s.b * 2.0;
		float glow = smoothstep(1.2, 2.8, s.a) * (1.0 - thermal);
		if (raw < 0.003 && glow <= 0.0) {
			t += dt;
			continue;
		}
		// Drobne kłęby i postrzępione brzegi, których siatka nie ma. Rdzeń chmury zostaje gęsty,
		// a im rzadszy dym, tym mocniej szum go wygryza.
		vec3 world = local + corner;
		vec3 q = world - noise_drift;
		float billow = textureLod(billow_noise, q * billow_scale, 0.0).r;
		float wisp = textureLod(wisp_noise, q * wisp_scale, 0.0).r;
		float shape = billow * 0.65 + wisp * 0.35;
		float edge = 1.0 - smoothstep(0.02, 0.9, raw);
		float erosion = edge * 0.6 * detail_strength;
		float density = raw * smoothstep(erosion, erosion + 0.3, shape) * (0.75 + 0.5 * shape);
		vec2 to_wall = min(local.xz, domain_size.xz - local.xz);
		density *= smoothstep(0.0, wall_soft * (0.5 + shape), min(to_wall.x, to_wall.y));
		// Gorący gaz bez dymu też trochę zasłania (świeci i jest „gęsty” optycznie).
		float hot = glow * 0.5 * (0.5 + shape);
		// Dym zasłonowy jest w termowizji jeszcze gęstszy niż w dzień (cząstki fosforu zatrzymują podczerwień),
		// więc gorący wóz za zasłoną nie prześwituje.
		float thermal_see_through = mix(0.1 + 0.25 * min(s.a, 2.0), 3.0, thermal_block);
		float sigma = (density + hot) * extinction * mix(1.0, thermal_see_through, thermal);
		if (sigma > 0.0) {
			vec3 source = vec3(0.0);
			if (density > 0.0) {
				vec2 l = textureLod(light, local * inv_size, 0.0).xy;
				vec3 albedo = (s.r * smoke_albedo + s.g * 1.25 * dust_albedo + s.b * 2.0 * soot_albedo) / max(raw, 1e-4);
				// Światło z dołu (od ziemi) słabnie wyżej w chmurze, z nieba słabnie w środku.
				vec3 scatter = sun_light * l.x + sky_light * (0.3 + 0.7 * l.y) + ground_light * (1.0 - 0.5 * l.y);
				vec3 to_flash = flash_position.xyz - world;
				scatter += flash_color / (1.0 + dot(to_flash, to_flash) / (flash_position.w * flash_position.w));
				// Żar w chmurze oświetla też dym wokół siebie.
				scatter += incandescence(s.a) * glow * 0.3;
				source = albedo * scatter * density;
			}
			source += incandescence(s.a) * glow_strength * hot;
			vec3 radiance = source / max(density + hot, 1e-4);
			// W termowizji widać ciepło, a dym jest prawie przezroczysty.
			// Dym zasłonowy w termowizji: jednolita, lekko ciepła szarość (cząstki fosforu są cieplejsze od tła).
			vec3 thermal_radiance = vec3(0.06 + 0.9 * min(s.a, 2.0) + thermal_block * 0.22);
			radiance = mix(radiance, thermal_radiance, thermal);
			float step_transmittance = exp(-sigma * dt);
			color += transmittance * radiance * (1.0 - step_transmittance);
			transmittance *= step_transmittance;
		}
		t += dt;
	}
	if (transmittance > 0.995) {
		discard;
	}
	ALBEDO = color;
	ALPHA = 1.0 - transmittance;
}
