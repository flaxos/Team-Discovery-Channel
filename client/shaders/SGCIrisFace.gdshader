shader_type spatial;
render_mode cull_disabled;

uniform float closure_amount : hint_range(0.0, 1.0) = 1.0;

varying vec2 face_position;

void vertex() {
	face_position = VERTEX.xz;
}

void fragment() {
	vec2 point = face_position / 2.735;
	float radius = length(point);
	float clamped_closure = clamp(closure_amount, 0.0, 1.0);
	float hole_radius = mix(1.03, 0.0, clamped_closure);
	if (radius < hole_radius || radius > 1.01) {
		discard;
	}
	float twist = 0.92 * (1.0 - radius) + (1.0 - clamped_closure) * 0.55;
	float sector = (atan(point.y, point.x + 0.00001) + twist) * 3.18309886;
	float phase = fract(sector);
	float joint = 1.0 - smoothstep(0.022, 0.055, min(phase, 1.0 - phase));
	joint *= smoothstep(0.035, 0.085, radius);
	float lip = 1.0 - smoothstep(0.0, 0.045, radius - hole_radius);
	float brushed = 0.95 + 0.05 * sin(radius * 95.0);
	float plate = (0.93 + 0.07 * cos(floor(sector) * 3.17)) * brushed;
	vec3 trinium = mix(vec3(0.21, 0.27, 0.32), vec3(0.38, 0.45, 0.50), radius);
	vec3 seam_col = vec3(0.055, 0.072, 0.084);
	ALBEDO = mix(trinium * plate, seam_col, clamp(joint + lip * 0.45, 0.0, 1.0));
	ROUGHNESS = mix(0.34, 0.62, joint);
	METALLIC = mix(0.74, 0.35, joint);
}
