shader_type canvas_item;

uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear;
uniform vec4 tint_color : source_color = vec4(0.122, 0.110, 0.141, 0.76);
uniform float blur_radius : hint_range(0.0, 12.0) = 5.5;
uniform float corner_radius : hint_range(0.0, 64.0) = 26.0;
uniform vec2 panel_size = vec2(320.0, 60.0);
uniform float specular_alpha : hint_range(0.0, 0.4) = 0.11;

float sd_rounded_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + vec2(r);
	return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

void fragment() {
	vec2 size = max(panel_size, vec2(1.0));
	float r = min(corner_radius, min(size.x, size.y) * 0.5);
	vec2 local_pos = (UV - vec2(0.5)) * size;
	float dist = sd_rounded_box(local_pos, size * 0.5, r);
	float alpha_mask = 1.0 - smoothstep(-1.0, 0.75, dist);

	if (alpha_mask <= 0.001) {
		discard;
	}

	vec2 px = SCREEN_PIXEL_SIZE * blur_radius;
	vec3 blur_col = texture(SCREEN_TEXTURE, SCREEN_UV).rgb * 0.20;

	// Inner ring (4 taps)
	blur_col += texture(SCREEN_TEXTURE, SCREEN_UV + vec2(px.x * 0.5, px.y * 0.5)).rgb * 0.10;
	blur_col += texture(SCREEN_TEXTURE, SCREEN_UV + vec2(-px.x * 0.5, px.y * 0.5)).rgb * 0.10;
	blur_col += texture(SCREEN_TEXTURE, SCREEN_UV + vec2(px.x * 0.5, -px.y * 0.5)).rgb * 0.10;
	blur_col += texture(SCREEN_TEXTURE, SCREEN_UV + vec2(-px.x * 0.5, -px.y * 0.5)).rgb * 0.10;

	// Outer ring (8 taps)
	blur_col += texture(SCREEN_TEXTURE, SCREEN_UV + vec2(px.x, 0.0)).rgb * 0.05;
	blur_col += texture(SCREEN_TEXTURE, SCREEN_UV + vec2(-px.x, 0.0)).rgb * 0.05;
	blur_col += texture(SCREEN_TEXTURE, SCREEN_UV + vec2(0.0, px.y)).rgb * 0.05;
	blur_col += texture(SCREEN_TEXTURE, SCREEN_UV + vec2(0.0, -px.y)).rgb * 0.05;
	blur_col += texture(SCREEN_TEXTURE, SCREEN_UV + vec2(px.x * 0.71, px.y * 0.71)).rgb * 0.05;
	blur_col += texture(SCREEN_TEXTURE, SCREEN_UV + vec2(-px.x * 0.71, px.y * 0.71)).rgb * 0.05;
	blur_col += texture(SCREEN_TEXTURE, SCREEN_UV + vec2(px.x * 0.71, -px.y * 0.71)).rgb * 0.05;
	blur_col += texture(SCREEN_TEXTURE, SCREEN_UV + vec2(-px.x * 0.71, -px.y * 0.71)).rgb * 0.05;

	vec3 frosted = mix(blur_col, tint_color.rgb, tint_color.a);

	// Delicate top-edge specular glass highlight (Apple Liquid Glass feel)
	float top_rim = smoothstep(-2.0, 0.0, dist) * (1.0 - smoothstep(0.0, 0.55, UV.y));
	frosted += vec3(1.0) * top_rim * specular_alpha;

	COLOR = vec4(frosted, alpha_mask);
}
