// shader: neon_rim_xray
// type: spatial
// perf: low
// used_by: CharacterVisual (next_pass of the rim overlay, player only)
//
// X1: the player x-ray silhouette. A low-alpha cyan pass drawn with the depth test DISABLED, so
// wherever a wall, pillar or prop stands between the camera and Nick, a faint outline of him
// still shows through. The ordinary opaque pass and the rim overlay draw on top of it where he
// is not occluded, so the pass only reads where he is hidden.
// blend_mix (not additive) on purpose: a 0.25-alpha mix can never exceed the colour it mixes
// toward, so it cannot blow out the bloom the way the additive rim can.

shader_type spatial;
render_mode blend_mix, depth_draw_never, depth_test_disabled, cull_back, unshaded;

uniform vec4 xray_color : source_color = vec4(0.0, 0.96, 1.0, 1.0); // cyan
uniform float xray_alpha : hint_range(0.0, 1.0) = 0.25;
uniform float rim_power : hint_range(0.5, 8.0) = 2.0;

void fragment() {
	// A flat fill plus a stronger edge so the silhouette keeps its outline.
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	ALBEDO = xray_color.rgb;
	ALPHA = clamp(xray_alpha * (0.6 + 0.8 * fresnel), 0.0, 0.5);
}
