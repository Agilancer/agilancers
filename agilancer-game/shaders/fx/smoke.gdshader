// Dust and smoke puffs: soft lit billboards with a noisy edge; particle COLOR tints and fades them.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled, diffuse_lambert, specular_disabled;
#include "res://shaders/common.gdshaderinc"

uniform vec4 color : source_color = vec4(0.55, 0.5, 0.42, 1.0);
uniform float softness = 1.0;

varying float v_seed;

void vertex() {
	v_seed = INSTANCE_CUSTOM.y * 13.0 + INSTANCE_CUSTOM.x;
	mat4 mat_world = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	mat_world = mat_world * mat4(vec4(cos(INSTANCE_CUSTOM.x), -sin(INSTANCE_CUSTOM.x), 0.0, 0.0), vec4(sin(INSTANCE_CUSTOM.x), cos(INSTANCE_CUSTOM.x), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat_world;
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float d = length(uv);
	float n = fbm(uv * 2.2 + vec2(v_seed, v_seed * 0.7) + TIME * 0.15);
	float a = smoothstep(1.0, 0.25, d + (n - 0.5) * 0.7 * softness);
	ALBEDO = color.rgb * COLOR.rgb;
	float near_lens = smoothstep(0.6, 2.6, length(VERTEX));   // fades out right at the lens
	ALBEDO *= near_lens;
	ALPHA = a * COLOR.a * color.a * near_lens;
	NORMAL = normalize(vec3(uv * 0.6, 1.0));
}
