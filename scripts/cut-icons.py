"""Cut user supplied AI 3x3 sheets. No network/runtime dependencies beyond Pillow."""
from PIL import Image, ImageFilter
from pathlib import Path
import math
root=Path(__file__).resolve().parent.parent
out=root/'public/assets/icons';out.mkdir(parents=True,exist_ok=True)
groups={'a':['paste','link','download','pause','play','close','trash','folder','search'],'b':['queue','clock','film','music','sun','moon','globe','bell','shield']}
for sheet,names in groups.items():
    source=Image.open(root/f'design-inputs/icons-{sheet}.png').convert('RGB')
    for index,name in enumerate(names):
        row,col=divmod(index,3)
        cell=source.crop((round(col*source.width/3),round(row*source.height/3),round((col+1)*source.width/3),round((row+1)*source.height/3))).convert('RGBA')
        pixels=[]
        for r,g,b,_ in cell.getdata():
            distance=max(abs(r-11),abs(g-15),abs(b-20))
            a=max(0,min(1,(distance-24)/36));a=a*a*(3-2*a)
            # Remove original matte from antialiased edges before storing straight alpha.
            rgb=tuple(round(max(0,min(255,(v-bg*(1-a))/a))) if a>0.015 else 0 for v,bg in zip((r,g,b),(11,15,20)))
            pixels.append((*rgb,round(a*255)))
        cell.putdata(pixels)
        box=cell.getchannel('A').point(lambda v:255 if v>20 else 0).getbbox()
        if not box:raise ValueError(name+' has no foreground')
        cell=cell.crop(box);side=math.ceil(max(cell.size)/.88)
        canvas=Image.new('RGBA',(side,side));canvas.alpha_composite(cell,((side-cell.width)//2,(side-cell.height)//2))
        for suffix,size in [('',512),('-18',18),('-22',22),('-26',26),('-36',36),('-44',44),('-52',52)]:
            canvas.resize((size,size),Image.Resampling.LANCZOS).save(out/f'{name}{suffix}.png',optimize=True)
        print(name,source.size,box)
for name in ['success']:
    im=Image.open(root/f'public/assets/{name}.png')
    for width in [480,960]:im.resize((width,round(im.height*width/im.width)),Image.Resampling.LANCZOS).save(root/f'public/assets/{name}-{width}.png')
