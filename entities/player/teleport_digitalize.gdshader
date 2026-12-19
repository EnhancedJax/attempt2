shader_type canvas_item;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float pixel_size : hint_range(1.0, 6.0) = 2.0;
uniform float direction : hint_range(-1.0, 1.0) = 1.0;
uniform float edge_width : hint_range(0.05, 0.45) = 0.22;
uniform float glow_intensity : hint_range(1.0, 4.0) = 2.4;
uniform vec4 beam_color : source_color = vec4(0.32, 0.94, 1.0, 1.0);

varying vec2 local_pos;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec4 tex_color = texture(TEXTURE, UV);
	if (tex_color.a <= 0.01) {
		discard;
	}

	vec2 cell = floor(local_pos / pixel_size);
	float cell_noise = hash12(cell);

	// Normalize vertical body span (~-14..+14 px around player origin).
	float norm_y = clamp((local_pos.y + 14.0) / 28.0, 0.0, 1.0);
	// direction > 0 sweeps bottom-to-top (depart); direction < 0 sweeps top-to-bottom (arrive).
	float sweep_axis = direction >= 0.0 ? (1.0 - norm_y) : norm_y;
	float threshold = sweep_axis * 0.65 + cell_noise * 0.35;

	float scaled_progress = progress * (1.0 + edge_width);
	if (threshold < scaled_progress - edge_width) {
		discard;
	}

	float band = 1.0 - smoothstep(scaled_progress - edge_width, scaled_progress, threshold);
	float digital_flicker = 0.75 + 0.25 * hash12(cell + vec2(floor(TIME * 24.0), 0.0));
	vec3 hdr_cyan = mix(beam_color.rgb, vec3(1.0), band * 0.55) * glow_intensity * digital_flicker;

	vec3 final_rgb = mix(tex_color.rgb, hdr_cyan, band);
	COLOR = vec4(final_rgb, tex_color.a) * COLOR;
}
