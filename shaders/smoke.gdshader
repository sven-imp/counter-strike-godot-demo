// CS2-style volumetric smoke: density comes from a 3D voxel grid (ImageTexture3D) written by smoke.gd;
// a scrolling 3D noise breaks up the voxel look. Runs inside a FogVolume (Forward+ volumetric fog).
shader_type fog;

uniform sampler3D density_tex : repeat_disable, filter_linear;
uniform sampler3D noise_tex : repeat_enable, filter_linear;
uniform vec3 vol_origin = vec3(0.0);
uniform vec3 vol_size = vec3(1.0);
uniform vec3 smoke_color : source_color = vec3(0.60, 0.62, 0.64);
uniform float density_scale = 5.5;

void fog() {
	vec3 uvw = (WORLD_POSITION - vol_origin) / vol_size;
	if (any(lessThan(uvw, vec3(0.0))) || any(greaterThan(uvw, vec3(1.0)))) {
		DENSITY = 0.0;
	} else {
		float d = texture(density_tex, uvw).r;
		float n = texture(noise_tex, WORLD_POSITION * 0.22 + vec3(0.0, TIME * 0.04, TIME * 0.02)).r;
		DENSITY = d * density_scale * (0.45 + 1.0 * n);
	}
	ALBEDO = smoke_color;
}
