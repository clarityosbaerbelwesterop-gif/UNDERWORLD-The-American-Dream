// Opaque interior mapping for non-enterable kit buildings. No extra light
// nodes, transparent sorting or shell geometry. Dimensions in metres.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D panes : filter_nearest, repeat_disable;
uniform sampler2D grime : filter_linear_mipmap, repeat_enable;
uniform float night : hint_range(0.0, 1.0);
uniform bool detailed;
uniform bool office;
varying vec4 pane;
varying flat vec3 room_id;
varying flat vec3 along;

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	pane = texelFetch(panes, ivec2(VERTEX_ID, 0), 0);
	vec3 right = cross(vec3(0, 1, 0), NORMAL);
	vec3 anchor = VERTEX - right * pane.x * pane.z - vec3(0, pane.y * pane.w, 0);
	along = mat3(MODEL_MATRIX) * right;
	room_id = round((MODEL_MATRIX * vec4(anchor, 1.0)).xyz * 2.0);
}

void fragment() {
	vec2 size = max(pane.zw, vec2(0.25));
	float count = max(1.0, round(size.x / (office ? 1.55 : 2.2)));
	size.x /= count;
	vec2 uv = clamp(pane.xy, vec2(0.0), vec2(0.99999));
	float section = floor(uv.x * count);
	uv.x = fract(uv.x * count);
	vec3 id = room_id + vec3(section * 7.0, 0, 0);
	float seed = hash(id);
	float blinds = hash(id + 17.0);
	float glow = smoothstep(0.0, 0.35, night - 1.25 * seed);
	// Offices belong to tenants: a run of bays on one floor shares its light switch and its lamps.
	vec3 tenant = floor((room_id + along * (section + 0.5) * size.x * 2.0) / vec3(13.0, 1.0, 13.0) + 0.02);
	float firm = hash(tenant + 5.0);
	float tubes = hash(tenant + 31.0);
	if (office) {
		float late = night * 0.86 - 1.25 * firm;          // more than half of them have gone home
		glow = smoothstep(0.0, 0.3, late) * step(0.16, seed) * mix(0.30, 0.85, tubes);
	}
	float angle = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec2 edge = min(uv, 1.0 - uv) * size;
	float footprint = max(0.001, length(fwidth(VERTEX)));
	float frame = 1.0 - smoothstep(0.014, 0.032 + footprint * 0.5, min(edge.x, edge.y));
	float detail = 1.0 - smoothstep(22.0, 62.0, length(VERTEX));
	float interior = 0.48 + 0.38 * uv.y;
	float dust = 0.0;
	if (detailed && pane.z > 0.0) {
		// Project the view ray into a shallow room and intersect the far wall,
		// floor, ceiling or either side. The frame stays on the glass plane.
		vec3 up = VIEW_MATRIX[1].xyz;
		vec2 ray = -vec2(dot(VIEW, cross(up, NORMAL)), dot(VIEW, up)) / max(angle, 0.13);
		vec2 side = mix(uv, 1.0 - uv, step(vec2(0.0), ray)) * size / max(abs(ray), vec2(0.001));
		float depth = min(1.8, min(side.x, side.y));
		vec2 hit = uv + depth * ray / size;
		float shade = 0.33 + 0.56 * hit.y + 0.11 * smoothstep(1.7, 1.8, depth);
		shade *= 0.62 + 0.38 * smoothstep(0.0, 0.4, depth);
		float curtain = 1.0 - smoothstep(0.05, 0.23, min(uv.x, 1.0 - uv.x) + 0.12 * seed);
		float fold = 0.57 + 0.13 * cos(uv.x * 47.0);
		float slat = 0.48 + 0.14 * sin(uv.y * size.y * 102.0) * (1.0 - smoothstep(0.015, 0.06, footprint));
		float covered = smoothstep(0.23 + blinds * 0.87, 0.25 + blinds * 0.87, uv.y);
		float furnishing = mix(shade, fold, office ? 0.0 : curtain);
		if (office) {
			float back = smoothstep(1.70, 1.80, depth);
			// desks, screens and cupboards against the light, a row of lamps under the ceiling
			float place = floor(hit.x * size.x / 0.62 + seed * 9.0);
			float top = 0.20 + 0.17 * hash(vec3(place, id.y, id.z + 3.0));
			furnishing *= 1.0 - 0.62 * back * (1.0 - smoothstep(top, top + 0.025, hit.y));
			float strip = step(0.965, hit.y) * step(0.32, fract(hit.x * size.x * 0.8)) * (1.0 - back);
			furnishing += strip * 0.9;
			furnishing *= 0.62 + 0.38 * smoothstep(0.1, 1.0, hit.y);
		}
		interior = mix(interior, mix(furnishing, slat, covered), detail);
		dust = texture(grime, uv * size).g * detail;
	}
	float glass = (1.0 - frame) * step(0.24, pane.z);
	vec3 tint = mix(vec3(0.036, 0.076, 0.105), vec3(0.14, 0.19, 0.21), blinds);
	vec3 white = tubes < 0.42 ? vec3(1.0, 0.77, 0.49) : (tubes < 0.80 ? vec3(1.0, 0.89, 0.72) : vec3(0.78, 0.89, 1.0));
	vec3 lamp = office ? white : blinds > 0.84 ? vec3(0.78, 0.88, 1.0) : mix(vec3(1.0, 0.46, 0.19), vec3(1.0, 0.78, 0.47), blinds);
	ALBEDO = mix(vec3(0.026, 0.032, 0.037), tint * interior, glass);
	ROUGHNESS = mix(0.53, 0.14 + 0.16 * dust, glass);
	METALLIC = 0.18 + 0.24 * glass;
	SPECULAR = 0.65;
	EMISSION = glass * interior * lamp * glow * (0.25 + 0.88 * angle);
}
