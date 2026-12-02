shader_type spatial;

uniform vec4 shallows : source_color = vec4(0.28, 0.47, 0.42, 1.0);
uniform vec4 deeper_water : source_color = vec4(0.06, 0.24, 0.29, 1.0);

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float wave_a = dot(world_xz, vec2(3.1, 1.2)) + TIME * 1.9;
	float wave_b = dot(world_xz, vec2(-0.9, 2.4)) - TIME * 1.3;
	vec2 ripple = vec2(cos(wave_a), cos(wave_b)) * 0.035;
	vec3 wave_normal = mat3(VIEW_MATRIX) * vec3(ripple.x, 1.0, ripple.y);
	NORMAL = normalize(mix(NORMAL, wave_normal, 0.72));
	ALBEDO = mix(shallows.rgb, deeper_water.rgb, smoothstep(0.0, 0.85, COLOR.r));
	ALBEDO *= 1.0 + 0.028 * (sin(wave_a) + sin(wave_b));
	ROUGHNESS = 0.46;
	SPECULAR = 0.32;
}
