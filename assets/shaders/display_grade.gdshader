// The venue grade (tracker ticket 13): one pass over everything already drawn,
// 3D battle and every 2D screen alike, so the picture holds up under exhibition
// lighting and reflected glare. The `Display` autoload hangs it on a CanvasLayer
// above every other layer and feeds it the `display` section of `Config`.
// All four at their neutral value (1) leave the picture exactly as it was, and
// the autoload then hides the layer, so a neutral kiosk pays for no extra pass.
shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
// Gamma on the dark tones: below 1 lifts shadows, which glare otherwise turns
// into one flat black.
uniform float shadow_lift = 1.0;
// Spread around mid-grey.
uniform float contrast = 1.0;
// Colour strength; glare desaturates, so a little above 1 puts it back.
uniform float saturation = 1.0;
// A plain multiply, last, so it brightens what the others shaped.
uniform float brightness = 1.0;

void fragment() {
	vec3 c = texture(screen_texture, SCREEN_UV).rgb;
	c = pow(max(c, vec3(0.0)), vec3(shadow_lift));
	c = (c - 0.5) * contrast + 0.5;
	float luma = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(vec3(luma), c, saturation);
	c *= brightness;
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
