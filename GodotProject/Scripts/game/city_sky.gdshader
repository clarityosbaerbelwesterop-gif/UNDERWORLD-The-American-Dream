// T-LOOK-10 - clouds and stars over the calibrated sky colours. A dome around the camera, so the
// environment (and with it every light value that was measured) stays as it is.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled, blend_mix;

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec3 to_sun = vec3(0.0, 0.3, -1.0);
uniform vec3 lit : source_color = vec3(1.0, 0.8, 0.6);
uniform vec3 shade : source_color = vec3(0.4, 0.42, 0.5);
uniform float cover = 0.45;      // 0 clear, 1 closed
uniform float brightness = 1.0;
uniform float stars = 0.0;
uniform vec2 drift = vec2(0.0);

varying vec3 dir;

void vertex() {
	dir = VERTEX;
	POSITION = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * VERTEX, 1.0);
	POSITION.z = POSITION.w * 1e-7;         // reversed depth: behind everything
}

float heap(vec2 p) {
	float broad = texture(noise, p * 0.11 + drift * 0.11).r;
	float body = texture(noise, p * 0.31 + drift * 0.33 + vec2(0.37, 0.11)).r;
	float edge = texture(noise, p * 0.93 + drift * 1.1).r;
	float crumb = texture(noise, p * 2.7 + drift * 2.4).r;
	return broad * 0.42 + body * 0.33 + edge * 0.17 + crumb * 0.08;
}

float dots(vec3 d) {
	vec3 cell = floor(d * 210.0);
	vec3 h = fract(sin(vec3(dot(cell, vec3(12.9, 78.2, 37.7)), dot(cell, vec3(39.3, 11.1, 83.2)), dot(cell, vec3(73.1, 52.2, 9.1)))) * 43758.5);
	float r = length(fract(d * 210.0) - 0.5 - (h - 0.5) * 0.5);
	return step(0.988, h.x) * smoothstep(0.30, 0.05, r) * (0.25 + 0.75 * h.y);
}

void fragment() {
	vec3 d = normalize(dir);
	if (d.y < 0.005) {
		discard;
	}
	vec3 sun = normalize(to_sun);
	vec2 p = d.xz / (d.y + 0.16);
	vec2 toward = normalize(sun.xz + vec2(1e-4)) * 0.10;
	float here = heap(p);
	float gate = mix(0.68, 0.30, cover);
	float thick = smoothstep(gate, gate + 0.17, here);
	float before = smoothstep(gate, gate + 0.17, heap(p + toward));
	// thin ice clouds, drawn out by the wind
	float veil = texture(noise, vec2(p.x * 0.045 + p.y * 0.02, p.y * 0.21) + drift * 0.05).r;
	veil *= texture(noise, vec2(p.x * 0.16, p.y * 0.62) + drift * 0.08).r;
	veil = smoothstep(0.20, 0.48, veil) * 0.38 * (1.0 - thick);

	float facing = max(dot(d, sun), 0.0);
	float light = clamp(1.05 - before * 0.62 - thick * 0.22, 0.12, 1.0);
	float rim = pow(facing, 9.0) * (1.0 - thick * 0.75);
	vec3 col = mix(shade, lit, light) + lit * rim * 0.75;
	col = mix(col, lit, veil * 0.6);
	float low = smoothstep(0.01, 0.20, d.y);      // they sink into the haze at the horizon
	float alpha = clamp(thick * 0.93 + veil, 0.0, 1.0) * low;

	float s = stars > 0.01 ? dots(d) * stars * low * (1.0 - alpha) : 0.0;
	ALBEDO = (col * brightness * alpha + vec3(0.85, 0.92, 1.0) * s) / max(alpha + s, 1e-4);
	ALPHA = clamp(alpha + s, 0.0, 1.0);
}
