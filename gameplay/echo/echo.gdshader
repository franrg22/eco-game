shader_type canvas_item;
// Holograma de los ecos: tinte cian, líneas de escaneo, parpadeo y disolución por bloques.

uniform vec4 tint : source_color = vec4(0.36, 0.88, 1.0, 1.0);
uniform float strength = 1.7;
uniform float seed = 0.0;
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	float scan = 0.7 + 0.3 * sin((UV.y * 40.0 - TIME * 5.0 + seed) * 3.14159);
	float flick = 0.82 + 0.18 * sin(TIME * 13.0 + seed * 7.0);
	float block = hash(floor(UV * 16.0) + vec2(seed, floor(TIME * 10.0)));
	float alive = step(dissolve, block);
	COLOR = vec4(tint.rgb * (0.35 + lum * 1.6) * strength, tex.a * scan * flick * alive * 0.8);
}
