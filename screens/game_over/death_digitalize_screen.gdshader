shader_type canvas_item;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec2 player_uv = vec2(0.5, 0.5);
uniform vec2 viewport_size = vec2(448.0, 238.0);
uniform float pixel_size : hint_range(1.0, 16.0) = 4.0;
uniform float edge_width : hint_range(0.02, 0.35) = 0.14;
uniform float noise_weight : hint_range(0.0, 0.4) = 0.16;
uniform float sweep_time = 0.0;
uniform vec4 edge_color : source_color = vec4(0.32, 0.94, 1.0, 1.0);
uniform vec4 edge_secondary_color : source_color = vec4(0.95, 0.25, 0.42, 1.0);
uniform vec4 fill_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	if (progress <= 0.0001) {
		COLOR = vec4(0.0, 0.0, 0.0, 0.0);
	} else {
		vec2 safe_vp = max(viewport_size, vec2(1.0));
		vec2 px = UV * safe_vp;
		vec2 cell = floor(px / pixel_size);
		vec2 cell_center_px = (cell + vec2(0.5)) * pixel_size;
		vec2 player_px = player_uv * safe_vp;

		float d0 = distance(player_px, vec2(0.0, 0.0));
		float d1 = distance(player_px, vec2(safe_vp.x, 0.0));
		float d2 = distance(player_px, vec2(0.0, safe_vp.y));
		float d3 = distance(player_px, safe_vp);
		float max_dist = max(max(d0, d1), max(d2, d3));
		max_dist = max(max_dist, 1.0);

		float norm_dist = clamp(distance(cell_center_px, player_px) / max_dist, 0.0, 1.0);
		float edge_to_player = 1.0 - norm_dist;
		float cell_noise = hash12(cell);
		float threshold = edge_to_player * (1.0 - noise_weight) + cell_noise * noise_weight;

		float sweep = progress * (1.0 + edge_width);
		if (threshold >= sweep) {
			COLOR = vec4(0.0, 0.0, 0.0, 0.0);
		} else if (threshold <= sweep - edge_width) {
			COLOR = fill_color;
		} else {
			float band_t = clamp((sweep - threshold) / max(edge_width, 0.001), 0.0, 1.0);
			float flicker = 0.72 + 0.28 * hash12(cell + vec2(floor(sweep_time * 24.0), 0.0));
			float tint_mix = step(0.68, hash12(cell + vec2(17.3, 9.1)));
			vec3 glow_rgb = mix(edge_color.rgb, edge_secondary_color.rgb, tint_mix * 0.45);
			glow_rgb = mix(glow_rgb, vec3(1.0), smoothstep(0.0, 0.35, band_t) * 0.35) * flicker;
			vec3 rgb = mix(glow_rgb, fill_color.rgb, smoothstep(0.55, 1.0, band_t));
			float alpha = smoothstep(0.0, 0.28, band_t);
			COLOR = vec4(rgb, alpha);
		}
	}
}
