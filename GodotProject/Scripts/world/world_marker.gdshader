shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add, fog_disabled;
// T-MIS-08: a ring of light standing on the ground. UV.y runs down the wall, the rim is soft on every side.
uniform vec3 tint : source_color = vec3(1.0, 0.7, 0.2);
uniform float strength = 1.0;
uniform bool ground = false;             // the disc under the wall
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

void fragment() {
	float a;
	if (ground) {
		float r = length(UV - vec2(0.5)) * 2.0;
		float ring = smoothstep(0.70, 0.90, r) * (1.0 - smoothstep(0.92, 1.0, r));
		float pulse = fract(TIME * 0.45);
		float wave = smoothstep(0.10, 0.0, abs(r - pulse * 0.88)) * (1.0 - pulse) * 0.35;
		a = ring * 0.9 + wave + 0.10 * (1.0 - smoothstep(0.0, 1.0, r));
	} else {
		float up = 1.0 - UV.y;
		a = pow(1.0 - up, 2.6) * 0.42 * (0.85 + 0.15 * sin(TIME * 2.1));
		// what it stands in front of never shows a hard line
		float d = texture(depth_tex, SCREEN_UV).r;
		vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
		a *= clamp((-v.z / v.w + VERTEX.z) * 2.5, 0.0, 1.0);
	}
	float far = -VERTEX.z;
	a *= 1.0 - smoothstep(90.0, 130.0, far);
	ALBEDO = tint * a * strength;
}
