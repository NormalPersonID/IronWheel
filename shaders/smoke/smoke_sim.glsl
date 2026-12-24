// Symulacja dymu objętościowego na siatce 3D (shader obliczeniowy). Każdy krok czasu to kilka przejść,
// wybieranych przez wersję shadera (scripts/effects/smoke_gpu.gd uruchamia je po kolei):
//   obstacles        komórki zajęte przez ziemię i bryły wozów (z ich prędkością, więc jadący wóz pcha dym),
//   curl             wirowość pola prędkości (do podtrzymania kłębów),
//   advect_velocity  przeniesienie prędkości, wypór ciepłego gazu, zawirowania, opór do wiatru, emitery,
//   divergence       źródła i ujścia powietrza,
//   jacobi           ciśnienie (wiele iteracji): powietrze nie może się ścisnąć, więc opływa przeszkody,
//   project          odjęcie gradientu ciśnienia,
//   advect_scalars   przeniesienie dymu, kurzu, sadzy i ciepła (z opadaniem kurzu),
//   correct_scalars  poprawka MacCormacka (kłęby się nie rozmywają), zanikanie, emitery,
//   light            przepuszczalność światła słońca i nieba w każdej komórce (cienie wewnątrz chmury),
//   occupancy        zgrubna siatka (4 x 4 x 4 komórki): gdzie w ogóle jest dym (rysowanie pomija pustkę).
// Kanały skalarne: r = jasny dym prochowy, g = kurz, b = ciemny dym (sadza), a = ciepło.
// Siatka płynie z wiatrem razem z dymem: przesuwa się o całe komórki (`shift`), a przejścia czytają
// dane z poprzedniego kroku z tym przesunięciem. Dzięki temu dym nie dochodzi do ściany obszaru.

#[versions]

obstacles = "#define PASS_OBSTACLES";
curl = "#define PASS_CURL";
advect_velocity = "#define PASS_ADVECT_VELOCITY";
divergence = "#define PASS_DIVERGENCE";
jacobi = "#define PASS_JACOBI";
project = "#define PASS_PROJECT";
advect_scalars = "#define PASS_ADVECT_SCALARS";
correct_scalars = "#define PASS_CORRECT_SCALARS";
light = "#define PASS_LIGHT";
occupancy = "#define PASS_OCCUPANCY";

#[compute]

#version 450

#VERSION_DEFINES

layout(local_size_x = 8, local_size_y = 4, local_size_z = 8) in;

layout(set = 0, binding = 0, std140) uniform Params {
	ivec4 size; // xyz: liczba komórek, w: liczba emiterów
	ivec4 counts; // x: liczba brył, yzw: przesunięcie siatki od poprzedniego kroku (komórki)
	vec4 origin; // xyz: róg siatki w świecie, w: rozmiar komórki (m)
	vec4 wind; // xyz: wiatr (m/s), w: krok czasu (s)
	vec4 sun; // xyz: kierunek do słońca, w: wysokość ziemi w świecie
	vec4 c1; // wypór, zawirowania, zanikanie dymu, stygnięcie
	vec4 c2; // opadanie kurzu (m/s), opór liniowy (1/s), zanikanie kurzu, gęstość optyczna
	vec4 c3; // zanikanie sadzy, czas, zanikanie przy ścianach (m), opór kwadratowy (1/m)
	vec4 c4; // zawirowania z szumu (m/s²), skala szumu (1/m), los obszaru, ciężar kurzu
	vec4 c5; // x: mieszanie z powietrzem (m²/s), yzw: jak daleko wiatr przesunął powietrze (m, dla szumu)
} p;

struct Emitter {
	vec4 a; // xyz: początek odcinka, w: promień
	vec4 b; // xyz: koniec odcinka, w: jak mocno narzuca prędkość (0..1)
	vec4 velocity; // xyz: prędkość, w: prędkość rozchodzenia się na boki (od osi odcinka)
	vec4 amounts; // dym, kurz, sadza, ciepło na sekundę
	vec4 extra; // x: spłaszczenie rozchodzenia (1 = tylko poziomo), y: losowe zawirowanie (m/s), z: rozprężanie gazu (1/s), w: los
};

struct Box {
	vec4 center;
	vec4 ax; // xyz: oś, w: połowa długości wzdłuż osi
	vec4 ay;
	vec4 az;
	vec4 lin; // prędkość liniowa bryły
	vec4 ang; // prędkość kątowa bryły
	vec4 com; // środek obrotu
};

#if defined(PASS_ADVECT_VELOCITY) || defined(PASS_CORRECT_SCALARS) || defined(PASS_DIVERGENCE)
layout(set = 0, binding = 1, std430) restrict readonly buffer Emitters {
	Emitter emitters[];
};
#endif

#ifdef PASS_OBSTACLES
layout(set = 0, binding = 2, std430) restrict readonly buffer Boxes {
	Box boxes[];
};
#endif

bool outside(ivec3 c) {
	return any(lessThan(c, ivec3(0))) || any(greaterThanEqual(c, p.size.xyz));
}

ivec3 clamp_cell(ivec3 c) {
	return clamp(c, ivec3(0), p.size.xyz - 1);
}

// Komórka poprzedniego kroku, która odpowiada komórce `c` po przesunięciu siatki.
ivec3 previous(ivec3 c) {
	return c + p.counts.yzw;
}

vec3 world_of(ivec3 c) {
	return p.origin.xyz + (vec3(c) + 0.5) * p.origin.w;
}

// Ściany boczne i sufit są otwarte: tam wieje wiatr, a dym ucieka.
bool open_border(ivec3 c) {
	return c.x == 0 || c.z == 0 || c.x == p.size.x - 1 || c.z == p.size.z - 1 || c.y == p.size.y - 1;
}

#if defined(PASS_ADVECT_VELOCITY) || defined(PASS_CORRECT_SCALARS) || defined(PASS_DIVERGENCE)
vec3 hash3(vec3 q) {
	q = fract(q * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yxz + 33.33);
	return fract((q.xxy + q.yxx) * q.zyx);
}

// Szum wartości (gładki), żeby wyrzut gazu był poszarpany, a nie gładką kulą.
float value_noise(vec3 q) {
	vec3 i = floor(q);
	vec3 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash3(i).x;
	float n100 = hash3(i + vec3(1, 0, 0)).x;
	float n010 = hash3(i + vec3(0, 1, 0)).x;
	float n110 = hash3(i + vec3(1, 1, 0)).x;
	float n001 = hash3(i + vec3(0, 0, 1)).x;
	float n101 = hash3(i + vec3(1, 0, 1)).x;
	float n011 = hash3(i + vec3(0, 1, 1)).x;
	float n111 = hash3(i + vec3(1, 1, 1)).x;
	return mix(mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y), mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y), f.z);
}

// Waga emitera w punkcie: 1 przy osi odcinka, 0 za promieniem. Zwraca też kierunek od osi.
float emitter_weight(Emitter e, vec3 w, out vec3 away) {
	vec3 ab = e.b.xyz - e.a.xyz;
	float t = clamp(dot(w - e.a.xyz, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
	vec3 offset = w - (e.a.xyz + ab * t);
	offset.y *= 1.0 - e.extra.x;
	float d = length(offset);
	away = d > 1e-4 ? offset / d : vec3(0.0, 1.0, 0.0);
	d = length(w - (e.a.xyz + ab * t));
	float r = max(e.a.w, p.origin.w * 0.75);
	return 1.0 - smoothstep(r * 0.35, r, d);
}
#endif

#ifdef PASS_OBSTACLES

layout(set = 0, binding = 3, rgba16f) uniform restrict writeonly image3D obstacles_out;

void main() {
	ivec3 c = ivec3(gl_GlobalInvocationID);
	if (outside(c)) {
		return;
	}
	vec3 w = world_of(c);
	vec4 o = vec4(0.0);
	if (w.y < p.sun.w) {
		o = vec4(0.0, 0.0, 0.0, 1.0);
	}
	for (int i = 0; i < p.counts.x; i++) {
		Box b = boxes[i];
		vec3 d = w - b.center.xyz;
		if (abs(dot(d, b.ax.xyz)) <= b.ax.w && abs(dot(d, b.ay.xyz)) <= b.ay.w && abs(dot(d, b.az.xyz)) <= b.az.w) {
			o = vec4(b.lin.xyz + cross(b.ang.xyz, w - b.com.xyz), 1.0);
		}
	}
	imageStore(obstacles_out, c, o);
}

#endif

#ifdef PASS_CURL

layout(set = 0, binding = 3) uniform sampler3D velocity_in;
layout(set = 0, binding = 4, rgba16f) uniform restrict writeonly image3D curl_out;

vec3 velocity_at(ivec3 c) {
	return texelFetch(velocity_in, clamp_cell(c), 0).xyz;
}

void main() {
	ivec3 c = ivec3(gl_GlobalInvocationID);
	if (outside(c)) {
		return;
	}
	ivec3 o = previous(c);
	vec3 l = velocity_at(o - ivec3(1, 0, 0));
	vec3 r = velocity_at(o + ivec3(1, 0, 0));
	vec3 d = velocity_at(o - ivec3(0, 1, 0));
	vec3 u = velocity_at(o + ivec3(0, 1, 0));
	vec3 b = velocity_at(o - ivec3(0, 0, 1));
	vec3 f = velocity_at(o + ivec3(0, 0, 1));
	vec3 w = vec3((u.z - d.z) - (f.y - b.y), (f.x - b.x) - (r.z - l.z), (r.y - l.y) - (u.x - d.x)) * (0.5 / p.origin.w);
	imageStore(curl_out, c, vec4(w, length(w)));
}

#endif

#ifdef PASS_ADVECT_VELOCITY

layout(set = 0, binding = 3) uniform sampler3D velocity_in;
layout(set = 0, binding = 4) uniform sampler3D curl_in;
layout(set = 0, binding = 5) uniform sampler3D scalars_in;
layout(set = 0, binding = 6, rgba16f) uniform restrict readonly image3D obstacles;
layout(set = 0, binding = 7, rgba16f) uniform restrict writeonly image3D velocity_out;

float curl_strength(ivec3 c) {
	return texelFetch(curl_in, clamp_cell(c), 0).w;
}

void main() {
	ivec3 c = ivec3(gl_GlobalInvocationID);
	if (outside(c)) {
		return;
	}
	vec4 solid = imageLoad(obstacles, c);
	if (solid.w > 0.5) {
		imageStore(velocity_out, c, vec4(solid.xyz, 0.0));
		return;
	}
	if (open_border(c)) {
		imageStore(velocity_out, c, vec4(p.wind.xyz, 0.0));
		return;
	}
	float h = p.origin.w;
	float dt = p.wind.w;
	ivec3 o = clamp_cell(previous(c));
	vec3 u = texelFetch(velocity_in, o, 0).xyz;
	vec3 back = vec3(previous(c)) + 0.5 - u * dt / h;
	vec3 v = texture(velocity_in, back / vec3(p.size.xyz)).xyz;

	// Ciepły gaz się unosi, ciężki kurz lekko ciągnie w dół.
	vec4 s = texelFetch(scalars_in, o, 0);
	v.y += (p.c1.x * s.a - p.c4.w * s.g) * dt;
	vec3 w = world_of(c);

	// Nieregularne zawirowania w dymie (szum płynie z wiatrem), więc żaden kłąb nie jest gładki.
	float smoke_here = min(s.r + s.g + s.b, 1.0);
	if (smoke_here > 0.01) {
		// Szum płynie z powietrzem (przesunięcie od wiatru) i powoli się zmienia; dwie wielkości wirów.
		vec3 q = (w - p.c5.yzw) * p.c4.y + vec3(p.c4.z, p.c3.y * 0.25, -p.c4.z);
		vec3 n = vec3(value_noise(q), value_noise(q + vec3(31.4, 7.1, 0.0)), value_noise(q + vec3(0.0, 13.7, 47.2))) - 0.5;
		vec3 q2 = q * 2.7 + vec3(17.0, -p.c3.y * 0.4, 5.0);
		vec3 n2 = vec3(value_noise(q2), value_noise(q2 + vec3(11.3, 23.9, 0.0)), value_noise(q2 + vec3(0.0, 5.2, 37.7))) - 0.5;
		v += (n * 2.0 + n2) * p.c4.x * smoke_here * dt;
	}

	// Podtrzymanie zawirowań, które siatka by rozmyła (vorticity confinement).
	vec3 g = vec3(curl_strength(c + ivec3(1, 0, 0)) - curl_strength(c - ivec3(1, 0, 0)),
			curl_strength(c + ivec3(0, 1, 0)) - curl_strength(c - ivec3(0, 1, 0)),
			curl_strength(c + ivec3(0, 0, 1)) - curl_strength(c - ivec3(0, 0, 1)));
	float g_length = length(g);
	if (g_length > 1e-5) {
		v += p.c1.y * h * cross(g / g_length, texelFetch(curl_in, c, 0).xyz) * dt;
	}

	// Opór i mieszanie z otaczającym powietrzem: szybki strumień hamuje mocniej.
	vec3 relative = v - p.wind.xyz;
	v -= relative * min(1.0, (p.c2.y + p.c3.w * length(relative)) * dt);

	for (int i = 0; i < p.size.w; i++) {
		Emitter e = emitters[i];
		vec3 away;
		float weight = emitter_weight(e, w, away);
		if (weight > 0.0) {
			vec3 jitter = (hash3(w * 1.7 + p.c3.y * 13.1 + e.extra.w) - 0.5) * 2.0 * e.extra.y;
			v = mix(v, e.velocity.xyz + away * e.velocity.w + jitter, clamp(weight * e.b.w, 0.0, 1.0));
		}
	}
	imageStore(velocity_out, c, vec4(v, 0.0));
}

#endif

#ifdef PASS_DIVERGENCE

layout(set = 0, binding = 3) uniform sampler3D velocity_in;
layout(set = 0, binding = 4, rgba16f) uniform restrict readonly image3D obstacles;
layout(set = 0, binding = 5, r32f) uniform restrict writeonly image3D divergence_out;

vec3 neighbour(ivec3 n, vec3 self) {
	if (outside(n)) {
		return self;
	}
	vec4 solid = imageLoad(obstacles, n);
	return solid.w > 0.5 ? solid.xyz : texelFetch(velocity_in, n, 0).xyz;
}

void main() {
	ivec3 c = ivec3(gl_GlobalInvocationID);
	if (outside(c)) {
		return;
	}
	if (imageLoad(obstacles, c).w > 0.5) {
		imageStore(divergence_out, c, vec4(0.0));
		return;
	}
	vec3 self = texelFetch(velocity_in, c, 0).xyz;
	float div = neighbour(c + ivec3(1, 0, 0), self).x - neighbour(c - ivec3(1, 0, 0), self).x
			+ neighbour(c + ivec3(0, 1, 0), self).y - neighbour(c - ivec3(0, 1, 0), self).y
			+ neighbour(c + ivec3(0, 0, 1), self).z - neighbour(c - ivec3(0, 0, 1), self).z;
	div *= 0.5 / p.origin.w;
	// Gorący gaz z lufy i z wybuchu rozpręża się i odpycha powietrze dookoła.
	vec3 w = world_of(c);
	for (int i = 0; i < p.size.w; i++) {
		vec3 away;
		div -= emitters[i].extra.z * emitter_weight(emitters[i], w, away);
	}
	imageStore(divergence_out, c, vec4(div));
}

#endif

#ifdef PASS_JACOBI

layout(set = 0, binding = 3, r32f) uniform restrict readonly image3D pressure_in;
layout(set = 0, binding = 4, r32f) uniform restrict writeonly image3D pressure_out;
layout(set = 0, binding = 5, r32f) uniform restrict readonly image3D divergence;
layout(set = 0, binding = 6, rgba16f) uniform restrict readonly image3D obstacles;

// Ciśnienie sąsiada: za otwartą ścianą 0, w przeszkodzie takie jak w komórce (brak przepływu przez ścianę).
float pressure_at(ivec3 n, float self) {
	if (outside(n)) {
		return 0.0;
	}
	return imageLoad(obstacles, n).w > 0.5 ? self : imageLoad(pressure_in, n).r;
}

void main() {
	ivec3 c = ivec3(gl_GlobalInvocationID);
	if (outside(c)) {
		return;
	}
	if (imageLoad(obstacles, c).w > 0.5) {
		imageStore(pressure_out, c, vec4(0.0));
		return;
	}
	float self = imageLoad(pressure_in, c).r;
	float sum = pressure_at(c + ivec3(1, 0, 0), self) + pressure_at(c - ivec3(1, 0, 0), self)
			+ pressure_at(c + ivec3(0, 1, 0), self) + pressure_at(c - ivec3(0, 1, 0), self)
			+ pressure_at(c + ivec3(0, 0, 1), self) + pressure_at(c - ivec3(0, 0, 1), self);
	float h = p.origin.w;
	imageStore(pressure_out, c, vec4((sum - imageLoad(divergence, c).r * h * h) / 6.0));
}

#endif

#ifdef PASS_PROJECT

layout(set = 0, binding = 3) uniform sampler3D velocity_in;
layout(set = 0, binding = 4, r32f) uniform restrict readonly image3D pressure;
layout(set = 0, binding = 5, rgba16f) uniform restrict readonly image3D obstacles;
layout(set = 0, binding = 6, rgba16f) uniform restrict writeonly image3D velocity_out;

float pressure_at(ivec3 n, float self) {
	if (outside(n)) {
		return 0.0;
	}
	return imageLoad(obstacles, n).w > 0.5 ? self : imageLoad(pressure, n).r;
}

void main() {
	ivec3 c = ivec3(gl_GlobalInvocationID);
	if (outside(c)) {
		return;
	}
	vec4 solid = imageLoad(obstacles, c);
	if (solid.w > 0.5) {
		imageStore(velocity_out, c, vec4(solid.xyz, 0.0));
		return;
	}
	vec3 v = texelFetch(velocity_in, c, 0).xyz;
	if (!open_border(c)) {
		float self = imageLoad(pressure, c).r;
		vec3 gradient = vec3(pressure_at(c + ivec3(1, 0, 0), self) - pressure_at(c - ivec3(1, 0, 0), self),
				pressure_at(c + ivec3(0, 1, 0), self) - pressure_at(c - ivec3(0, 1, 0), self),
				pressure_at(c + ivec3(0, 0, 1), self) - pressure_at(c - ivec3(0, 0, 1), self));
		v -= gradient * (0.5 / p.origin.w);
	}
	imageStore(velocity_out, c, vec4(v, 0.0));
}

#endif

#if defined(PASS_ADVECT_SCALARS) || defined(PASS_CORRECT_SCALARS)

// Punkt, z którego przypłynęła zawartość komórki (w komórkach). Kurz dodatkowo opada.
vec3 trace(ivec3 c, vec3 u, float direction, bool dust) {
	vec3 velocity = u;
	if (dust) {
		velocity.y -= p.c2.x;
	}
	return vec3(c) + 0.5 - direction * velocity * p.wind.w / p.origin.w;
}

// To samo, ale w komórkach poprzedniego kroku (przed przesunięciem siatki).
vec3 trace_previous(ivec3 c, vec3 u, bool dust) {
	return trace(c, u, 1.0, dust) + vec3(p.counts.yzw);
}

#endif

#ifdef PASS_ADVECT_SCALARS

layout(set = 0, binding = 3) uniform sampler3D scalars_in;
layout(set = 0, binding = 4) uniform sampler3D velocity_in;
layout(set = 0, binding = 5, rgba16f) uniform restrict writeonly image3D scalars_out;

void main() {
	ivec3 c = ivec3(gl_GlobalInvocationID);
	if (outside(c)) {
		return;
	}
	vec3 inv_size = 1.0 / vec3(p.size.xyz);
	vec3 u = texelFetch(velocity_in, c, 0).xyz;
	vec4 s = texture(scalars_in, trace_previous(c, u, false) * inv_size);
	s.g = texture(scalars_in, trace_previous(c, u, true) * inv_size).g;
	imageStore(scalars_out, c, s);
}

#endif

#ifdef PASS_CORRECT_SCALARS

layout(set = 0, binding = 3) uniform sampler3D scalars_in;
layout(set = 0, binding = 4) uniform sampler3D scalars_advected;
layout(set = 0, binding = 5) uniform sampler3D velocity_in;
layout(set = 0, binding = 6, rgba16f) uniform restrict readonly image3D obstacles;
layout(set = 0, binding = 7, rgba16f) uniform restrict writeonly image3D scalars_out;

// Najmniejsza i największa wartość wokół punktu: poprawka nie może wyjść poza nie (bez prążków).
void neighbourhood(vec3 q, out vec4 low, out vec4 high) {
	ivec3 base = ivec3(floor(q - 0.5));
	low = vec4(1e9);
	high = vec4(-1e9);
	for (int i = 0; i < 8; i++) {
		vec4 v = texelFetch(scalars_in, clamp_cell(base + ivec3(i & 1, (i >> 1) & 1, (i >> 2) & 1)), 0);
		low = min(low, v);
		high = max(high, v);
	}
}

void main() {
	ivec3 c = ivec3(gl_GlobalInvocationID);
	if (outside(c)) {
		return;
	}
	if (open_border(c) || imageLoad(obstacles, c).w > 0.5) {
		imageStore(scalars_out, c, vec4(0.0));
		return;
	}
	float h = p.origin.w;
	float dt = p.wind.w;
	vec3 inv_size = 1.0 / vec3(p.size.xyz);
	vec3 u = texelFetch(velocity_in, c, 0).xyz;
	vec4 advected = texelFetch(scalars_advected, c, 0);
	// MacCormack: przenieś wynik z powrotem i popraw o połowę błędu.
	vec4 back = texture(scalars_advected, trace(c, -u, 1.0, false) * inv_size);
	back.g = texture(scalars_advected, (vec3(c) + 0.5 + (u - vec3(0.0, p.c2.x, 0.0)) * dt / h) * inv_size).g;
	vec4 s = advected + 0.5 * (texelFetch(scalars_in, clamp_cell(previous(c)), 0) - back);
	vec4 low;
	vec4 high;
	neighbourhood(trace_previous(c, u, false), low, high);
	vec4 dust_low;
	vec4 dust_high;
	neighbourhood(trace_previous(c, u, true), dust_low, dust_high);
	low.g = dust_low.g;
	high.g = dust_high.g;
	s = clamp(s, low, high);

	// Mieszanie z powietrzem (dyfuzja burzliwa): chmura rośnie, rzednie i ma miękkie brzegi.
	vec4 around = texelFetch(scalars_advected, clamp_cell(c + ivec3(1, 0, 0)), 0)
			+ texelFetch(scalars_advected, clamp_cell(c - ivec3(1, 0, 0)), 0)
			+ texelFetch(scalars_advected, clamp_cell(c + ivec3(0, 1, 0)), 0)
			+ texelFetch(scalars_advected, clamp_cell(c - ivec3(0, 1, 0)), 0)
			+ texelFetch(scalars_advected, clamp_cell(c + ivec3(0, 0, 1)), 0)
			+ texelFetch(scalars_advected, clamp_cell(c - ivec3(0, 0, 1)), 0);
	s += min(p.c5.x * dt / (h * h), 0.15) * (around - 6.0 * advected);

	// Przy ścianach obszaru dym rzednie, zamiast znikać nagle na granicy. Szerokość tego pasa zmienia się
	// z szumem (w przestrzeni i powoli w czasie), więc dym nie kończy się równą ścianą.
	vec3 w = world_of(c);
	vec3 from_wall = min(vec3(c), vec3(p.size.xyz - 1) - vec3(c)) * h;
	float wall = min(min(from_wall.x, from_wall.z), from_wall.y + 100.0 * float(c.y < p.size.y / 2));
	float soft = p.c3.z * (0.4 + 1.2 * value_noise(w * 0.09 + vec3(0.0, p.c3.y * 0.05, 0.0)));
	s *= 1.0 - (1.0 - smoothstep(0.0, soft, wall)) * min(1.0, 3.0 * dt);

	s.r *= exp(-p.c1.z * dt);
	s.g *= exp(-p.c2.z * dt);
	s.b *= exp(-p.c3.x * dt);
	// Bardzo gorący gaz (świecący) stygnie w ułamku sekundy, ciepły kilka sekund i przez ten czas się unosi.
	s.a *= exp(-(p.c1.w * max(s.a - 1.0, 0.0) + 0.3) * dt);

	for (int i = 0; i < p.size.w; i++) {
		Emitter e = emitters[i];
		vec3 away;
		float weight = emitter_weight(e, w, away);
		if (weight > 0.0) {
			float clumps = 0.15 + 1.7 * value_noise(w * 0.8 + e.extra.w + p.c3.y * 2.0);
			s += e.amounts * weight * clumps * dt;
		}
	}
	imageStore(scalars_out, c, clamp(s, vec4(0.0), vec4(6.0)));
}

#endif

#ifdef PASS_LIGHT

layout(set = 0, binding = 3) uniform sampler3D scalars_in;
layout(set = 0, binding = 4, rgba16f) uniform restrict writeonly image3D scalars_out;
layout(set = 0, binding = 5, rgba16f) uniform restrict writeonly image3D light_out;

float optical_density(vec4 s) {
	return s.r + s.g * 1.25 + s.b * 2.0;
}

// Grubość optyczna od komórki w danym kierunku (kroki rosną z odległością).
float optical_depth(vec3 from, vec3 direction, int steps) {
	vec3 inv_size = 1.0 / vec3(p.size.xyz);
	float depth = 0.0;
	float t = 0.5;
	for (int i = 0; i < steps; i++) {
		float step_length = 0.7 + float(i) * 0.15;
		vec3 q = from + direction * (t + step_length * 0.5);
		if (any(lessThan(q, vec3(0.0))) || any(greaterThan(q, vec3(p.size.xyz)))) {
			break;
		}
		depth += optical_density(textureLod(scalars_in, q * inv_size, 0.0)) * step_length;
		t += step_length;
	}
	return depth * p.origin.w;
}

void main() {
	ivec3 c = ivec3(gl_GlobalInvocationID);
	if (outside(c)) {
		return;
	}
	vec4 s = texelFetch(scalars_in, c, 0);
	imageStore(scalars_out, c, s);
	vec3 from = vec3(c) + 0.5;
	float sun = exp(-p.c2.w * optical_depth(from, p.sun.xyz, 22));
	float sky = exp(-0.5 * p.c2.w * optical_depth(from, vec3(0.0, 1.0, 0.0), 10));
	imageStore(light_out, c, vec4(sun, sky, 0.0, 0.0));
}

#endif

#ifdef PASS_OCCUPANCY

layout(set = 0, binding = 3, rgba16f) uniform restrict readonly image3D scalars_in;
layout(set = 0, binding = 4, r32f) uniform restrict writeonly image3D occupancy_out;

// Największa gęstość w bloku 4 x 4 x 4 komórki (z zapasem jednej komórki na filtrowanie).
void main() {
	ivec3 c = ivec3(gl_GlobalInvocationID);
	if (any(greaterThanEqual(c, (p.size.xyz + 3) / 4))) {
		return;
	}
	ivec3 base = c * 4 - 1;
	float most = 0.0;
	for (int i = 0; i < 216; i++) {
		vec4 s = imageLoad(scalars_in, clamp_cell(base + ivec3(i % 6, (i / 6) % 6, i / 36)));
		// Gorący gaz też się liczy, bo świeci, nawet gdy jest w nim mało dymu.
		most = max(most, max(s.r + s.g * 1.25 + s.b * 2.0, (s.a - 0.8) * 0.5));
	}
	imageStore(occupancy_out, c, vec4(most));
}

#endif
