// T-LOOK-11. The land between and behind the houses. It was one flat colour per district, the largest empty
// surface in every street view. One continuous world projection, so blocks and cells join without a seam.
// The average brightness stays at `tint`; what is added goes both ways from there.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 tint : source_color = vec3(0.44, 0.42, 0.39);
uniform vec3 growth : source_color = vec3(0.30, 0.31, 0.15);
// 0 = paved yard (slabs, seams, cracks, oil), 1 = open soil and grass
uniform float wild : hint_range(0.0, 1.0) = 0.0;
// how much of the open soil is overgrown; on a yard: how much grows out of the seams
uniform float green : hint_range(0.0, 1.0) = 0.25;
uniform float slab = 4.5;
uniform sampler2D grain_map : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform bool detailed = true;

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
	float away = length(VERTEX);
	float close_up = 1.0 - smoothstep(10.0, 55.0, away);
	float broad = variation(p * 0.045 + 7.3);
	float mid = variation(p * 0.24 + broad * 1.3);
	float small = variation(p * 1.35 + mid);
	float footprint = max(length(dFdx(p)), length(dFdy(p)));
	float grit = 0.0;
	vec2 grain = vec2(0.0);
	if (detailed) {
		grain = texture(grain_map, p / 3.1).rg * 2.0 - 1.0;
		grit = (variation(p * 46.0) - 0.5) * (1.0 - smoothstep(0.02, 0.09, footprint));
		grit += (variation(p * 11.0 + grain) - 0.5) * 0.7 * (1.0 - smoothstep(0.08, 0.35, footprint));
	}

	// --- paved yard
	vec2 cell = floor(p / slab);
	vec2 to_seam = (abs(fract(p / slab + 0.5) - 0.5)) * slab;
	float dist = min(to_seam.x, to_seam.y) + (small - 0.5) * 0.03;
	float aa = max(0.004, footprint);
	float seam = (1.0 - smoothstep(0.012, 0.02 + aa, dist)) * min(1.0, 0.03 / aa);
	// cracks: the line where a wandering field passes its middle, only in some slabs
	// (stretched along one axis per slab so they run across it, and broken up so they never close to a ring)
	vec2 run = hash(cell + 9.0) > 0.5 ? vec2(0.22, 0.95) : vec2(0.95, 0.22);
	float jag = variation(p * 3.1) - 0.5;
	float field = variation(p * run + vec2(small, mid) * 0.35 + jag * 0.16);
	float width = max(0.004, fwidth(field));
	float crack = (1.0 - smoothstep(0.002, width + 0.005, abs(field - 0.5))) * min(1.0, 0.014 / width) * step(0.5, hash(cell + 3.0)) * smoothstep(0.42, 0.55, variation(p * 0.45 + 60.0)) * close_up;
	float oil = smoothstep(0.66, 0.92, variation(p * 0.38 + 21.0)) * smoothstep(0.35, 0.75, small);
	float yard = 0.86 + 0.20 * hash(cell) + 0.22 * (broad - 0.5) + 0.26 * (mid - 0.5) + 0.12 * (small - 0.5) + 0.34 * grit;
	yard *= 1.0 - 0.45 * seam - 0.42 * crack - 0.34 * oil;
	float weeds = max(seam, crack * 0.7) * smoothstep(0.50, 0.66, variation(p * 0.7 + 40.0)) * green;
	vec3 paved = mix(tint * yard, growth * (0.8 + 0.7 * grit), clamp(weeds * 1.4, 0.0, 0.9));

	// --- soil and grass
	float cover = smoothstep(0.62 - 0.5 * green, 0.92 - 0.5 * green, 0.42 * broad + 0.38 * mid + 0.20 * small + 0.25 * grit);
	float blades = 1.0 + 0.9 * grit + 0.3 * (small - 0.5);
	vec3 soil = tint * (0.98 + 0.30 * (mid - 0.5) + 0.22 * (small - 0.5) + 0.42 * grit);
	vec3 open_land = mix(soil, growth * blades * (0.86 + 0.34 * broad), cover);

	vec3 base = mix(paved, open_land, wild);
	float film = wetness * (1.0 - wild) * smoothstep(0.45, 0.75, mid * 0.6 + small * 0.2 + oil * 0.3 + wetness * 0.15);
	ALBEDO = clamp(base, 0.0, 1.0) * (1.0 - 0.30 * wetness - 0.18 * film);
	ROUGHNESS = mix(mix(0.92 - 0.35 * oil, 1.0, wild) - 0.30 * wetness * (1.0 - wild), 0.18, film);
	SPECULAR = mix(0.4, 0.15, wild);
	float relief = mix(2.2, 5.0, wild) * close_up * (1.0 - 0.7 * film);
	vec3 bump = (VIEW_MATRIX * vec4(grain.x, 0.0, -grain.y, 0.0)).xyz;
	NORMAL = normalize(NORMAL + bump * relief);
}
