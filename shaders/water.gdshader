// Interactive water: analytic expanding ripple rings (fed by player wading, props, bullets, grenades),
// ambient waves, depth-based refraction + colour, foam where water meets geometry.
// Reflections come from the sky radiance (low roughness + Fresnel) and screen-space reflections.
shader_type spatial;
render_mode specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.12, 0.45, 0.48, 1.0);
uniform vec4 deep_color : source_color = vec4(0.015, 0.10, 0.17, 1.0);
uniform float depth_max = 1.6;
uniform float time_s = 0.0;
uniform vec4 ripples[16];          // x, z, start time, amplitude
uniform float refract_strength = 0.05;
uniform float foam_width = 0.45;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

varying vec3 wpos;

// xy = slope (dh/dx, dh/dz), z = height
vec3 ripple_field(vec2 p) {
	vec3 acc = vec3(0.0);
	for (int i = 0; i < 16; i++) {
		vec4 r = ripples[i];
		float age = time_s - r.z;
		if (age < 0.0 || age > 3.2) {
			continue;
		}
		vec2 d = p - r.xy;
		float dist = length(d);
		float x = dist - age * 1.7;
		float decay = exp(-age * 1.0) * r.w;
		float env = exp(-x * x * 5.0);
		float k = 9.0;
		float h = env * cos(k * x) * decay * 0.08;
		float dh = env * (-10.0 * x * cos(k * x) - k * sin(k * x)) * decay * 0.08;
		vec2 dir = dist > 0.001 ? d / dist : vec2(0.0);
		acc.xy += dir * dh;
		acc.z += h;
	}
	return acc;
}

vec3 waves(vec2 p, float t) {
	vec2 d1 = normalize(vec2(1.0, 0.6));
	vec2 d2 = normalize(vec2(-0.5, 1.0));
	float ph1 = dot(p, d1) * 1.7 + t * 0.9;
	float ph2 = dot(p, d2) * 2.9 + t * 1.3;
	float a1 = 0.012;
	float a2 = 0.006;
	vec2 s = d1 * a1 * 1.7 * cos(ph1) + d2 * a2 * 2.9 * cos(ph2);
	float h = a1 * sin(ph1) + a2 * sin(ph2);
	return vec3(s, h);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 rf = ripple_field(w.xz);
	vec3 wv = waves(w.xz, time_s);
	VERTEX.y += rf.z + wv.z;
	wpos = w;
}

void fragment() {
	vec3 rf = ripple_field(wpos.xz);
	vec3 wv = waves(wpos.xz, time_s);
	vec2 slope = rf.xy + wv.xy;
	vec3 n_world = normalize(vec3(-slope.x, 1.0, -slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

	float depth = texture(depth_tex, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	vec4 vw = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vw.xyz /= vw.w;
	float water_depth = max((-vw.z) - (-VERTEX.z), 0.0);

	vec2 off = NORMAL.xy * refract_strength * clamp(water_depth * 2.0, 0.0, 1.0);
	vec3 scene = textureLod(screen_tex, SCREEN_UV + off, 0.0).rgb;

	float df = clamp(water_depth / depth_max, 0.0, 1.0);
	vec3 tint = mix(shallow_color.rgb, deep_color.rgb, pow(df, 0.6));
	vec3 col = mix(scene * mix(vec3(1.0), shallow_color.rgb * 1.8, df), tint, smoothstep(0.0, 1.0, df));

	float foam_edge = 1.0 - smoothstep(0.0, foam_width, water_depth);
	float stripes = 0.5 + 0.5 * sin(water_depth * 40.0 - time_s * 3.0 + wv.z * 80.0);
	float rip_foam = smoothstep(0.03, 0.07, abs(rf.z));
	float foam = clamp(foam_edge * (0.4 + 0.6 * stripes) + rip_foam * 0.45, 0.0, 1.0);

	ALBEDO = mix(col, vec3(0.92, 0.96, 0.98), foam);
	ROUGHNESS = mix(0.04, 0.6, foam);
	SPECULAR = 0.7;
	METALLIC = 0.0;
}
