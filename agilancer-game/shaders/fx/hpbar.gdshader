// A small health bar over a foe's head: always facing the camera, fixed on screen, a dark frame, the lost part
// trailing behind in pale gold, the rest in the foe's colour.
shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled, blend_mix;

uniform float ratio = 1.0;
uniform float lag = 1.0;
uniform vec4 fill : source_color = vec4(0.85, 0.16, 0.1, 1.0);
uniform float alpha = 1.0;

void vertex() {
	// billboard, constant pixel size: scale by distance
	mat4 mw = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * mw;
	float dist = length((MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(dist * 0.085, 0, 0, 0), vec4(0, dist * 0.085, 0, 0), vec4(0, 0, 1, 0), vec4(0, 0, 0, 1));
}

void fragment() {
	vec2 uv = UV;
	float bx = 0.035;
	float by = 0.22;
	bool frame = uv.x < bx || uv.x > 1.0 - bx || uv.y < by || uv.y > 1.0 - by;
	float x = (uv.x - bx) / (1.0 - 2.0 * bx);
	vec3 c = vec3(0.04, 0.03, 0.03);
	if (!frame) {
		if (x < ratio) {
			c = fill.rgb * (1.1 - 0.35 * (uv.y - by) / (1.0 - 2.0 * by));
		} else if (x < lag) {
			c = vec3(0.95, 0.82, 0.5);
		} else {
			c = vec3(0.1, 0.07, 0.06);
		}
	} else {
		c = vec3(0.55, 0.45, 0.28) * 0.6;
	}
	ALBEDO = c;
	ALPHA = alpha * 0.92;
}
