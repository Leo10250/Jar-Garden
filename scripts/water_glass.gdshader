shader_type canvas_item;

// The two layers share a mask, with a flat surface and a rounded jar base.
uniform vec2 pool_size;
uniform float radius;

void fragment() {
	vec2 edge = vec2(abs(UV.x - 0.5) - 0.5, UV.y - 1.0) * pool_size + vec2(radius);
	float distance_to_glass = length(max(edge, vec2(0.0))) - radius;
	COLOR.a *= 1.0 - smoothstep(-0.9, 0.9, distance_to_glass);
	COLOR.rgb = mix(COLOR.rgb, vec3(0.09, 0.43, 0.6), 0.24 * UV.y);
}
