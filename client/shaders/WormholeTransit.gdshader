shader_type canvas_item;

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float phase : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered) * 2.0;
	float angle = atan(centered.y, centered.x);

	// Radial star-streak vortex rays accelerating outward from tunnel center
	float rays = sin(angle * 22.0 + phase * 18.0) * 0.5 + 0.5;
	float rings = sin(dist * 16.0 - phase * 24.0) * 0.5 + 0.5;
	float tunnel = smoothstep(0.05, 0.95, dist);
	float streaks = pow(rays * 0.65 + rings * 0.35, 1.8) * tunnel;

	// Bright cyan-white event horizon surge at center fading outward into deep hyperspace blue
	vec3 deep_blue = vec3(0.03, 0.14, 0.42);
	vec3 cyan_glow = vec3(0.28, 0.82, 1.0);
	vec3 core_flash = vec3(0.88, 0.97, 1.0);

	float core = exp(-dist * 2.4) * smoothstep(0.0, 0.35, 1.0 - phase);
	vec3 col = mix(deep_blue, cyan_glow, clamp(streaks * 0.85 + (1.0 - tunnel) * 0.45, 0.0, 1.0));
	col = mix(col, core_flash, clamp(core * 0.9, 0.0, 1.0));

	COLOR = vec4(col, clamp(intensity, 0.0, 0.96));
}
