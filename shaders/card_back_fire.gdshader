// Card back with fire veins: glowing lava cracks that slowly shift and pulse
// through the dark field inside the frame, and a fire ring around the emblem.
// `seed` gives every card its own pattern. Texture size: 300 x 424.
// `from_art`: the back is a painting that already has orange cracks; those
// cracks are made to glow and pulse instead of adding new veins.
shader_type canvas_item;
#include "res://shaders/noise.gdshaderinc"

uniform float seed = 0.0;
uniform vec4 vein_color : source_color = vec4(1.0, 0.42, 0.08, 1.0);
uniform float strength = 2.0;
uniform bool from_art = false;
uniform float ring_radius = 66.0;

const vec2 SIZE = vec2(300.0, 424.0);

float rounded_box(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - half_size + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	vec2 px = UV * SIZE;
	vec2 c = px - SIZE * 0.5;
	// only inside the frame, and not over the emblem in the middle
	float inside = 1.0 - smoothstep(-3.0, 0.0, rounded_box(c, SIZE * 0.5 - 24.0, 12.0));
	float er = length(c);
	inside *= smoothstep(ring_radius + 2.0, ring_radius + 10.0, er);

	if (from_art) {
		// the painting's lava: orange pixels (much more red than blue)
		float lava = smoothstep(0.12, 0.4, base.r - base.b) * smoothstep(0.25, 0.6, base.r);
		float flow = fbm(px * 0.02 + seed + vec2(0.0, -TIME * 0.25));
		float heat = 0.45 + 0.55 * sin(flow * 18.0 - TIME * 2.4 + seed);
		vec3 g = vein_color.rgb * lava * (0.35 + 0.9 * heat) + vec3(1.0, 0.8, 0.45) * lava * lava * heat * 0.6;
		float ring = 1.0 - smoothstep(0.0, 3.0, abs(er - ring_radius));
		g += vein_color.rgb * ring * (0.5 + 0.5 * sin(atan(c.y, c.x) * 5.0 + TIME * 2.0 + seed)) * 0.9;
		base.rgb += g * strength * 0.6 * base.a * max(inside, ring);
		COLOR = base;
	} else {

	// veins: the lines where warped noise crosses its middle value
	vec2 p = px * 0.011 + seed * 7.31;
	vec2 warp = vec2(fbm(p + vec2(0.0, TIME * 0.06)), fbm(p + 5.2 - vec2(TIME * 0.05, 0.0)));
	float n = fbm(p * 1.3 + warp * 1.6);
	float ridge = 1.0 - abs(n - 0.5) * 2.0;
	float vein = smoothstep(0.88, 0.985, ridge);
	float core = smoothstep(0.965, 1.0, ridge);
	// heat travels along the veins
	float pulse = 0.5 + 0.5 * sin(n * 38.0 - TIME * 2.6 + seed);
	vec3 glow = vein_color.rgb * vein * (0.35 + 0.65 * pulse) + vec3(1.0, 0.85, 0.5) * core * pulse;
	// a faint warm haze around the veins
	glow += vein_color.rgb * smoothstep(0.7, 0.95, ridge) * 0.12;

	// fire ring around the emblem
	float ring = 1.0 - smoothstep(0.0, 3.5, abs(er - 66.0));
	float ring_flick = 0.6 + 0.4 * sin(atan(c.y, c.x) * 6.0 + TIME * 2.0 + seed) * fbm(vec2(er, TIME));
	glow += vein_color.rgb * ring * ring_flick * 1.2;

	base.rgb += glow * strength * base.a * max(inside, ring);
	COLOR = base;
	}
}
