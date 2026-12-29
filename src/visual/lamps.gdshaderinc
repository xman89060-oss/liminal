// 頂燈的共用計算。燈面（lamp.gdshader）與被照亮的表面（surface.gdshader）
// 用同一套雜湊決定每盞燈是壞的、閃爍的或正常的，兩者才會一致。

float hash12(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// cell 是燈所在格子的世界座標索引；回傳 0（熄滅）到 1（全亮）。
float lamp_power(vec2 cell, float off_rate, float flicker_rate, float time) {
	float id = hash12(cell);
	if (id < off_rate) {
		return 0.0;
	}
	if (id < off_rate + flicker_rate) {
		float burst = step(0.6, hash12(vec2(floor(time * 0.7), id * 997.0)));
		return 1.0 - burst * step(0.5, hash12(vec2(floor(time * 12.0), id * 531.0))) * 0.8;
	}
	// 燈管老化程度不一
	return 0.78 + 0.22 * hash12(cell + 17.0);
}
