"""Rebuild the idle animation from Mint.frames (Pillow + NumPy)."""
from pathlib import Path
from PIL import Image
import io,struct
import numpy as np
root=Path(__file__).resolve().parents[1]/'Assets'
with (root/'Mint.frames').open('rb') as source:
    size=struct.unpack('<I',source.read(4))[0]
    original=Image.open(io.BytesIO(source.read(size))).convert('RGBa')
# Crop only transparent margins. Local coordinates are in original source pixels.
box=(164,55,484,567)
assert original.size==(588,567)
y,x=np.mgrid[55:568:8,164:485:8]
def bell(cx,cy,w,h):
    return np.exp(-((x-cx)/w)**2-((y-cy)/h)**2)
def smooth(t):
    t=np.clip(t,0,1)
    return t*t*(3-2*t)
head=smooth((243-y)/54)
shoulder=bell(311,241,123,74)
rib=bell(312,277,81,60)
upper=smooth((374-y)/60)
dy=(head*4.0+(1-head)*(shoulder*7.4+rib*6.1))*upper
dx=(x-312)*(.049*rib+.015*shoulder)*(1-head)*upper
rect=[(i,j,i+8,j+8) for j in range(0,512,8) for i in range(0,320,8)]
def render(u):
    xy=np.stack([x-dx*u,y+dy*u],axis=-1)
    corners=np.concatenate([xy[:-1,:-1],xy[1:,:-1],xy[1:,1:],xy[:-1,1:]],2).reshape(-1,8)
    return original.transform((320,512),Image.Transform.MESH,list(zip(rect,corners.tolist())),Image.Resampling.BICUBIC).convert('RGBA')
with (root/'Breath.frames').open('wb') as out:
    for u in np.linspace(0,1,40):
        b=io.BytesIO()
        render(u).save(b,'WEBP',lossless=True,method=2)
        out.write(struct.pack('<I',b.tell()))
        out.write(b.getvalue())
