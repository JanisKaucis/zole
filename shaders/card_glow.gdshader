// The glow around a card's edge (legal card, lifted card): the halo texture's
// alpha, broken up by noise that rises like soft flames. A saturated colour
// with alpha, so it shows on light tables too; the bright core goes above 1.0
// and blooms on boards with HDR glow.
shader_type canvas_item;
#include "res://shaders/noise.gdshaderinc"

uniform vec4 glow_color : source_color = vec4(0.3, 0.85, 1.0, 1.0);
uniform float intensity = 1.0;
uniform float seed = 0.0;

void fragment() {
	float a = texture(TEXTURE, UV).a;
	vec2 p = UV * vec2(7.0, 10.0) + vec2(seed, -TIME * 1.4);
	float n = fbm(p + fbm(p * 1.7 + TIME * 0.3) * 0.8);
	float flick = 0.45 + 1.1 * n;
	float alpha = a * clamp(intensity * flick, 0.0, 1.0);
	vec3 col = glow_color.rgb * mix(1.0, 1.0 + 0.6 * intensity, a * a);
	COLOR = vec4(col, alpha);
}
