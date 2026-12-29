// 表面的凹凸與光澤，surface.gdshader 與 looks/l2.gdshader 共用。
// 高度取自兩處：材質貼圖本身的明暗（接縫、孔洞是凹的），以及一張細顆粒法線圖。

group_uniforms relief;
// look_textures.gd 的 detail()
uniform sampler2D detail_map : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float detail_strength = 0.0;
uniform float relief_strength = 0.0;
// 乾燥表面的反光強度與集中度
uniform float specular_amount = 0.0;
uniform float specular_power = 24.0;
// 光澤不均的程度：有些地方磨亮了，有些地方是霧面。釉面這類均勻的材質調低
uniform float specular_variation = 0.85;
// 1 代表家具與管線：燈光與貼圖依法線連續變化，圓面上不會有硬邊
uniform float object_light = 0.0;
group_uniforms;

const float DETAIL_METERS = 0.9;
// 量貼圖坡度時的取樣間距（UV）
const float RELIEF_STEP = 0.006;

// slope 是沿貼圖 u、v 方向的坡度
vec3 bump_normal(vec3 n, vec2 slope) {
	vec3 a = abs(n);
	bool flat_face = a.y > max(a.x, a.z);
	vec3 t = !flat_face && a.x > a.z ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
	vec3 b = flat_face ? vec3(0.0, 0.0, 1.0) : vec3(0.0, -1.0, 0.0);
	return normalize(n - t * slope.x - b * slope.y);
}

// 朝向光源的一側變亮、背光側變暗。toward 是燈光主要的來向（可以是零向量）。
float relief_shade(vec3 n, vec3 bumped, vec3 toward) {
	vec3 key = normalize(toward + vec3(0.15, 0.3, 0.1));
	return clamp(1.0 + 1.2 * (dot(bumped, key) - dot(n, key)), 0.55, 1.45);
}
