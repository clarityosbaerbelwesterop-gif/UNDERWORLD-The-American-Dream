// UNDERWORLD - shared code of the FX particle shaders (spatial_fx_particle_add / _mix).
// Author: Claude Code (T-FX-02, C3). Target: Forward+ (Godot 4.7), desktop. Budget per pixel:
// 1 depth read (only when soft_distance > 0) + 1 sheet read (2 when frame_blend), no loops.
// Used by the GPUParticles3D layers that Scripts/tools/build_fx.gd generates.
//  * flipbook: frame from INSTANCE_CUSTOM.z (ParticleProcessMaterial anim_speed / anim_offset);
//    frame_blend cross-fades neighbouring frames (smooth smoke / fire); off for random-frame sprites
//  * billboard: camera-facing quad rotated by the particle angle (INSTANCE_CUSTOM.x); off when the
//    emitter aligns the quad to the velocity itself (sparks, embers)
//  * axis billboard: quad +Y along the particle's +Z (= the emitter axis, e.g. the barrel), turned
//    around it to face the camera; needs no velocity, so it is drawn from the first frame (muzzle plume).
//    Fades out when the camera looks straight down the axis (the quad would be edge-on)
//  * soft particles: alpha fades where the quad meets scene depth (no hard intersection lines)
//  * axis fade: alpha x how much the camera looks along the particle's +Z (= the emitter axis): the
//    muzzle star is the gas disc at the muzzle plane, seen from behind/front, gone from the side
//  * vertex colour = ParticleProcessMaterial color_ramp; tint_amount blends it in (0 for baked sheets)
//  * at the lens: a camera-facing sprite fades out from 0.9 to 0.35 m before the camera, so no chip or puff
//    ever fills the picture (live QA F-5-3)
// Every branch below tests a uniform, so it is coherent across the draw (no divergent branching).

group_uniforms sheet;
uniform sampler2D sheet_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform int frames_h = 1;
uniform int frames_v = 1;
uniform bool frame_loop = false;      // fire: the sheet loops seamlessly
uniform bool frame_blend = false;     // cross-fade frame n -> n+1 by the fractional phase
group_uniforms look;
uniform bool billboard = true;
uniform bool axis_billboard = false;
uniform float tint_amount : hint_range(0.0, 1.0) = 1.0;   // 1 = sheet * vertex colour, 0 = sheet colour only
uniform float intensity : hint_range(0.0, 16.0) = 1.0;    // HDR multiplier (> 1 feeds the glow)
uniform float soft_distance : hint_range(0.0, 4.0) = 0.0; // metres of depth fade; 0 = hard intersections
uniform float axis_fade : hint_range(0.0, 1.0) = 0.0;     // 1 = invisible when seen at 90 deg to the emitter axis
group_uniforms;
uniform sampler2D depth_texture : hint_depth_texture, filter_linear, repeat_disable;

varying vec2 uv_next;
varying float frame_mix;
varying float axis_alpha;

// UV of one flipbook cell: column = frame mod h, row = frame div h (+0.5 guards float floor).
vec2 cell_uv(vec2 uv, float frame, float fh, float fv) {
	return (uv + vec2(mod(frame, fh), floor((frame + 0.5) / fh))) / vec2(fh, fv);
}

void vertex() {
	axis_alpha = 1.0;
	vec3 axis = normalize(MODEL_MATRIX[2].xyz);
	vec3 to_cam = normalize(INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz);
	float facing = abs(dot(axis, to_cam));
	if (axis_fade > 0.0) {
		axis_alpha = mix(1.0, smoothstep(0.2, 0.65, facing), axis_fade);
	}
	if (billboard) {
		axis_alpha *= smoothstep(0.35, 0.9, distance(INV_VIEW_MATRIX[3].xyz, MODEL_MATRIX[3].xyz));
		// camera basis at the particle position, rolled by the particle angle, then the particle scale
		mat4 m = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
		float a = INSTANCE_CUSTOM.x;
		m = m * mat4(vec4(cos(a), -sin(a), 0.0, 0.0), vec4(sin(a), cos(a), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_MATRIX = VIEW_MATRIX * m;
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	} else if (axis_billboard) {
		vec3 x = cross(axis, to_cam);
		if (dot(x, x) < 1e-6) {
			x = cross(axis, abs(axis.y) < 0.99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0));
		}
		x = normalize(x);
		mat4 m = mat4(vec4(x * length(MODEL_MATRIX[0].xyz), 0.0), vec4(axis * length(MODEL_MATRIX[1].xyz), 0.0),
				vec4(cross(x, axis), 0.0), MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = VIEW_MATRIX * m;
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
		axis_alpha *= 1.0 - smoothstep(0.85, 0.98, facing);
	}
	float fh = float(frames_h);
	float fv = float(frames_v);
	float total = fh * fv;
	float f = INSTANCE_CUSTOM.z * total;
	float f0 = floor(f);
	float f1 = f0 + 1.0;
	if (frame_loop) {
		f0 = mod(f0, total);
		f1 = mod(f1, total);
	} else {
		f0 = clamp(f0, 0.0, total - 1.0);
		f1 = clamp(f1, 0.0, total - 1.0);
	}
	frame_mix = frame_blend ? fract(f) : 0.0;
	uv_next = cell_uv(UV, f1, fh, fv);
	UV = cell_uv(UV, f0, fh, fv);
}

vec4 sheet_sample(vec2 uv) {
	vec4 c = texture(sheet_texture, uv);
	if (frame_blend) {
		c = mix(c, texture(sheet_texture, uv_next), frame_mix);
	}
	return c;
}

// 0 where the quad touches the scene, 1 at soft_distance in front of it (view-space metres).
// Depth is reversed-Z in Godot 4.3+; INV_PROJECTION_MATRIX already accounts for it.
float soft_fade(vec2 screen_uv, vec3 vertex, mat4 inv_projection) {
	if (soft_distance <= 0.0) {
		return 1.0;
	}
	float d = texture(depth_texture, screen_uv).r;
	vec4 view = inv_projection * vec4(screen_uv * 2.0 - 1.0, d, 1.0);
	float scene_depth = -view.z / view.w;
	return clamp((scene_depth + vertex.z) / soft_distance, 0.0, 1.0);
}

vec3 tinted(vec3 sheet_rgb, vec3 vertex_rgb) {
	return sheet_rgb * mix(vec3(1.0), vertex_rgb, tint_amount);
}
