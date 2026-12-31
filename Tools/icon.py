"""Regenerate the macOS icon from the original 2800 x 3970 wallpaper.
Usage: python3 Tools/icon.py /path/to/original.jpg   (Pillow, NumPy, macOS)
"""
from pathlib import Path
import argparse
import subprocess
import tempfile

import numpy as np
from PIL import Image, ImageFilter, ImageOps

ASSETS = Path(__file__).resolve().parents[1] / "Assets"
# Coordinates use pixels from the upright original, not its chat thumbnail.
CROP = (350, 158, 1650, 1458)


def portrait(path):
    with Image.open(path) as original:
        image = ImageOps.exif_transpose(original)
        if image.size != (2800, 3970):
            raise ValueError("Expected the 2800 x 3970 source image")
        return image.crop(CROP).convert("RGB")


def render(face, size):
    # Traditional macOS layout, 824pt artwork in a 1024pt canvas.
    canvas = 2048
    edge = 1648
    inset = (canvas - edge) // 2
    t = (np.arange(edge, dtype=np.float32) + .5) / (edge / 2) - 1
    axis = np.abs(t) ** 4.8
    distance = (1 - (axis[:, None] + axis[None, :]) ** (1 / 4.8)) * (edge / 2)
    mask = Image.fromarray((np.clip(distance + .5, 0, 1) * 255).astype('uint8'))
    art = face.resize((edge, edge), Image.Resampling.LANCZOS)
    if size <= 128:
        # Sharpen at the destination resolution for small Finder icons.
        small = max(1, round(size * edge / canvas))
        art = art.resize((small, small), Image.Resampling.LANCZOS)
        art = art.filter(ImageFilter.UnsharpMask(radius=.65, percent=58, threshold=2))
        art = art.resize((edge, edge), Image.Resampling.BICUBIC)
    art.putalpha(mask)
    # A fine edge light and a soft shadow keep the sky visible on pale backgrounds.
    shine = np.clip(4.5 - distance, 0, 1) * (46 - 28 * t[:, None])
    gloss = Image.new('RGBA', art.size, 'white')
    gloss.putalpha(Image.fromarray(shine.astype('uint8')))
    art = Image.alpha_composite(art, gloss)
    art.putalpha(mask)
    out = Image.new('RGBA', (canvas, canvas), (11, 31, 57, 0))
    shadow = Image.new('L', out.size)
    shadow.paste(mask, (inset, inset + 20))
    out.putalpha(shadow.filter(ImageFilter.GaussianBlur(24)).point(lambda p: p * .25))
    out.alpha_composite(art, (inset, inset))
    return out.resize((size, size), Image.Resampling.LANCZOS)


def build(face):
    with tempfile.TemporaryDirectory() as folder:
        icons = Path(folder) / 'MintDesk.iconset'
        icons.mkdir()
        sizes = {}
        for points in (16, 32, 128, 256, 512):
            for scale in (1, 2):
                pixels = points * scale
                if pixels not in sizes:
                    sizes[pixels] = render(face, pixels)
                suffix = '@2x' if scale == 2 else ''
                sizes[pixels].save(icons / f'icon_{points}x{points}{suffix}.png')
        subprocess.run(['iconutil', '-c', 'icns', str(icons),
                        '-o', str(ASSETS / 'MintDesk.icns')], check=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('wallpaper', type=Path)
    build(portrait(parser.parse_args().wallpaper))
