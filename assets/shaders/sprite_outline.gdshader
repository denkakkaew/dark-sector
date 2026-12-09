shader_type canvas_item;
// A solid outline around a cut-out sprite: the title's alien traffic
// (SpaceBackdrop.ship_outline), so a ship keeps its silhouette over a bright
// still — Mars' orange sky, the city's lit windows — as well as over black space.
//
// The outline is drawn where the sprite is transparent but a neighbour `width`
// texels away is not, and the sprite is laid over it. It only grows into the
// texture's own transparent margin, so the art needs `width` texels of empty
// border; alien_ship_side.png has them.

uniform vec4 outline_color : source_color = vec4(0.02, 0.03, 0.08, 0.9);
// In texels of the sprite's own texture, not screen pixels.
uniform float width : hint_range(0.0, 16.0) = 4.0;

varying vec4 tint;

void vertex() {
	// Vertex colour x modulate: the ship's fade, applied to sprite and outline alike.
	tint = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec2 step_uv = TEXTURE_PIXEL_SIZE * width;
	float near = 0.0;
	for (int i = 0; i < 8; i++) {
		float angle = float(i) * 0.785398;
		near = max(near, texture(TEXTURE, UV + vec2(cos(angle), sin(angle)) * step_uv).a);
	}
	float ring = outline_color.a * near;
	// The sprite over its outline ("over" compositing, straight alpha).
	float a = tex.a + ring * (1.0 - tex.a);
	vec3 rgb = a > 0.0 ? (tex.rgb * tex.a + outline_color.rgb * ring * (1.0 - tex.a)) / a : vec3(0.0);
	COLOR = vec4(rgb, a) * tint;
}
