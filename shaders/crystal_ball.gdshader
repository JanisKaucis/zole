// A glass crystal ball with blue flames swirling inside: sphere-mapped
// domain-warped noise, a hot white-blue core (HDR, so it glows), a fresnel
// rim, highlights and a soft aura around the glass.
shader_type canvas_item;
#include "res://shaders/noise.gdshaderinc"

uniform float intensity = 1.0;
const float R = 0.74;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	vec3 col = vec3(0.0);
	float a = 0.0;
	if (r < R) {
		vec2 s = p / R;
		float z = sqrt(max(0.0, 1.0 - dot(s, s)));
		vec2 sp = s / (z + 0.55);            // bend the view like a lens
		float t = TIME;
		vec2 q = sp * 2.0 + vec2(0.0, t * 0.7);
		float w = fbm(q + fbm(q * 1.6 + vec2(t * 0.35, -t * 0.55)) * 1.9);
		float flame = smoothstep(0.38, 0.9, w + 0.30 - s.y * 0.5);
		flame *= 1.0 - smoothstep(0.25, 1.05, length(s * vec2(1.15, 0.9) - vec2(0.0, 0.1)));
		vec3 deep = vec3(0.005, 0.02, 0.09);
		vec3 fcol = mix(vec3(0.03, 0.15, 0.85), vec3(0.35, 0.85, 1.25), flame);
		fcol = mix(fcol, vec3(1.2, 1.5, 1.9), smoothstep(0.8, 1.0, flame));
		col = mix(deep, fcol, clamp(flame * 1.4, 0.0, 1.0)) * intensity;
		col += vec3(0.12, 0.35, 1.1) * exp(-length(s - vec2(0.0, 0.3)) * 3.5) * 0.6 * intensity;
		float fres = pow(1.0 - z, 3.0);
		col += vec3(0.45, 0.72, 1.1) * fres;
		col += vec3(1.3) * (1.0 - smoothstep(0.0, 0.17, length((s - vec2(-0.36, -0.44)) * vec2(1.0, 1.6))));
		col += vec3(0.7) * (1.0 - smoothstep(0.0, 0.07, length(s - vec2(0.3, 0.5))));
		a = 1.0;
	} else {
		float aura = exp(-(r - R) * 10.0) * (1.0 - smoothstep(0.92, 1.0, r));
		col = vec3(0.25, 0.55, 1.2) * intensity;
		a = aura * 0.55;
	}
	COLOR = vec4(col, a);
}
