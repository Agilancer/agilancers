// Additive soft sprite / ribbon: a hot core and a soft falloff, tinted and faded per instance (COLOR carries
// the particle colour and alpha). mode 0: round sprite, 1: streak (fades along UV.x and across UV.y),
// 2: flat ribbon (fades across UV.y only), 3: spark (thin, very hot core).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 color : source_color = vec4(1.0, 0.8, 0.5, 1.0);
uniform float energy = 3.0;
uniform int mode = 0;
uniform float fade = 1.0;
uniform bool billboard = false;

varying float v_seed;

void vertex() {
	v_seed = MODEL_MATRIX[3].x * 3.17 + MODEL_MATRIX[3].z * 1.71;
	if (billboard) {
		mat4 mat_world = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
		mat_world = mat_world * mat4(vec4(cos(INSTANCE_CUSTOM.x), -sin(INSTANCE_CUSTOM.x), 0.0, 0.0), vec4(sin(INSTANCE_CUSTOM.x), cos(INSTANCE_CUSTOM.x), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_MATRIX = VIEW_MATRIX * mat_world;
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float a = 0.0;
	if (mode == 0) {
		float d = length(uv);
		a = pow(max(0.0, 1.0 - d), 2.2) + pow(max(0.0, 1.0 - d * 3.0), 3.0) * 1.5;
	} else if (mode == 1) {
		float along = smoothstep(-1.0, -0.6, uv.x) * (1.0 - smoothstep(0.2, 1.0, uv.x));
		a = pow(max(0.0, 1.0 - abs(uv.y)), 2.5) * along;
	} else if (mode == 2) {
		a = pow(max(0.0, 1.0 - abs(uv.y)), 1.6) * smoothstep(0.0, 0.08, UV.x) * smoothstep(1.0, 0.85, UV.x);
	} else if (mode == 4) {
		// a tongue of flame: wide at the foot, licking up to a point, its tip whipping
		float y = UV.y;
		float w = mix(0.04, 0.8, pow(y, 0.8));
		float x = uv.x + sin(TIME * 11.0 + y * 6.0 + v_seed) * 0.16 * (1.0 - y);
		float body = 1.0 - smoothstep(w * 0.35, w, abs(x));
		body *= smoothstep(0.0, 0.3, y) * smoothstep(1.0, 0.82, y);
		float core = (1.0 - smoothstep(0.0, w * 0.45, abs(x))) * smoothstep(0.45, 0.9, y) * smoothstep(1.0, 0.88, y);
		a = body * 0.7 + core * 0.9;
	} else {
		float d = length(uv * vec2(1.0, 3.0));
		a = pow(max(0.0, 1.0 - d), 3.0) * 2.0;
	}
	vec4 c = color * COLOR;
	ALBEDO = c.rgb * energy * a * c.a * fade;
	float near_lens = smoothstep(0.6, 2.6, length(VERTEX));   // fades out right at the lens
	ALBEDO *= near_lens;
}
