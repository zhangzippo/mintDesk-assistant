"""Rebuild the stretch corrections from the user-provided 60 fps source.
Run after exporting the original RGB crops with ExportStretch.swift.
Only edited frames are stored. No runtime image processing is needed.
"""
import numpy as np
from PIL import Image,ImageFilter,ImageDraw
from pathlib import Path
from io import BytesIO
from zipfile import ZipFile
import sys
from retouch import source, repair, assets

def regions(i):
    if 454<=i<=464:
        yield (12,218,246,580)
    if i in (480,481):yield (100,70,160,148)
    if 469<=i<=546:
        keys=[(466,913,320),(469,866,337),(472,782,365),(476,663,382),(481,574,400),(484,551,414),(493,546,400),(510,573,408),(521,604,380),(528,632,368),(540,713,348),(549,747,375)]
        t,x,y=zip(*keys)
        l,top=round(np.interp(i,t,x)),round(np.interp(i,t,y))
        yield (l,top,min(l+266,1120),569)
    if 561<=i<=564:yield (290,223,485,525)
    

def cropmask(i,box,source,original):
    rgb=np.asarray(source.crop(box)).astype('int16')
    before=np.asarray(original.crop(box))
    r,g,b=rgb.transpose(2,0,1)
    # Cyan or pale letters, black gaps between letters, and navy video strip
    fg=((r>=27)&(g<150)&(b-r<17)&(g-r<11)&(g>15))
    fg|=(before>160)&((g>115)|((r>=21)&(b-r<18)))
    y,x=np.mgrid[box[1]:box[3],box[0]:box[2]]
    fg &= ~((r<31)&(g<29)&(g>=r)&(before<120))
    if 480<=i<=518:
        fg |= (r>=21)&(g>=14)&(b-r<17)&(g-r<11)&(x>box[0]+54)&(x<box[0]+134)&(y>=469)&(y<527)
    if i in (480,481) and box[0]==100:
        fg|=(r>=14)&(r>=g)&(b-r<12)
    im=Image.fromarray(np.uint8(fg)*255)
    # Close small outline gaps, clear isolated background noise.
    im=im.filter(ImageFilter.MedianFilter(3)).filter(ImageFilter.MinFilter(5)).filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MaxFilter(7)).filter(ImageFilter.MinFilter(7)).copy()
    # Retain components touching the original glove. Remove disconnected pixels.
    base=Image.fromarray(np.uint8((before>170)&(r<100)&(g<95)&(r>22))*255).filter(ImageFilter.MinFilter(7))
    seeds=np.array(base)[::6,::6]
    for iy,ix in zip(*np.nonzero(seeds)):
        xy=(ix*6,iy*6)
        if im.getpixel(xy)==255:ImageDraw.floodfill(im,xy,127)
    region=np.array(im)==127
    # Fill enclosed holes, retaining the intentional opening by the fingers.
    clean=Image.fromarray(np.uint8(region)*255).copy()
    for seed in [(0,0),(clean.width-1,0),(0,clean.height-1),(clean.width-1,clean.height-1)]:
        if not clean.getpixel(seed):ImageDraw.floodfill(clean,seed,127)
    inside=np.asarray(clean)==0
    if 483<=i<=518 and box[0]>500:
        inside &= ~((y<480)&(x>665)&(b-r>31))
    region|=inside
    return Image.fromarray(np.uint8(region)*255)
def gloves(i,im,source):
    matte=im.getchannel('A').resize((1120,1080),Image.Resampling.BICUBIC)
    for box in regions(i):
        l,t,r,b=box
        patch=cropmask(i,box,source,matte)
        data=np.maximum(np.asarray(patch),np.asarray(matte.crop(box)))
        if i in (480,481) and l==100:
            for row in data:
                p=np.flatnonzero(row>192)
                if len(p) and p[-1]-p[0]>=24:row[p[0]:p[-1]]=255
        if 454<=i<=461 and l==12:
            y,x=np.mgrid[t:b,l:r]
            shapes={
                454:[(45,507),(44,505),(48,503),(55,503),(45,493),(46,490),(52,491),(74,502),(88,499),(88,516),(69,517)],
                455:[(41,489),(40,485),(53,485),(47,473),(49,471),(56,473),(72,488),(90,486),(90,501),(75,505)],
                456:[(38,468),(39,463),(51,468),(49,452),(53,451),(70,471),(81,474),(81,491),(63,485)],
                457:[(38,442),(39,438),(51,444),(51,429),(55,429),(67,448),(80,455),(84,472),(67,472),(47,459)],
                458:[(39,413),(42,412),(51,419),(53,408),(57,409),(62,435),(73,436),(78,451),(59,450),(44,432)],
                459:[(42,382),(46,381),(55,390),(61,377),(65,381),(61,411),(76,410),(77,427),(54,424),(42,404)],
                460:[(43,371),(51,354),(55,353),(56,365),(66,356),(70,359),(60,380),(67,389),(70,401),(48,395)],
                461:[(46,365),(47,340),(58,325),(63,326),(59,337),(75,332),(74,339),(61,351),(76,355),(77,378)]}
            if i in shapes:
                layer=Image.fromarray(data)
                ImageDraw.Draw(layer).polygon([(x-l,y-t) for x,y in shapes[i]],fill=255)
                data=np.array(layer)
            if i in (457,458,459,460,461):
                cx,cy=[(156,443),(154,430),(146,413),(139,392),(135,383)][i-457]
                data[(np.abs(x-cx)<17)&(np.abs(y-cy)<14)]=255
                if i in (459,460,461):
                    data[(np.abs(x-cx)<15)&(np.abs(y-cy-13)<10)]=255
        if i==474:
            data[484-t:498-t,793-l:817-l]=255
        if i==470:
            data[410-t:435-t,895-l:917-l]=255
        if 481<=i<=504 and l>490:
            # The hand curls down onto the wristband. Close the short notch between them.
            mask=Image.fromarray(data).filter(ImageFilter.MaxFilter(17)).filter(ImageFilter.MinFilter(17))
            y,x=np.mgrid[t:b,l:r]
            wrist=(y>458)&(y<502)&(x>589)&(x<678)
            data[wrist]=np.asarray(mask)[wrist]
            if 484<=i<=495:
                mid=int(np.interp(i,[484,488,493,495],[629,617,619,621]))
                ht=int(np.interp(i,[484,488,493,495],[480,481,478,477]))
                data[(x>=mid-7)&(x<mid+15)&(y>=ht)&(y<ht+17)]=255

        if 478<=i<=537 and l>490:
            rgb=np.asarray(source.crop(box)).astype('int16')
            red,green,blue=rgb.transpose(2,0,1)
            y,x=np.mgrid[t:b,l:r]
            remove=(blue-red>27)&(red<40)&(y>=501)&(y<539)&(green<55)&(x<718)
            remove |= (blue-red>36)&(y>=496)&(y<=504)&(green>red+20)&(x<734)
            remove|=(red<28)&(x<614)&(y>501)&(y<538)
            remove |= (y>=496)&(y<511)&(blue>red+18)&(green>red+6)&(x<650)
            data[remove]=0
            if 481<=i<=489:
                data[(x>=741)&(x<777)&(y>462)&(y<497)&(red<28)&(green>=red-1)]=0
            if 481<=i<=516:
                tip=(x>box[0]+150)&(y<505)
                data[tip]=np.asarray(patch)[tip]
        if i==562:
            data[401-t:431-t,379-l:397-l]=255
        matte.paste(Image.fromarray(data),(l,t))
    if 476<=i<=532:
        rect=(577,419,640,521)
        spot=np.array(matte.crop(rect))
        red,green,blue=np.asarray(source.crop(rect)).astype('int16').transpose(2,0,1)
        y,x=np.mgrid[419:521,577:640]
        spot[((red<26)&(green<29)&(blue<33)&(x<598)&(y<499))|((red<30)&(blue>red+24)&(y>=499))]=0
        matte.paste(Image.fromarray(spot),rect[:2])
    if 467<=i<=540:
        crop=(630,319,701,359)
        a=np.array(matte.crop(crop))
        r,g,b=np.asarray(source.crop(crop)).transpose(2,0,1)
        a[(r<27)&(g<35)&(b<38)]=0
        a[-6:]=np.minimum(a[-6:],np.maximum(a[-7],np.asarray(matte.crop((630,361,701,362)))[0]))
        matte.paste(Image.fromarray(a),crop[:2])
    orig=im.copy()
    a=matte.resize((588,567),Image.Resampling.LANCZOS)
    new=source.resize((588,400),Image.Resampling.LANCZOS).convert('RGBA')
    new.putalpha(a.crop((0,0,588,400)))
    for l,t,r,b in regions(i):
        box=tuple(round(p*.525) for p in (l,t,r,b))
        orig.paste(new.crop(box),box)
    if 476<=i<=532:
        box=(303,220,336,274)
        orig.paste(new.crop(box),box)
    if 467<=i<=540:
        box=(331,168,368,189)
        orig.paste(new.crop(box),box)
    return orig


if __name__ == '__main__':
    folder = Path(sys.argv[1])
    with ZipFile(assets/'Stretch.zip','w') as patches:
        for i, webp in enumerate(source()):
            if not (454 <= i <= 464 or 467 <= i <= 546 or 561 <= i <= 564):
                continue
            raw = Image.open(folder/f'{i}.png').convert('RGB')
            assert raw.size == (1120,762)
            original = repair(i, Image.open(BytesIO(webp)).convert('RGBA'))
            result = gloves(i, original, raw)
            buffer = BytesIO()
            result.save(buffer, 'WEBP', lossless=True, method=3)
            patches.writestr(str(i), buffer.getvalue())
