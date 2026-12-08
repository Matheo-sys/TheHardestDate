shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float focal_distortion : hint_range(0.0, 1.0) = 0.0;
uniform float pulse : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 centered = uv - vec2(0.5);
	float dist = length(centered);
	float dist_sq = dot(centered, centered);

	// Distorsion focale radiale (effet Vertigo / tension sur la vue 3D)
	float warp_amount = (focal_distortion * 0.16) + (pulse * focal_distortion * 0.05);
	vec2 warped_uv = clamp(
		vec2(0.5) + centered * (1.0 + warp_amount * dist_sq * 2.4),
		vec2(0.001),
		vec2(0.999)
	);

	// Légère aberration chromatique sur les bords proportionnelle au stress
	float chroma = focal_distortion * (0.005 + pulse * 0.004) * dist;
	vec2 dir = dist > 0.0001 ? centered / dist : vec2(0.0);

	float r = texture(screen_texture, clamp(warped_uv + dir * chroma, vec2(0.001), vec2(0.999))).r;
	float g = texture(screen_texture, warped_uv).g;
	float b = texture(screen_texture, clamp(warped_uv - dir * chroma, vec2(0.001), vec2(0.999))).b;

	COLOR = vec4(r, g, b, 1.0);
}
