shader_type fog;
// Wolumetryczna mgiełka dymu (FogVolume) wokół wylotu lufy. Łapie światło błysku strzału
// i słońca. Gęstość z dwóch warstw szumu 3D, miękki, postrzępiony brzeg.
// Emisja = żar gazów prochowych przez pierwsze ułamki sekundy.

uniform float density = 1.0;
uniform vec3 albedo : source_color = vec3(0.8, 0.78, 0.74);
uniform vec3 emission : source_color = vec3(1.0, 0.55, 0.2);
uniform float emission_energy = 0.0;
uniform sampler3D noise_texture : repeat_enable, filter_linear;
uniform float noise_scale = 0.22;
uniform vec3 noise_offset = vec3(0.0);

void fog() {
	vec3 local = UVW * 2.0 - 1.0;
	float radial = length(local);
	float coarse = texture(noise_texture, WORLD_POSITION * noise_scale + noise_offset).r;
	float fine = texture(noise_texture, WORLD_POSITION * noise_scale * 2.7 - noise_offset * 1.3).r;
	float billow = coarse * 0.65 + fine * 0.35;
	float shape = 1.0 - smoothstep(0.2, 1.0, radial + (billow - 0.5) * 1.2);
	float amount = shape * smoothstep(0.42, 0.75, billow + (1.0 - radial) * 0.25);
	DENSITY = density * amount;
	ALBEDO = albedo;
	// Żar świeci tylko tam, gdzie jest dym (bez świecącej "skorupy" na brzegu kłębu).
	EMISSION = emission * emission_energy * amount * (1.0 - radial);
}
