// T-LOOK-06. One continuous projection across rotated street batches in LA and NY.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D base_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain_map : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool sidewalk;
uniform float wetness : hint_range(0.0, 1.0);
uniform float pitch;
uniform float road_half;
uniform float lane_offset;
uniform float origin;
uniform bool detailed;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float variation(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = fract(p);
	t = t * t * (3.0 - 2.0 * t);
	return mix(mix(hash(cell), hash(cell + vec2(1, 0)), t.x),
	           mix(hash(cell + vec2(0, 1)), hash(cell + 1.0), t.x), t.y);
}

void fragment() {
	vec2 p = world_pos.xz;
	vec2 grid = abs(mod(p - origin + pitch * 0.5, pitch) - pitch * 0.5);
	float across = min(grid.x, grid.y);
	float edge = abs(across - road_half);
	float close_up = 1.0 - smoothstep(8.0, 48.0, length(VERTEX));
	float broad = variation(p * 0.21);
	float stain = variation(p * 0.87 + broad * 1.7);
	float wear = 0.55 * broad + 0.45 * stain;
	vec2 uv = p / (sidewalk ? 3.0 : 4.0);
	vec3 base = texture(base_map, uv).rgb;
	vec2 grain = texture(grain_map, uv).rg * 2.0 - 1.0;
	float grit = 0.0;
	float pores = 0.0;
	float repairs = 0.0;
	if (detailed) {
		// Different orientation and scale break up the repeating aggregate at walking height.
		vec2 fine = texture(grain_map, vec2(p.y, -p.x) * 0.73).rg * 2.0 - 1.0;
		// Filter subpixel chips as the viewing angle gets shallower.
		float footprint = max(length(dFdx(p)), length(dFdy(p)));
		float fine_fade = 1.0 - smoothstep(0.012, 0.055, footprint);
		float chips = variation(p * 85.0) - 0.5;
		float pits = variation(p * 19.0 + grain * 1.6) - 0.5;
		pores = chips * fine_fade + pits * 0.36 * close_up;
		grit = (pores * 0.74 + clamp(fine.r * 5.0, -0.15, 0.15)) * close_up;
		if (sidewalk) {
			grit *= 0.48;
		} else {
			// Worn edges around irregular patches of resurfaced asphalt.
			float patch = variation(p * 0.53 + 0.34 * stain) + 0.055 * pits;
			float line = abs(patch - 0.73);
			float width = max(0.003, fwidth(patch));
			repairs = (1.0 - smoothstep(0.001, width + 0.004, line)) * min(1.0, 0.012 / width);
			repairs = (0.50 * repairs + 0.15 * smoothstep(0.73, 0.75, patch)) * close_up;
		}
		grain += vec2(-fine.y, fine.x) * 0.55;
	}
	float dirt = (1.0 - smoothstep(0.0, 0.55 + stain * 0.65, edge)) * (0.32 + stain * 0.46);
	float track = 0.0;
	float joint = 0.0;
	if (sidewalk) {
		// Saw cuts and individual slabs. Filter thin seams out in the distance.
		vec2 slab = p / 1.5;
		vec2 seam = abs(fract(slab + 0.5) - 0.5) * 1.5;
		float dist = min(seam.x, seam.y);
		float aa = max(0.002, max(fwidth(p.x), fwidth(p.y)));
		joint = (1.0 - smoothstep(0.003, 0.009 + aa, dist)) * min(1.0, 0.014 / aa);
		float border = 1.0 - smoothstep(0.0, 0.065, dist);
		float panel = hash(floor(slab));
		base *= vec3(1.02, 0.90, 0.85) * (0.84 + 0.26 * panel - 0.55 * joint - 0.12 * border);
	} else {
		// Two softened wheel paths per lane. Fade out at the junctions.
		float wheel = abs(abs(across - lane_offset + 0.12 * (broad - 0.5)) - 0.78);
		track = (1.0 - smoothstep(0.04, 0.38, wheel)) * smoothstep(road_half, road_half + 5.0, max(grid.x, grid.y));
		base *= vec3(1.09, 0.94, 0.99) * (1.0 - track * (0.08 + 0.13 * stain));
	}
	base *= (0.78 + 0.44 * wear + grit - repairs) * (1.0 - dirt * 0.58);
	// A damp substrate dries first, shallow depressions hold a smoother film.
	float film = wetness * smoothstep(0.47, 0.70, wear + wetness * 0.12 + dirt * 0.27 - track * 0.15 + pores * 0.1);
	if (sidewalk) {
		film *= 0.76 * (1.0 - joint);
	}
	ALBEDO = base * (1.0 - 0.33 * wetness - 0.21 * film);
	ROUGHNESS = mix(0.88 - track * 0.12 - 0.38 * wetness + (stain - 0.5) * 0.1 + pores * 0.08 - repairs * 0.2, 0.18, film);
	float relief = (sidewalk ? 5.0 : 3.0) * close_up * (1.0 - 0.55 * wetness - 0.37 * film);
	// Unlike the mesh tangents, the texture axes never rotate with an instance.
	vec3 bump = (VIEW_MATRIX * vec4(grain.x, 0.0, -grain.y, 0.0)).xyz;
	NORMAL = normalize(NORMAL + bump * relief);
}
