shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float focal_distortion : hint_range(0.0, 1.0) = 0.0;
uniform float pulse : hint_range(0.0, 1.0) = 0.0;
uniform float tunnel_strength : hint_range(0.0, 1.0) = 0.0;
uniform float sweat_amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 centered = uv - vec2(0.5);
	float dist = length(centered);
	float dist_sq = dot(centered, centered);

	// 1. Distorsion focale radiale (Palier 1+)
	float warp_amount = (focal_distortion * 0.16) + (pulse * focal_distortion * 0.05);
	vec2 warped_uv = clamp(
		vec2(0.5) + centered * (1.0 + warp_amount * dist_sq * 2.4),
		vec2(0.001),
		vec2(0.999)
	);

	// 2. Légère aberration chromatique sur les bords proportionnelle au stress
	float chroma = focal_distortion * (0.005 + pulse * 0.004) * dist;
	vec2 dir = dist > 0.0001 ? centered / dist : vec2(0.0);

	float r = texture(screen_texture, clamp(warped_uv + dir * chroma, vec2(0.001), vec2(0.999))).r;
	float g = texture(screen_texture, warped_uv).g;
	float b = texture(screen_texture, clamp(warped_uv - dir * chroma, vec2(0.001), vec2(0.999))).b;
	vec3 col = vec3(r, g, b);

	// 3. Flou humide / buée de sueur (Palier 2+)
	if (sweat_amount > 0.005) {
		float blur_r = sweat_amount * 0.0095;
		vec3 blurred = col * 0.28;
		blurred += texture(screen_texture, clamp(warped_uv + vec2(blur_r, blur_r * 0.7), vec2(0.001), vec2(0.999))).rgb * 0.18;
		blurred += texture(screen_texture, clamp(warped_uv + vec2(-blur_r, blur_r * 0.7), vec2(0.001), vec2(0.999))).rgb * 0.18;
		blurred += texture(screen_texture, clamp(warped_uv + vec2(blur_r, -blur_r * 0.7), vec2(0.001), vec2(0.999))).rgb * 0.18;
		blurred += texture(screen_texture, clamp(warped_uv + vec2(-blur_r, -blur_r * 0.7), vec2(0.001), vec2(0.999))).rgb * 0.18;
		// Légère teinte humide / froide sur la vue floutée
		col = mix(col, blurred * vec3(0.95, 0.98, 1.03), clamp(sweat_amount * 0.9, 0.0, 0.92));
	}

	// 4. Vision tunnel (Palier 2+) : vignette sombre qui pulse au rythme du stress
	if (tunnel_strength > 0.005) {
		// Ratio légèrement elliptique adapté au 16:9
		vec2 ellipse_uv = centered * vec2(1.0, 1.25);
		float edist = length(ellipse_uv);
		float inner_radius = mix(0.62, 0.24, tunnel_strength) - (pulse * tunnel_strength * 0.045);
		float outer_radius = mix(0.95, 0.56, tunnel_strength);
		float vignette = smoothstep(inner_radius, outer_radius, edist);
		vec3 tunnel_tint = vec3(0.08, 0.015, 0.025);
		col = mix(col, tunnel_tint, clamp(vignette * (0.55 + tunnel_strength * 0.42), 0.0, 0.95));
	}

	COLOR = vec4(col, 1.0);
}
