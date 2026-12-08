// A rune circle on the ground: two turning rings of glyphs and a pulsing edge; marks where a strike will fall.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/common.gdshaderinc"

uniform vec4 color : source_color = vec4(1.0, 0.9, 0.6, 1.0);
uniform float energy = 2.5;
uniform float life = 1.0;
uniform float spin = 0.4;

float glyph(vec2 p, float id) {
	p = fract(p) - 0.5;
	float h = fract(sin(id * 127.1) * 43758.5);
	float s = smoothstep(0.07, 0.0, abs(p.x)) * step(abs(p.y), 0.3);
	if (h > 0.4) s += smoothstep(0.07, 0.0, abs(p.y + 0.15)) * step(abs(p.x), 0.22);
	if (h > 0.7) s += smoothstep(0.07, 0.0, abs(p.x - p.y)) * step(length(p), 0.3);
	return clamp(s, 0.0, 1.0);
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float d = length(uv);
	if (d > 1.0) discard;
	float ang = atan(uv.y, uv.x) / 6.2831;
	float t = TIME * spin;
	float l1 = exp(-pow((d - 0.97) * 60.0, 2.0)) + exp(-pow((d - 0.82) * 80.0, 2.0)) + exp(-pow((d - 0.5) * 80.0, 2.0)) * 0.7;
	float b1 = step(0.84, d) * step(d, 0.95) * glyph(vec2((ang + t) * 36.0, (d - 0.84) / 0.11), floor((ang + t) * 36.0));
	float b2 = step(0.52, d) * step(d, 0.62) * glyph(vec2((ang - t * 1.3) * 22.0, (d - 0.52) / 0.1), floor((ang - t * 1.3) * 22.0) + 50.0);
	// a star of lines inside
	float star = 0.0;
	for (int k = 0; k < 3; k++) {
		float a = 3.14159 * float(k) / 3.0 + t * 2.0;
		vec2 dir = vec2(cos(a), sin(a));
		star += exp(-pow(abs(dot(uv, vec2(-dir.y, dir.x))) * 90.0, 2.0)) * step(d, 0.5);
	}
	float pulse = 0.75 + 0.25 * sin(TIME * 6.0);
	ALBEDO = color.rgb * energy * (l1 + b1 * 1.2 + b2 + star * 0.6) * pulse * life;
}
