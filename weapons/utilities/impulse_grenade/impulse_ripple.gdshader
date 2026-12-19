shader_type canvas_item;
render_mode blend_add, unshaded;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 primary_color : source_color = vec4(0.18, 0.78, 1.0, 1.0);
uniform vec4 secondary_color : source_color = vec4(0.06, 0.42, 1.0, 1.0);
uniform vec4 core_color : source_color = vec4(0.88, 0.98, 1.0, 1.0);
uniform float ring_thickness : hint_range(0.01, 0.25) = 0.065;
uniform float secondary_offset : hint_range(0.02, 0.35) = 0.14;

void fragment() {
	vec2 centered = (UV - vec2(0.5)) * 2.0;
	float dist = length(centered);
	float angle = atan(centered.y, centered.x);

	// Ease-out expansion so the shockwave snaps outward then decelerates smoothly.
	float eased = 1.0 - pow(1.0 - clamp(progress, 0.0, 1.0), 2.6);
	float outer_radius = mix(0.08, 0.96, eased);

	// Subtle crisp electric shimmer around the circumference.
	float shimmer = 0.012 * sin(angle * 12.0 + progress * 14.0) * (1.0 - progress);
	float d_outer = abs(dist - (outer_radius + shimmer));

	// Leading shockwave ring with crisp bright core.
	float width_outer = ring_thickness * mix(1.25, 0.45, progress);
	float ring1 = exp(-pow(d_outer / max(width_outer, 0.005), 2.0) * 3.8);
	float ring1_hot = exp(-pow(d_outer / max(width_outer * 0.38, 0.003), 2.0) * 5.0);

	// Secondary concentric trailing ripple.
	float inner_radius = max(0.0, outer_radius - secondary_offset * mix(0.55, 1.15, eased));
	float d_inner = abs(dist - inner_radius);
	float width_inner = ring_thickness * 0.75 * mix(1.0, 0.4, progress);
	float ring2 = exp(-pow(d_inner / max(width_inner, 0.005), 2.0) * 3.2) * smoothstep(0.06, 0.22, eased);

	// Third faint inner kinetic echo ring.
	float echo_radius = max(0.0, outer_radius - secondary_offset * 2.05 * eased);
	float d_echo = abs(dist - echo_radius);
	float ring3 = exp(-pow(d_echo / max(width_inner * 0.65, 0.004), 2.0) * 3.0) * smoothstep(0.18, 0.45, eased) * 0.5;

	// Soft luminous kinetic wash inside the expanding front.
	float interior_wash = smoothstep(outer_radius + 0.02, outer_radius - 0.16, dist)
		* smoothstep(0.0, outer_radius, dist)
		* (1.0 - eased) * 0.26;

	// Brief radial energy flash at center on detonation.
	float core_flash = exp(-dist * dist * 16.0) * pow(max(0.0, 1.0 - progress * 2.8), 2.0) * 1.15;

	// Clip cleanly inside the quad circle.
	float edge_mask = smoothstep(1.0, 0.94, dist);
	float fade_out = 1.0 - smoothstep(0.45, 1.0, progress);

	vec3 col = primary_color.rgb * ring1 * 1.15
		+ core_color.rgb * (ring1_hot * 0.95 + core_flash)
		+ secondary_color.rgb * (ring2 * 0.85 + ring3 * 0.6 + interior_wash);

	float alpha = clamp((ring1 * 0.95 + ring2 * 0.65 + ring3 * 0.4 + interior_wash + core_flash) * fade_out * edge_mask, 0.0, 1.0);
	COLOR = vec4(col, alpha);
}
