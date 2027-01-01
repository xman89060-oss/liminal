shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// 用世界座標投影貼圖，牆、地、天花板網格不需要 UV。
// 燈光、污漬、鏡頭效果預設關閉，由各世界的 looks 檔開啟。
#include "res://src/visual/lamps.gdshaderinc"
#include "res://src/visual/relief.gdshaderinc"

// 貼圖存「明暗倍率 / 1.5」（look_textures.gd 的 RANGE）。
// Compatibility 渲染器讓自訂 shader 直接以 sRGB 值運算，所以乘回 1.5 即可。
const float SHADE_GAIN = 1.5;
// occlusion_map 的 G 通道 = 天花板高度 / CEILING_RANGE（與 occlusion_map.gd 一致）
const float CEILING_RANGE = 16.0;

uniform sampler2D albedo_texture : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float tile_meters = 2.0;
uniform vec3 tint : source_color = vec3(1.0);
// 牆腳變暗的程度，假的環境遮蔽
uniform float foot_shade = 0.3;

// RoomBuilder 為每個 chunk 的網格設定。R = 牆體占比，用來做接觸陰影。
uniform sampler2D occlusion_map : hint_default_black, repeat_disable, filter_linear_mipmap;
uniform float occlusion_size = 0.0;
uniform float occlusion_strength = 0.55;

group_uniforms lamps;
uniform float lamp_strength = 0.0;
uniform float lamp_spacing = 4.0;
uniform float lamp_height = 2.8;
uniform float lamp_off_rate = 0.0;
uniform float lamp_flicker_rate = 0.0;
uniform vec3 lamp_color : source_color = vec3(1.0);
// 沒有燈照到時的亮度與色偏
uniform float fill_light = 1.0;
uniform vec3 shadow_tint : source_color = vec3(1.0);

group_uniforms weathering;
uniform sampler2D grime_map : hint_default_black, repeat_enable, filter_linear_mipmap;
uniform float grime_strength = 0.0;
// 污漬大小的倍率
uniform float grime_scale = 1.0;
// 潮濕處的反光
uniform float sheen = 0.0;

group_uniforms camera;
// 暗角與底片顆粒
uniform float film = 0.0;

varying vec3 world_position;
varying vec3 world_normal;
varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

// x = 四盞最近頂燈的漫射光總量，y = 地面積水的反光，z = 一般的反光。
// bumped 是加上凹凸後的法線；toward 傳回光主要的來向。
vec3 lamp_light(vec3 p, vec3 n, vec3 bumped, vec3 view, float height, float time, out vec3 toward) {
	float s = lamp_spacing;
	float spread = s * s * 0.2;
	bool rounded = object_light > 0.5;
	// 牆面只取正面那一側的燈；圓面用這個偏移會換組換出接縫，所以不偏
	vec2 base = floor((p.xz + (rounded ? vec2(0.0) : n.xz * s * 0.5)) / s - 0.5);
	vec3 result = vec3(0.0);
	toward = vec3(0.0);
	for (int i = 0; i < 4; i++) {
		vec2 cell = base + vec2(float(i % 2), float(i / 2));
		vec2 d = (cell + 0.5) * s - p.xz;
		// 視窗函數讓燈在換組時貢獻剛好為零，不會出現接縫
		vec2 window = max(vec2(0.0), 1.0 - d * d / (s * s));
		window *= window;
		vec3 to_lamp = normalize(vec3(d.x, max(height - p.y, 0.1), d.y));
		float amount;
		float glint = 0.0;
		float reach = window.x * window.y;
		if (rounded) {
			amount = 1.6 * exp(-dot(d, d) / spread) * (0.35 + 0.65 * max(dot(n, to_lamp) * 0.8 + 0.2, 0.0)) * (window.x + window.y - reach);
		} else if (n.y > 0.5) {
			amount = exp(-dot(d, d) / spread) * (0.4 + 0.6 * to_lamp.y) * reach;
			glint = pow(max(normalize(to_lamp + view).y, 0.0), 60.0) * reach;
		} else if (n.y < -0.5) {
			// 天花板只有燈框周圍的光暈與反射光
			amount = (exp(-dot(d, d) / 1.1) * 0.7 + exp(-dot(d, d) / spread) * 0.55) * reach;
			to_lamp = normalize(vec3(d.x, -0.4, d.y));
		} else {
			float front = dot(d, n.xz);
			vec2 along = d - n.xz * front;
			float rise = height - p.y;
			float facing = front / max(length(vec3(front, rise, length(along))), 0.1);
			reach = (abs(n.x) > 0.5 ? window.y : window.x) * step(0.0, front) * step(front, s);
			amount = exp(-dot(along, along) / spread) * reach;
			amount *= 1.0 / (1.0 + 0.06 * front * front);
			amount *= (0.6 + 0.8 * max(facing, 0.0)) / (1.0 + 0.12 * rise * rise);
		}
		if (amount + glint > 0.001) {
			float power = lamp_power(cell, lamp_off_rate, lamp_flicker_rate, time);
			float spec = 0.0;
			if (specular_amount > 0.0) {
				spec = pow(max(dot(bumped, normalize(to_lamp + view)), 0.0), specular_power) * reach;
			}
			result += vec3(amount, glint, spec) * power;
			toward += to_lamp * amount * power;
		}
	}
	return result;
}

// 圓面上依法線混合三個方向的投影，貼圖才不會在 45 度處接不起來
float blend_grime(vec3 p, vec3 weight, float scale) {
	return dot(weight, vec3(
		texture(grime_map, p.zy / scale).r,
		texture(grime_map, p.xz / scale).r,
		texture(grime_map, p.xy / scale).r));
}

void fragment() {
	// 內插後的法線長度不是 1（平滑法線的圓管在面中央會偏短）
	vec3 normal = normalize(world_normal);
	vec3 facing = abs(normal);
	bool is_wall = facing.y <= 0.5;
	vec2 plane = vec2(world_position.x, -world_position.y);
	if (!is_wall) {
		plane = world_position.xz;
	} else if (facing.x > 0.5) {
		plane = vec2(world_position.z, -world_position.y);
	}
	// 東西向的面 0.82、南北向 0.94、水平 1.0，斜面介於其間
	float shade = dot(facing * facing, vec3(0.82, 1.0, 0.94));
	bool rounded = object_light > 0.5;
	vec3 texel = texture(albedo_texture, plane / tile_meters).rgb;
	vec3 weight = facing * facing * facing * facing;
	weight /= weight.x + weight.y + weight.z;
	if (rounded && max(facing.x, max(facing.y, facing.z)) < 0.99) {
		texel = texture(albedo_texture, vec2(world_position.z, -world_position.y) / tile_meters).rgb * weight.x
			+ texture(albedo_texture, world_position.xz / tile_meters).rgb * weight.y
			+ texture(albedo_texture, vec2(world_position.x, -world_position.y) / tile_meters).rgb * weight.z;
	}
	vec3 color = texel * tint * SHADE_GAIN;
	if (overlay > 0.0) {
		color *= mix(vec3(1.0), texture(overlay_map, plane / map_meters).rgb * SHADE_GAIN, overlay);
	}

	// 凹凸
	vec2 slope = vec2(0.0);
	if (relief_strength > 0.0 && !rounded) {
		float here = dot(texel, vec3(0.333));
		vec2 uv = plane / tile_meters;
		slope = vec2(
			dot(texture(albedo_texture, uv + vec2(RELIEF_STEP, 0.0)).rgb, vec3(0.333)) - here,
			dot(texture(albedo_texture, uv + vec2(0.0, RELIEF_STEP)).rgb, vec3(0.333)) - here) * relief_strength;
	}
	slope += (texture(detail_map, plane / DETAIL_METERS).rg * 2.0 - 1.0) * detail_strength;
	float shine_scale = 1.0;
	if (map_normal > 0.0 || map_rough > 0.0) {
		vec3 scanned = texture(surface_map, plane / map_meters).rgb;
		// 圓面的投影方向會變，掃描法線只用在平面上
		if (!rounded) {
			slope += scan_slope(scanned.rg) * map_normal;
		}
		shine_scale = scan_shine(scanned.b);
	}
	vec3 bumped = bump_normal(normal, slope);

	// 接觸陰影與天花板高度
	float height = lamp_height;
	float occlusion = 1.0;
	if (occlusion_size > 0.0) {
		vec2 offset = is_wall || rounded ? normal.xz * 0.5 : vec2(0.0);
		vec2 map_uv = (local_position.xz + offset) / occlusion_size;
		vec2 sharp = textureLod(occlusion_map, map_uv, 0.0).rg;
		float solid = 0.5 * (sharp.r + textureLod(occlusion_map, map_uv, 1.0).r);
		occlusion = 1.0 - occlusion_strength * smoothstep(0.0, 0.4, solid);
		float ceiling = sharp.g * CEILING_RANGE;
		if (ceiling > 0.5) {
			height = ceiling;
		}
		if (is_wall && !rounded) {
			occlusion *= 1.0 - foot_shade * 0.8 * (1.0 - smoothstep(0.0, 0.45, height - world_position.y));
		}
	}
	if (is_wall || rounded) {
		occlusion *= 1.0 - foot_shade * (1.0 - smoothstep(0.0, 0.6, abs(world_position.y)));
	}

	// 污漬、水痕、潮濕
	float wet = 0.0;
	// 打散污漬的邊緣，免得像貼上去的色塊
	float ragged = 0.0;
	if (grime_strength > 0.0) {
		ragged = texture(grime_map, (plane + vec2(world_position.y * 0.3)) / 0.8).r - 0.5;
		if (rounded) {
			color *= 1.0 - grime_strength * 0.35 * smoothstep(0.35, 0.75, blend_grime(world_position, weight, 1.3) + ragged * 0.25);
		} else if (!is_wall && normal.y > 0.0) {
			float blotch = texture(grime_map, world_position.xz / (11.0 * grime_scale)).r + ragged * 0.06;
			wet = smoothstep(0.58, 0.76, blotch);
			color *= 1.0 - grime_strength * (0.28 * wet + 0.14 * smoothstep(0.35, 0.65, texture(grime_map, world_position.zx / (3.7 * grime_scale)).r));
		} else if (!is_wall) {
			vec2 tile = floor(world_position.xz / (tile_meters * 0.5));
			color *= 0.93 + 0.12 * hash12(tile);
			float blotch = texture(grime_map, world_position.xz / (7.3 * grime_scale)).r + ragged * 0.07;
			float stain = smoothstep(0.71, 0.79, blotch) * (0.75 + ragged);
			float rim = stain * (1.0 - smoothstep(0.77, 0.83, blotch));
			color *= mix(vec3(1.0), vec3(0.8, 0.7, 0.5), grime_strength * (0.35 * stain + 0.45 * rim));
		} else {
			vec2 side = vec2(plane.x, world_position.y);
			float broad = texture(grime_map, side / 9.0).r;
			float streak = texture(grime_map, side * vec2(0.45, 0.07)).r;
			float damp = (1.0 - smoothstep(0.1, 0.25 + broad * 1.1, world_position.y)) * smoothstep(0.3, 0.7, broad);
			float stain = max(damp, 0.6 * smoothstep(0.62, 0.85, streak) * smoothstep(0.5, 0.75, broad));
			color *= mix(vec3(1.0), vec3(0.7, 0.63, 0.47), grime_strength * stain);
			color *= 1.0 + grime_strength * (broad - 0.5) * 0.35;
		}
	}

	// 頂燈
	if (lamp_strength > 0.0) {
		vec3 view = normalize(CAMERA_POSITION_WORLD - world_position);
		vec3 toward;
		vec3 lit = lamp_light(world_position, normal, bumped, view, height, TIME, toward);
		float amount = lamp_strength * lit.x;
		color *= mix(shadow_tint, lamp_color, clamp(amount, 0.0, 1.0)) * (fill_light + amount);
		color *= relief_shade(normal, bumped, toward);
		color += lamp_color * (sheen * wet * lit.y);
		float polished = mix(1.0, 0.25 + 1.5 * smoothstep(0.35, 0.7, texture(grime_map, (plane + 3.1) / 2.3).r), specular_variation);
		color += lamp_color * (specular_amount * polished * shine_scale * lit.z);
		shade = mix(1.0, shade, 0.6);
	}
	color *= shade * occlusion;

	if (film > 0.0) {
		float edge = length((SCREEN_UV - 0.5) * vec2(1.0, 0.85));
		color *= 1.0 - film * 0.55 * smoothstep(0.25, 0.75, edge);
		color *= 1.0 + film * 0.16 * (hash12(FRAGCOORD.xy + fract(TIME) * 193.0) - 0.5);
	}
	ALBEDO = color;
	ROUGHNESS = 1.0;
}
