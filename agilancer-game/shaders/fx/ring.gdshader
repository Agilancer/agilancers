// A shockwave: a bright ring on a flat quad, its edge torn by noise, growing with `progress` and burning out.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/common.gdshaderinc"

uniform vec4 color : source_color = vec4(1.0, 0.8, 0.5, 1.0);
uniform float energy = 4.0;
uniform float progress = 0.0;
uniform float width = 0.12;
uniform float seed = 0.0;
uniform float fill = 0.25;     // how much light fills the disc inside the ring

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float d = length(uv);
	float r = progress;
	float ang = atan(uv.y, uv.x);
	float n = vnoise(vec2(ang * 3.0 + seed, progress * 4.0)) * 0.5 + vnoise(vec2(ang * 9.0 - seed, progress * 9.0)) * 0.25;
	float w = width * (0.6 + n);
	float ring = exp(-pow((d - r) / max(w, 0.001), 2.0) * 2.5);
	float inner = fill * smoothstep(r, r * 0.2, d) * (1.0 - progress);
	float k = (1.0 - smoothstep(0.55, 1.0, progress));
	float a = (ring * (0.7 + n) + inner) * k * step(d, 1.0);
	ALBEDO = color.rgb * energy * a * color.a;
	float near_lens = smoothstep(1.0, 4.0, length(VERTEX));   // a ground ring sweeping under the lens fades early
	ALBEDO *= near_lens;
}
