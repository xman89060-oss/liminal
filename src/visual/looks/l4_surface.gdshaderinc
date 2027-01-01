// L4 旅館：牆面分層（踢腳、護牆板、腰線、壁紙、天花線板）、門框與壁燈。
// 由 l4.gd 插進 surface.gdshader，所以可以直接用那邊的 grime_map、lamp_*、hash12。

uniform float l4_trimwork = 0.0;
uniform vec3 l4_wood : source_color = vec3(0.23, 0.14, 0.09);
uniform vec3 l4_brass : source_color = vec3(0.62, 0.47, 0.24);
uniform vec3 l4_plaster : source_color = vec3(0.8, 0.72, 0.58);
uniform float l4_sconce_strength = 0.0;
uniform float l4_sconce_off_rate = 0.0;
// 木紋的掃描材質
uniform sampler2D l4_wood_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;

const float L4_DOOR_HEIGHT = 2.1;
const float L4_SCONCE_SPACING = 6.0;
// 離格線的距離：避開 0.15 m 寬的牆端面與門洞
const float L4_SCONCE_OFFSET = 0.45;
const float L4_SCONCE_Y = 1.7;

// 抗鋸齒的色帶：v 落在 from～to 之間為 1
float l4_band(float v, float from, float to, float aa) {
	return smoothstep(from - aa, from + aa, v) - smoothstep(to - aa, to + aa, v);
}

vec3 l4_grain(float u, float y) {
	// 掃描圖的木紋是橫的，轉 90 度讓牆板是直紋
	return l4_wood * texture(l4_wood_map, vec2(y, u) / 1.2).rgb * SHADE_GAIN;
}

// 牆面由下而上：踢腳、護牆板、腰線、壁紙、天花線板
vec3 l4_layers(vec3 paper, float u, float y, float top) {
	float aa = max(fwidth(y), 0.002);
	float au = max(fwidth(u), 0.002);
	vec3 wood = l4_grain(u, y);
	// 護牆板上的凸框，每 0.75 m 一片
	float half_width = 0.29 - abs(fract(u / 0.75) - 0.5) * 0.75;
	float half_height = 0.27 - abs(y - 0.48);
	float inset = min(half_width, half_height);
	float ring = l4_band(inset, 0.0, 0.035, max(aa, au));
	float bevel = half_height < half_width ? (y > 0.48 ? 1.55 : 0.45) : 0.8;
	vec3 lower = wood * mix(1.0, bevel, ring);
	lower *= mix(1.0, 1.12, smoothstep(0.035 - aa, 0.035 + aa, inset));
	// 踢腳
	lower *= mix(1.0, 0.6, 1.0 - smoothstep(0.11 - aa, 0.11 + aa, y));
	lower *= 1.0 + 0.6 * l4_band(y, 0.095, 0.11, aa);
	// 腰線：上緣受光、下方投影
	lower *= 1.0 - 0.5 * l4_band(y, 0.84, 0.87, aa);
	lower = mix(lower, wood * 1.25, l4_band(y, 0.87, 0.95, aa));
	lower *= 1.0 + 0.7 * l4_band(y, 0.93, 0.95, aa);
	vec3 result = mix(lower, paper, smoothstep(0.95 - aa, 0.95 + aa, y));
	result = mix(result, l4_brass, l4_band(y, 0.975, 0.99, aa) * 0.8);
	// 天花線板
	float down = top - y;
	float crown = 1.0 - smoothstep(0.15 - aa, 0.15 + aa, down);
	vec3 moulding = l4_plaster * 0.9;
	moulding *= 1.0 - 0.4 * l4_band(down, 0.05, 0.065, aa) - 0.45 * l4_band(down, 0.135, 0.15, aa);
	moulding *= 1.0 + 0.18 * l4_band(down, 0.065, 0.1, aa);
	result *= 1.0 - 0.3 * l4_band(down, 0.15, 0.21, 0.02);
	return mix(result, moulding, crown);
}

// 門洞的側板與門楣底面包木框。門寬 1.2 m，側板固定在 cell 的 0.3 與 0.7。
bool l4_is_door_frame(vec3 p, vec3 n) {
	if (n.y < -0.5) {
		return abs(p.y - L4_DOOR_HEIGHT) < 0.01;
	}
	if (p.y > L4_DOOR_HEIGHT || n.y > 0.5) {
		return false;
	}
	bool along_x = abs(n.x) > 0.5;
	float q = fract((along_x ? p.x : p.z) / lamp_spacing);
	float facing = along_x ? n.x : n.z;
	return abs(q - (facing > 0.0 ? 0.3 : 0.7)) < 0.005;
}

// 只畫在對齊格線的正面牆上
bool l4_is_main_face(vec3 p, vec3 n) {
	if (abs(n.y) > 0.05) {
		return false;
	}
	float q = fract((abs(n.x) > 0.5 ? p.x : p.z) / lamp_spacing);
	return abs(min(q, 1.0 - q) - 0.025) < 0.006;
}

// rgb = 燈罩與銅座的顏色，a = 覆蓋率；glow 是打在牆上的光
vec4 l4_sconce(float u, float y, vec3 p, vec3 n, float time, out float glow) {
	// 第幾盞、離燈中心多遠（每盞在格線旁 L4_SCONCE_OFFSET 處）
	float along = (u - L4_SCONCE_OFFSET) / L4_SCONCE_SPACING + 0.5;
	float du = (fract(along) - 0.5) * L4_SCONCE_SPACING;
	float id = hash12(vec2(floor(along), floor(dot(p.xz, abs(n.xz)) * 7.0) + n.x * 3.0 + n.z * 5.0));
	float power = 1.0;
	if (id < l4_sconce_off_rate) {
		power = 0.0;
	} else if (id > 1.0 - lamp_flicker_rate) {
		power = 1.0 - 0.7 * step(0.6, hash12(vec2(floor(time * 9.0), id * 311.0)));
	}
	float dy = y - L4_SCONCE_Y;
	float aa = max(fwidth(u), fwidth(y)) + 0.001;
	// 上下兩道扇形光
	float reach = max(abs(dy) - 0.11, 0.0);
	float width = 0.09 + reach * 0.45;
	float fan = exp(-du * du / (width * width)) * exp(-reach * (dy > 0.0 ? 2.6 : 2.0));
	float halo = exp(-(du * du + dy * dy) / 0.22);
	glow = (fan * smoothstep(0.02, 0.14, abs(dy)) * 0.9 + halo * 0.45) * power;
	// 燈罩（上窄下寬）與銅座
	float taper = 0.085 - dy * 0.28;
	float shade = l4_band(dy, -0.09, 0.11, aa) * (1.0 - smoothstep(taper - aa, taper + aa, abs(du)));
	float plate = l4_band(dy, -0.2, -0.07, aa) * (1.0 - smoothstep(0.022 - aa, 0.022 + aa, abs(du)));
	float knob = 1.0 - smoothstep(0.035 - aa, 0.035 + aa, length(vec2(du, dy + 0.2)));
	float round_shade = 1.0 - 0.55 * pow(clamp(abs(du) / taper, 0.0, 1.0), 2.0);
	vec3 cloth = lamp_color * round_shade * mix(0.28, 1.35 - 0.9 * abs(dy + 0.02), power);
	float trim = l4_band(dy, -0.09, -0.072, aa) + l4_band(dy, 0.095, 0.11, aa);
	cloth = mix(cloth, l4_brass * (0.5 + 0.5 * power), clamp(trim, 0.0, 1.0));
	vec3 metal = l4_brass * (0.45 + 0.35 * power) * (1.0 - 12.0 * du);
	return vec4(mix(metal, cloth, shade), clamp(max(shade, max(plate, knob)), 0.0, 1.0));
}

// 上燈光前的底色：牆面分層、門框，或天花板的漏水痕
vec3 l4_albedo(vec3 color, vec2 plane, float height, bool is_wall, vec3 p, vec3 n, out bool frame) {
	frame = false;
	if (l4_trimwork > 0.5) {
		frame = l4_is_door_frame(p, n);
		if (frame) {
			// 木紋沿面的水平方向取樣才是直紋
			float along = n.y < -0.5 ? p.x + p.z : (abs(n.x) > 0.5 ? p.z : p.x);
			return l4_grain(along, p.y) * (n.y < -0.5 ? 0.9 : 1.1);
		}
		// 傾斜的面是「出口世界」線索的牆面碎片，要保留壁紙本身
		if (is_wall && abs(n.y) < 0.05) {
			return l4_layers(color, plane.x, p.y, height);
		}
	} else if (!is_wall && n.y < 0.0) {
		float blotch = texture(grime_map, p.xz / 8.6).r;
		float stain = smoothstep(0.72, 0.8, blotch);
		float rim = stain * (1.0 - smoothstep(0.8, 0.84, blotch));
		color *= mix(vec3(1.0), vec3(0.8, 0.69, 0.5), 0.2 * stain + 0.22 * rim);
	}
	return color;
}

// 上完燈光後加上壁燈與它打在牆上的光
vec3 l4_sconces(vec3 color, vec3 base, float u, float height, bool is_wall, vec3 p, vec3 n, float time) {
	if (l4_sconce_strength <= 0.0 || !is_wall || height - p.y <= 0.2 || !l4_is_main_face(p, n)) {
		return color;
	}
	float glow;
	vec4 sconce = l4_sconce(u, p.y, p, n, time, glow);
	color += base * lamp_color * glow * l4_sconce_strength;
	return mix(color, sconce.rgb, sconce.a);
}
