shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// L2 管線層：潮濕混凝土、鏽蝕鐵管、地上的積水。cell 小於 3 m 的世界燈具只放在
// 棋盤格上，燈光計算要跟著做，所以不能沿用 surface.gdshader。
#include "res://src/visual/lamps.gdshaderinc"
#include "res://src/visual/relief.gdshaderinc"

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

// x = 最近四盞燈的漫射光總量，y = 反光；toward 傳回光主要的來向
vec2 lamp_light(vec3 p, vec3 n, vec3 bumped, vec3 view, float height, float time, out vec3 toward) {
	float spread = lamp_spacing * lamp_spacing * 0.42;
	bool rounded = object_light > 0.5;
	// 牆面只取正面那一側的燈；圓面用這個偏移會換組換出接縫，所以不偏
	vec2 sample_at = p.xz + (rounded ? vec2(0.0) : n.xz * lamp_spacing * 0.5);
	vec2 base = floor(to_lattice(sample_at));
	vec2 result = vec2(0.0);
	toward = vec3(0.0);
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
		if (rounded) {
			amount = 1.3 * exp(-dot(d, d) / spread) * (0.2 + 0.8 * max(dot(n, to_lamp) * 0.8 + 0.2, 0.0));
		} else if (n.y > 0.5) {
			amount = exp(-dot(d, d) / spread) * (0.4 + 0.6 * to_lamp.y);
		} else if (n.y < -0.5) {
			amount = exp(-dot(d, d) / 0.5) * 0.6 + exp(-dot(d, d) / spread) * 0.2;
			to_lamp = normalize(vec3(d.x, -0.4, d.y));
		} else {
			float front = dot(d, n.xz);
			vec2 along = d - n.xz * front;
			float rise = height - p.y;
			amount = exp(-dot(along, along) / spread) * step(0.0, front) / (1.0 + 0.12 * front * front);
			amount *= (0.6 + 0.8 * max(dot(n, to_lamp), 0.0)) / (1.0 + 0.2 * rise * rise);
		}
		float glint = pow(max(dot(bumped, normalize(to_lamp + view)), 0.0), gloss_power);
		float power = lamp_power(cell, lamp_off_rate, lamp_flicker_rate, time);
		result += vec2(amount, glint) * weight * power;
		toward += to_lamp * amount * weight * power;
	}
	return result;
}

// 圓面上依法線混合三個方向的投影，鏽斑才不會被拉成條紋
float blend_grime(vec3 p, vec3 weight, float scale) {
	return dot(weight, vec3(
		texture(grime_map, p.zy / scale).r,
		texture(grime_map, p.xz / scale).r,
		texture(grime_map, p.xy / scale).r));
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
	// 內插後的法線長度不是 1（平滑法線的圓管在面中央會偏短）
	vec3 normal = normalize(world_normal);
	vec3 facing = abs(normal);
	bool is_wall = facing.y <= 0.5;
	vec2 plane = world_position.xz;
	if (is_wall) {
		plane = vec2(facing.x > 0.5 ? world_position.z : world_position.x, -world_position.y);
	}
	// 東西向的面 0.8、南北向 0.95、水平 1.0，斜面介於其間
	float shade = dot(facing * facing, vec3(0.8, 1.0, 0.95));
	bool rounded = object_light > 0.5;
	vec3 weight = facing * facing * facing * facing;
	weight /= weight.x + weight.y + weight.z;
	vec3 texel = texture(albedo_texture, plane / tile_meters).rgb;
	if (rounded && max(facing.x, max(facing.y, facing.z)) < 0.99) {
		texel = texture(albedo_texture, vec2(world_position.z, -world_position.y) / tile_meters).rgb * weight.x
			+ texture(albedo_texture, world_position.xz / tile_meters).rgb * weight.y
			+ texture(albedo_texture, vec2(world_position.x, -world_position.y) / tile_meters).rgb * weight.z;
	}
	vec3 color = texel * tint * SHADE_GAIN;
	if (overlay > 0.0) {
		color *= mix(vec3(1.0), texture(overlay_map, plane / map_meters).rgb * SHADE_GAIN, overlay);
	}

	vec2 slope = vec2(0.0);
	if (relief_strength > 0.0 && !rounded) {
		float here = dot(texel, vec3(0.333));
		vec2 uv = plane / tile_meters;
		slope = vec2(
			dot(texture(albedo_texture, uv + vec2(RELIEF_STEP, 0.0)).rgb, vec3(0.333)) - here,
			dot(texture(albedo_texture, uv + vec2(0.0, RELIEF_STEP)).rgb, vec3(0.333)) - here) * relief_strength;
	}
	vec2 bumps = texture(detail_map, plane / DETAIL_METERS).rg * 2.0 - 1.0;
	float shine_scale = 1.0;
	if (map_normal > 0.0 || map_rough > 0.0) {
		vec3 scanned = texture(surface_map, plane / map_meters).rgb;
		if (!rounded) {
			slope += scan_slope(scanned.rg) * map_normal;
		}
		shine_scale = scan_shine(scanned.b);
	}
	// 鏽蝕處表面坑坑疤疤
	float pitted = 0.0;

	float height = lamp_height;
	float occlusion = 1.0;
	if (occlusion_size > 0.0) {
		vec2 offset = is_wall || rounded ? normal.xz * 0.45 : vec2(0.0);
		vec2 map_uv = (local_position.xz + offset) / occlusion_size;
		vec2 sharp = textureLod(occlusion_map, map_uv, 0.0).rg;
		float solid = 0.5 * (sharp.r + textureLod(occlusion_map, map_uv, 1.0).r);
		occlusion = 1.0 - 0.65 * smoothstep(0.0, 0.4, solid);
		if (sharp.g * CEILING_RANGE > 0.5) {
			height = sharp.g * CEILING_RANGE;
		}
		if (is_wall && !rounded) {
			occlusion *= 1.0 - 0.3 * (1.0 - smoothstep(0.0, 0.5, height - world_position.y));
		}
	}

	float wet = 0.0;
	float shine = gloss;
	// 打散污漬與剝落的邊緣，免得像貼上去的色塊
	float ragged = texture(grime_map, (plane + vec2(world_position.y * 0.3)) / 0.55).r - 0.5;
	if (kind == WALL && is_wall) {
		vec2 face = vec2(plane.x, world_position.y);
		float peel = texture(grime_map, face / 3.1).r + ragged * 0.14;
		float paint = (1.0 - smoothstep(0.585, 0.615, peel)) * (1.0 - step(DADO, world_position.y));
		if (paint > 0.0) {
			// 舊漆：剝落處露出水泥，快剝掉的邊緣先泛白
			color *= mix(vec3(1.0), vec3(0.6, 0.74, 0.68) * (1.0 + 0.35 * smoothstep(0.52, 0.6, peel)), paint);
			shine = mix(shine, 0.14, paint);
		}
		// 漆膜有厚度：上緣受光、下緣投影
		float above = texture(grime_map, (face + vec2(0.0, 0.018)) / 3.1).r + ragged * 0.14;
		float lip = (1.0 - smoothstep(0.585, 0.615, peel)) - (1.0 - smoothstep(0.585, 0.615, above));
		color *= 1.0 + 0.45 * lip * (1.0 - step(DADO, world_position.y));
		if (abs(world_position.y - DADO) < 0.022 && peel < 0.57) {
			color *= vec3(2.1, 1.6, 0.55);
		}
		// 從天花板往下流的鏽水
		float streak = texture(grime_map, vec2(plane.x / 0.9, world_position.y / 11.0)).r;
		streak += 0.35 * (texture(grime_map, vec2(plane.x / 2.1, world_position.y / 2.3)).r - 0.5) + ragged * 0.12;
		float rust = smoothstep(0.55, 0.88, streak) * smoothstep(0.2, 1.0, world_position.y / height);
		color *= mix(vec3(1.0), vec3(0.82, 0.62, 0.45), rust);
		// 滲水的深色痕跡帶一點反光
		float leak = smoothstep(0.6, 0.72, texture(grime_map, vec2(plane.x / 2.6 + 0.37, world_position.y / 17.0)).r + ragged * 0.06);
		color *= 1.0 - 0.4 * leak;
		shine = max(shine, leak * 0.35);
		color *= 1.0 - 0.45 * (1.0 - smoothstep(0.02, 0.1 + 0.3 * peel, world_position.y));
	} else if (kind == FLOOR && normal.y > 0.5) {
		float blotch = texture(grime_map, world_position.xz / 8.0).r + ragged * 0.09;
		color *= 1.0 - 0.35 * smoothstep(0.4, 0.75, texture(grime_map, world_position.zx / 3.3).r);
		wet = smoothstep(0.565, 0.61, blotch);
		shine = max(shine, wet * 0.45);
		// 水窪外圍一圈潮濕的深色
		color *= 1.0 - 0.2 * smoothstep(0.45, 0.58, blotch) - 0.42 * wet;
	} else if (kind == CEILING) {
		color *= 1.0 - 0.45 * smoothstep(0.38, 0.74, texture(grime_map, world_position.xz / 5.0).r + ragged * 0.08);
	} else if (kind == PIPE || kind == PAINT) {
		bool pipe = kind == PIPE;
		float broad = blend_grime(world_position, weight, pipe ? 1.9 : 1.3);
		float fine = blend_grime(world_position + 3.7, weight, 0.33);
		// 水氣聚在下側，鏽得比較兇
		float field = broad + (fine - 0.5) * 0.5 - 0.05 * normal.y;
		float halo = pipe ? smoothstep(0.38, 0.66, field) : 0.6 * smoothstep(0.58, 0.8, field);
		float core = pipe ? smoothstep(0.56, 0.72, field) : 0.7 * smoothstep(0.72, 0.84, field);
		float grain = dot(texel, vec3(0.333)) * SHADE_GAIN;
		// 先是暈開的黃褐色，中心才是起泡的鏽
		color *= mix(vec3(1.0), vec3(1.02, 0.74, 0.48), halo * 0.75);
		color = mix(color, RUST * grain * (0.55 + 0.9 * fine), core * 0.9);
		// 沿側面往下流的鏽水
		float run = blend_grime(vec3(world_position.x, world_position.y * 0.1, world_position.z), weight, 0.45);
		color *= mix(vec3(1.0), vec3(0.85, 0.66, 0.5), smoothstep(0.55, 0.75, run) * halo * (1.0 - facing.y));
		shine *= 1.0 - 0.85 * core - 0.3 * halo * (1.0 - core);
		pitted = core + 0.3 * halo;
		// 朝上的面積著灰，不反光
		float dust = smoothstep(0.45, 0.95, normal.y) * smoothstep(0.3, 0.7, broad + ragged * 0.4);
		color *= mix(vec3(1.0), vec3(0.66, 0.62, 0.56), dust);
		shine *= 1.0 - 0.6 * dust;
		color *= 1.0 - 0.35 * (1.0 - smoothstep(0.0, 0.3, world_position.y));
	}
	vec3 bumped = bump_normal(normal, slope + bumps * detail_strength * (1.0 + 2.5 * pitted));
	// 光澤不均
	shine *= 0.3 + 1.4 * smoothstep(0.35, 0.7, texture(grime_map, (plane + 3.1) / 1.7).r);

	vec3 view = normalize(CAMERA_POSITION_WORLD - world_position);
	vec3 toward;
	vec2 lit = lamp_light(world_position, normal, bumped, view, height, TIME, toward);
	float amount = lamp_strength * lit.x;
	color *= mix(shadow_tint, lamp_color, clamp(amount * 1.3, 0.0, 1.0)) * (fill_light + amount);
	color *= relief_shade(normal, bumped, toward);
	color += lamp_color * (shine * shine_scale * lit.y);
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
