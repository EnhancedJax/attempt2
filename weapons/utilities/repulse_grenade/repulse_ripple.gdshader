shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 primary_color : source_color = vec4(0.95, 0.12, 0.28, 1.0);
uniform vec4 accent_color : source_color = vec4(1.0, 0.48, 0.58, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.92, 0.95, 1.0);
uniform float distortion_strength : hint_range(0.0, 0.05) = 0.014;

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered) * 2.0;

	if (dist > 1.0) {
		COLOR = vec4(0.0);
	} else {
		float p = clamp(progress, 0.0, 1.0);
		float eased_p = 1.0 - pow(1.0 - p, 1.65);

		// Three staggered concentric rings contracting inward toward the center
		float r1 = mix(0.96, 0.02, eased_p);
		float r2 = mix(1.16, 0.05, clamp((p - 0.08) / 0.92, 0.0, 1.0));
		float r3 = mix(0.74, 0.0, clamp(p / 0.78, 0.0, 1.0));

		float w1 = mix(0.085, 0.032, p);
		float w2 = mix(0.065, 0.024, p);
		float w3 = mix(0.055, 0.020, p);

		float ring1 = exp(-pow((dist - r1) / max(w1, 0.001), 2.0));
		float ring2 = exp(-pow((dist - r2) / max(w2, 0.001), 2.0)) * 0.78;
		float ring3 = exp(-pow((dist - r3) / max(w3, 0.001), 2.0)) * 0.62 * (1.0 - smoothstep(0.68, 0.88, p));

		// Subtle inward radial suction streaks
		float angle = atan(centered.y, centered.x);
		float streaks = pow(0.5 + 0.5 * sin(angle * 12.0 + dist * 10.0 + p * 9.0), 4.0);
		float streak_band = smoothstep(0.04, 0.25, dist) * (1.0 - smoothstep(0.65, 0.98, dist));
		float suction_lines = streaks * streak_band * (1.0 - p) * 0.45;

		// Soft inward crimson vacuum tint inside the outer contracting ring
		float inside_wave = (1.0 - smoothstep(r1 - 0.04, r1 + 0.06, dist)) * smoothstep(0.0, 0.14, dist);
		float vacuum_tint = inside_wave * (1.0 - p) * 0.22;

		// Collapsing core flash peaking as the main ring reaches center
		float core_peak = sin(clamp((p - 0.22) / 0.62, 0.0, 1.0) * 3.14159265);
		float core_radius = mix(0.24, 0.05, smoothstep(0.25, 0.92, p));
		float core_glow = exp(-pow(dist / max(core_radius, 0.01), 2.0)) * core_peak * 1.15;

		// Subtle radial screen-space distortion along the contracting rings
		vec2 dir = dist > 0.0001 ? centered / (dist * 0.5) : vec2(0.0);
		float warp_wave = (ring1 + ring2 * 0.6) * (1.0 - p) * smoothstep(0.02, 0.12, dist);
		vec2 warped_uv = SCREEN_UV - dir * warp_wave * distortion_strength;
		vec4 bg = texture(screen_texture, warped_uv);

		float fade_out = 1.0 - smoothstep(0.76, 1.0, p);
		float edge_fade = 1.0 - smoothstep(0.88, 1.0, dist);

		float total_energy = (ring1 + ring2 + ring3 + suction_lines + vacuum_tint + core_glow) * fade_out * edge_fade;
		vec3 energy_rgb = primary_color.rgb * (ring1 * 0.95 + ring2 * 0.85 + vacuum_tint * 1.1 + suction_lines)
			+ accent_color.rgb * (ring1 * 0.45 + ring3 * 0.85 + suction_lines * 0.6)
			+ core_color.rgb * (core_glow * 1.25 + pow(ring1, 3.0) * 0.4);

		float warp_alpha = clamp(warp_wave * 0.9 * fade_out * edge_fade, 0.0, 1.0);
		float out_alpha = clamp(max(total_energy, warp_alpha), 0.0, 1.0);
		vec3 final_rgb = mix(energy_rgb, bg.rgb + energy_rgb, warp_alpha * 0.65);

		COLOR = vec4(final_rgb, out_alpha);
	}
}
