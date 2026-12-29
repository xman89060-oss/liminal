shader_type spatial;
render_mode unshaded;
// 滑梯管內壁：UV.x 是離出口的距離，越深越黑

uniform vec3 color : source_color = vec3(0.8, 0.5, 0.35);

void fragment() {
	ALBEDO = color * 0.55 * exp(-UV.x * 0.9);
}
