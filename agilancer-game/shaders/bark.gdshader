// Old bark: projected three ways in the tree's own space (grain up the trunk), deep moss on the windward and upper
// faces and thick about the roots, each tree its own shade.
shader_type spatial;
render_mode diffuse_burley;
#include "res://shaders/common.gdshaderinc"

uniform sampler2D bark : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float scale = 0.55;          // repeats per metre
uniform float mossiness = 0.7;

varying vec3 opos;
varying vec3 onrm;
varying float v_rnd;

void vertex() {
	opos = VERTEX;
	onrm = NORMAL;
	v_rnd = INSTANCE_CUSTOM.r;
}

vec4 tri(sampler2D t, vec3 p, vec3 w) {
	vec4 x = texture(t, vec2(p.z, p.y * 0.57) );
	vec4 y = texture(t, p.xz);
	vec4 z = texture(t, vec2(p.x, p.y * 0.57));
	return x * w.x + y * w.y + z * w.z;
}

void fragment() {
	vec3 w = pow(abs(onrm), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec3 p = opos * scale;
	vec3 b = tri(bark, p, w).rgb;
	vec3 m = tri(moss, opos * 0.8, w).rgb * vec3(0.75, 0.95, 0.55);
#ifndef LITE
	vec3 bn = tri(bark_n, p, w).rgb;
	vec3 mn = tri(moss_n, opos * 0.8, w).rgb;
#endif
	float n = fbm(opos.xz * 1.3 + opos.y * 0.7 + v_rnd * 17.0);
	float up = smoothstep(0.1, 0.7, onrm.y);
	float base = 1.0 - smoothstep(0.3, 2.6, opos.y + n * 1.2);
	float north = smoothstep(-0.2, 0.8, -onrm.z);   // the shaded side
	float mo = clamp((up * 0.8 + base * 0.9 + north * 0.35) * mossiness + (n - 0.5) * 0.8, 0.0, 1.0);
	mo = smoothstep(0.35, 0.75, mo);
	vec3 col = b * mix(vec3(0.75, 0.72, 0.68), vec3(0.95, 0.9, 0.82), v_rnd);
	col = mix(col, m, mo);
	// cavities darker
	col *= mix(0.55, 1.0, smoothstep(0.15, 0.6, dot(b, vec3(0.333))));
	ALBEDO = col;
#ifndef LITE
	NORMAL_MAP = mix(bn, mn, mo);
	NORMAL_MAP_DEPTH = 1.4;
#endif
	ROUGHNESS = mix(0.88, 0.95, mo);
	SPECULAR = 0.25;
}
