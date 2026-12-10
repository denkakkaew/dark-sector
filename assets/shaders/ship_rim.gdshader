// A rim round each alien ship in battle (tracker ticket 13). Glare off a kiosk
// screen flattens a hull into its background; a rim along its silhouette, in a
// colour that stands off that background, keeps the target readable.
//
// Drawn as each hull mesh's `material_overlay` (see AlienShip._apply_rim),
// mixed over the hull's own shading toward `rim_color`, so the hull keeps its
// look face-on and only the edges change. Mixed rather than added so the rim
// can also be dark: against Mars' bright orange a pale edge would blur the
// silhouette, so that scene's look asks for a dark one (CampaignData's
// `look.rim`, applied by SceneLook). `strength` is Config's display.alien_rim.
shader_type spatial;
// fog_disabled: the rim is a readability mark, not part of the scene, so Mars'
// haze must not fade it.
render_mode unshaded, blend_mix, depth_draw_never, cull_back, fog_disabled, shadows_disabled;

uniform vec4 rim_color : source_color = vec4(0.78, 0.93, 1.0, 1.0);
uniform float strength = 0.5;
// Higher keeps the rim to a thinner edge.
uniform float power = 2.2;

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), power);
	ALBEDO = rim_color.rgb;
	ALPHA = clamp(edge * strength * 1.5, 0.0, 1.0);
}
