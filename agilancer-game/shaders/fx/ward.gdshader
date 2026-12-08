// The guard's ward: a faint curved wall of golden light in front of the raised shield, a hex lattice in it, brighter
// at its foot and its grazing edges; a blow on the shield lights the whole lattice for a moment.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 color : source_color = vec4(1.0, 0.76, 0.38, 1.0);
uniform float alpha = 1.0;
uniform float hit = 0.0;

float hex_edge(vec2 p) {
	vec2 r = vec2(1.0, 1.7320508);
	vec2 h = r * 0.5;
	vec2 a = mod(p, r) - h;
	vec2 b = mod(p - h, r) - h;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	g = abs(g);
	float d = max(dot(g, normalize(r)), g.x);
	return smoothstep(0.40, 0.49, d);
}

void fragment() {
	vec2 uv = UV;
	float side = smoothstep(0.0, 0.32, uv.x) * smoothstep(1.0, 0.68, uv.x);
	float vert = smoothstep(0.0, 0.06, uv.y) * pow(1.0 - uv.y, 1.6);
	float lat = hex_edge(vec2(uv.x * 11.0, uv.y * 8.0 - TIME * 0.15));
	// a soft band of light climbing the wall
	float band = pow(1.0 - abs(fract(uv.y * 0.8 - TIME * 0.35) - 0.5) * 2.0, 6.0);
	float foot = smoothstep(0.25, 0.0, uv.y);
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0);
	float v = 0.02 + lat * (0.05 + band * 0.12) + foot * 0.18 + fres * 0.12;
	v += hit * (0.2 + lat * 0.8);
	ALBEDO = color.rgb * v * side * vert * alpha;
	float near_lens = smoothstep(0.6, 2.6, length(VERTEX));   // fades out right at the lens
	ALBEDO *= near_lens;
}
