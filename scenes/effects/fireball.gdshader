shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

// The body of an explosion: a turbulent ball that bursts out, burns from white through orange and red, then
// tears open into smoke. COLOR.a is its age (0..1) and COLOR.r a seed, so every blast shares one material.
// Hot gas adds light to the picture, smoke covers it.

uniform sampler2D noise_tex : repeat_enable, filter_linear;

varying vec2 state;

void vertex() {
	state = COLOR.ra;
}

float turbulence(vec2 at) {
	return clamp((texture(noise_tex, at).r - 0.5) * 2.1 + 0.5, 0.0, 1.0);
}

void fragment() {
	float seed = state.x;
	float age = state.y;
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float grow = 1.0 - pow(1.0 - age, 4.0);
	float reach = mix(0.22, 0.72, grow);

	vec2 at = p * (0.5 - grow * 0.12) + seed * vec2(3.17, 7.71);
	float coarse = turbulence(at);
	float fine = turbulence(at * 2.3 + (coarse - 0.5) * 0.16 + vec2(0.0, age * 0.12));
	float n = coarse * 0.62 + fine * 0.38;

	float inside = reach + (n - 0.5) * 0.44 - r;
	float body = smoothstep(0.0, 0.16, inside);
	// Holes open from the rim inwards as it dies.
	float hold = n * 0.75 + (1.0 - r) * 0.6;
	body *= smoothstep(age * 1.25 - 0.22, age * 1.25 + 0.1, hold);
	body *= 1.0 - smoothstep(0.75, 1.0, age);

	float heat = clamp(0.95 - age * 1.9 + (fine - 0.5) * 0.75 + inside * 0.4 + (1.0 - r) * 0.3, 0.0, 1.0);
	vec3 smoke = mix(vec3(0.05, 0.043, 0.042), vec3(0.2, 0.165, 0.15), fine);
	vec3 color = mix(smoke, vec3(0.55, 0.09, 0.02), smoothstep(0.05, 0.28, heat));
	color = mix(color, vec3(1.0, 0.4, 0.06), smoothstep(0.26, 0.52, heat));
	color = mix(color, vec3(1.0, 0.76, 0.28), smoothstep(0.5, 0.78, heat));
	color = mix(color, vec3(1.0, 0.95, 0.8), smoothstep(0.8, 1.0, heat));

	float cover = body * mix(0.82, 0.94, heat);
	COLOR = vec4(color * cover, cover);
}
