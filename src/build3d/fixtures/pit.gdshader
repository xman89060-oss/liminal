shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;
// 看不到池底：池底一圈黑，水面上再壓一層淡的，斜看時也暗得下去。UV.x 是離中心的比例

uniform vec3 color : source_color = vec3(0.0, 0.015, 0.025);
uniform float density = 0.97;
// 這個比例以內是最濃的，往外淡出
uniform float core = 0.8;

void fragment() {
	// 遠到被霧蓋住時跟著淡掉
	float near = 1.0 - smoothstep(25.0, 50.0, length(VERTEX));
	ALBEDO = color;
	ALPHA = density * (1.0 - smoothstep(core, 1.0, UV.x) * 0.9) * near;
}
