// UNDERWORLD - alpha-blended, scene-lit FX particle: smoke, dust, steam, chips, blood, explosion.
// Author: Claude Code (T-FX-02, C3). Target: Forward+ (Godot 4.7), desktop; see the .gdshaderinc for the budget.
// Hot pixels of a baked-colour sheet (red well above blue: the fireball) also emit, scaled by intensity,
// so an explosion glows at night while its smoke stays lit by the scene.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert_wrap, specular_disabled, shadows_disabled;

#include "res://Scripts/fx/spatial_fx_particle.gdshaderinc"

// red - blue of a sheet pixel: grey smoke is ~0, orange fire 0.5+. Emission ramps in between.
const float HEAT_KEY_START = 0.1;
const float HEAT_KEY_FULL = 0.4;

void fragment() {
	vec4 c = sheet_sample(UV);
	vec3 rgb = tinted(c.rgb, COLOR.rgb);
	ALBEDO = rgb;
	ROUGHNESS = 1.0;
	EMISSION = rgb * smoothstep(HEAT_KEY_START, HEAT_KEY_FULL, c.r - c.b) * intensity;
	ALPHA = c.a * COLOR.a * axis_alpha * soft_fade(SCREEN_UV, VERTEX, INV_PROJECTION_MATRIX);
}
