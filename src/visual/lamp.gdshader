shader_type spatial;
render_mode unshaded;
// 頂燈。頂點色是燈面與燈框的亮度；UV2 是頂點相對燈中心的水平位移，
// 用來讓同一盞燈的所有頂點一起閃爍（不論是 MultiMesh 或合併網格）。

uniform vec3 light_color : source_color = vec3(1.0);
// 會閃爍的燈所占比例
uniform float flicker_rate = 0.0;

varying float brightness;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	vec2 center = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz - UV2;
	float id = hash(floor(center * 2.0 + 0.25));
	brightness = 1.0;
	if (id < flicker_rate) {
		float step_time = floor(TIME * 12.0);
		float burst = step(0.6, hash(vec2(floor(TIME * 0.7), id * 97.0)));
		brightness = 1.0 - burst * step(0.5, hash(vec2(step_time, id * 53.0))) * 0.75;
	}
}

void fragment() {
	ALBEDO = COLOR.rgb * light_color * brightness;
}
