shader_type spatial;
render_mode unshaded;
// 頂燈。頂點色區分燈面（白）與燈框（灰）；UV2 是頂點相對燈中心的水平位移，
// 用來找出燈所在的格子（不論是 MultiMesh 或合併網格）。
#include "res://src/visual/lamps.gdshaderinc"

uniform vec3 light_color : source_color = vec3(1.0);
uniform float lamp_spacing = 4.0;
uniform float lamp_off_rate = 0.0;
// 會閃爍的燈所占比例
uniform float flicker_rate = 0.0;
// 燈面亮度，大於 1 搭配色調映射會呈現過曝
uniform float intensity = 1.0;

varying float power;
varying vec2 panel;

void vertex() {
	vec2 center = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz - UV2;
	power = lamp_power(floor(center / lamp_spacing), lamp_off_rate, flicker_rate, TIME);
	panel = UV2;
}

void fragment() {
	if (COLOR.r > 0.9) {
		// 兩支燈管透過霧面蓋板
		float tube = exp(-pow((abs(panel.y) - 0.13) / 0.08, 2.0)) * (1.0 - smoothstep(0.45, 0.54, abs(panel.x)));
		vec3 lit = light_color * intensity * (0.7 + 0.45 * tube);
		vec3 unlit = light_color * (0.16 - 0.06 * tube);
		ALBEDO = mix(unlit, lit, power);
	} else {
		ALBEDO = COLOR.rgb * light_color * (0.35 + 0.65 * power);
	}
}
