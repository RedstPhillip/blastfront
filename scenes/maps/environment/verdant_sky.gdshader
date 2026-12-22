shader_type canvas_item;
render_mode unshaded;

// Verdant's evening: deep green-blue overhead running down to a warm horizon, a low sun, and two decks of
// cloud lit from the sun's side (each cloud is compared with the field a step towards the sun, so the
// near edge burns and the far side falls into shade). Stars come through where the sky is dark.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 zenith_color : source_color = vec4(0.035, 0.09, 0.115, 1.0);
uniform vec4 upper_color : source_color = vec4(0.1, 0.24, 0.24, 1.0);
uniform vec4 lower_color : source_color = vec4(0.4, 0.46, 0.38, 1.0);
uniform vec4 horizon_color : source_color = vec4(0.9, 0.6, 0.36, 1.0);
uniform vec4 sun_color : source_color = vec4(1.0, 0.72, 0.42, 1.0);
uniform vec4 cloud_shade : source_color = vec4(0.13, 0.22, 0.23, 1.0);
uniform vec4 cloud_lit : source_color = vec4(1.0, 0.76, 0.5, 1.0);
// In px of this rect.
uniform vec2 sun_px = vec2(3000.0, 1300.0);
uniform float sun_radius = 58.0;
uniform float cloud_amount = 0.85;

varying vec2 local_px;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	local_px = VERTEX;
}

void fragment() {
	float up = clamp((sun_px.y + 70.0 - local_px.y) / 900.0, 0.0, 1.0);
	vec3 col = mix(horizon_color.rgb, lower_color.rgb, smoothstep(0.0, 0.2, up));
	col = mix(col, upper_color.rgb, smoothstep(0.1, 0.52, up));
	col = mix(col, zenith_color.rgb, smoothstep(0.42, 1.0, up));

	vec2 d = local_px - sun_px;
	float dist = length(d);
	float wide = exp(-length(d * vec2(0.55, 1.0)) / 300.0);
	// Away from the sun the horizon cools down again.
	col = mix(col, mix(lower_color.rgb, upper_color.rgb, 0.45), (1.0 - exp(-abs(d.x) / 1500.0)) * (1.0 - smoothstep(0.0, 0.5, up)) * 0.8);
	col += sun_color.rgb * wide * 0.26;

	vec2 cell = floor(local_px / 3.0);
	float h = hash(cell);
	if (h < 0.0028 && up > 0.4) {
		float twinkle = 0.6 + 0.4 * sin(TIME * (1.2 + h * 900.0) + h * 6000.0);
		col += vec3(0.86, 0.95, 0.92) * twinkle * smoothstep(0.4, 0.8, up) * (0.3 + fract(h * 7919.0) * 0.7);
	}

	float disc = 1.0 - smoothstep(sun_radius - 1.6, sun_radius + 1.0, dist);
	vec3 disc_color = mix(vec3(1.0, 0.97, 0.88), sun_color.rgb * 1.05, smoothstep(0.3, 1.0, dist / sun_radius) * 0.55);
	col = mix(col, disc_color, disc);
	col += sun_color.rgb * exp(-max(dist - sun_radius, 0.0) / 60.0) * 0.4 * (1.0 - disc);

	vec2 sun_dir = -d / max(dist, 1.0);
	// High deck: long torn streaks.
	if (up > 0.16) {
		vec2 p = local_px * vec2(0.00016, 0.00062) + vec2(TIME * 0.0006, 0.0);
		float n = texture(noise_tex, p).r * 0.62 + texture(noise_tex, p * 3.1 + 0.37).g * 0.38;
		float toward = texture(noise_tex, p + sun_dir * vec2(0.012, 0.03)).r * 0.62 + texture(noise_tex, (p + sun_dir * vec2(0.012, 0.03)) * 3.1 + 0.37).g * 0.38;
		float cover = smoothstep(0.5, 0.72, n) * smoothstep(0.16, 0.34, up) * (1.0 - smoothstep(0.7, 1.0, up));
		float light = clamp(0.35 + (n - toward) * 4.5, 0.0, 1.0);
		vec3 cloud = mix(cloud_shade.rgb, cloud_lit.rgb, light * (0.3 + 0.7 * exp(-dist / 900.0)));
		col = mix(col, cloud, cover * cloud_amount * 0.72);
	}
	// Low deck: a bank along the horizon, burning where it passes the sun.
	if (up < 0.42) {
		vec2 p = local_px * vec2(0.00034, 0.0017) - vec2(TIME * 0.0011, 0.0);
		float n = texture(noise_tex, p + 0.21).g * 0.6 + texture(noise_tex, p * 2.7).r * 0.4;
		float toward = texture(noise_tex, p + 0.21 + sun_dir * vec2(0.01, 0.028)).g * 0.6 + texture(noise_tex, (p + sun_dir * vec2(0.01, 0.028)) * 2.7).r * 0.4;
		float cover = smoothstep(0.52, 0.68, n) * smoothstep(0.03, 0.12, up) * (1.0 - smoothstep(0.24, 0.42, up));
		float light = clamp(0.4 + (n - toward) * 5.0, 0.0, 1.0);
		vec3 cloud = mix(mix(cloud_shade.rgb, lower_color.rgb, 0.45), cloud_lit.rgb, light * (0.25 + 0.75 * exp(-dist / 620.0)));
		cloud += sun_color.rgb * (1.0 - cover) * exp(-dist / 260.0) * 0.5;
		col = mix(col, cloud, cover * cloud_amount * 0.85);
	}
	COLOR = vec4(col, 1.0);
}
