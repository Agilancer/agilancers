// Beams and bolts: a bright core down UV.y=0.5 with a soft sheath; noise scrolls along the beam. Used on ribbons
// (lightning, chains of light) and on cylinders (pillars of sunlight, with UV.x around and UV.y up).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/common.gdshaderinc"

uniform vec4 color : source_color = vec4(0.7, 0.8, 1.0, 1.0);
uniform float energy = 5.0;
uniform float fade = 1.0;
uniform int cylinder = 0;
uniform float scroll = 3.0;

void fragment() {
	float a;
	if (cylinder >= 1) {
		// pillar: 1 = a core brighter at the silhouette's middle; 2 = a sleeve lit only toward its edges (fresnel).
		// noise rising, fading to the top
		float face = abs(dot(NORMAL, VIEW));
		float n = fbm(vec2(UV.x * 8.0, UV.y * 3.0 - TIME * scroll));
		float prof = cylinder == 1 ? pow(face, 3.0) : pow(1.0 - face, 1.6) * smoothstep(0.0, 0.25, face);
		a = prof * (0.55 + n * 0.6) * smoothstep(1.0, 0.55, UV.y) * smoothstep(0.0, 0.05, UV.y);
	} else {
		float across = abs(UV.y - 0.5) * 2.0;
		float n = vnoise(vec2(UV.x * 10.0 - TIME * scroll, UV.y * 2.0));
		// a near-white core inside a coloured sheath
		float ends = smoothstep(0.0, 0.04, UV.x) * smoothstep(1.0, 0.96, UV.x);
		float core = exp(-across * across * 18.0) * 1.6 * ends;
		float sheath = exp(-across * 3.0) * 0.35 * (0.6 + n) * ends;
		ALBEDO = (mix(color.rgb, vec3(1.0), 0.6) * core + color.rgb * sheath) * energy * fade * COLOR.a;
		a = -1.0;
	}
	if (a >= 0.0) {
		ALBEDO = color.rgb * energy * a * fade * COLOR.a;
	}
	float near_lens = smoothstep(0.6, 2.6, length(VERTEX));   // fades out right at the lens
	ALBEDO *= near_lens;
}
