shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// 用世界座標投影貼圖，牆、地、天花板網格不需要 UV。

uniform sampler2D albedo_texture : source_color, repeat_enable, filter_linear_mipmap;
uniform float tile_meters = 2.0;
// 牆腳變暗的程度，假的環境遮蔽
uniform float foot_shade = 0.3;

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 facing = abs(world_normal);
	vec2 plane = vec2(world_position.x, -world_position.y);
	float shade = 0.94;
	if (facing.y > 0.5) {
		plane = world_position.xz;
		shade = 1.0;
	} else if (facing.x > 0.5) {
		plane = vec2(world_position.z, -world_position.y);
		shade = 0.82;
	}
	if (facing.y <= 0.5) {
		shade *= 1.0 - foot_shade * (1.0 - smoothstep(0.0, 0.6, abs(world_position.y)));
	}
	ALBEDO = texture(albedo_texture, plane / tile_meters).rgb * shade;
	ROUGHNESS = 1.0;
}
