shader_type spatial;
render_mode unshaded;
// L1 的淺水：用視線反射到天花板的位置找燈，做出倒影中多出的一排燈。
#include "res://src/visual/lamps.gdshaderinc"

uniform vec3 water_color : source_color = vec3(0.1);
uniform vec3 lamp_color : source_color = vec3(1.0);
uniform float lamp_spacing = 5.0;
uniform float lamp_height = 3.2;
uniform float lamp_off_rate = 0.0;
uniform float lamp_flicker_rate = 0.0;

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 color = water_color;
	float alpha = 0.6;
	if (world_normal.y > 0.5) {
		vec3 view = normalize(world_position - CAMERA_POSITION_WORLD);
		vec2 ripple = vec2(
			sin(world_position.x * 3.1 + TIME * 0.7) + sin(world_position.z * 1.7 - TIME * 0.5),
			sin(world_position.z * 2.9 + TIME * 0.6) + sin(world_position.x * 1.9 + TIME * 0.4)) * 0.009;
		vec3 bounced = reflect(view, normalize(vec3(ripple.x, 1.0, ripple.y)));
		float travel = (lamp_height - world_position.y) / max(bounced.y, 0.05);
		vec2 hit = world_position.xz + bounced.xz * travel;
		vec2 cell = floor(hit / lamp_spacing);
		vec2 outside = abs(hit - (cell + 0.5) * lamp_spacing) - vec2(0.62, 0.11);
		float lamp = 1.0 - smoothstep(-0.1, 0.22 + travel * 0.015, max(outside.x, outside.y));
		lamp *= lamp_power(cell, lamp_off_rate, lamp_flicker_rate, TIME);
		float grazing = pow(1.0 - clamp(-view.y, 0.0, 1.0), 3.0);
		float shine = lamp * (0.3 + 0.45 * grazing);
		color = mix(color, color * 2.2, grazing);
		color = mix(color, lamp_color * 0.95, shine);
		alpha = mix(mix(alpha, 0.85, grazing), 0.95, shine);
	}
	ALBEDO = color;
	ALPHA = alpha;
}
