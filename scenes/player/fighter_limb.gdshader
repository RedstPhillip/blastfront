shader_type canvas_item;
render_mode unshaded;

// Bends the shared limb mesh (FighterLimb) along a joint: outline first, fill on top, soft edges.
// In the mesh: VERTEX = across/along in half widths, UV.x = way along the limb, UV.y = 0 outline or 1 fill,
// COLOR.a = 0 on the outer rim.

uniform vec2 start_point;
uniform vec2 joint_point;
uniform vec2 end_point;
uniform vec2 widths = vec2(4.0, 3.0);
uniform float outline = 1.25;
uniform float softness = 0.9;
uniform vec4 line_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 fill_color : source_color = vec4(1.0);

void vertex() {
	float t = UV.x;
	float rest = 1.0 - t;
	vec2 at = rest * rest * start_point + 2.0 * rest * t * joint_point + t * t * end_point;
	vec2 along = rest * (joint_point - start_point) + t * (end_point - joint_point);
	along = dot(along, along) > 0.0001 ? normalize(along) : vec2(0.0, 1.0);
	float reach = mix(widths.x, widths.y, t) * 0.5 + outline * (1.0 - UV.y) + softness * (1.0 - COLOR.a);
	VERTEX = at + (vec2(along.y, -along.x) * VERTEX.x + along * VERTEX.y) * reach;
	vec4 tone = mix(line_color, fill_color, UV.y);
	COLOR = vec4(tone.rgb, tone.a * COLOR.a);
}
