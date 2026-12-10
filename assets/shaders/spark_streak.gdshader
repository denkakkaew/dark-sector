// A spark from an explosion (ticket 23): a thin streak laid along the spark's
// own flight and turned to face the camera around that line, so sparks fly out
// radially. CPUParticles3D's align_y puts the flight direction in each
// particle's Y axis; a Y-billboard material would undo that and stand every
// spark upright, which is what this shader is for.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D streak : source_color, filter_linear;

void vertex() {
	vec3 along = MODEL_MATRIX[1].xyz;
	float length_ = length(along);
	along = along / max(length_, 0.0001);
	float width = length(MODEL_MATRIX[0].xyz);
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 side = normalize(cross(along, CAMERA_POSITION_WORLD - centre));
	vec3 world = centre + side * VERTEX.x * width + along * VERTEX.y * length_;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec4 glow = texture(streak, UV);
	ALBEDO = COLOR.rgb * glow.rgb;
	ALPHA = COLOR.a * glow.a;
}
