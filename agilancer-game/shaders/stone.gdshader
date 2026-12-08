// Ruin stone: dressed blocks, rubble cores, fallen stones, flagstones and the moss over them.
// Pictures are projected three ways in the ruin's own space at about 2 m a repeat, each stone shifted by its own random
// number so neighbours never show the same patch; a much larger layer of noise varies colour and grime over whole walls.
// The meshes carry what Blender knew in their UVs: UV.x the cavity (1 deep in a joint or crevice, 0 on an open face),
// UV.y a random number per stone, UV2.x how far below the wall's broken top a point lies (x 16 m).
// Moss gathers on whatever faces the sky, creeps down from the broken tops and up from the ground, and fills the joints;
// stone darkens toward the wall feet, in every joint and where rain runs down.
shader_type spatial;
render_mode diffuse_burley;
#include "res://shaders/common.gdshaderinc"

uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone2 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone2_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float scale = 0.42;          // repeats per metre: 0.5 is one every 2 m
uniform float aspect = 1.0;          // the picture's width over its height
uniform float second = 0.0;          // share of stones cut from the second picture
uniform float desat = 0.4;           // how much of the pictures' own colour survives
uniform vec3 tint : source_color = vec3(0.83, 0.86, 0.92);
uniform float mossiness = 1.0;
uniform float moss_up = 1.0;         // how readily what faces the sky grows moss
uniform float moss_scale = 0.8;
uniform float ground_h = 0.15;       // the ground's height in the ruin's own space
uniform float has_data = 0.0;        // 1 for the ruin's meshes, which carry the UV data
uniform float normal_depth = 1.0;
uniform float macro = 1.0;           // strength of the wall-sized colour and grime
uniform float norm_lum = 0.0;        // 1: bring both pictures to one mean brightness
uniform float stone_var = 0.15;      // how much one stone's brightness differs from the next

varying vec3 opos;
varying vec3 onrm;

void vertex() {
	opos = VERTEX;
	onrm = NORMAL;
}

vec3 unpack_n(vec4 t) {
	vec2 xy = t.xy * 2.0 - 1.0;
	return vec3(xy, sqrt(max(0.0, 1.0 - dot(xy, xy))));
}

// three-way projection of colour and normal (whiteout blend), in object space
void tri(sampler2D c, sampler2D n, vec3 p, vec3 N, vec3 w, vec2 off, out vec3 col, out vec3 nrm) {
	vec2 ux = vec2(p.z, p.y * aspect) + off;
	vec2 uy = vec2(p.x, p.z) + off;      // seen from above the picture is not stretched: courses only run up walls
	vec2 uz = vec2(p.x, p.y * aspect) + off;
	col = texture(c, ux).rgb * w.x + texture(c, uy).rgb * w.y + texture(c, uz).rgb * w.z;
	vec3 tx = unpack_n(texture(n, ux));
	vec3 ty = unpack_n(texture(n, uy));
	vec3 tz = unpack_n(texture(n, uz));
	tx.xy *= normal_depth; ty.xy *= normal_depth; tz.xy *= normal_depth;
	tx = vec3(tx.xy + N.zy, abs(tx.z) * N.x);
	ty = vec3(ty.xy + N.xz, abs(ty.z) * N.y);
	tz = vec3(tz.xy + N.xy, abs(tz.z) * N.z);
	nrm = normalize(tx.zyx * w.x + ty.xzy * w.y + tz.xyz * w.z);
}

void fragment() {
	vec3 N = normalize(onrm);
	vec3 w = pow(abs(N), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec3 org = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 wp = opos;
	float cav = UV.x * has_data;
	float sid = mix(hash21(floor(opos.xz * 1.7) + floor(opos.y * 2.3)), UV.y, has_data);
	float dtop = mix(9.0, UV2.x * 16.0, has_data);
	float hg = opos.y - ground_h;

	// the stone: one of two pictures, each stone its own patch of it
	vec2 off = vec2(sid * 13.71, fract(sid * 7.31) * 5.17);
	vec3 p = opos * scale;
	vec3 c1, n1, c2, n2;
	tri(stone, stone_n, p, N, w, off, c1, n1);
	// both pictures brought to the same mean brightness, so a second stone differs in grain, not in value
	float l1 = max(0.04, dot(textureLod(stone, vec2(0.5), 12.0).rgb, vec3(0.3, 0.59, 0.11)));
#ifdef LITE
	// the phone tier cuts every stone from the first picture
	c2 = c1;
	n2 = n1;
	float l2 = l1;
#else
	tri(stone2, stone2_n, p * 1.13, N, w, off + 3.7, c2, n2);
	float l2 = max(0.04, dot(textureLod(stone2, vec2(0.5), 12.0).rgb, vec3(0.3, 0.59, 0.11)));
#endif
	c1 *= mix(1.0, 0.5 / l1, norm_lum);
	c2 *= mix(1.0, 0.5 / l2, norm_lum);
	float pick = step(1.0 - second, fract(sid * 91.7));
	vec3 s = mix(c1, c2, pick);
	vec3 sn = normalize(mix(n1, n2, pick));
	float lum = dot(s, vec3(0.3, 0.59, 0.11));
	s = mix(vec3(lum), s, desat) * tint;
	// stone by stone: a little lighter or darker, warmer or colder
	float h1 = fract(sid * 47.13);
	float h2 = fract(sid * 23.57);
	s *= 1.0 - stone_var + 2.0 * stone_var * h1;
	s *= mix(vec3(0.96, 0.98, 1.02), vec3(1.04, 1.0, 0.95), h2);

	// over whole walls: broad patches of colour and grime, rain streaks, darker feet and joints
	float big = fbm(wp.xz * 0.07 + vec2(wp.y * 0.05, 3.1));
	float mid = fbm(wp.xz * 0.31 + vec2(wp.y * 0.27, 8.7));
	vec3 col = s * mix(vec3(0.7, 0.7, 0.68), vec3(1.08, 1.05, 0.98), mix(0.55, big, macro));
	col *= mix(1.0, 0.8 + 0.34 * mid, macro);
	float vert = 1.0 - smoothstep(0.35, 0.8, abs(N.y));
	// broad drifts of old weathering, dark and a little green, hanging in long vertical stains
#ifdef LITE
	float stain = vnoise(vec2((wp.x + wp.z) * 0.9, wp.y * 0.43) + 13.0);
	float streak = 0.0;
#else
	float stain = fbm(vec2((wp.x + wp.z) * 0.42, wp.y * 0.2) + 13.0);
	float streak = fbm(vec2((wp.x + wp.z) * 2.6, wp.y * 0.16 + 5.0));
#endif
	col = mix(col, col * vec3(0.52, 0.56, 0.47), smoothstep(0.46, 0.76, stain) * 0.8 * macro);
	float rain = smoothstep(0.45, 0.75, streak) * vert * (0.55 + 0.45 * smoothstep(3.0, 0.0, dtop));
	col *= mix(1.0, 0.64, rain * macro);
	col *= mix(1.0, 0.82, smoothstep(1.2, 0.0, dtop) * vert * macro);   // stained just under the broken tops
	float foot = 1.0 - smoothstep(-0.1, 1.4 + mid * 1.2, hg);
	col *= mix(1.0, 0.55, foot * macro);
	col *= mix(1.0, 0.32, pow(cav, 1.3));
	// lichen
#ifndef LITE
	float li = smoothstep(0.73, 0.79, fbm(wp.xy * 3.1 + wp.z * 1.7 + sid * 3.0));
	col = mix(col, col * vec3(1.18, 1.2, 0.95) + vec3(0.04, 0.045, 0.02), li * 0.55 * vert);
#endif

	// moss: on whatever faces the sky, down from the broken tops, up from the ground, in the joints
	float m1 = fbm(wp.xz * 0.9 + wp.y * 0.6 + 2.0);
#ifdef LITE
	float m2 = mid;
#else
	float m2 = vnoise3(wp * 3.3);
#endif
	float upf = smoothstep(0.25, 0.85, N.y);
	float up = upf * moss_up;
	// down the faces from the broken tops (the tops themselves are left to what faces the sky, so they stay patchy)
	float drip = (1.0 - smoothstep(0.0, 0.5 + 2.2 * m1, dtop)) * (1.0 - upf);
	float creep = 1.0 - smoothstep(0.0, 0.25 + 1.1 * m1, hg);
	float mo = max(up * (0.45 + 0.9 * m1), max(drip * 0.85, creep * 0.8) * (0.35 + 1.0 * m1));
	mo += cav * 0.55 * max(max(drip, creep), up * 0.7);
	mo = smoothstep(0.5, 0.7, mo * mossiness + (m2 - 0.5) * 0.55);
	vec3 mp = wp * moss_scale;
	vec3 mc, mn;
#ifdef LITE
	mc = texture(moss, vec2(mp.z, mp.y * aspect)).rgb * w.x + texture(moss, mp.xz).rgb * w.y + texture(moss, vec2(mp.x, mp.y * aspect)).rgb * w.z;
	mn = sn;
#else
	tri(moss, moss_n, mp, N, w, vec2(0.0), mc, mn);
#endif
	mc *= mix(vec3(0.62, 0.78, 0.4), vec3(0.85, 0.92, 0.5), m1) * mix(0.75, 1.05, m2);
	mc *= mix(1.0, 0.6, pow(cav, 1.5));
	col = mix(col, mc, mo);

	vec3 nn = normalize(mix(sn, mn, mo * 0.7));
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(nn, 0.0)).xyz);
	ALBEDO = col;
	AO = mix(1.0, 0.25, cav);
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = mix(0.86, 0.95, mo);
	SPECULAR = 0.3;
}
