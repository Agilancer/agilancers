// Grass, wild tufts and meadow flowers (clumps modelled in Blender: assets/grass/grass.glb), each laid as a MultiMesh
// grid that follows the hero.
//
// Every clump belongs to a whole-number cell of the land and draws its place, size, turn and colour from that cell's
// number. The old grass hashed its world position in floats, which came out a hair different each time the grid
// stepped after the hero, so the whole field re-rolled (morphed) as you ran. A cell's number never changes, so a clump
// never does.
//
// Each grid thins out clump by clump over a band at its edges (each clump at its own distance), and the near grid
// hands over to a coarser, wider-bladed far grid the same way, so no ring or border shows.
//
// Mesh channels: UV.x across a blade, UV.y up it (flipped by glTF: 1 root, 0 tip). UV2.x the part (0 blade,
// 0.25 seed head, 0.5 flower heart, 0.75 leaf, 1 petal), UV2.y a random number per blade.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/common.gdshaderinc"

uniform sampler2D field : filter_linear, repeat_disable;   // r: ground height (0..1 over the land), g: how much grass,
                                                           // b: keep the tall stands down (roads, ruins, shrines)
uniform vec2 field_origin = vec2(-260.0, -260.0);
uniform float field_size = 520.0;
uniform float h_min = 0.0;
uniform float h_range = 1.0;

uniform vec3 center = vec3(0.0);     // the hero: the grid's middle, and where the grass is trodden flat
uniform float spacing = 0.2;         // cell size, metres
uniform float r_in = 0.0;            // the far grid starts here (0: no hole)
uniform float band_in = 4.0;
uniform float r_out = 20.0;          // and thins out to nothing by here
uniform float band_out = 5.0;
uniform uint salt = 0u;              // a different set of random numbers per layer
uniform float size = 1.0;
uniform float patch_freq = 0.0;      // 0: grows everywhere; else only in patches of this frequency (per metre)
uniform float patch_cover = 1.0;     // how much of the land the patches cover
uniform float patch_fill = 1.0;      // and how many cells inside a patch carry a clump
uniform float widen = 0.0;           // blades widen this much per 10 m out, so far grass doesn't thin to threads
uniform float thin = 1.0;            // blade width (the browser tier's near grass is a little narrower, and denser)
uniform float freeze_time = -1.0;    // tests only: hold the breeze still at this time

uniform vec3 ground_a : source_color = vec3(0.28, 0.36, 0.14);   // the terrain's two grasses, averaged (world.gd)
uniform vec3 ground_b : source_color = vec3(0.32, 0.38, 0.16);
uniform vec3 base_col : source_color = vec3(0.06, 0.09, 0.035);
uniform vec3 mid_col : source_color = vec3(0.15, 0.22, 0.09);
uniform vec3 tip_col : source_color = vec3(0.36, 0.42, 0.2);
uniform vec3 dry_col : source_color = vec3(0.54, 0.52, 0.3);
uniform vec3 sheen_col : source_color = vec3(0.68, 0.76, 0.5);

varying float v_tip;
varying float v_part;
varying float v_rnd;
varying float v_gust;
varying float v_dry;
varying float v_far;
varying float v_lush;
varying float v_short;
varying vec3 v_ground;
varying vec3 v_tint;
varying vec3 v_wpos;
varying float v_time;
#ifdef LITE
varying float v_cloud;
#endif

const vec2 WIND = vec2(0.857, 0.514);

uint hash_u(ivec2 c, uint s) {
	uvec2 q = uvec2(c + ivec2(1048576));
	uint h = q.x * 1597334677u + q.y * 668265261u + s * 374761393u;
	h ^= h >> 15u;
	h *= 1274126177u;
	h ^= h >> 13u;
	h *= 1911520717u;
	h ^= h >> 16u;
	return h;
}

float h01(ivec2 c, uint s) {
	return float(hash_u(c, s) >> 8u) / 16777216.0;
}

vec3 flower_tint(vec2 xz, float r) {
	// flowers in a patch mostly share a colour
	float k = fract(vnoise(xz * 0.09 + 5.0) * 2.7 + r * 0.3) * 5.0;
	if (k < 1.0) return vec3(0.88, 0.88, 0.82);   // white
	if (k < 2.0) return vec3(0.95, 0.72, 0.04);   // buttercup
	if (k < 3.0) return vec3(0.42, 0.20, 0.72);   // violet
	if (k < 4.0) return vec3(0.22, 0.36, 0.85);   // cornflower
	return vec3(0.90, 0.38, 0.55);                // campion pink
}

void vertex() {
	float T = freeze_time >= 0.0 ? freeze_time : TIME;
	ivec2 cell = ivec2(floor(center.xz / spacing)) + ivec2(round(INSTANCE_CUSTOM.xz));
	vec2 xz = (vec2(cell) + 0.08 + vec2(h01(cell, salt + 1u), h01(cell, salt + 2u)) * 0.84) * spacing;
	vec2 fuv = (xz - field_origin) / field_size;
	vec4 f = textureLod(field, fuv, 0.0);
	float inside = step(0.0, fuv.x) * step(fuv.x, 1.0) * step(0.0, fuv.y) * step(fuv.y, 1.0);
	float ground_h = h_min + f.r * h_range;
	float d = length(xz - center.xz);

	// how much of this clump grows: the field, its patch, and the thinning bands
	float t_out = r_out - band_out * h01(cell, salt + 3u);
	float grow = 1.0 - smoothstep(t_out - 1.2, t_out + 1.2, d);
	if (r_in > 0.0) {
		float t_in = r_in - band_in * h01(cell, salt + 4u);
		grow *= smoothstep(t_in - 1.2, t_in + 1.2, d);
	}
	float g = f.g * inside;
	grow *= smoothstep(0.05, 0.45, g);
	if (patch_freq > 0.0) {
		float pn = vnoise(xz * patch_freq + vec2(float(salt) * 0.37, 1.3));
		grow *= smoothstep(1.0 - patch_cover, 1.0 - patch_cover + 0.08, pn) * step(h01(cell, salt + 9u), patch_fill);
	}

	// size and turn: meadows of long grass and swards of short, shorter at the edges of paths
	float meadow = vnoise(xz * 0.07 + vec2(11.0, 3.0));
	float stand = smoothstep(0.22, 0.82, vnoise(xz * 0.032 + vec2(3.0, 17.0)) * 0.72 + vnoise(xz * 0.09 + 8.0) * 0.28);
	stand = mix(stand, min(stand, 0.4), f.b);   // no hip-high grass where the fighting is
	float hs = size * mix(0.42, 1.45, stand) * mix(0.7, 1.08, meadow) * mix(0.82, 1.18, h01(cell, salt + 5u)) * mix(0.5, 1.0, smoothstep(0.1, 0.8, g));
	float ws = thin * (1.0 + widen * d * 0.1) * mix(0.85, 1.15, h01(cell, salt + 7u));
	float ang = h01(cell, salt + 6u) * 6.2831853;
	float c = cos(ang);
	float s = sin(ang);
	vec3 v = VERTEX;
	v.y *= hs;
	v.xz *= ws;
	v.xz = vec2(c * v.x - s * v.z, s * v.x + c * v.z);
	vec3 n = NORMAL;
	n.xz = vec2(c * n.x - s * n.z, s * n.x + c * n.z);

	// the breeze: a steady lean, gusts rolling over the field, each clump swaying in its own time, blades fluttering
	float gust = smoothstep(0.38, 0.82, vnoise(xz * 0.05 - WIND * T * 1.15));
	float sway = sin(T * 1.8 + dot(xz, WIND) * 0.55 + h01(cell, salt + 8u) * 6.28);
	float bend = 0.035 + gust * 0.34 + sway * (0.07 + gust * 0.05);
	float flut = sin(T * 6.3 + UV2.y * 37.0 + xz.x * 1.7) * (0.025 + 0.06 * gust);
	float hgt = max(v.y, 0.0);
	float lift = hgt * hgt / max(hs * 0.6, 0.05);
	vec2 push = WIND * bend * lift + vec2(-WIND.y, WIND.x) * flut * lift;
	// trodden: blades round the hero bend away and flatten
	vec2 away = xz - center.xz;
	float tread = 1.0 - smoothstep(0.3, 1.1, length(away));
	push += normalize(away + vec2(0.0001)) * tread * hgt * 0.75;
	v.xz += push;
	v.y -= 0.5 * dot(push, push) / max(hgt, 0.05) * step(0.001, hgt);
	v.y *= 1.0 - tread * 0.4;
	v *= grow;
	VERTEX = v + vec3(xz.x, ground_h, xz.y);
	n.xz += push * 1.5;
	float far = smoothstep(6.0, max(r_out, 7.0), d);
	NORMAL = normalize(mix(normalize(n), vec3(0.0, 1.0, 0.0), 0.35 + 0.45 * far));

	v_tip = 1.0 - UV.y;
	v_part = UV2.x;
	v_rnd = UV2.y;
	v_gust = gust;
	v_far = smoothstep(r_out * 0.55, r_out, d) * step(0.5, r_in) + smoothstep(r_out * 0.75, r_out, d) * (1.0 - step(0.5, r_in));
	float macro = vnoise(xz * 0.012) * 0.65 + vnoise(xz * 0.031 + 4.0) * 0.35;
	float macro2 = vnoise(xz * 0.05 + 7.0);
	v_dry = smoothstep(0.4, 0.72, macro2) * 0.65 + smoothstep(0.62, 0.8, meadow) * 0.15 + smoothstep(0.55, 0.95, stand) * 0.5;
	v_short = 1.0 - smoothstep(0.1, 0.4, stand);
	v_lush = vnoise(xz * 0.025 + vec2(2.0, 9.0)) * 0.6 + vnoise(xz * 0.21) * 0.4;
	v_ground = mix(ground_a, ground_b, smoothstep(0.35, 0.65, macro)) * mix(vec3(0.92, 0.98, 0.85), vec3(1.08, 1.04, 0.92), macro2);
	v_tint = flower_tint(xz, h01(cell, salt + 10u));
	v_wpos = VERTEX;
	v_time = T;
#ifdef LITE
	v_cloud = cloud_shade(xz, T);
#endif
}

void fragment() {
	float t = v_tip;
	vec3 col;
	if (v_part < 0.12 || (v_part > 0.62 && v_part < 0.88)) {
		// a blade or a leaf: dark at the root, bright at the tip, each blade its own shade
		vec3 tipc = mix(tip_col, dry_col, v_dry);
		col = mix(base_col, mid_col, smoothstep(0.0, 0.45, t));
		col = mix(col, tipc, smoothstep(0.35, 1.0, t));
		col *= mix(vec3(0.76, 0.9, 0.72), vec3(1.12, 1.06, 0.82), v_rnd);
		// deep, lush hollows and paler swards
		col *= mix(vec3(0.68, 0.82, 0.7), vec3(1.06, 1.03, 0.92), smoothstep(0.25, 0.75, v_lush));
		col *= mix(vec3(1.0), vec3(0.86, 0.98, 0.8), v_short);
		// a gust lays the blades over and shows their paler backs: the silver wave across a field
		col = mix(col, sheen_col, v_gust * 0.2 * t);
	} else if (v_part < 0.4) {
		col = mix(vec3(0.26, 0.2, 0.09), vec3(0.46, 0.38, 0.19), v_rnd);   // seed heads
	} else if (v_part < 0.62) {
		col = vec3(0.95, 0.66, 0.1);                                      // a flower's heart
	} else {
		col = v_tint * mix(0.8, 1.05, UV.x);                              // petals
	}
	// the root sinks into the ground's colour; far off, all of the clump does, so the grass's edge never shows
	col = mix(col, v_ground * 0.5, (1.0 - smoothstep(0.0, 0.22, t)) * 0.45);
	col = mix(col, v_ground, v_far * 0.65);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// the browser's renderer shows the same colours a touch louder (no ambient occlusion): settle them
	col = mix(vec3(dot(col, vec3(0.3, 0.59, 0.11))), col, 0.78) * 0.84;
#endif
#ifdef LITE
	ALBEDO = col * v_cloud;
#else
	ALBEDO = col * cloud_shade(v_wpos.xz, v_time);
#endif
	ROUGHNESS = 0.55;
	SPECULAR = 0.32;
	BACKLIGHT = col * 0.35 * t;
	// both sides of a blade take the same (rounded, mostly upward) normal
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
