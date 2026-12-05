// UNDERWORLD - terrain splat shader (T-TERR-01). Blends three tiled CC0 PBR sets by the splat map
// written by Tools/uwp build-terrain (T_<id>_Splat.png, UV2): R = dry ground, G = rock, B = grass.
// UV = world planar (1 unit = 8 m). Rock tiles larger (cliffs), dry ground slightly smaller.
// A height-aware blend (albedo luminance) keeps transitions from looking like a cross-fade.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D grass_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dry_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dry_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D splat_map : filter_linear, repeat_disable;
uniform float dry_scale = 1.4;
uniform float rock_scale = 0.45;
uniform float blend_sharpness = 6.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 grass_tint : source_color = vec3(0.95, 0.93, 0.82);   // sun-dried chaparral grass
uniform vec3 dry_tint : source_color = vec3(0.82, 0.77, 0.68);     // the dirt scan is very light
uniform vec3 rock_tint : source_color = vec3(0.92, 0.88, 0.84);

void fragment() {
	vec3 cg = texture(grass_d, UV).rgb * grass_tint;
	vec3 cd = texture(dry_d, UV * dry_scale).rgb * dry_tint;
	vec3 cr = texture(rock_d, UV * rock_scale).rgb * rock_tint;
	vec3 w = max(texture(splat_map, UV2).rgb, vec3(0.0));
	// height blend: brighter (higher) texels of each layer win at the borders
	vec3 hgt = vec3(dot(cd, vec3(0.33)), dot(cr, vec3(0.33)), dot(cg, vec3(0.33)));
	w = pow(max(w * (0.6 + hgt), vec3(1e-4)), vec3(blend_sharpness));
	w /= max(w.r + w.g + w.b, 1e-4);
	ALBEDO = (cd * w.r + cr * w.g + cg * w.b) * tint;
	NORMAL_MAP = texture(dry_n, UV * dry_scale).rgb * w.r + texture(rock_n, UV * rock_scale).rgb * w.g
		+ texture(grass_n, UV).rgb * w.b;
	ROUGHNESS = 0.92 - 0.1 * w.g;
}
