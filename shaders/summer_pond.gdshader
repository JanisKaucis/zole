// A small pond on a summer night: dark water reflecting the dusk sky, a grassy
// muddy shore, and rings of ripples spreading from where it was hit
// (`ripple` = seconds since the hit, `hit` in UV).
shader_type canvas_item;
#include "res://shaders/noise.gdshaderinc"

uniform float ripple = 100.0;
uniform vec2 hit = vec2(0.5, 0.5);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float shape = r + (fbm(UV * 6.0) - 0.5) * 0.18;
	if (shape > 1.0) {
		discard;
	}
	float water_mask = 1.0 - smoothstep(0.76, 0.8, shape);
	vec3 shore = mix(vec3(0.2, 0.16, 0.08), vec3(0.16, 0.36, 0.12), fbm(UV * 16.0));
	// dusk reflected: pink-gold at the top, deep blue below
	vec3 water = mix(vec3(0.85, 0.55, 0.45), vec3(0.05, 0.14, 0.24), smoothstep(0.1, 0.75, UV.y));
	water = mix(water, vec3(0.04, 0.1, 0.18), 0.45 + 0.2 * fbm(UV * 4.0 + TIME * 0.03));
	// gentle wavelets
	float w = sin((UV.x * 3.0 + UV.y) * 30.0 + TIME * 1.5 + fbm(UV * 5.0) * 6.0);
	water += vec3(0.6, 0.55, 0.5) * smoothstep(0.92, 1.0, w) * 0.18;
	// ripples from the hit
	vec2 d = (UV - hit) * vec2(2.5, 1.0);
	float dist = length(d);
	float front = ripple * 0.35;
	float rings = sin((dist - front) * 70.0);
	float env = exp(-ripple * 1.2) * (1.0 - smoothstep(0.0, 0.08, abs(dist - front * 0.7) - front * 0.3));
	water += vec3(0.75, 0.8, 0.85) * smoothstep(0.6, 1.0, rings) * env * 0.6;
	vec3 col = mix(shore, water, water_mask);
	// a dark rim where the water meets the shore
	col *= 1.0 - 0.35 * (smoothstep(0.7, 0.78, shape) * (1.0 - smoothstep(0.78, 0.82, shape)));
	COLOR = vec4(col, 1.0);
}
