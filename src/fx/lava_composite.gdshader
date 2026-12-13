shader_type canvas_item;
// Pool density is in green. Red also includes the falling, hotter ribbons.
uniform bool low_effects = false;
varying vec2 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x),
		mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

// Isolated blisters rise and collapse inside the liquid silhouette. Stable
// world-space offsets keep the pattern in place as the camera moves.
float blister(vec2 p) {
	vec2 size = vec2(31.0, 17.0);
	float seed = hash(floor(p / size));
	float phase = fract(TIME * 0.41 + seed);
	vec2 center = vec2(6.0 + 19.0 * seed, 12.0 - 7.0 * phase);
	vec2 d = mod(p, size) - center;
	float radius = 1.0 + 2.2 * phase;
	float ring = 1.0 - smoothstep(0.3, 1.1, abs(length(d) - radius));
	return ring * smoothstep(0.52, 0.8, phase) * (1.0 - smoothstep(0.90, 1.0, phase))
		* (0.6 - d.y * 0.15);
}

void fragment() {
	vec2 field = texture(TEXTURE, UV).rg;
	float pool = smoothstep(0.05, 0.42, field.g);
	float d = field.r;
	vec2 uv = UV;
	vec2 px = TEXTURE_PIXEL_SIZE;
	if (!low_effects && pool > 0.0) {
		uv.y += sin(world_pos.x * 0.12 + TIME * 1.1) * 0.85 * pool * px.y;
		d = texture(TEXTURE, uv).r;
	}
	float a = smoothstep(0.44, 0.56, d);
	if (a < 0.01) {
		discard;
	}
	float skin = 1.0 - smoothstep(0.44, 0.56, texture(TEXTURE, uv - vec2(0, 2.6 * px.y)).r);
	float depth = smoothstep(0.4, 0.6, texture(TEXTURE, uv - vec2(0, 13.0 * px.y)).r);
	vec2 p = floor(world_pos);
	vec2 drift = p * vec2(0.048, 0.092) + TIME * vec2(0.095, -0.03);
	vec2 fall = vec2(p.x * 0.19, (p.y - TIME * 31.0) * 0.036);
	vec2 flow = pool > 0.5 ? drift : fall;
	float n = vnoise(flow);
	if (!low_effects) {
		n = mix(n, vnoise(flow * 2.45 - vec2(TIME * 0.25, 0)), 0.28);
	}
	vec3 gold = vec3(1.0, 0.87, 0.45);
	vec3 orange = vec3(1.0, 0.37, 0.035);
	vec3 ember = vec3(0.62, 0.075, 0.018);
	vec3 crust = vec3(0.25, 0.047, 0.045);
	float heat = 1.0 - smoothstep(0.03, 0.28, abs(n - 0.43));
	vec3 col = mix(ember, orange, heat * (1.0 - 0.55 * depth * pool));
	col = mix(col, crust, smoothstep(0.54, 0.61, n) * pool);
	float seam = 1.0 - smoothstep(0.0, 0.06, abs(n - 0.52));
	col += vec3(0.42, 0.31, 0.08) * seam * (1.0 - depth * pool * 0.58);
	if (!low_effects && pool > 0.0) {
		col = mix(col, gold, blister(p) * pool * (1.0 - depth * 0.8));
	}
	col = mix(col, gold, skin * 0.91);
	COLOR = vec4(col, a);
}
