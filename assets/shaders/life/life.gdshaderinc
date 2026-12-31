void turn(inout vec3 at, float angle) {
	float s = sin(angle);
	float c = cos(angle);
	at.xz = vec2(c * at.x + s * at.z, -s * at.x + c * at.z);
}
