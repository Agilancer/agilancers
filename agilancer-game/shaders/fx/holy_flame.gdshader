// One tongue of flame (premultiplied over the scene): wide at its foot, licking up to a whipping point, standing upright (it turns only about the
// vertical to face the camera). Noise rising through it eats the upper part into licks and loose wisps, so no two
// tongues hold one outline. White-gold at the root, cooling toward the tip colour only near the top. Each particle
// flickers on its own seed (its instance), so a wall of them never moves in step.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/common.gdshaderinc"

uniform vec4 base_col : source_color = vec4(1.0, 0.58, 0.14, 1.0);   // the root: deep orange-gold
uniform vec4 mid_col : source_color = vec4(1.0, 0.72, 0.2, 1.0);     // the body: saturated gold
uniform vec4 tip_col : source_color = vec4(0.72, 0.86, 1.0, 1.0);    // only the very tips
uniform float energy = 1.25;

varying float v_seed;

void vertex() {
	v_seed = float(INSTANCE_ID) * 1.618;
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 to_cam = INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz;
	to_cam.y = 0.0;
	to_cam = length(to_cam) > 0.001 ? normalize(to_cam) : vec3(0.0, 0.0, 1.0);
	vec3 right = normalize(cross(up, to_cam));
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	mat4 mw = mat4(vec4(right * sx, 0.0), vec4(up * sy, 0.0), vec4(to_cam, 0.0), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * mw;
}

void fragment() {
	float y = UV.y;                 // 0 at the tip, 1 at the root
	float h = 1.0 - y;              // 0 at the root, 1 at the tip
	float x = UV.x * 2.0 - 1.0;
	float sd = fract(v_seed);
	// the tongue's sway, growing toward the tip
	x += sin(TIME * (7.0 + sd * 5.0) + h * 5.0 + v_seed * 6.0) * 0.2 * h;
	x += sin(TIME * 15.0 + v_seed * 3.0 + h * 11.0) * 0.06 * h;
	x += sin(TIME * 3.1416 + v_seed * 6.0) * 0.14 * h * h;      // a slow lean in the draught, each its own way
	float w = mix(1.0, 0.2, pow(h, 0.8));
	float shape = 1.0 - smoothstep(w * 0.2, w, abs(x));
	// noise streaming upward through it
	vec2 np = vec2(UV.x * 3.4 + v_seed * 7.0, h * 2.8 - TIME * (2.4 + sd * 0.9));
	float n = vnoise(np) * 0.55 + vnoise(np * 2.3 + vec2(3.1, -TIME * 2.1)) * 0.3 + vnoise(np * 5.1 + vec2(-TIME * 3.0, 1.7)) * 0.15;
	float e = h * 0.78 + (n - 0.5) * 1.35 - 0.1;
	float dens = smoothstep(e, e + 0.22, shape);
	dens *= smoothstep(1.0, 0.84, y);          // a soft foot, not a hard edge in the grass
	float core = smoothstep(0.55, 1.0, shape) * smoothstep(0.35, 0.85, y) * dens;
	vec3 col = mix(mid_col.rgb, base_col.rgb, smoothstep(0.5, 0.95, y));
	col = mix(tip_col.rgb, col, smoothstep(0.0, 0.1, y));
	vec3 c = col * dens * 0.85 + vec3(1.0, 0.84, 0.5) * core * 0.32;
	// premultiplied: the flame both glows and slightly darkens what lies behind it, so gold stays gold on sunlit grass
	float k = COLOR.a;
	ALBEDO = c * energy * COLOR.rgb * k;
	float near_lens = smoothstep(0.6, 2.6, length(VERTEX));   // fades out right at the lens
	ALBEDO *= near_lens;
	ALPHA = clamp(dens * 0.42 * k, 0.0, 1.0) * near_lens;
}
