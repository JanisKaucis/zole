// A small frozen pond: dark clear ice with sky reflections, a snowy shore,
// and cracks that spread from where it was hit (`crack` 0..1, `hit` in UV).
shader_type canvas_item;
#include "res://shaders/noise.gdshaderinc"

uniform float crack = 0.0;
uniform vec2 hit = vec2(0.5, 0.5);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float shape = r + (fbm(UV * 6.0) - 0.5) * 0.18;
	if (shape > 1.0) {
		discard;
	}
	float ice_mask = 1.0 - smoothstep(0.74, 0.8, shape);
	vec3 shore = mix(vec3(0.75, 0.84, 0.95), vec3(0.96, 0.98, 1.0), fbm(UV * 18.0));
	vec3 ice = mix(vec3(0.04, 0.16, 0.3), vec3(0.12, 0.36, 0.55), UV.y + fbm(UV * 4.0 + TIME * 0.02) * 0.4);
	// reflections: soft diagonal streaks
	float streak = sin((UV.x * 1.2 - UV.y) * 18.0 + fbm(UV * 3.0) * 4.0);
	ice += vec3(0.35, 0.55, 0.75) * smoothstep(0.75, 1.0, streak) * 0.35;
	// bubbles frozen in the ice
	float b = hash21(floor(UV * vec2(60.0, 30.0)));
	ice += vec3(0.5, 0.7, 0.9) * step(0.985, b) * 0.4;
	// cracks spreading from the hit point
	vec2 d = (UV - hit) * vec2(2.4, 1.0);
	float dist = length(d);
	float reach = crack * 0.9;
	float k = cell_edge(UV * vec2(14.0, 6.0) + hit * 3.0);
	float ray = abs(sin(atan(d.y, d.x) * 5.0 + fbm(UV * 8.0) * 3.0));
	float lines = max(1.0 - smoothstep(0.0, 0.06, k), (1.0 - smoothstep(0.0, 0.08, ray)) * step(dist, reach * 0.8));
	lines *= 1.0 - smoothstep(reach - 0.05, reach, dist);
	ice = mix(ice, vec3(0.85, 0.95, 1.0), lines * 0.85);
	vec3 col = mix(shore, ice, ice_mask);
	float a = 1.0 - smoothstep(0.92, 1.0, shape);
	COLOR = vec4(col, a);
}
