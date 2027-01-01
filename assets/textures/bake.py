#!/usr/bin/env python3
"""把 Poly Haven 的 CC0 掃描材質轉成遊戲用的兩張圖（需要 numpy、Pillow）。

  <name>.webp    明暗與色差倍率 / 1.5（與 look_textures.gd 的 RANGE 一致），平均為 1，
                 所以顏色仍由 theme 決定
  <name>_n.webp  RG = 法線（OpenGL 方向）、B = 粗糙度（平均 0.5）

用法：python3 assets/textures/bake.py <原始檔目錄>
原始檔不進版本庫；目錄裡沒有的會自動下載。
"""
import pathlib
import sys
import time
import urllib.request

import numpy as np
from PIL import Image

BASE = "https://huggingface.co/datasets/hanshuo123i/polyhaven-textures-1k/resolve/main"
HERE = pathlib.Path(__file__).resolve().parent
ALBEDO_SIZE = 1024
NORMAL_SIZE = 512
RANGE = 1.5

# name: (Poly Haven id, 明暗起伏的標準差, 色差保留比例, 壓掉大塊明暗的比例, 法線坡度的標準差)
MATERIALS = {
    "wallpaper": ("decrepit_wallpaper", 0.06, 0.45, 0.5, 0.07),
    "carpet": ("curly_teddy_natural", 0.17, 0.3, 0.9, 0.42),
    "carpet_office": ("dirty_carpet", 0.2, 0.15, 0.9, 0.35),
    "concrete_wall": ("concrete_wall_008", 0.11, 0.6, 0.4, 0.12),
    "concrete_floor": ("concrete_floor_worn_02", 0.13, 0.6, 0.35, 0.14),
    "concrete_rough": ("concrete_floor_02", 0.17, 0.5, 0.3, 0.22),
    "concrete_plank": ("concrete_slab_wall_02", 0.13, 0.5, 0.2, 0.25),
    "rust": ("rust_coarse_01", 0.2, 0.55, 0.2, 0.2),
    "plaster": ("painted_plaster_wall", 0.035, 0.3, 0.7, 0.11),
    "stucco": ("white_stucco_02", 0.055, 0.3, 0.7, 0.18),
    "wood": ("dark_wood", 0.22, 0.8, 0.2, 0.08),
    "wood_floor": ("wood_floor_worn", 0.17, 0.7, 0.2, 0.12),
    "fabric": ("rough_linen", 0.1, 0.1, 0.9, 0.3),
    "lino": ("linoleum_brown", 0.06, 0.4, 0.6, 0.06),
}
LUMA = np.array([0.299, 0.587, 0.114])


def fetch(source: pathlib.Path, asset: str, kind: str) -> np.ndarray:
    path = source / f"{asset}_{kind}.jpg"
    if not path.exists():
        url = f"{BASE}/{asset}/{asset}_{kind}_1k.jpg"
        for attempt in range(8):
            try:
                urllib.request.urlretrieve(url, path)
                break
            except urllib.error.HTTPError as error:
                if error.code != 429 or attempt == 7:
                    raise
                time.sleep(75)
    return np.asarray(Image.open(path).convert("RGB"), dtype=np.float64) / 255.0


def blur(values: np.ndarray, sigma: float) -> np.ndarray:
    """頻域高斯模糊，邊緣自然相接。"""
    fy = np.fft.fftfreq(values.shape[0])[:, None]
    fx = np.fft.rfftfreq(values.shape[1])[None, :]
    gain = np.exp(-2.0 * (np.pi * sigma) ** 2 * (fx * fx + fy * fy))
    return np.fft.irfft2(np.fft.rfft2(values) * gain, s=values.shape)


def albedo(color: np.ndarray, occlusion: np.ndarray, contrast: float, chroma: float, flatten: float) -> Image.Image:
    rel = color * (0.5 + 0.5 * occlusion[..., None])
    rel /= rel.mean(axis=(0, 1))
    light = rel @ LUMA
    # 大塊明暗會讓重複很明顯
    low = np.maximum(blur(light, rel.shape[0] / 12.0), 0.05)
    rel *= ((light.mean() / low) ** flatten)[..., None]
    light = rel @ LUMA
    rel = light[..., None] + (rel - light[..., None]) * chroma
    gain = contrast / max(light.std(), 1e-4)
    factor = 1.0 + (rel - light.mean()) * gain
    factor = np.clip(factor, 0.15, RANGE)
    factor /= factor.mean(axis=(0, 1))
    stored = np.clip(factor / RANGE * 255.0 + 0.5, 0, 255).astype(np.uint8)
    return Image.fromarray(stored).resize((ALBEDO_SIZE, ALBEDO_SIZE), Image.LANCZOS)


def surface(normal: np.ndarray, roughness: np.ndarray, slope: float) -> Image.Image:
    size = (NORMAL_SIZE, NORMAL_SIZE)
    data = np.stack([normal[..., 0], normal[..., 1], roughness], axis=-1)
    small = np.asarray(Image.fromarray((data * 255.0).astype(np.uint8)).resize(size, Image.BOX), dtype=np.float64) / 255.0
    xy = small[..., :2] * 2.0 - 1.0
    z = np.sqrt(np.maximum(1.0 - (xy * xy).sum(axis=-1), 0.1))
    tilt = xy / z[..., None]
    tilt -= tilt.mean(axis=(0, 1))
    tilt *= slope / max(tilt.std(), 1e-4)
    packed = tilt / np.sqrt(1.0 + (tilt * tilt).sum(axis=-1))[..., None]
    rough = small[..., 2]
    rough = 0.5 + (rough - rough.mean()) * min(0.12 / max(rough.std(), 1e-4), 3.0)
    out = np.dstack([packed * 0.5 + 0.5, np.clip(rough, 0.0, 1.0)])
    # 只留 5 位元：無損壓縮小很多，看不出差別
    return Image.fromarray((np.clip(out * 255.0 + 0.5, 0, 255).astype(np.uint8) & 0xF8) | 4)


def main() -> None:
    source = pathlib.Path(sys.argv[1])
    source.mkdir(parents=True, exist_ok=True)
    for name in sys.argv[2:] or MATERIALS:
        asset, contrast, chroma, flatten, slope = MATERIALS[name]
        arm = fetch(source, asset, "arm")
        albedo(fetch(source, asset, "diff"), arm[..., 0], contrast, chroma, flatten).save(HERE / f"{name}.webp", quality=90, method=6)
        surface(fetch(source, asset, "nor_gl"), arm[..., 1], slope).save(HERE / f"{name}_n.webp", lossless=True, method=6)
        print(name, (HERE / f"{name}.webp").stat().st_size, (HERE / f"{name}_n.webp").stat().st_size)


if __name__ == "__main__":
    main()
