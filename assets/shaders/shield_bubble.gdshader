// The SHIELD over the base (ticket 25): a dome of light, a thin bright edge and
// all but clear inside, so it says "protected" without covering the low part of
// the screen where the last aliens are aimed at.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform vec4 colour : source_color = vec4(0.35, 0.75, 1.0, 1.0);
uniform float strength = 0.45;

void fragment() {
	float edge = pow(1.0 - abs(dot(NORMAL, VIEW)), 4.0);
	ALBEDO = colour.rgb * (0.02 + edge) * strength;
}
