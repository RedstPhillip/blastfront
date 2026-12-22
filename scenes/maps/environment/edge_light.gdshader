shader_type canvas_item;
render_mode unshaded;

// The lit or shaded bevel inside the terrain's outline (see WorldLight). The falloff rides in the vertex
// alpha; noise breaks it up so it lies on rough stone instead of a clean strip.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

varying vec2 world_px;

void vertex() {
	world_px = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	float rough = texture(noise_tex, world_px * 0.013).r * 0.6 + texture(noise_tex, world_px * 0.05).g * 0.4;
	float a = COLOR.a * COLOR.a * 1.6;
	a *= smoothstep(0.2, 0.75, rough + COLOR.a * 0.5);
	COLOR = vec4(COLOR.rgb, clamp(a, 0.0, 1.0));
}
