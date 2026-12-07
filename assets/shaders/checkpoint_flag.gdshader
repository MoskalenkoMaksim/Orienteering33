shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform vec4 white_fabric : source_color = vec4(0.97, 0.95, 0.89, 1.0);
uniform vec4 orange_fabric : source_color = vec4(0.98, 0.35, 0.055, 1.0);

void vertex() {
	// Keep the corner seams fixed and give the cloth slack between the edges.
	float slack = sin(UV.x * PI) * sin(UV.y * PI);
	VERTEX.z += slack * (0.014 + 0.006 * sin(UV.y * TAU));
}

void fragment() {
	float diagonal = UV.x + UV.y - 1.0;
	float blend_width = max(fwidth(diagonal), 0.002);
	vec3 fabric = mix(white_fabric.rgb, orange_fabric.rgb,
			smoothstep(-blend_width, blend_width, diagonal));

	vec2 edge = min(UV, 1.0 - UV);
	float edge_distance = min(edge.x, edge.y);
	float hem = 1.0 - smoothstep(0.011, 0.025, edge_distance);
	float folds = 0.97 + 0.03 * cos((UV.x + UV.y * 0.13) * TAU * 3.0);
	ALBEDO = fabric * folds * mix(1.0, 0.72, hem);
	ROUGHNESS = 0.94;
}
