// The guard's ward: a faint curved wall of golden light in front of the raised shield, a hex lattice in it, brighter
// at its foot and its grazing edges; a blow on the shield lights the whole lattice for a moment.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 color : source_color = vec4(1.0, 0.76, 0.38, 1.0);
uniform float alpha = 1.0;
uniform float hit = 0.0;
uniform float sta = 1.0;      // the shield arm's stamina, 0..1: the wall thins and reddens as it runs out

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
	// a standing wall: full at its foot, still there at chest height, gone by its top
	float vert = smoothstep(0.0, 0.06, uv.y) * pow(1.0 - uv.y, 0.8);
	float lat = hex_edge(vec2(uv.x * 11.0, uv.y * 8.0 - TIME * 0.15));
	// a soft band of light climbing the wall
	float band = pow(1.0 - abs(fract(uv.y * 0.8 - TIME * 0.35) - 0.5) * 2.0, 6.0);
	float foot = smoothstep(0.25, 0.0, uv.y);
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0);
	// a bright rim along its top edge, so a raised guard reads from behind him (where the board itself is hidden)
	float rim = smoothstep(0.86, 0.97, uv.y) * smoothstep(1.0, 0.985, uv.y);
	float v = 0.05 + lat * (0.12 + band * 0.25) + foot * 0.3 + fres * 0.22;
	v *= mix(0.45, 1.0, sta);
	v += hit * (0.2 + lat * 0.8);
	vec3 col = mix(vec3(1.0, 0.3, 0.14), color.rgb, smoothstep(0.15, 0.45, sta));
	ALBEDO = col * (v * vert * 1.35 + rim * 0.0) * side * alpha;
	float near_lens = smoothstep(0.6, 2.6, length(VERTEX));   // fades out right at the lens
	ALBEDO *= near_lens;
}
