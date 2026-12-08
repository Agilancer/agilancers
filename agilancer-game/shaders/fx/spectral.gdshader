// A thing made of light: bright at its grazing edges (fresnel), faint through its body, a slow shimmer running
// along it. Additive, so it never hides what is behind it.
shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 color : source_color = vec4(0.65, 0.88, 1.0, 1.0);
uniform float energy = 1.6;
uniform float fade = 1.0;
uniform float shimmer = 1.0;
uniform float core = 0.0;       // light filling the body face-on too: a solid blade of light, not glass
uniform vec2 near_fade = vec2(0.8, 3.2);   // fades out between these distances from the lens
uniform float etch = 0.0;       // engraved bands and runes cut into the light (darker lines across the body)

varying vec3 v_local;

void vertex() {
	v_local = VERTEX;
}

void fragment() {
	float f = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.2);
	float s = 0.5 + 0.5 * sin(v_local.y * 9.0 - TIME * 7.0);
	float v = f * 1.8 + 0.12 + s * 0.12 * shimmer + pow(clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.0) * core;
	if (etch > 0.0) {
		// a band of engraving: thin lines, with short rune strokes standing across them
		vec3 q = v_local * vec3(24.0, 24.0, 24.0);
		float lines = smoothstep(0.42, 0.47, abs(fract(q.x * 0.5) - 0.5));
		float runes = step(0.72, fract(sin(floor(q.y) * 12.9898 + floor(q.z) * 78.233) * 43758.5453))
			* smoothstep(0.07, 0.03, abs(fract(q.y) - 0.5));
		v *= 1.0 - etch * 0.55 * max(lines, runes);
		v += etch * 0.25 * runes * f;
	}
	ALBEDO = color.rgb * v * energy * fade;
	float near_lens = smoothstep(near_fade.x, near_fade.y, length(VERTEX));   // fades out before it reaches the lens
	ALBEDO *= near_lens;
}
