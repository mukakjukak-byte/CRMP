// Небо в стиле КРМП: бирюзовый горизонт, тёплые закатные облака, низкое солнце.
shader_type sky;

uniform vec3 horizon_color : source_color = vec3(0.42, 0.86, 0.95);
uniform vec3 zenith_color : source_color = vec3(0.52, 0.6, 0.66);
uniform vec3 cloud_light : source_color = vec3(1.0, 0.72, 0.42);
uniform vec3 cloud_dark : source_color = vec3(0.55, 0.45, 0.4);
uniform vec3 ground_color : source_color = vec3(0.75, 0.78, 0.8);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * noise(p); p *= 2.03; a *= 0.5; }
	return v;
}

void sky() {
	vec3 d = EYEDIR;
	if (d.y < 0.0) {
		COLOR = mix(horizon_color, ground_color, clamp(-d.y * 4.0, 0.0, 1.0));
	} else {
		float h = pow(clamp(d.y, 0.0, 1.0), 0.45);
		vec3 sky = mix(horizon_color, zenith_color, h);
		// облака на «куполе»
		vec2 uv = d.xz / (d.y + 0.15) * 1.3 + vec2(TIME * 0.004, 0.0);
		float c = fbm(uv * 1.6);
		float dens = smoothstep(0.45, 0.8, c) * smoothstep(0.03, 0.25, d.y);
		vec3 sun_dir = LIGHT0_DIRECTION;
		float toward_sun = clamp(dot(normalize(d.xz + 0.0001), normalize(sun_dir.xz + 0.0001)) * 0.5 + 0.5, 0.0, 1.0);
		vec3 cl = mix(cloud_dark, cloud_light, toward_sun * (1.0 - c * 0.6) + 0.15);
		sky = mix(sky, cl, dens * 0.9);
		// солнце
		float s = max(dot(d, sun_dir), 0.0);
		sky += vec3(1.0, 0.85, 0.6) * (pow(s, 600.0) * 3.0 + pow(s, 12.0) * 0.25);
		COLOR = sky;
	}
}
