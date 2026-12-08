// A struck body's flash: drawn over its own skin as an additive pass, a bright fresnel rim and a light lift of the
// whole body, so the form stays lit and opaque underneath.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform float amount = 0.0;
uniform vec4 color : source_color = vec4(1.0, 0.86, 0.6, 1.0);

void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	ALBEDO = color.rgb * (f * 0.95 + 0.04) * amount;
}
