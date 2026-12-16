// Midsummer board: a summer-night meadow (grass moving in the wind, daisies
// and cornflowers, warm light from the bonfire side) with an oval linen
// tablecloth in the middle for the cards: a fine weave, soft folds and a red
// woven border with a diamond pattern, like a Latvian folk belt.
shader_type canvas_item;
#include "res://shaders/noise.gdshaderinc"

uniform vec2 rect_size = vec2(1600.0, 900.0);
uniform vec2 origin = vec2(0.0);  // where the rect starts, in board space
uniform vec2 center = vec2(800.0, 470.0);
uniform vec2 radii = vec2(580.0, 340.0);

// A small flower in a grid cell: white daisy, blue cornflower or yellow buttercup.
vec3 flowers(vec2 px, vec3 col) {
	vec2 cell = floor(px / 26.0);
	float h = hash21(cell);
	// flowers grow in clumps, sparse elsewhere
	float clump = smoothstep(0.45, 0.7, fbm(cell * 0.09 + 21.0));
	if (h < 0.995 - 0.09 * clump) {
		return col;
	}
	vec2 c = (cell + 0.2 + 0.6 * vec2(hash21(cell + 3.1), hash21(cell + 7.7))) * 26.0;
	vec2 d = px - c;
	float r = length(d);
	float a = atan(d.y, d.x);
	float kind = hash21(cell + 5.3);
	float petals = 3.0 + 1.2 * cos(a * 6.0 + kind * 40.0);
	vec3 petal = kind > 0.75 ? vec3(0.35, 0.5, 1.0) : (kind > 0.5 ? vec3(1.0, 0.86, 0.25) : vec3(0.98, 0.97, 0.92));
	col = mix(col, petal, 1.0 - smoothstep(petals - 0.8, petals + 0.4, r));
	col = mix(col, vec3(1.0, 0.75, 0.15), 1.0 - smoothstep(1.2, 2.0, r));
	return col;
}

void fragment() {
	vec2 px = origin + UV * rect_size;

	// meadow: patches of light and dark green, blades leaning in the wind
	float wind = sin(TIME * 0.8 + px.x * 0.004) * 6.0 + fbm(px * 0.003 + TIME * 0.1) * 8.0;
	vec2 bp = vec2(px.x + wind * (fract(px.y * 0.07) ), px.y);
	float blades = vnoise(vec2(bp.x * 0.35, bp.y * 0.045));
	float patch = fbm(px * 0.0035);
	vec3 grass = mix(vec3(0.07, 0.22, 0.08), vec3(0.22, 0.45, 0.14), patch);
	grass = mix(grass * 0.7, grass * 1.25, blades);
	grass *= 0.9 + 0.2 * fbm(px * 0.02 + 3.0);
	grass = flowers(px, grass);
	// warm evening light from the right (the bonfire side), dusk on the left
	float warm = smoothstep(0.0, 1.0, (px.x - origin.x) / rect_size.x);
	grass *= mix(vec3(0.72, 0.78, 0.95), vec3(1.12, 0.98, 0.82), warm);

	// the tablecloth
	vec2 e = (px - center) / radii;
	float r = length(e);
	float edge_noise = (fbm(px * 0.02) - 0.5) * 0.008;
	float cloth = 1.0 - smoothstep(0.995, 1.0, r + edge_noise);
	// linen: warm off-white, a fine weave and slubs (thicker threads)
	vec3 linen = vec3(0.92, 0.88, 0.78);
	float weave = 0.5 + 0.25 * sin(px.x * 2.1) + 0.25 * sin(px.y * 2.1);
	linen *= 0.95 + 0.05 * weave;
	linen *= 0.96 + 0.06 * vnoise(vec2(px.x * 0.6, px.y * 0.02)) * vnoise(vec2(px.x * 0.02, px.y * 0.6));
	// soft folds
	float fold = fbm(vec2(px.x * 0.004, px.y * 0.0025) + 11.0);
	linen *= 0.88 + 0.18 * fold;
	// the woven border: a red band with diamonds, thin red lines on both sides
	float ang = atan(e.y, e.x);
	float u = ang / 6.2831853 * 72.0;
	float v = (r - 0.84) / 0.09;
	vec3 red = vec3(0.68, 0.08, 0.07);
	if (v > 0.0 && v < 1.0) {
		float dia = abs(fract(u) - 0.5) * 2.0 + abs(v - 0.5) * 2.0;
		float on = 1.0 - smoothstep(0.62, 0.7, dia);
		on -= 1.0 - smoothstep(0.28, 0.34, dia);
		on += step(abs(v - 0.5), 0.06) * step(0.7, dia);
		on = max(on, 1.0 - smoothstep(0.08, 0.12, min(v, 1.0 - v)));
		linen = mix(linen, red * (0.9 + 0.15 * weave), clamp(on, 0.0, 1.0));
	}
	float line2 = abs(r - 0.955);
	linen = mix(linen, red, 1.0 - smoothstep(0.004, 0.007, line2));
	// a little darker towards the hem, lit in the middle
	linen *= 0.92 + 0.1 * (1.0 - r);
	linen *= mix(vec3(0.9, 0.92, 1.0), vec3(1.05, 1.0, 0.92), warm);

	vec3 col = mix(grass, linen, cloth);
	// the cloth's shadow on the grass
	float shadow = smoothstep(1.0, 1.02, r) * (1.0 - smoothstep(1.02, 1.09, r));
	col *= 1.0 - 0.35 * shadow;
	COLOR = vec4(col, 1.0);
}
