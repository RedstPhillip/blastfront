shader_type canvas_item;

// Ball body. Shaded as a sphere in the world's light (key_color from light_dir, ambient_color in the
// shade, a rim where the light wraps around the edge), with an optional pattern painted on it that curves
// with the ball, status tint and hit flash. Without a world light (menus, `lit` 0) a soft light from above.

uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 status_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float status_amount : hint_range(0.0, 1.0) = 0.0;
uniform float lit : hint_range(0.0, 1.0) = 0.0;
uniform vec4 key_color : source_color = vec4(1.0, 0.96, 0.88, 1.0);
uniform vec4 ambient_color : source_color = vec4(0.4, 0.46, 0.5, 1.0);
// Towards the light, in the sprite's own space (y down, flips undone by Player).
uniform vec2 light_dir = vec2(0.3, -0.95);
// 0 plain, 1 bands, 2 split, 3 hex, 4 tiger, 5 shatter, 6 topo, 7 scan (CareerText.PATTERNS order).
uniform int pattern = 0;
uniform float pattern_strength = 0.34;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// How much paint lies at a point of the ball (-1 darker .. 1 lighter). q: -1..1 across the ball, bulged.
float paint(vec2 q) {
	if (pattern == 1) {
		return -smoothstep(0.42, 0.46, abs(fract(q.y * 2.1 + 0.25) - 0.5) * 2.0) * step(-0.85, q.y);
	}
	if (pattern == 2) {
		return q.x + q.y * 0.35 > 0.0 ? -1.0 : 0.0;
	}
	if (pattern == 3) {
		vec2 s = vec2(1.0, 1.7320508);
		vec2 h = q * 3.1;
		vec4 c = floor(vec4(h, h - vec2(0.5, 1.0)) / s.xyxy) + 0.5;
		vec4 g = vec4(h - c.xy * s, h - (c.zw + 0.5) * s);
		vec2 n = dot(g.xy, g.xy) < dot(g.zw, g.zw) ? g.xy : g.zw;
		vec2 id = dot(g.xy, g.xy) < dot(g.zw, g.zw) ? c.xy : c.zw + 0.5;
		vec2 an = abs(n);
		float edge = 0.5 - max(dot(an, s * 0.5), an.x);
		return mix(-1.0, (hash(id) - 0.5) * 0.9, smoothstep(0.03, 0.08, edge));
	}
	if (pattern == 4) {
		float wave = q.y * 5.2 + sin(q.x * 3.1 + q.y * 2.0) * 0.7 + (value_noise(q * 4.0) - 0.5) * 1.6;
		return -smoothstep(0.1, 0.35, sin(wave * 2.2) - 0.25 - (1.0 - abs(q.x)) * 0.75 + 0.35);
	}
	if (pattern == 5) {
		vec2 p = q * 2.4;
		float best = 9.0;
		vec2 id = vec2(0.0);
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec2 cell = floor(p) + vec2(float(x), float(y));
				vec2 at = cell + vec2(hash(cell), hash(cell + 7.7));
				float d = abs(p.x - at.x) + abs(p.y - at.y) * 0.8;
				if (d < best) {
					best = d;
					id = cell;
				}
			}
		}
		return floor(hash(id + 3.1) * 3.0) - 1.4;
	}
	if (pattern == 6) {
		float height = value_noise(q * 1.7 + 4.0) * 0.7 + value_noise(q * 3.6) * 0.3;
		return -(1.0 - smoothstep(0.05, 0.16, abs(fract(height * 6.5) - 0.5)));
	}
	if (pattern == 7) {
		float row = floor(q.y * 9.0);
		return -step(0.42, hash(vec2(row, 3.0))) * step(fract(q.y * 9.0), 0.62) * step(hash(vec2(row, 9.0)) * 1.2 - 1.1, q.x);
	}
	return 0.0;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec4 base = tex * COLOR;
	vec2 c = (UV - 0.5) * 2.08;
	float r2 = dot(c, c);
	float z = sqrt(max(1.0 - r2, 0.0));
	vec3 col = base.rgb;
	if (pattern > 0 && r2 < 1.0) {
		vec2 q = c * (asin(min(sqrt(r2), 0.999)) / max(sqrt(r2), 0.001)) / 1.5708 * 1.5;
		float p = paint(q) * (1.0 - smoothstep(0.78, 0.94, r2));
		col = p < 0.0 ? mix(col, col * 0.32, -p * pattern_strength * 1.7) : mix(col, col * 1.2 + 0.16, p * pattern_strength);
	}

	// Sphere shading. The painted texture already carries a soft top light, so this only leans it.
	vec3 normal = vec3(c, z);
	vec3 to_light = normalize(vec3(light_dir, 0.55));
	float diffuse = dot(normal, to_light);
	float wrapped = clamp(diffuse * 0.62 + 0.42, 0.0, 1.0);
	vec3 plain = col * (1.0 - c.y * 0.12);
	// The team colour has to read at a glance, so even full shade keeps a good part of it.
	vec3 shade = mix(mix(ambient_color.rgb, vec3(1.0), 0.4), vec3(1.0), wrapped);
	vec3 sunlit = col * shade * mix(vec3(1.0), key_color.rgb * 1.24, clamp(diffuse, 0.0, 1.0));
	col = mix(plain, sunlit, lit);

	float edge = smoothstep(0.42, 0.9, r2) * (1.0 - smoothstep(0.93, 1.0, r2));
	float toward = smoothstep(0.05, 0.85, dot(normalize(c + 0.0001), light_dir));
	col += key_color.rgb * edge * toward * mix(0.26, 0.62, lit);
	// The ground throws a little of the world's shade colour back up.
	col += ambient_color.rgb * edge * smoothstep(0.1, 0.9, c.y) * 0.3 * lit;
	float spark = pow(max(dot(normalize(to_light + vec3(0.0, 0.0, 1.0)), normal), 0.0), 38.0);
	col += key_color.rgb * spark * 0.3 * lit;

	col = mix(col, status_tint.rgb * (0.6 + 0.4 * dot(col, vec3(0.333))), status_amount);
	col = mix(col, flash_color.rgb, flash);
	COLOR = vec4(col, base.a);
}
