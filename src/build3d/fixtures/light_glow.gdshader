shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
// 光落在水面上的亮斑。UV.x 是離中心的比例

uniform vec3 color : source_color = vec3(1.0, 0.87, 0.62);
uniform float strength = 0.3;

void fragment() {
	float far = 1.0 - smoothstep(30.0, 55.0, length(VERTEX));
	ALBEDO = color * strength * (1.0 - smoothstep(0.45, 1.0, UV.x)) * far;
}
