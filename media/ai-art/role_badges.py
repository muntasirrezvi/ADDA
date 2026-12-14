import cv2, numpy as np, sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter
SRC='/home/claude/adda-repo/app/assets/store/badge_official.webp'
FONT='/tmp/badge/fonts/LilitaOne.ttf'
S=4
src=Image.open(SRC); frames=[]
for i in range(src.n_frames):
    src.seek(i); frames.append(np.array(src.convert('RGBA')))
H,W=frames[0].shape[:2]

def big(a): return cv2.resize(a,(W*S,H*S),interpolation=cv2.INTER_LANCZOS4)

def recolor(rgba, hue, sat_mul=1.0, val_mul=1.0):
    rgb=rgba[...,:3]; hsv=cv2.cvtColor(rgb,cv2.COLOR_RGB2HSV).astype(np.int32)
    m=(hsv[...,0]>=95)&(hsv[...,0]<=135)&(hsv[...,1]>50)
    hsv[...,0]=np.where(m,hue,hsv[...,0])
    hsv[...,1]=np.where(m,np.clip(hsv[...,1]*sat_mul,0,255),hsv[...,1])
    hsv[...,2]=np.where(m,np.clip(hsv[...,2]*val_mul,0,255),hsv[...,2])
    out=rgba.copy(); out[...,:3]=cv2.cvtColor(hsv.astype(np.uint8),cv2.COLOR_HSV2RGB); return out

def plate(img, box, fill_top, fill_bot, radius):
    """a nameplate with a gold rim over the old word"""
    x0,y0,x1,y1=box
    w,h=x1-x0,y1-y0
    pl=Image.new('RGBA',(w,h),(0,0,0,0))
    grad=np.zeros((h,w,4),np.uint8)
    for y in range(h):
        t=y/(h-1); c=[int(fill_top[k]*(1-t)+fill_bot[k]*t) for k in range(3)]
        grad[y,:,:3]=c; grad[y,:,3]=255
    g=Image.fromarray(grad)
    mask=Image.new('L',(w,h),0); ImageDraw.Draw(mask).rounded_rectangle([0,0,w-1,h-1],radius,fill=255)
    rim=Image.new('RGBA',(w,h),(0,0,0,0)); rd=ImageDraw.Draw(rim)
    rd.rounded_rectangle([0,0,w-1,h-1],radius,fill=(150,95,20,255))
    rd.rounded_rectangle([3,3,w-4,h-4],radius-3,fill=(250,205,90,255))
    rd.rounded_rectangle([7,7,w-8,h-8],radius-7,fill=(120,70,10,255))
    inner=Image.new('L',(w,h),0); ImageDraw.Draw(inner).rounded_rectangle([9,9,w-10,h-10],radius-9,fill=255)
    pl=Image.composite(g,rim,inner); pl.putalpha(mask)
    img.alpha_composite(pl,(x0,y0))

def word(img, text, box, top, bot, outline, size_max):
    x0,y0,x1,y1=box; bw,bh=x1-x0,y1-y0
    size=size_max
    while True:
        f=ImageFont.truetype(FONT,size); l,t,r,b=f.getbbox(text,stroke_width=max(2,size//14))
        if r-l<=bw and b-t<=bh: break
        size-=2
    sw=max(3,size//12)
    l,t,r,b=f.getbbox(text,stroke_width=sw)
    tx=x0+(bw-(r-l))//2-l; ty=y0+(bh-(b-t))//2-t
    # shadow
    sh=Image.new('RGBA',img.size,(0,0,0,0)); ImageDraw.Draw(sh).text((tx+4,ty+6),text,font=f,fill=(20,10,0,170),stroke_width=sw,stroke_fill=(20,10,0,170))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(3)))
    # outline
    ol=Image.new('RGBA',img.size,(0,0,0,0)); ImageDraw.Draw(ol).text((tx,ty),text,font=f,fill=outline+(255,),stroke_width=sw,stroke_fill=outline+(255,))
    img.alpha_composite(ol)
    # gradient fill
    m=Image.new('L',img.size,0); ImageDraw.Draw(m).text((tx,ty),text,font=f,fill=255)
    gh=b-t; grad=np.zeros((img.size[1],img.size[0],4),np.uint8)
    for y in range(img.size[1]):
        tt=np.clip((y-(ty+t))/max(gh,1),0,1); grad[y,:,:3]=[int(top[k]*(1-tt)+bot[k]*tt) for k in range(3)]; grad[y,:,3]=255
    gi=Image.fromarray(grad); gi.putalpha(m); img.alpha_composite(gi)
    # top gloss
    gl=Image.new('L',img.size,0); ImageDraw.Draw(gl).rectangle([0,0,img.size[0],ty+t+gh*0.42],fill=90)
    gm=Image.fromarray(np.minimum(np.array(m),np.array(gl))); wh=Image.new('RGBA',img.size,(255,255,255,0)); wh.putalpha(gm); img.alpha_composite(wh)

def build(role, hue, label, top_label=None, sat=1.0, val=1.0):
    f0=big(frames[0])
    f0=recolor(f0,hue,sat,val)
    im=Image.fromarray(f0)
    # panel colors after recolor (sample the ribbon) for the plate
    samp=f0[340:395,95:120,:3].reshape(-1,3); samp=samp[samp.sum(1)>60]
    dark=tuple(int(v) for v in np.percentile(samp,15,axis=0)); light=tuple(int(v) for v in np.percentile(samp,80,axis=0))
    plate(im,(138,268,612,408),light,dark,40)
    word(im,label,(160,278,592,400),(255,240,140),(235,150,20),(90,45,5),150)
    if top_label:
        plate(im,(190,178,560,266),light,dark,30)
        word(im,top_label,(205,184,545,262),(255,255,255),(190,200,215),(25,30,60),90)
    ed=np.array(im)
    out=[]
    g0=cv2.cvtColor(frames[0][...,:3],cv2.COLOR_RGB2GRAY).astype(np.float32)
    for i,fr in enumerate(frames):
        if i==0: M=np.eye(2,3,dtype=np.float32)
        else:
            gi=cv2.cvtColor(fr[...,:3],cv2.COLOR_RGB2GRAY).astype(np.float32)
            M=np.eye(2,3,dtype=np.float32)
            try: _,M=cv2.findTransformECC(g0,gi,M,cv2.MOTION_AFFINE,(cv2.TERM_CRITERIA_EPS|cv2.TERM_CRITERIA_COUNT,200,1e-5),None,5)
            except cv2.error: pass
        Mb=M.copy(); Mb[:,2]*=S
        w=cv2.warpAffine(ed,Mb,(W*S,H*S),flags=cv2.INTER_LINEAR,borderMode=cv2.BORDER_CONSTANT,borderValue=(0,0,0,0))
        small=cv2.resize(w,(W,H),interpolation=cv2.INTER_AREA)
        # keep sparkles/glow outside the badge from the original frame (recolored)
        orig=recolor(fr,hue,sat,val)
        outside=(small[...,3]<8)
        small[outside]=orig[outside]
        out.append(Image.fromarray(small))
    path=f'/home/claude/adda-repo/app/assets/store/badge_{role}.webp'
    out[0].save(path,save_all=True,append_images=out[1:],duration=179,loop=0,lossless=False,quality=90,method=6)
    # preview sheet
    sheet=Image.new('RGBA',(W*len(out),H),(40,40,40,255))
    for k,o in enumerate(out): sheet.alpha_composite(o,(k*W,0))
    sheet.save(f'/tmp/badgegen/{role}_sheet.png')
    bg=Image.new('RGBA',(W*S,H*S),(40,40,40,255)); bg.alpha_composite(Image.fromarray(ed)); bg.save(f'/tmp/badgegen/{role}_big.png')

build('manager',140,'Manager')
build('bd',88,'BD')
build('moderator',176,'Moderator')
build('agent',62,'Agent')
build('host',160,'Host','Verified')
print('done')
