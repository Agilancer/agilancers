// Heat shimmer: the scene behind, nudged about by rising noise. Drawn before the flames (lower priority) so they sit
// on top of it.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/common.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float strength = 0.006;
uniform float life = 1.0;

void fragment() {
	float h = UV.y;
	float mask = pow(sin(clamp(h, 0.0, 1.0) * PI), 1.5) * life;
	vec2 q = UV * vec2(18.0, 5.0);
	vec2 n = vec2(vnoise(q + vec2(0.0, TIME * 1.6)), vnoise(q + vec2(5.2, TIME * 1.9))) - 0.5;
	ALBEDO = textureLod(screen_tex, SCREEN_UV + n * strength * mask, 0.0).rgb;
	float near_lens = smoothstep(0.6, 2.6, length(VERTEX));   // fades out right at the lens
	ALBEDO *= near_lens;
	ALPHA = mask * smoothstep(0.6, 2.6, length(VERTEX));
}
