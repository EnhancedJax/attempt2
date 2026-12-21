shader_type canvas_item;

uniform float shimmer_progress : hint_range(-0.5, 1.5) = -0.5;
uniform float shimmer_width : hint_range(0.05, 0.6) = 0.24;
uniform float aura_strength : hint_range(0.0, 1.0) = 0.0;
uniform float flash_white : hint_range(0.0, 1.0) = 0.0;
uniform float anim_time = 0.0;
uniform vec4 gold_color : source_color = vec4(1.0, 0.86, 0.34, 1.0);
uniform vec4 cyan_color : source_color = vec4(0.36, 0.94, 1.0, 1.0);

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
	vec4 tex = texture(TEXTURE, UV);
	if (tex.a <= 0.01) {
		discard;
	}

	// Normalize local sprite coordinates around the character body (~-16..+16 px)
	vec2 body_uv = clamp((local_pos + vec2(16.0, 18.0)) / vec2(32.0, 36.0), 0.0, 1.0);
	float diag = body_uv.x * 0.45 + (1.0 - body_uv.y) * 0.55;
	float dist = abs(diag - shimmer_progress);
	float band = 1.0 - smoothstep(0.0, shimmer_width, dist);
	float core = 1.0 - smoothstep(0.0, shimmer_width * 0.38, dist);

	float pulse = 0.5 + 0.5 * sin(anim_time * 9.0 + body_uv.y * 6.0);
	vec3 shimmer_tint = mix(cyan_color.rgb, gold_color.rgb, clamp(0.35 + pulse * 0.65, 0.0, 1.0));
	vec2 spark_cell = floor(local_pos * 0.5);
	float spark = step(0.92, hash12(spark_cell + vec2(floor(anim_time * 16.0), 3.7))) * (band + aura_strength * 0.5);

	vec3 rgb = tex.rgb;
	rgb = mix(rgb, shimmer_tint * 1.45, clamp(aura_strength * (0.28 + 0.18 * pulse), 0.0, 0.65));
	rgb += shimmer_tint * band * 1.35;
	rgb += vec3(1.0, 0.98, 0.9) * (core * 0.9 + spark * 0.85);
	rgb = mix(rgb, vec3(1.0, 0.98, 0.88) * 1.5, flash_white);

	COLOR = vec4(rgb, tex.a) * COLOR;
}
