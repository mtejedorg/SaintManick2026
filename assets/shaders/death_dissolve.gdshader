// shader: death_dissolve
// type: spatial
// perf: low
// used_by: CharacterVisual.play_dissolve (replaces the player's base materials for the death beat)
//
// D38 (a): Nick's death dissolve. A lit stand-in for the model's own StandardMaterial3D (albedo
// colour + texture, roughness, metallic, optional emission are copied over by CharacterVisual)
// that discards every fragment whose procedural world-space value noise sits below `dissolve`
// (0..1), with a hot cyan band just above the threshold. No texture: the noise is a hash of the
// world position. assets/shaders/neon_rim.gdshader carries the same noise so the additive rim
// overlay vanishes with the body it sits on (keep the two functions identical).
//
// Cull is disabled so the cut-away shows the inside of the body; at dissolve = 0 the look is
// the original material.

shader_type spatial;
render_mode cull_disabled;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float roughness : hint_range(0.0, 1.0) = 0.6;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy : hint_range(0.0, 16.0) = 0.0;

uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform vec4 edge_color : source_color = vec4(0.0, 0.96, 1.0, 1.0);
uniform float edge_width = 0.06;
uniform float edge_energy = 8.0;
uniform float noise_scale = 5.0;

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

// Two octaves, stretched so the whole 0..1 threshold range sweeps the body evenly.
float dissolve_noise(vec3 p) {
	float n = 0.65 * value_noise(p * noise_scale) + 0.35 * value_noise(p * noise_scale * 2.6 + 17.0);
	return smoothstep(0.15, 0.85, n);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n = dissolve_noise(world_pos);
	// -edge_width at 0 (nothing cut, no band), 1.001 at 1 (everything cut).
	float threshold = mix(-edge_width, 1.001, dissolve);
	if (n < threshold) {
		discard;
	}
	vec4 tex = texture(albedo_tex, UV);
	vec3 base = albedo_color.rgb * tex.rgb;
	float edge = 1.0 - smoothstep(threshold, threshold + edge_width, n);
	ALBEDO = mix(base, vec3(0.0), edge);
	ROUGHNESS = roughness;
	METALLIC = metallic;
	EMISSION = emission_color.rgb * emission_energy + edge_color.rgb * edge_energy * edge;
}
