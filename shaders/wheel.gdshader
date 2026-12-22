shader_type spatial;
// Koło: guma na zewnątrz, felga w kolorze pancerza w środku.
// Granica jest liczona z odległości od osi koła, więc w Blenderze nic nie trzeba zaznaczać.

uniform vec3 rim_color : source_color = vec3(0.34, 0.36, 0.23);
uniform vec3 tyre_color : source_color = vec3(0.05, 0.05, 0.05);
// Promień felgi w metrach. Wszystko dalej od osi to opona.
uniform float rim_radius = 0.33;
// Oś koła w układzie siatki (w tym modelu: Y).
uniform vec3 axle = vec3(0.0, 1.0, 0.0);

varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	vec3 a = normalize(axle);
	float radius = length(local_position - a * dot(local_position, a));
	float tyre = step(rim_radius, radius);
	ALBEDO = mix(rim_color, tyre_color, tyre);
	ROUGHNESS = mix(0.75, 0.95, tyre);
}
