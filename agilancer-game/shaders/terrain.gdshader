// The ground: the glade's grasses in the sun, dark loam, moss and needle litter under the old trees, worn earth and
// fallen stone about the ruins. The field map says where each belongs (r: meadow, g: worn path, b: ruin ground).
shader_type spatial;
render_mode diffuse_burley;
#include "res://shaders/common.gdshaderinc"

uniform sampler2D field : filter_linear, repeat_disable;
uniform vec2 field_origin = vec2(-100.0);
uniform float field_size = 200.0;
uniform sampler2D grass_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_b : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D loam : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D loam_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D litter : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D litter_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stones : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stones_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile = 0.28;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 fuv = (wpos.xz - field_origin) / field_size;
	vec4 f = texture(field, fuv);
	vec2 uv = wpos.xz * tile * vec2(0.57, 1.0);
	float macro = fbm(wpos.xz * 0.02);
	float macro2 = fbm(wpos.xz * 0.07 + 7.0);
	vec3 ga = texture(grass_a, uv).rgb;
	vec3 ga2 = texture(grass_a, uv * 0.27 + 0.37).rgb;
	vec3 gb = texture(grass_b, uv * 0.8 + 0.5).rgb;
	vec3 g = mix(mix(ga, ga2, 0.4), gb, smoothstep(0.35, 0.65, macro)) * vec3(0.82, 0.9, 0.7);
	g *= mix(vec3(0.9, 0.97, 0.84), vec3(1.06, 1.03, 0.9), macro2);
	vec3 lo = texture(loam, uv * 0.9).rgb * vec3(0.75, 0.7, 0.64);
	vec3 mo = texture(moss, uv * 0.75 + 0.3).rgb * vec3(0.8, 0.9, 0.7);
	vec3 li = texture(litter, uv * 1.1).rgb * vec3(0.85, 0.78, 0.7);
	vec3 st = texture(stones, uv * 0.6).rgb;
	// the forest floor: loam, moss in the hollows, needle litter in drifts
	float mossy = smoothstep(0.4, 0.7, fbm(wpos.xz * 0.045 + 3.0));
	float drift = smoothstep(0.45, 0.75, fbm(wpos.xz * 0.03 + 11.0));
	vec3 forest = mix(mix(lo, li, drift), mo, mossy * 0.8);
	vec3 nF = mix(mix(texture(loam_n, uv * 0.9).rgb, texture(litter_n, uv * 1.1).rgb, drift), texture(moss_n, uv * 0.75 + 0.3).rgb, mossy * 0.8);
	// meadow edge breaks up with noise so it never draws a circle
	float meadow = smoothstep(0.25, 0.75, f.r + (macro2 - 0.5) * 0.5);
	vec3 col = mix(forest, g, meadow);
	vec3 n = mix(nF, texture(grass_n, uv).rgb, meadow);
	float path = smoothstep(0.2, 0.8, f.g + (macro2 - 0.5) * 0.4);
	col = mix(col, lo * vec3(1.15, 1.08, 1.0), path * 0.85);
	float ruin = smoothstep(0.2, 0.8, f.b + (fbm(wpos.xz * 0.3) - 0.5) * 0.6);
	col = mix(col, st * vec3(0.85, 0.87, 0.8), ruin);
	n = mix(n, texture(stones_n, uv * 0.6).rgb, ruin);
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = 1.0;
	ALBEDO = col * cloud_shade(wpos.xz, TIME);
	ROUGHNESS = mix(0.92, 0.8, ruin);
	SPECULAR = 0.3;
}
