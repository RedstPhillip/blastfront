shader_type canvas_item;

// Bends the shared cloth mesh (FighterHeadband) along the simulated chain: outline first, cloth on top.
// Same mesh layout as fighter_limb.gdshader, without the round ends.

const int LAST = 6;

uniform vec2 spine[7];
uniform vec2 widths = vec2(2.4, 5.0);
uniform float outline = 1.0;
uniform float softness = 0.9;
uniform vec4 line_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 fill_color : source_color = vec4(1.0);

// A curve through all points of the chain.
vec2 at_length(float t) {
	float place = clamp(t, 0.0, 1.0) * float(LAST);
	int link = min(int(place), LAST - 1);
	float w = place - float(link);
	vec2 before = spine[max(link - 1, 0)];
	vec2 from = spine[link];
	vec2 to = spine[link + 1];
	vec2 after = spine[min(link + 2, LAST)];
	return 0.5 * (from * 2.0 + (to - before) * w + (2.0 * before - 5.0 * from + 4.0 * to - after) * w * w
			+ (3.0 * from - before - 3.0 * to + after) * w * w * w);
}

void vertex() {
	float t = UV.x;
	vec2 along = at_length(t + 0.0833) - at_length(t - 0.0833);
	along = dot(along, along) > 0.0001 ? normalize(along) : vec2(0.0, 1.0);
	float grow = outline * (1.0 - UV.y);
	float reach = mix(widths.x, widths.y, sqrt(t)) * 0.5 + grow + softness * (1.0 - COLOR.a);
	vec2 at = at_length(t) + vec2(along.y, -along.x) * VERTEX.x * reach;
	// The end is cut on the slant.
	at += along * step(0.999, t) * (VERTEX.x * widths.y * 0.45 + grow);
	VERTEX = at;
	vec4 tone = mix(line_color, fill_color, UV.y);
	COLOR = vec4(tone.rgb, tone.a * COLOR.a);
}
