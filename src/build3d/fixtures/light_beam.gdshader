shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// 光柱：視線越貼著側面越淡，邊緣因此是柔的；裡面有緩緩飄動的塵

uniform vec3 color : source_color = vec3(1.0, 0.87, 0.62);
uniform float strength = 0.19;
uniform sampler2D noise_map : hint_default_black, repeat_enable, filter_linear_mipmap;

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 to_camera = CAMERA_POSITION_WORLD - world_position;
	float facing = abs(dot(normalize(world_normal.xz), normalize(to_camera.xz)));
	float soft = facing * facing;
	float dust = texture(noise_map, vec2(UV.x * 3.0, world_position.y / 9.0 + TIME * 0.012)).r;
	// 走進光裡時不要整個畫面發白
	float near = smoothstep(0.3, 4.0, length(to_camera.xz));
	float far = 1.0 - smoothstep(30.0, 55.0, length(to_camera));
	float fall = mix(0.55, 1.0, UV.y);
	ALBEDO = color * strength * soft * fall * (0.7 + 0.6 * dust) * mix(0.35, 1.0, near) * far;
}
