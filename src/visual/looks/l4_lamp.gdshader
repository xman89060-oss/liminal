shader_type spatial;
render_mode unshaded;
// 銅框八角吸頂燈。頂點色區分玻璃（白）與銅框（灰）；UV2 是相對燈中心的水平位移。
#include "res://src/visual/lamps.gdshaderinc"

uniform vec3 light_color : source_color = vec3(1.0);
uniform vec3 brass : source_color = vec3(0.62, 0.47, 0.24);
uniform float lamp_spacing = 3.0;
uniform float lamp_off_rate = 0.0;
uniform float flicker_rate = 0.0;
uniform float intensity = 1.0;
uniform float glass_radius = 0.18;

varying float power;
varying vec2 offset;

void vertex() {
	vec2 center = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz - UV2;
	power = lamp_power(floor(center / lamp_spacing), lamp_off_rate, flicker_rate, TIME);
	offset = UV2;
}

void fragment() {
	if (COLOR.r > 0.9) {
		float r = length(offset) / glass_radius;
		float angle = atan(offset.y, offset.x);
		// 放射狀銅條與一圈銅環
		float ribs = smoothstep(0.975, 0.995, abs(cos(angle * 4.0))) * step(0.3, r);
		float ring = 1.0 - smoothstep(0.025, 0.055, abs(r - 0.5));
		vec3 lit = light_color * intensity * (1.2 - 0.6 * r * r);
		vec3 glass = mix(light_color * 0.14, lit, power);
		ALBEDO = mix(glass, brass * (0.3 + 0.45 * power), max(ribs, ring));
	} else {
		ALBEDO = brass * light_color * (0.35 + 0.6 * power);
	}
}
