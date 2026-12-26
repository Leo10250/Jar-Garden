shader_type canvas_item;

// The illustrations already have open eyes and a smile. Blend in an ink
// eyelid or a little open mouth over a locally sampled patch of skin.
uniform vec4 eyes;
uniform vec3 mouth_radius;
uniform float close_eyes = 0.0;
uniform float joy = 0.0;
uniform float yawn = 0.0;
uniform float gaze = 0.0;
uniform bool silhouette = false;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 p = UV * 512.0;
	vec4 src = texture(TEXTURE, UV);
	vec3 ink = vec3(0.11, 0.19, 0.10);
	float r = mouth_radius.z;
	vec2 center = p.x < mouth_radius.x ? eyes.xy : eyes.zw;
	vec2 d = (p - center) / r;
	if (length(d) < 1.65 && (close_eyes > 0.0 || abs(gaze) > 0.001)) {
		vec2 sample_pos = center + vec2(sign(mouth_radius.x - center.x) * 1.42 * r, d.y * r);
		vec3 skin = texture(TEXTURE, sample_pos / 512.0).rgb;
		float cover = 1.0 - smoothstep(1.13, 1.57, length(d));
		vec3 eye = texture(TEXTURE, UV - vec2(gaze * r * 0.28 / 512.0, 0.0)).rgb;
		float lid_y = (0.34 - 0.68 * joy) * (1.0 - d.x * d.x);
		float lid = length(vec2(max(abs(d.x) - 0.88, 0.0), d.y - lid_y));
		vec3 closed = mix(ink, skin, smoothstep(0.13, 0.29, lid));
		src.rgb = mix(src.rgb, mix(eye, closed, close_eyes), cover);
	}
	vec2 lip = (p - mouth_radius.xy) / r;
	if (yawn > 0.0 && length(lip) < 1.65) {
		vec3 skin = texture(TEXTURE, (mouth_radius.xy + vec2(lip.x, -1.32) * r) / 512.0).rgb;
		float radius = length(vec2(lip.x * 1.28, lip.y));
		vec3 inside = mix(ink, vec3(0.83, 0.37, 0.32), smoothstep(0.05, 0.56, lip.y));
		vec3 open = mix(inside, skin, smoothstep(0.54, 0.72, radius));
		src.rgb = mix(src.rgb, open, yawn * (1.0 - smoothstep(1.29, 1.62, length(lip))));
	}
	if (silhouette) {
		src.rgb = mix(vec3(0.28, 0.45, 0.39), vec3(0.10, 0.22, 0.20), UV.y);
	}
	COLOR = src * tint;
}
