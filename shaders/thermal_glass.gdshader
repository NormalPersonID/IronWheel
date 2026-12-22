shader_type spatial;
// Szyba kamery termowizyjnej: ciemne, lustrzane szkło z fioletowym połyskiem,
// który pod kątem przechodzi w zielonkawy (jak powłoka na prawdziwych szybach germanowych).

uniform vec3 face_tint : source_color = vec3(0.42, 0.16, 0.70);
uniform vec3 edge_tint : source_color = vec3(0.20, 0.60, 0.45);
// Lekka poświata, żeby szybę było widać także w cieniu.
uniform float glow = 0.06;

void fragment() {
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 tint = mix(face_tint, edge_tint, smoothstep(0.3, 0.95, edge));
	ALBEDO = tint;
	METALLIC = 1.0;
	ROUGHNESS = 0.08;
	EMISSION = face_tint * glow;
}
