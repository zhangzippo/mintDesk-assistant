"""Rebuild Details.frames from Mint.frames with Pillow and NumPy.

The first five frames close the eyelids, then 18 frames animate the ears.
Three sets of ten in-betweens connect the resting, lifted and greeting poses.
Coordinates are in source pixels with the origin at the top left.
"""
import io
import struct
from pathlib import Path
import numpy as np
from PIL import Image
from retouch import repair

assets = Path(__file__).resolve().parents[1] / 'Assets'
with (assets / 'Mint.frames').open('rb') as stream:
    frames = []
    while size := stream.read(4):
        frames.append(stream.read(int.from_bytes(size, 'little')))


def pose(index):
    return repair(index, Image.open(io.BytesIO(frames[index])).convert('RGBA'))


def smooth(x):
    t = np.clip(x, 0, 1)
    return t*t*(3-2*t)


rest = pose(0)


def blink(amount):
    # Occlude the irises with skin, carrying the lash lines down in a shallow arc.
    # Work at 4x so the curved lids are still visible at menu-bar pet scale.
    out = rest.copy()
    for cx, cy, sign in [(287.8, 172.9, -1), (326.4, 168.6, 1)]:
        l, t = int(cx)-13, int(cy)-10
        patch = out.crop((l, t, l+27, t+21)).resize((108, 84), Image.Resampling.BICUBIC)
        rgb = np.array(patch, dtype=float)[:, :, :3]
        y, x = np.mgrid[:84, :108] / 4 + .125
        u = (x+l-cx)/10.1
        v = y+t-cy + 1.03*u
        arc = np.maximum(1-u*u, 0)
        top, bottom = -2.3-2.25*arc, 1.2+5.6*arc
        lid = top+(4.0+1.7*arc-top)*amount
        wing = smooth((1.13-np.abs(u))/0.24)
        mask = wing*smooth((v-top+1.75)/2.4)*smooth((bottom-v+1.45)/2)
        skin = np.array([255, 234, 219])-np.array([4, 22, 15])*np.exp(-((v-lid+1.4)/3.2)**2)[:, :, None]
        fill = mask*np.maximum(smooth((lid-v+0.5)/1.45), smooth((amount-.73)/.27))
        rgb += (skin-rgb)*fill[:, :, None]
        lash = wing*np.exp(-((v-lid)/(1.04+.34*sign*u))**2)
        rgb += (np.array([71, 48, 69])-rgb)*(.94*lash)[:, :, None]
        out.paste(Image.fromarray(np.uint8(np.clip(rgb, 0, 255))).resize((27, 21), Image.Resampling.LANCZOS), (l, t))
    return out


def mesh(image, grid, step):
    h, w = grid.shape[:2]
    cells = np.concatenate([grid[:-1,:-1], grid[1:,:-1], grid[1:,1:], grid[:-1,1:]], 2)
    rects = [(i*step, j*step, (i+1)*step, (j+1)*step) for j in range(h-1) for i in range(w-1)]
    return image.convert('RGBa').transform(image.size, Image.Transform.MESH,
        list(zip(rects, cells.reshape(-1, 8).tolist())), Image.Resampling.BICUBIC).convert('RGBA')


def twitch(left, right):
    # Separate pivots, pinned to the fur. Keep the bangs and hair clip fixed.
    result = rest.copy()
    for box, px, py, side, degrees in [((212, 76, 282, 162), 257, 130, -1, left),
                                     ((332, 66, 398, 154), 349, 118, 1, right)]:
        if degrees == 0:
            continue
        l, t, r, b = box
        y, x = np.mgrid[t:b+1:2, l:r+1:2]
        dx, dy = x-px, y-py
        weight = smooth((side*dx-.54*dy+2)/20)*smooth((11-dy)/18)
        if side == 1:
            weight *= smooth((x-348)/11)
        a = np.radians(-side*degrees)*weight
        grid = np.stack([px-l+dx*np.cos(a)-dy*np.sin(a), py-t+dx*np.sin(a)+dy*np.cos(a)], 2)
        result.paste(mesh(rest.crop(box), grid, 2), (l, t))
    return result


# Screen left/right ear, eyes, chin, collar, glove, wrist, elbow, shoulder,
# opposite arm, torso, belt, bag, hips, knees and hair endpoints, in pairs.
anchors = {
    0: [(233,102),(366,87),(288,173),(326,169),(310,208),(311,230),
        (248,365),(225,349),(193,303),(255,246),(360,245),(388,325),(432,407),(452,433),
        (313,300),(304,349),(263,383),(360,420),(264,478),(357,482),(268,552),(365,552),
        (215,414),(438,399),(279,224),(312,94)],
    127: [(251,69),(376,121),(281,164),(318,171),(300,205),(293,232),
        (229,367),(208,343),(181,319),(231,242),(322,243),(356,324),(391,404),(417,456),
        (295,307),(288,349),(246,398),(376,411),(247,482),(332,479),(244,552),(343,552),
        (143,414),(406,399),(267,211),(313,86)],
    144: [(181,93),(315,98),(213,157),(253,154),(233,200),(244,218),
        (119,174),(107,209),(108,253),(194,237),(288,240),(316,325),(358,404),(376,431),
        (249,285),(249,343),(198,380),(317,405),(203,476),(295,477),(208,552),(309,552),
        (148,411),(406,427),(218,203),(236,83)],
    310: [(271,78),(401,97),(314,151),(353,160),(333,195),(332,220),
        (305,89),(273,125),(250,207),(287,236),(372,240),(390,315),(429,408),(448,454),
        (332,286),(321,339),(257,376),(404,406),(261,474),(340,475),(256,552),(348,552),
        (240,401),(496,407),(295,195),(341,83)],
    326: [(255,82),(382,119),(293,170),(331,178),(306,212),(304,246),
        (166,226),(190,264),(209,310),(244,245),(344,258),(378,338),(441,302),(474,267),
        (292,321),(286,374),(221,394),(354,441),(226,480),(318,487),(226,552),(336,552),
        (170,438),(489,390),(280,212),(318,91)]
}


def kernel(a, b):
    d = np.sum((a[:, None]-b[None, :])**2, axis=2)
    return d*np.log(d+1e-7)


def transition(first, last):
    # Thin-plate splines between hand-marked joints. Only interpolate the very
    # short links between clips. All gestures themselves use the original poses.
    a, b = (np.array(anchors[i], dtype=float)/100 for i in (first, last))
    start, end = pose(first), pose(last)
    grid = np.mgrid[0:577:8, 0:593:8][::-1].transpose(1, 2, 0)/100
    xy = grid.reshape(-1, 2)
    for step in range(1, 11):
        u = step/11
        p = a+(b-a)*u
        affine = np.column_stack((p, np.ones(len(p))))
        system = np.block([[kernel(p, p)+np.eye(len(p))*.015, affine],
                           [affine.T, np.zeros((3, 3))]])
        weights = np.linalg.solve(system, np.vstack([b-a, np.zeros((3, 2))]))
        delta = (np.column_stack((kernel(xy, p), xy, np.ones(len(xy)))) @ weights).reshape(grid.shape)
        if u < .5:
            yield mesh(start, (grid-u*delta)*100, 8)
        else:
            yield mesh(end, (grid+(1-u)*delta)*100, 8)


def render():
    for step in range(1, 6):
        yield blink(step/5)
    angles = [-3, -4, 2, 12, 19, 21, 17, 9, 1, -5, -6, -3, 1, 3, 2, 0, 0, 0]
    for i, angle in enumerate(angles):
        yield twitch(angle, angles[i-3]*.84 if i >= 3 else 0)
    for pair in [(0, 127), (144, 310), (144, 326)]:
        yield from transition(*pair)


if __name__ == '__main__':
    with (assets/'Details.frames').open('wb') as target:
        for i, image in enumerate(render()):
            buffer = io.BytesIO()
            image.save(buffer, 'WEBP', lossless=True, method=2)
            target.write(struct.pack('<I', buffer.tell()))
            target.write(buffer.getvalue())
        assert i+1 == 53
