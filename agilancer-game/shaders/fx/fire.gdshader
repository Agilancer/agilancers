// Consecration's ground: a disc of holy fire. Flowing noise tongues lick inward from a blazing rim; a band of runes
// turns slowly inside the rim; the middle seethes with embers. Additive over the ground (a flat disc a hand above it).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/common.gdshaderinc"

uniform vec4 hot : source_color = vec4(1.0, 0.75, 0.3, 1.0);
uniform vec4 deep : source_color = vec4(1.0, 0.25, 0.04, 1.0);
uniform vec4 holy : source_color = vec4(1.0, 0.95, 0.7, 1.0);
uniform float energy = 3.0;
uniform float life = 1.0;       // 0..1 fades in and out
uniform float radius = 7.0;
uniform float inner = 1.0;     // how much of the flowing fire fills the middle (the rim always burns)

float rune(vec2 p, float id) {
	// a little glyph from crossing strokes, different per cell
	p = fract(p) - 0.5;
	float s = 0.0;
	float h = fract(sin(id * 91.7) * 43758.5);
	s += smoothstep(0.06, 0.0, abs(p.x)) * step(abs(p.y), 0.35);
	if (h > 0.3) s += smoothstep(0.06, 0.0, abs(p.y - 0.2 * sign(h - 0.6))) * step(abs(p.x), 0.25);
	if (h > 0.55) s += smoothstep(0.06, 0.0, abs(p.x + p.y * 0.8)) * step(length(p), 0.33);
	if (h < 0.2) s += smoothstep(0.06, 0.0, abs(length(p) - 0.25));
	return clamp(s, 0.0, 1.0);
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float d = length(uv);
	if (d > 1.0) discard;
	float ang = atan(uv.y, uv.x);
	float t = TIME;
	// flames: noise streaming toward the middle, strongest near the rim
	vec2 fp = vec2(ang * 4.0, d * 6.0 + t * 1.6);
	float f = fbm(fp) * 0.6 + fbm(fp * 2.3 + vec2(0.0, t * 2.5)) * 0.4;
	float rim = smoothstep(0.7, 0.97, d) * (1.0 - smoothstep(0.97, 1.0, d));
	float body = smoothstep(0.35, 0.95, f + d * 0.35) * smoothstep(1.0, 0.85, d);
	body *= mix(inner, 1.0, smoothstep(0.5, 0.9, d));
	// the rune band
	float band = smoothstep(0.66, 0.7, d) * (1.0 - smoothstep(0.82, 0.86, d));
	float ra = ang / 6.2831 * 28.0 + t * 0.35;
	float rr = (d - 0.66) / 0.2;
	float glyph = rune(vec2(ra, rr * 1.1), floor(ra)) * band;
	float edge_line = exp(-pow((d - 0.64) * 70.0, 2.0)) + exp(-pow((d - 0.88) * 70.0, 2.0));
	// embers in the middle
	float em = pow(vnoise(uv * radius * 1.6 + vec2(t * 0.3, -t * 0.2)), 6.0) * 4.0 * smoothstep(0.75, 0.2, d);
	vec3 c = mix(deep.rgb, hot.rgb, f) * body * 1.3 + hot.rgb * rim * 2.0 * (0.6 + f);
	c += holy.rgb * (glyph * 2.2 + edge_line * 1.4) * (0.7 + 0.3 * sin(t * 3.0 + ang * 5.0));
	c += hot.rgb * em;
	// the bound: a crisp bright line at the very edge, so the field reads as a held circle, not a spill
	float bound = exp(-pow((d - 0.975) * 95.0, 2.0));
	c += mix(holy.rgb, vec3(1.0), 0.4) * bound * 2.4 * (0.85 + 0.15 * sin(t * 5.0 + ang * 9.0));
	ALBEDO = c * energy * life;
	float near_lens = smoothstep(0.6, 2.6, length(VERTEX));   // fades out right at the lens
	ALBEDO *= near_lens;
}
