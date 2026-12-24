// Noise, and the cloud shadows everything on the board shares (keep the cloud
// settings the same on every material).
float hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
// Soft noise, 0 to 1, with features about 1 unit across. Baked into a texture
// that repeats every 32 units: working it out per pixel is far slower.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
float fbm(vec2 p) { return texture(noise_tex, p / 32.0).r; }

// Slow cloud shadows over everything: 1 in the sun.
uniform float cloud_strength : hint_range(0.0, 1.0) = 0.22;
// Size of a cloud, in world units.
uniform float cloud_size = 45.0;
float clouds(vec2 world, float time) {
	float n = fbm(world / cloud_size + vec2(time * 0.012, time * 0.006));
	return 1.0 - cloud_strength * smoothstep(0.5, 0.68, n);
}

