// "Frozen foil" card finish: a bright sheen sweeping across, icy
// iridescence and rime frost on the card's edges.
shader_type canvas_item;
#include "res://shaders/noise.gdshaderinc"

uniform float phase = 0.0;
uniform float frost_amount = 1.0;

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	float band = UV.x * 0.8 + UV.y * 0.6 - fract(TIME * 0.22 + phase) * 2.6 + 0.4;
	float sheen = exp(-band * band * 30.0);
	vec3 irid = 0.5 + 0.5 * cos(6.2831 * (UV.y * 1.3 + UV.x * 0.7 + TIME * 0.08 + vec3(0.55, 0.62, 0.75)));
	vec3 col = base.rgb;
	col += sheen * mix(vec3(0.7, 0.9, 1.2), irid, 0.45) * 0.75;
	vec2 d = min(UV, 1.0 - UV);
	float edge = min(d.x, d.y * 0.72);
	float f = 1.0 - smoothstep(0.0, 0.09, edge - (fbm(UV * vec2(18.0, 13.0)) - 0.35) * 0.08);
	col = mix(col, vec3(0.86, 0.94, 1.0), f * 0.75 * frost_amount);
	COLOR = vec4(col, base.a);
}
