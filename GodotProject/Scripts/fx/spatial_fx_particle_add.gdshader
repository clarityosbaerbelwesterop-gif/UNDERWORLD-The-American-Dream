// UNDERWORLD - additive, unlit FX particle: muzzle flash, fire, sparks, embers.
// Author: Claude Code (T-FX-02, C3). Target: Forward+ (Godot 4.7), desktop; see the .gdshaderinc for the budget.
// Colour above 1 (intensity) is HDR and feeds the glow. Fog-free: a flash is a light source.
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://Scripts/fx/spatial_fx_particle.gdshaderinc"

void fragment() {
	vec4 c = sheet_sample(UV);
	ALBEDO = tinted(c.rgb, COLOR.rgb) * intensity;
	ALPHA = c.a * COLOR.a * axis_alpha * soft_fade(SCREEN_UV, VERTEX, INV_PROJECTION_MATRIX);
}
