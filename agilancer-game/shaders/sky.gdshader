// A high summer sky over the glade: deep blue overhead, warm haze on the horizon, a burning sun with a wide halo, and
// slow towers of fair-weather cloud lit gold on their sunward sides.
shader_type sky;
render_mode use_debanding;
#include "res://shaders/common.gdshaderinc"

uniform vec3 zenith : source_color = vec3(0.10, 0.27, 0.66);
uniform vec3 horizon : source_color = vec3(0.70, 0.78, 0.86);
uniform vec3 ground : source_color = vec3(0.14, 0.16, 0.12);
uniform float cover = 0.5;
uniform float sun_size = 2600.0;
uniform float exposure = 1.0;

void sky() {
	vec3 d = EYEDIR;
	float up = clamp(d.y, -1.0, 1.0);
	vec3 col = mix(horizon, zenith, pow(max(up, 0.0), 0.5));
	col = mix(col, ground, smoothstep(0.0, -0.1, up));
	vec3 sd = LIGHT0_DIRECTION;
	float s = max(dot(d, sd), 0.0);
	col += LIGHT0_COLOR * LIGHT0_ENERGY * (pow(s, sun_size) * 60.0 + pow(s, 120.0) * 0.6 + pow(s, 12.0) * 0.18 + pow(s, 3.0) * 0.06);
	if (up > 0.0 && !AT_CUBEMAP_PASS) {
#ifdef LITE
		// the phone tier's clouds stand still: a sky that moves has its reflection drawn again every frame
		vec2 uv = d.xz / (up + 0.1) * 1.3;
#else
		vec2 uv = d.xz / (up + 0.1) * 1.3 + vec2(TIME * 0.006, TIME * 0.0025);
#endif
		float n = fbm(uv);
		float n2 = fbm(uv * 2.9 + 3.1);
		float c = smoothstep(cover, cover + 0.25, n * 0.8 + n2 * 0.3) * smoothstep(0.0, 0.22, up);
		float lit = clamp(0.5 + (fbm(uv + sd.xz * 0.06) - n) * 3.5, 0.0, 1.0);
		vec3 cc = mix(vec3(0.56, 0.6, 0.68), vec3(1.05, 1.0, 0.93), lit);
		cc += LIGHT0_COLOR * pow(s, 6.0) * 0.6;
		col = mix(col, cc, c * 0.9);
	} else if (up > 0.0) {
		vec2 uv = d.xz / (up + 0.1) * 1.3;
		float c = smoothstep(cover, cover + 0.25, fbm(uv) * 0.8 + fbm(uv * 2.9 + 3.1) * 0.3) * smoothstep(0.0, 0.22, up);
		col = mix(col, vec3(0.9, 0.9, 0.92), c * 0.85);
	}
	COLOR = col * exposure;
}
