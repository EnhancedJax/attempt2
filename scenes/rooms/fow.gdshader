shader_type canvas_item;
render_mode unshaded;

uniform vec4 fog_color : source_color = vec4(0.0635131, 0.0635131, 0.063513, 1.0);
uniform vec2 mask_size_px = vec2(256.0, 256.0);
uniform vec2 origin_px = vec2(0.0, 0.0);
uniform float max_reveal_radius_px = 256.0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float reveal_softness : hint_range(0.01, 0.5) = 0.22;
uniform float edge_feather : hint_range(0.01, 1.0) = 1.0;

void fragment() {
	float norm_dist = texture(TEXTURE, UV).r;
	float base_alpha = 1.0 - smoothstep(0.0, edge_feather, norm_dist);

	vec2 pixel_pos = UV * mask_size_px;
	float dist_norm = distance(pixel_pos, origin_px) / max(max_reveal_radius_px, 1.0);

	float sweep = progress * (1.0 + reveal_softness);
	float reveal_factor = smoothstep(sweep - reveal_softness, sweep, dist_norm);

	COLOR = vec4(fog_color.rgb, fog_color.a * base_alpha * reveal_factor);
}
