shader_type canvas_item;
// The title screen's colour grade for the attract stills (AttractBackdrop.gd).
//
// The stills are photographs of night scenes — the ISS over Earth's dark side,
// a city at night — and the kiosk stands in a bright exhibition hall, where
// room light and reflections on the glass flatten everything dark into one grey.
// This lifts the scenery out of that without turning the night into day:
//
//   clarity     local contrast: each pixel is pushed away from a blurred copy of
//               its neighbourhood (a lower mip level), on brightness only so it
//               adds no colour fringes. Sharpens the station rails, Earth's limb
//               and the city blocks without making the whole picture harsher.
//   lift        a gamma below 1: raises the shadows a lot and the highlights
//               hardly at all, so the dark deck comes up while Mars' bright sky
//               and the city lights do not blow out.
//   contrast    a small overall contrast boost around mid-grey.
//   saturation  a small colour boost, so the scenery reads as colourful in a
//               bright room, the way the splash reference does.
//
// The node must sample with mipmaps (TEXTURE_FILTER_LINEAR_WITH_MIPMAPS) and the
// texture must have them imported, or textureLod() reads the full-size image
// and clarity silently does nothing. AttractBackdrop sets the filter; the
// stills' .import files turn mipmaps on; tests/title_backdrop_test.gd checks both.
// GL Compatibility friendly: one extra texture read, no screen texture.

uniform float lift : hint_range(0.3, 1.0) = 0.8;
uniform float clarity : hint_range(0.0, 2.0) = 0.6;
// Mip level the "neighbourhood" is read from. On a 1920px still, 4 is a ~120px
// wide image: a blur radius of a few percent of the screen.
uniform float clarity_lod : hint_range(0.0, 8.0) = 4.0;
uniform float contrast : hint_range(0.5, 2.0) = 1.08;
uniform float saturation : hint_range(0.0, 2.0) = 1.15;

const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);

void fragment() {
	vec3 c = texture(TEXTURE, UV).rgb;
	vec3 around = textureLod(TEXTURE, UV, clarity_lod).rgb;
	c += (dot(c, LUMA) - dot(around, LUMA)) * clarity;
	c = pow(max(c, vec3(0.0)), vec3(lift));
	c = (c - 0.5) * contrast + 0.5;
	c = mix(vec3(dot(c, LUMA)), c, saturation);
	// COLOR arrives as texture x modulate; its alpha is the cross-fade.
	COLOR = vec4(clamp(c, 0.0, 1.0), COLOR.a);
}
