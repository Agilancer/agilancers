// Shared bits: hashes, value noise, fbm, and the drifting dapple of light through the canopy.
float hash21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), u.x), mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), u.x), u.y);
}
// LITE (the phone and browser tier, set by World.shader): three octaves in place of five, brought to the same range
#ifdef LITE
float fbm(vec2 p) {
	float v = 0.0, a = 0.5;
	for (int i = 0; i < 3; i++) { v += a * vnoise(p); p = p * 2.03 + vec2(17.1, 9.2); a *= 0.5; }
	return v * 1.107;
}
#else
float fbm(vec2 p) {
	float v = 0.0, a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * vnoise(p); p = p * 2.03 + vec2(17.1, 9.2); a *= 0.5; }
	return v;
}
#endif
float vnoise3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float n = i.x + i.y * 57.0 + i.z * 113.0;
	float a = fract(sin(n) * 43758.5453), b = fract(sin(n + 1.0) * 43758.5453);
	float c = fract(sin(n + 57.0) * 43758.5453), d = fract(sin(n + 58.0) * 43758.5453);
	float e = fract(sin(n + 113.0) * 43758.5453), f2 = fract(sin(n + 114.0) * 43758.5453);
	float g = fract(sin(n + 170.0) * 43758.5453), h = fract(sin(n + 171.0) * 43758.5453);
	return mix(mix(mix(a, b, u.x), mix(c, d, u.x), u.y), mix(mix(e, f2, u.x), mix(g, h, u.x), u.y), u.z);
}
// 1 in sunlight; the slow drift of high cloud over the glade
float cloud_shade(vec2 xz, float t) {
	float n = fbm(xz * 0.0065 + vec2(t * 0.008, t * 0.003));
	return 1.0 - 0.22 * smoothstep(0.52, 0.7, n);
}
