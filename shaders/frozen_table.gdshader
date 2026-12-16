// Winter board: snowy ground all around (soft blue hollows, glitter) and an
// oval sheet of ice in the middle with cracks, a moving sheen and snow drifts
// along its edge. The middle stays calm and readable for the cards.
shader_type canvas_item;
#include "res://shaders/noise.gdshaderinc"

uniform vec2 rect_size = vec2(1600.0, 900.0);
uniform vec2 origin = vec2(0.0);  // where the rect starts, in board space
uniform vec2 center = vec2(800.0, 430.0);
uniform vec2 radii = vec2(560.0, 290.0);

void fragment() {
	vec2 px = origin + UV * rect_size;

	// snowy ground
	float n = fbm(px * 0.004);
	float n2 = fbm(px * 0.02 + 7.0);
	vec3 snow = mix(vec3(0.66, 0.76, 0.9), vec3(0.95, 0.98, 1.0), n * 0.7 + n2 * 0.3);
	snow *= 0.86 + 0.14 * smoothstep(0.3, 0.7, fbm(px * 0.006 + 5.0));
	float gl = hash21(floor(px / 2.0));
	if (gl > 0.996) {
		snow += vec3(0.8, 0.9, 1.0) * max(0.0, sin(TIME * 3.0 + gl * 400.0)) * 0.9;
	}

	// the ice sheet
	vec2 e = (px - center) / radii;
	float r = length(e);
	float table = 1.0 - smoothstep(0.98, 1.0, r);
	vec2 q = px * 0.005;
	float frost = fbm(q * 1.4 + fbm(q * 2.3) * 1.6);
	vec3 ice = mix(vec3(0.30, 0.52, 0.72), vec3(0.62, 0.84, 0.96), frost);
	float k1 = cell_edge(px * 0.009);
	ice += vec3(0.75, 0.92, 1.0) * (1.0 - smoothstep(0.0, 0.045, k1)) * 0.35 * fbm(px * 0.012);
	float k2 = cell_edge(px * 0.03 + 3.0);
	ice += vec3(0.8, 0.95, 1.0) * (1.0 - smoothstep(0.0, 0.03, k2)) * 0.08;
	float band = abs(fract((px.x + px.y) * 0.0007 - TIME * 0.05) - 0.5);
	ice += vec3(0.6, 0.85, 1.0) * (1.0 - smoothstep(0.0, 0.06, band)) * 0.15;
	// darker under the snow bank, lighter in the middle
	ice *= 0.85 + 0.2 * (1.0 - r);
	// snow drifts blown onto the ice near its edge
	float drift = smoothstep(0.78, 1.0, r + (fbm(px * 0.011) - 0.5) * 0.3);
	ice = mix(ice, vec3(0.9, 0.95, 1.0) * (0.9 + 0.1 * n2), drift * 0.9);

	vec3 col = mix(snow, ice, table);
	// the snow bank around the ice: shade right at the edge, a lit crest after it
	float shade = smoothstep(0.98, 1.01, r) * (1.0 - smoothstep(1.01, 1.08, r));
	float crest = smoothstep(1.04, 1.1, r) * (1.0 - smoothstep(1.1, 1.22, r));
	col *= 1.0 - 0.18 * shade;
	col += vec3(0.06) * crest;
	COLOR = vec4(col, 1.0);
}
