shader_type canvas_item;
render_mode blend_add;

uniform float intensity : hint_range(0.0, 2.0) = 0.0;
uniform float width_scale : hint_range(0.05, 1.5) = 1.0;
uniform float flow_direction : hint_range(-1.0, 1.0) = 1.0;
uniform vec4 core_color : source_color = vec4(0.88, 0.99, 1.0, 1.0);
uniform vec4 outer_color : source_color = vec4(0.22, 0.85, 1.0, 1.0);

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	float dist_x = abs(UV.x - 0.5) * 2.0 / max(width_scale, 0.02);
	if (dist_x > 1.0) {
		discard;
	}

	float outer_beam = pow(1.0 - dist_x, 2.2);
	float inner_core = pow(max(0.0, 1.0 - dist_x * 2.4), 2.0);

	// Crisp vertical digital scan streaks flowing up (depart) or down (arrive).
	float col_id = floor(UV.x * 22.0);
	float scroll_y = UV.y * 14.0 + TIME * 12.0 * flow_direction + hash12(vec2(col_id, 3.7)) * 10.0;
	float streak = step(0.62, hash12(vec2(col_id, floor(scroll_y)))) * (1.0 - dist_x);

	// Soft top fade and sharp landing base glow near UV.y = 1.0.
	float top_fade = smoothstep(0.0, 0.22, UV.y);
	float bottom_fade = smoothstep(1.0, 0.94, UV.y);
	float vertical_mask = top_fade * bottom_fade;

	float energy = (outer_beam * 0.65 + inner_core * 1.35 + streak * 0.55) * vertical_mask * intensity;
	vec3 col = mix(outer_color.rgb, core_color.rgb, clamp(inner_core + streak * 0.4, 0.0, 1.0));
	COLOR = vec4(col * 1.9, clamp(energy, 0.0, 1.0));
}
