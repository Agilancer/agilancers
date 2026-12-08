// Leaf cards: cut out of the leaf-cluster pictures, lit through from behind when the sun is beyond them, swaying as
// whole limbs in the breeze and fluttering as single leaves. Normals come bent out from the crown (baked in Blender)
// so a crown shades as one soft mass instead of a heap of flat cards.
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://shaders/common.gdshaderinc"

uniform sampler2D leaf_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D leaf_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float is_pine = 0.0;
uniform float sway = 0.08;
uniform vec2 shade_h = vec2(2.0, 12.0);   // heights over which inner, lower foliage comes out of its own shade
uniform vec3 tint_a : source_color = vec3(0.62, 0.78, 0.48);
uniform vec3 tint_b : source_color = vec3(0.95, 1.0, 0.7);

varying float v_rnd;
varying float v_h;
varying vec3 v_wpos;

void vertex() {
	v_rnd = INSTANCE_CUSTOM.r;
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float h = max(VERTEX.y, 0.0);
	v_h = h;
	float k = h * h * 0.004;
	float t = TIME * 0.9 + root.x * 0.13 + root.z * 0.11;
	float gust = 0.6 + 0.4 * sin(TIME * 0.31 + root.x * 0.02);
	VERTEX.x += (sin(t) * sway + sin(t * 2.3 + VERTEX.z * 0.4) * sway * 0.3) * k * gust;
	VERTEX.z += cos(t * 0.83) * sway * 0.7 * k * gust;
	// single leaves flutter (UV2.x holds a random number per card)
	float fl = sin(TIME * 7.0 + UV2.x * 40.0 + VERTEX.y) * 0.025 * gust;
	VERTEX += NORMAL * fl * smoothstep(1.0, 4.0, h);
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 t = texture(leaf_tex, UV);
	if (t.a < 0.42) discard;
	vec3 col = t.rgb;
#ifdef LITE
	float var_ = 0.35 + v_rnd * 0.3;
#else
	float var_ = fbm(v_wpos.xz * 0.12 + v_rnd * 10.0);
#endif
	col *= mix(tint_a, tint_b, clamp(var_ * 0.8 + v_rnd * 0.4, 0.0, 1.0));
	col *= mix(0.55, 1.0, smoothstep(shade_h.x, shade_h.y, v_h));   // inner, lower foliage in its own shade
	col = mix(col, col * vec3(0.8, 0.85, 0.75), is_pine);
	ALBEDO = col;
#ifndef LITE
	NORMAL_MAP = texture(leaf_n, UV).rgb;
	NORMAL_MAP_DEPTH = 0.6;
#endif
	ROUGHNESS = 0.7;
	SPECULAR = 0.35;
	BACKLIGHT = col * vec3(0.9, 1.0, 0.55) * 0.75;
	// seen from below, a canopy glows with the sky coming through it, green-gold, instead of going black
	vec3 to_cam = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
	float under = smoothstep(0.05, -0.55, to_cam.y);
	EMISSION = col * vec3(0.55, 0.68, 0.4) * 0.32 * under;
	AO = mix(0.6, 1.0, smoothstep(shade_h.x, shade_h.y, v_h));
	AO_LIGHT_AFFECT = 0.3;
}
