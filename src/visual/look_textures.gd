extends RefCounted
## 用程式產生可無縫重複的材質貼圖。同樣的輸入永遠得到同樣的像素。

const SIZE: int = 128

## 圖樣名稱 -> 貼圖一次重複涵蓋的公尺數
const TILE_METERS: Dictionary = {
	"grain": 2.0,
	"wallpaper": 1.0,
	"carpet": 1.6,
	"ceiling_tiles": 1.2,
}


static func create(pattern: String, color: Color, seed_text: String) -> ImageTexture:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = seed_text.hash()
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = seed_text.hash() & 0x7fffffff
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.04
	var blotch: Image = noise.get_seamless_image(SIZE, SIZE)
	var data: PackedByteArray = PackedByteArray()
	data.resize(SIZE * SIZE * 3)
	var i: int = 0
	for y: int in SIZE:
		for x: int in SIZE:
			var shade: float = blotch.get_pixel(x, y).r - 0.5
			var factor: float = 1.0
			match pattern:
				"wallpaper":
					factor = _wallpaper(x, y) + shade * 0.1 + random.randf_range(-0.02, 0.02)
				"carpet":
					factor = 1.0 + shade * 0.3 + random.randf_range(-0.14, 0.14)
				"ceiling_tiles":
					factor = _ceiling_tiles(x, y) + shade * 0.05 + random.randf_range(-0.02, 0.02)
					if random.randf() < 0.07:
						factor -= 0.14
				_:
					factor = 1.0 + shade * 0.1 + random.randf_range(-0.03, 0.03)
			data[i] = clampi(roundi(color.r * factor * 255.0), 0, 255)
			data[i + 1] = clampi(roundi(color.g * factor * 255.0), 0, 255)
			data[i + 2] = clampi(roundi(color.b * factor * 255.0), 0, 255)
			i += 3
	var image: Image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGB8, data)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## 直條壁紙：深淺相間、條紋交界有細線，淺色條上有重複的小菱形。
static func _wallpaper(x: int, y: int) -> float:
	var stripe: int = x / 16
	var local_x: int = x % 16
	var factor: float = 1.0 if stripe % 2 == 0 else 0.93
	if local_x == 0:
		factor = 0.84
	elif stripe % 2 == 0 and absi(local_x - 8) + absi(y % 32 - 16) in [4, 5]:
		factor = 0.87
	return factor


## 2×2 片天花板礦纖板，片與片之間有凹縫。
static func _ceiling_tiles(x: int, y: int) -> float:
	var half: int = SIZE / 2
	if x % half < 2 or y % half < 2:
		return 0.7
	return 1.0 if (x / half + y / half) % 2 == 0 else 0.97
