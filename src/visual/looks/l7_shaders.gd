extends RefCounted
## L7 用的 shader 程式碼（l7.gd 使用）。

## 插入共用表面 shader 的地面倒影：反射視線打到天花板的位置若在燈面內就亮起。
const GLOSS_CODE: String = """
uniform float gloss = 0.0;
uniform vec2 gloss_half = vec2(0.9, 0.3);

// 倒影的光路若穿過格線上的牆，就看不到那盞燈
float gloss_open(vec2 from, vec2 offset) {
	float open = 1.0;
	for (int axis = 0; axis < 2; axis++) {
		if (abs(offset[axis]) < 0.01) {
			continue;
		}
		float line = (floor(from[axis] / lamp_spacing) + step(0.0, offset[axis])) * lamp_spacing;
		for (int i = 0; i < 4; i++) {
			float t = (line - from[axis]) / offset[axis];
			if (t >= 1.0) {
				break;
			}
			open *= 1.0 - smoothstep(0.05, 0.18, textureLod(occlusion_map, (from + offset * t) / occlusion_size, 0.0).r);
			line += sign(offset[axis]) * lamp_spacing;
		}
	}
	return open;
}

float gloss_reflection(vec3 p, vec3 view, float height, vec2 local, float time) {
	float up = max(view.y, 0.08);
	float travel = (height - p.y) / up;
	vec2 offset = -view.xz * travel;
	vec2 hit = p.xz + offset;
	vec2 cell = floor(hit / lamp_spacing);
	vec2 d = abs(hit - (cell + 0.5) * lamp_spacing);
	// 越遠的倒影越糊
	float blur = 0.05 + travel * 0.025;
	vec2 inside = vec2(1.0) - smoothstep(gloss_half - blur, gloss_half + blur, d);
	float amount = inside.x * inside.y;
	if (amount <= 0.001) {
		return 0.0;
	}
	amount *= lamp_power(cell, lamp_off_rate, lamp_flicker_rate, time);
	if (occlusion_size > 0.0) {
		amount *= gloss_open(local, offset);
	}
	float fresnel = 0.12 + 0.88 * pow(1.0 - clamp(view.y, 0.0, 1.0), 3.0);
	return amount * fresnel * exp(-travel / 30.0);
}
"""

const GLOSS_CALL: String = """	if (gloss > 0.0 && world_normal.y > 0.5) {
		color += lamp_color * gloss * gloss_reflection(world_position, normalize(CAMERA_POSITION_WORLD - world_position), height, local_position.xz, TIME);
	}
"""

## 垂直面上的布簾：下摺淺、上摺深，頂端一段是透氣網。
const CURTAIN_CALL: String = """	if (abs(world_normal.y) < 0.5) {
		float along = abs(world_normal.x) > 0.5 ? world_position.z : world_position.x;
		float fold = cos(along * 52.36) + 0.45 * cos(along * 21.0 + 1.7);
		color *= 1.0 + 0.11 * fold * mix(0.3, 1.0, smoothstep(0.5, 1.2, world_position.y));
		float mesh_band = step(1.68, world_position.y) * step(world_position.y, 1.98);
		float holes = step(0.35, fract(along * 40.0)) * step(0.35, fract(world_position.y * 40.0));
		// 網眼小於像素時改用平均值，免得遠處閃爍
		holes = mix(holes, 0.42, clamp(fwidth(along) * 80.0 - 0.6, 0.0, 1.0));
		color = mix(color, color * (1.18 - 0.36 * holes), mesh_band);
	}
"""

const FIXTURE_CODE: String = """
shader_type spatial;
render_mode unshaded;
#include "res://src/visual/lamps.gdshaderinc"

uniform vec3 light_color : source_color = vec3(1.0);
uniform float lamp_spacing = 3.0;
uniform float lamp_off_rate = 0.0;
uniform float flicker_rate = 0.0;
uniform float intensity = 1.0;
uniform vec2 half_size = vec2(0.9, 0.3);

varying float power;
varying vec2 panel;

void vertex() {
	vec2 center = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz - UV2;
	power = lamp_power(floor(center / lamp_spacing), lamp_off_rate, flicker_rate, TIME);
	panel = UV2;
}

void fragment() {
	if (COLOR.r > 0.9) {
		// 兩支長燈管透過霧面蓋板
		float tube = exp(-pow((abs(panel.y) - 0.13) / 0.065, 2.0)) * (1.0 - smoothstep(half_size.x - 0.14, half_size.x - 0.05, abs(panel.x)));
		vec3 lit = light_color * intensity * (0.68 + 0.5 * tube);
		vec3 unlit = light_color * (0.2 - 0.07 * tube);
		ALBEDO = mix(unlit, lit, power);
	} else {
		ALBEDO = COLOR.rgb * light_color * (0.35 + 0.65 * power);
	}
}
"""

## 水面：淺淺一層暗綠的靜水，映出燈具。
const WATER_CODE: String = """
shader_type spatial;
render_mode blend_mix, diffuse_lambert, specular_disabled;
#include "res://src/visual/lamps.gdshaderinc"

uniform vec3 water_color : source_color = vec3(0.08, 0.15, 0.12);
uniform vec3 lamp_color : source_color = vec3(1.0);
uniform float lamp_spacing = 3.0;
uniform float lamp_off_rate = 0.0;
uniform float flicker_rate = 0.0;
uniform float ceiling_height = 2.8;
uniform vec2 half_size = vec2(0.9, 0.3);

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 view = normalize(CAMERA_POSITION_WORLD - world_position);
	if (abs(world_normal.y) < 0.5) {
		ALBEDO = water_color;
		ALPHA = 0.8;
	} else {
		vec2 p = world_position.xz;
		float t = TIME * 0.35;
		vec2 slope = vec2(
			sin(p.x * 2.1 + p.y * 0.8 + t) + 0.5 * sin(p.y * 5.3 - t * 1.6),
			sin(p.y * 1.7 - p.x * 1.2 + t * 1.3) + 0.5 * sin(p.x * 6.1 + t)) * 0.009;
		vec3 normal = normalize(vec3(slope.x, 1.0, slope.y));
		float fresnel = 0.04 + 0.96 * pow(1.0 - clamp(dot(view, normal), 0.0, 1.0), 4.0);
		vec3 mirrored = reflect(-view, normal);
		float travel = (ceiling_height - world_position.y) / max(mirrored.y, 0.05);
		vec2 hit = p + mirrored.xz * travel;
		vec2 cell = floor(hit / lamp_spacing);
		vec2 d = abs(hit - (cell + 0.5) * lamp_spacing);
		float soft = 0.04 + travel * 0.012;
		vec2 inside = vec2(1.0) - smoothstep(half_size - soft, half_size + soft, d);
		float lamp = inside.x * inside.y * lamp_power(cell, lamp_off_rate, flicker_rate, TIME);
		lamp *= exp(-travel / 25.0) * clamp(fresnel * 3.0, 0.45, 0.9);
		float alpha = clamp(mix(0.76, 0.96, fresnel) + lamp, 0.0, 1.0);
		ALBEDO = mix(water_color, vec3(0.45, 0.55, 0.52), fresnel);
		EMISSION = lamp_color * lamp / alpha;
		ALPHA = alpha;
	}
	ROUGHNESS = 1.0;
}
"""
