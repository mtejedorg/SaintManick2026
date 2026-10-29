// shader: neon_rim
// type: spatial
// perf: low
// used_by: neon_rim_material.tres, neon_rim_material_magenta.tres
//
// Fresnel-based neon rim glow applied as material_overlay on CharacterVisual meshes.
// Does not replace the base material — it is ADDED on top (blend_add) via EMISSION.
// NOTE: in Godot 4 `unshaded` outputs ALBEDO only and drops EMISSION, so the old unshaded
// blend_mix overlay painted black over every silhouette edge. This version is lit-but-black
// (ALBEDO = 0, no specular) and emits the rim, which blend_add then sums onto the mesh.
//
// === Driven from GDScript ===
// CharacterVisual.update_rim_color(color)  — live rim color swap (telegraph flash)
// material.set_shader_parameter("rim_color", Color(...))  — direct override
// material.set_shader_parameter("rim_strength", 0.0)  — disable rim (e.g. dead state)

shader_type spatial;
// blend_add + depth_draw_never: the overlay only ever ADDS light (flat areas add 0) and never
// writes depth, so it can't z-fight with the base mesh beneath it.
render_mode blend_add, depth_draw_never, cull_back, specular_disabled;

// Legacy slot (kept so existing .tres parameter sets still load); ALBEDO is forced to black.
uniform vec4 albedo : source_color = vec4(0.0, 0.0, 0.0, 0.0);

// --- Rim ---
uniform vec4 rim_color : source_color = vec4(0.0, 0.96, 1.0, 1.0); // cyan default
uniform float rim_power : hint_range(0.5, 8.0) = 3.5;
uniform float rim_strength : hint_range(0.0, 4.0) = 2.5; // >1 drives HDR bloom

// --- Optional constant emission (e.g. always-on glow for boss meshes) ---
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_strength : hint_range(0.0, 8.0) = 0.0;

// --- D38 (a) death dissolve: same world-space value noise as death_dissolve.gdshader (keep the
// two identical). Fragments below the threshold are discarded so the rim vanishes with the
// body; the band just above it glows hot cyan. 0 = off (a branch skipped for every enemy).
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform vec4 dissolve_edge_color : source_color = vec4(0.0, 0.96, 1.0, 1.0);
uniform float dissolve_edge_width = 0.06;
uniform float dissolve_edge_energy = 8.0;
uniform float dissolve_noise_scale = 5.0;

varying vec3 world_pos;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float value_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i);
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	return mix(mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
			mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y), f.z);
}

float dissolve_noise(vec3 p) {
	float n = 0.65 * value_noise(p * dissolve_noise_scale) + 0.35 * value_noise(p * dissolve_noise_scale * 2.6 + 17.0);
	return smoothstep(0.15, 0.85, n);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float dissolve_edge = 0.0;
	if (dissolve > 0.0) {
		float n = dissolve_noise(world_pos);
		float threshold = mix(-dissolve_edge_width, 1.001, dissolve);
		if (n < threshold) {
			discard;
		}
		dissolve_edge = 1.0 - smoothstep(threshold, threshold + dissolve_edge_width, n);
	}

	// Fresnel: strongest at silhouette edges where surface normal is ~perpendicular to view
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);

	vec3 rim = rim_color.rgb * fresnel * rim_strength;

	// Black albedo + no specular: the only light this overlay contributes is EMISSION.
	ALBEDO = vec3(0.0);
	EMISSION = rim + emission_color.rgb * emission_strength + dissolve_edge_color.rgb * dissolve_edge_energy * dissolve_edge;
	// Fully opaque in blend_add terms: ALPHA scales the added color, and fresnel already
	// fades the rim to zero in flat areas.
	ALPHA = 1.0;
}
