shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// L2 管線層：潮濕混凝土、鏽蝕鐵管、地上的積水。cell 小於 3 m 的世界燈具只放在
// 棋盤格上，燈光計算要跟著做，所以不能沿用 surface.gdshader。
#include "res://src/visual/lamps.gdshaderinc"

// 與 look_textures.gd 的 RANGE、occlusion_map.gd 的 CEILING_RANGE 一致
const float SHADE_GAIN = 1.5;
const float CEILING_RANGE = 16.0;
// 與 l2.gd 的 Kind 一致
const int WALL = 0;
const int FLOOR = 1;
const int CEILING = 2;
const int PIPE = 3;
const int PAINT = 4;
// 牆面下半截舊漆的高度
const float DADO = 1.1;
// 鏽的顏色（乘上貼圖明暗）
const vec3 RUST = vec3(0.23, 0.14, 0.085);

uniform sampler2D albedo_texture : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float tile_meters = 2.4;
uniform vec3 tint : source_color = vec3(1.0);
uniform int kind = 0;
uniform sampler2D grime_map : hint_default_black, repeat_enable, filter_linear_mipmap;
// RoomBuilder 為每個 chunk 的網格設定
uniform sampler2D occlusion_map : hint_default_black, repeat_disable, filter_linear_mipmap;
uniform float occlusion_size = 0.0;
uniform float gloss = 0.0;
uniform float gloss_power = 30.0;

group_uniforms lamps;
uniform float lamp_spacing = 2.5;
uniform float lamp_height = 2.4;
uniform float lamp_off_rate = 0.0;
uniform float lamp_flicker_rate = 0.0;
uniform vec3 lamp_color : source_color = vec3(1.0, 0.7, 0.4);
uniform float lamp_strength = 2.0;
uniform float fill_light = 0.2;
uniform vec3 shadow_tint : source_color = vec3(1.0);

varying vec3 world_position;
varying vec3 world_normal;
varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

// 棋盤格上的燈，在轉 45 度的座標中是整數方格
vec2 to_lattice(vec2 xz) {
	vec2 g = xz / lamp_spacing - 0.5;
	return vec2(g.x + g.y, g.x - g.y) * 0.5;
}

vec2 lamp_cell(vec2 ab) {
	return vec2(ab.x + ab.y, ab.x - ab.y);
}

// x = 最近四盞燈的漫射光總量，y = 反光
vec2 lamp_light(vec3 p, vec3 n, vec3 view, float height, float time) {
	float spread = lamp_spacing * lamp_spacing * 0.42;
	// 牆面只取正面那一側的燈
	vec2 sample_at = p.xz + n.xz * lamp_spacing * 0.5;
	vec2 base = floor(to_lattice(sample_at));
	vec2 result = vec2(0.0);
	for (int i = 0; i < 4; i++) {
		vec2 ab = base + vec2(float(i % 2), float(i / 2));
		vec2 cell = lamp_cell(ab);
		// 視窗函數讓燈在換組時貢獻剛好為零，不會出現接縫
		vec2 off = ab - to_lattice(sample_at);
		vec2 window = max(vec2(0.0), 1.0 - off * off);
		float weight = window.x * window.x * window.y * window.y;
		vec2 d = (cell + 0.5) * lamp_spacing - p.xz;
		vec3 to_lamp = normalize(vec3(d.x, max(height - p.y, 0.1), d.y));
		float amount;
		if (n.y > 0.5) {
			amount = exp(-dot(d, d) / spread) * (0.4 + 0.6 * to_lamp.y);
		} else if (n.y < -0.5) {
			amount = exp(-dot(d, d) / 0.5) * 0.6 + exp(-dot(d, d) / spread) * 0.2;
		} else {
			float front = dot(d, n.xz);
			vec2 along = d - n.xz * front;
			float rise = height - p.y;
			amount = exp(-dot(along, along) / spread) * step(0.0, front) / (1.0 + 0.12 * front * front);
			amount *= (0.6 + 0.8 * max(dot(n, to_lamp), 0.0)) / (1.0 + 0.2 * rise * rise);
		}
		float glint = pow(max(dot(n, normalize(to_lamp + view)), 0.0), gloss_power);
		float power = lamp_power(cell, lamp_off_rate, lamp_flicker_rate, time);
		result += vec2(amount, glint) * weight * power;
	}
	return result;
}

// 水面是鏡子：沿反射方向走到天花板高度，看那裡有沒有燈
float mirrored_lamp(vec3 p, vec3 view, vec2 ripple, float height, float time) {
	float rise = max(view.y, 0.08);
	vec2 hit = p.xz - view.xz * (height - p.y) / rise + ripple;
	vec2 cell = lamp_cell(floor(to_lattice(hit) + 0.5));
	vec2 d = abs(hit - (cell + 0.5) * lamp_spacing);
	float panel = (1.0 - smoothstep(0.3, 0.7, d.x)) * (1.0 - smoothstep(0.05, 0.4, d.y));
	return (0.9 * panel + 0.3 * exp(-dot(d, d) * 1.2)) * lamp_power(cell, lamp_off_rate, lamp_flicker_rate, time);
}

void fragment() {
	vec3 facing = abs(world_normal);
	bool is_wall = facing.y <= 0.5;
	vec2 plane = world_position.xz;
	float shade = 1.0;
	if (is_wall) {
		bool east_west = facing.x > 0.5;
		plane = vec2(east_west ? world_position.z : world_position.x, -world_position.y);
		shade = east_west ? 0.8 : 0.95;
	}
	vec3 color = texture(albedo_texture, plane / tile_meters).rgb * tint * SHADE_GAIN;

	float height = lamp_height;
	float occlusion = 1.0;
	if (occlusion_size > 0.0) {
		vec2 offset = is_wall ? world_normal.xz * 0.45 : vec2(0.0);
		vec2 map_uv = (local_position.xz + offset) / occlusion_size;
		vec2 sharp = textureLod(occlusion_map, map_uv, 0.0).rg;
		float solid = 0.5 * (sharp.r + textureLod(occlusion_map, map_uv, 1.0).r);
		occlusion = 1.0 - 0.65 * smoothstep(0.0, 0.4, solid);
		if (sharp.g * CEILING_RANGE > 0.5) {
			height = sharp.g * CEILING_RANGE;
		}
		if (is_wall) {
			occlusion *= 1.0 - 0.3 * (1.0 - smoothstep(0.0, 0.5, height - world_position.y));
		}
	}

	float wet = 0.0;
	float shine = gloss;
	if (kind == WALL && is_wall) {
		float peel = texture(grime_map, vec2(plane.x, world_position.y) / 3.1).r;
		if (world_position.y < DADO && peel < 0.6) {
			// 舊漆剝落處露出水泥
			color *= vec3(0.6, 0.74, 0.68);
			shine = 0.1;
		}
		if (abs(world_position.y - DADO) < 0.022 && peel < 0.56) {
			color *= vec3(2.1, 1.6, 0.55);
		}
		// 從天花板往下流的鏽水
		float streak = texture(grime_map, vec2(plane.x / 0.9, world_position.y / 11.0)).r;
		streak += 0.35 * (texture(grime_map, vec2(plane.x / 2.1, world_position.y / 2.3)).r - 0.5);
		float rust = smoothstep(0.6, 0.85, streak) * smoothstep(0.2, 1.0, world_position.y / height);
		color *= mix(vec3(1.0), vec3(0.82, 0.62, 0.45), rust);
		// 滲水的深色痕跡帶一點反光
		float leak = smoothstep(0.62, 0.7, texture(grime_map, vec2(plane.x / 2.6 + 0.37, world_position.y / 17.0)).r);
		color *= 1.0 - 0.42 * leak;
		shine = max(shine, leak * 0.3);
		color *= 1.0 - 0.45 * (1.0 - smoothstep(0.02, 0.1 + 0.3 * peel, world_position.y));
	} else if (kind == FLOOR && world_normal.y > 0.5) {
		float blotch = texture(grime_map, world_position.xz / 8.0).r;
		color *= 1.0 - 0.35 * smoothstep(0.45, 0.7, texture(grime_map, world_position.zx / 3.3).r);
		wet = smoothstep(0.57, 0.6, blotch);
		shine = max(shine, wet * 0.45);
		// 水窪外圍一圈潮濕的深色
		color *= 1.0 - 0.2 * smoothstep(0.47, 0.57, blotch) - 0.45 * wet;
	} else if (kind == CEILING) {
		color *= 1.0 - 0.45 * smoothstep(0.4, 0.72, texture(grime_map, world_position.xz / 5.0).r);
	} else if (kind == PIPE || kind == PAINT) {
		// 沿面的切線取樣，斜面（管子的側邊）上的鏽斑才不會被拉成條紋
		vec2 around = facing.y > 0.5 ? world_position.xz : vec2(dot(world_position.xz, normalize(vec2(-world_normal.z, world_normal.x))), world_position.y);
		float patchy = texture(grime_map, around / (kind == PIPE ? 1.9 : 1.1)).r;
		float rust = kind == PIPE ? smoothstep(0.46, 0.64, patchy) : 0.7 * smoothstep(0.73, 0.83, patchy);
		float grain = dot(texture(albedo_texture, plane / tile_meters).rgb, vec3(0.333)) * SHADE_GAIN;
		color = mix(color, RUST * grain, rust * 0.85);
		shine *= 1.0 - 0.75 * rust;
		color *= 1.0 - 0.35 * (1.0 - smoothstep(0.0, 0.3, world_position.y));
	}

	vec3 view = normalize(CAMERA_POSITION_WORLD - world_position);
	vec2 lit = lamp_light(world_position, world_normal, view, height, TIME);
	float amount = lamp_strength * lit.x;
	color *= mix(shadow_tint, lamp_color, clamp(amount * 1.3, 0.0, 1.0)) * (fill_light + amount);
	color += lamp_color * (shine * lit.y);
	color *= shade * occlusion;
	if (wet > 0.0) {
		// 天花板滴水造成的漣漪
		vec2 drip = floor(world_position.xz / 1.7);
		vec2 from_drip = world_position.xz - (drip + 0.25 + 0.5 * vec2(hash12(drip), hash12(drip + 31.0))) * 1.7;
		float radius = length(from_drip);
		float age = fract(TIME * 0.35 + hash12(drip + 7.0));
		float front = (radius - age * 0.9) * 9.0;
		float ring = sin(front * 5.0) * exp(-front * front) * (1.0 - age);
		vec2 ripple = from_drip / max(radius, 0.05) * ring * 0.25;
		// 水面不平，倒影邊緣跟著碎開
		ripple += (vec2(texture(grime_map, world_position.xz / 0.9).r, texture(grime_map, world_position.zx / 0.7).r) - 0.5) * 0.3;
		float fresnel = 0.3 + 0.7 * pow(1.0 - clamp(view.y, 0.0, 1.0), 3.0);
		color += lamp_color * wet * fresnel * (mirrored_lamp(world_position, view, ripple, height, TIME) + 0.11 * clamp(lit.x, 0.0, 1.0));
	}

	// 暗角與底片顆粒
	float edge = length((SCREEN_UV - 0.5) * vec2(1.0, 0.85));
	color *= 1.0 - 0.6 * smoothstep(0.2, 0.72, edge);
	color *= 1.0 + 0.16 * (hash12(FRAGCOORD.xy + fract(TIME) * 193.0) - 0.5);
	ALBEDO = color;
	ROUGHNESS = 1.0;
}
