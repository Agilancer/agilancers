// The tower shield: its own painted face (the model's -Z side) as imported, and the back (+Z) given real work: oak
// planks running the board's length, two leather arm straps with iron rivets, and an iron rim round the edge.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D rm_tex : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D wood_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 box_min;          // the board's bounds in model space
uniform vec3 box_max;
uniform vec4 tint : source_color = vec4(1.0);

varying vec3 v_pos;
varying vec3 v_nrm;

void vertex() {
	v_pos = VERTEX;
	v_nrm = NORMAL;
}

float rivet(vec2 p, vec2 c, float r) {
	return 1.0 - smoothstep(r * 0.6, r, length(p - c));
}

void fragment() {
	vec4 a = texture(albedo_tex, UV);
	vec3 rm = texture(rm_tex, UV).rgb;
	vec3 col = a.rgb * tint.rgb;
	float rough = rm.g;
	float metal = rm.b;
	vec3 nmap = texture(normal_tex, UV).rgb;
	// the back: model normal toward +Z, seen from behind
	float back = smoothstep(0.1, 0.45, normalize(v_nrm).z);
	if (!FRONT_FACING) {
		back = 1.0;
	}
	if (back > 0.001) {
		vec3 c = (box_min + box_max) * 0.5;
		vec3 hs = (box_max - box_min) * 0.5;
		vec2 p = v_pos.xy - c.xy;
		// planks: the grain runs up the board, a dark seam every 9 cm
		vec2 wuv = vec2(p.x * 1.6 + 0.3, p.y * 0.55);
		vec3 wood = texture(wood_tex, wuv).rgb * vec3(0.78, 0.62, 0.46);
		vec3 wn = texture(wood_n, wuv).rgb;
		float k = p.x / 0.09;
		float seam_d = (0.5 - abs(fract(k) - 0.5)) * 0.09;
		float seam = 1.0 - smoothstep(0.0, 0.004, seam_d);
		wood *= 1.0 - seam * 0.6;
		wood *= 0.85 + 0.15 * sin(floor(k) * 12.9898);
		vec3 bc = wood;
		float br = 0.78;
		float bm = 0.0;
		// two leather straps across, riveted at each end
		float strap = 0.0;
		for (int i = 0; i < 2; i++) {
			float y0 = c.y + hs.y * (i == 0 ? 0.28 : -0.22);
			float d = abs(v_pos.y - y0);
			float s = 1.0 - smoothstep(0.032, 0.038, d);
			strap = max(strap, s);
			float rv = max(rivet(p, vec2(-hs.x * 0.62, y0 - c.y), 0.012), rivet(p, vec2(hs.x * 0.62, y0 - c.y), 0.012));
			if (rv > 0.0) {
				bc = mix(bc, vec3(0.42, 0.4, 0.38), rv);
				bm = max(bm, rv * 0.9);
				br = mix(br, 0.35, rv);
			}
		}
		bc = mix(bc, vec3(0.2, 0.11, 0.06) * (0.85 + 0.15 * texture(wood_tex, wuv * 3.0).r), strap * (1.0 - bm));
		br = mix(br, 0.6, strap);
		// iron rim round the sides and the top
		float edge = min(hs.x - abs(p.x), hs.y - p.y);
		float rim = 1.0 - smoothstep(0.022, 0.03, edge);
		bc = mix(bc, vec3(0.3, 0.3, 0.31), rim);
		bm = mix(bm, 0.85, rim);
		br = mix(br, 0.42, rim);
		col = mix(col, bc, back);
		rough = mix(rough, br, back);
		metal = mix(metal, bm, back);
		nmap = mix(nmap, wn, back * (1.0 - rim));
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	NORMAL_MAP = nmap;
}
