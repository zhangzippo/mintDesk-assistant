"""Repair small matte artifacts, preserving the master WebPs and their RGB data.

'prepare' uses Pillow + NumPy once to generate Alpha.zip. The normal build
only needs the standard library to splice ALPH chunks into the app copy.
"""
from pathlib import Path
from io import BytesIO
import struct
import sys
from zipfile import ZipFile

assets = Path(__file__).resolve().parents[1] / 'Assets'


def repair(i, image):
    import numpy as np
    a = np.array(image.getchannel('A'))
    # The source matte sometimes contains a fixed rectangle alongside the
    # hair. Its edge has the same alpha signature even when the pose changes.
    left = np.any((a[204:216, 231] == 94) & (a[204:216, 232] == 235))
    right = np.any((a[204:216, 244] == 94) & (a[204:216, 243] == 235))
    if left or right:
        x = slice(230, 246)
        rgb = np.asarray(image)
        for y in range(200, 219):
            limit = np.maximum(a[199, x], a[219, x])
            dark = np.max(rgb[y, x, :3], axis=1) < 94
            limit[dark] = np.minimum(a[199, x], a[219, x])[dark]
            a[y, x] = np.minimum(a[y, x], limit)
    if 313 <= i <= 318:
        rgb = np.asarray(image)
        band = a[240:264, 230:245]
        band[np.max(rgb[240:264, 230:245, :3], axis=2) < 44] = 0
    if i == 330:
        for x in range(413, 429):
            solid = np.flatnonzero(a[227:270, x] > 200)
            if len(solid) and solid[-1]-solid[0] > 26:
                a[227+solid[0]:228+solid[-1],x] = 255
    if a[184, 362] == 143 and a[184, 363] == 13:
        x = slice(334, 365)
        for y in range(182, 188):
            a[y, x] = np.minimum(a[y, x], np.maximum(a[181,x], a[188,x]))
    # Restore only enclosed gaps in the dark elbow band and gloves.
    for start, end, l, r, top, bottom in [(294,314,217,293,173,280),
                                          (328,331,387,457,208,289),
                                          (348,352,208,268,178,238)]:
        if start <= i <= end:
            for row in a[top:bottom]:
                solid = np.flatnonzero(row[l:r] > 213) + l
                if len(solid):
                    for p, q in zip(solid, solid[1:]):
                        if 1 < q-p <= 25:
                            row[p+1:q] = 255
    from PIL import Image
    result = image.copy()
    result.putalpha(Image.fromarray(a))
    return result


def alpha_end(webp):
    assert webp[30:34] == b'ALPH'
    size = int.from_bytes(webp[34:38], 'little')
    return 38 + size + size % 2


def source():
    with (assets/'Mint.frames').open('rb') as stream:
        while length := stream.read(4):
            yield stream.read(int.from_bytes(length, 'little'))


def prepare():
    from PIL import Image
    with ZipFile(assets/'Alpha.zip', 'w') as patches:
        for i, webp in enumerate(source()):
            image = Image.open(BytesIO(webp)).convert('RGBA')
            result = repair(i, image)
            if result.getchannel('A').tobytes() == image.getchannel('A').tobytes():
                continue
            output = BytesIO()
            # Only the alpha plane will be taken from this encode.
            result.save(output, 'WEBP', method=2, quality=20)
            blob = output.getvalue()
            patches.writestr(str(i), blob[30:alpha_end(blob)])


def assemble(path):
    assert path.resolve() != (assets/'Mint.frames').resolve()
    with ZipFile(assets/'Alpha.zip') as patches, ZipFile(assets/'Stretch.zip') as gloves, path.open('wb') as target:
        for i, data in enumerate(source()):
            # Recovered glove pixels include RGB and alpha. These frames
            # already include the standard matte repairs.
            if str(i) in gloves.NameToInfo:
                data = gloves.read(str(i))
            elif str(i) in patches.NameToInfo:
                body = data[8:30]+patches.read(str(i))+data[alpha_end(data):]
                data = b'RIFF'+struct.pack('<I', len(body))+body
            target.write(struct.pack('<I', len(data)))
            target.write(data)


if __name__ == '__main__':
    if sys.argv[1] == 'prepare':
        prepare()
    else:
        assemble(Path(sys.argv[1]))
