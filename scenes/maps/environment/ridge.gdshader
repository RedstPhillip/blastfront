shader_type canvas_item;
render_mode unshaded;

// Backdrop silhouettes (BackdropMesh) as lit landscape instead of flat cut-outs. The vertex colour is the
// layer's own tone; UV.x is the depth below the silhouette's edge in px and UV.y how much that edge faces
// the light (0..1). Over that: relief from the noise field lit from the sun's side, a lit rim where the
// edge catches the light, sunlight bleeding around everything near the sun, and mist that thickens
// towards the layer's foot so the next layer stands out from it.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec2 sun_px = vec2(0.0, -100.0);
uniform vec4 sun_color : source_color = vec4(1.0, 0.82, 0.52, 1.0);
uniform float bleed = 0.35;
uniform float bleed_radius = 420.0;
uniform float relief = 0.5;
// Texture repeats per px: x across, y down (rock: stretched down the slope, forest: even).
uniform vec2 relief_scale = vec2(0.0016, 0.0011);
// Level beds in the rock (0 = none), `bed_height` px thick.
uniform float beds = 0.0;
uniform float bed_height = 17.0;
uniform float rim_strength = 0.6;
uniform float rim_width = 7.0;
uniform vec4 mist_color : source_color = vec4(0.6, 0.72, 0.62, 1.0);
uniform float mist_top = 0.0;
uniform float mist_bottom = 160.0;
uniform float mist_strength = 0.8;
uniform float mist_speed = 0.006;

varying vec2 local_px;

void vertex() {
	local_px = VERTEX;
}

void fragment() {
	vec3 col = COLOR.rgb;
	vec2 to_sun = sun_px - local_px;
	float sun_distance = length(to_sun);
	vec2 sun_dir = to_sun / max(sun_distance, 1.0);

	// Relief: the slope of the noise field towards the light, at two sizes.
	vec2 p = local_px * relief_scale;
	vec2 step_large = sun_dir * vec2(0.012, 0.012);
	float large = texture(noise_tex, p).r - texture(noise_tex, p + step_large).r;
	float fine = texture(noise_tex, p * 4.3).g - texture(noise_tex, p * 4.3 + step_large * 1.6).g;
	float lit = large * 5.0 + fine * 2.2;
	col *= 1.0 + clamp(lit, -0.6, 0.9) * relief;
	col += sun_color.rgb * max(lit, 0.0) * relief * 0.12;

	if (beds > 0.0) {
		float warp = texture(noise_tex, local_px * vec2(0.0011, 0.002)).g * 30.0;
		float at = (local_px.y + warp) / bed_height;
		float tone = texture(noise_tex, vec2(floor(at) * 0.137, 0.5)).r - 0.5;
		float seam = 1.0 - smoothstep(0.0, 0.18, fract(at));
		col *= 1.0 + (tone * 1.5 - seam * 0.32) * beds;
	}

	// The silhouette's edge.
	float rim = exp(-UV.x / rim_width) * UV.y;
	col = mix(col, sun_color.rgb, rim * rim_strength * (0.35 + 0.65 * exp(-sun_distance / (bleed_radius * 2.2))));

	// Mist from the valley.
	float drift = texture(noise_tex, vec2(local_px.x * 0.00055 + TIME * mist_speed, local_px.y * 0.0016)).r;
	float level = smoothstep(mist_top, mist_bottom, local_px.y + (drift - 0.5) * (mist_bottom - mist_top) * 0.9);
	float glow = exp(-sun_distance / bleed_radius);
	col = mix(col, mix(mist_color.rgb, sun_color.rgb, glow * 0.55), level * mist_strength);

	col += sun_color.rgb * glow * bleed;
	COLOR = vec4(col, COLOR.a);
}
