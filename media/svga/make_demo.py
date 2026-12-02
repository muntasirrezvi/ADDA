import struct, zlib, io, math, random, subprocess, sys
from PIL import Image, ImageDraw, ImageFilter
A='/home/claude/adda-repo/app/assets'
def vint(n):
    o=bytearray()
    while True:
        b=n&0x7f; n>>=7
        if n: o.append(b|0x80)
        else: o.append(b); return bytes(o)
def key(f,t): return vint(f<<3|t)
def ld(f,b): return key(f,2)+vint(len(b))+b
def fl(f,v): return key(f,5)+struct.pack('<f',v)
def vi(f,v): return key(f,0)+vint(v)
def png(im):
    b=io.BytesIO(); im.save(b,'PNG',optimize=True); return b.getvalue()
W,H,FPS,N=750,1334,20,80
imgs={}
# backdrop glow
g=Image.new('RGBA',(400,400),(0,0,0,0)); d=ImageDraw.Draw(g)
for r in range(200,0,-4):
    a=int(150*(1-r/200)**1.6); d.ellipse((200-r,200-r,200+r,200+r),fill=(255,190,60,a))
imgs['glow']=png(g)
# sparkle
s=Image.new('RGBA',(64,64),(0,0,0,0)); d=ImageDraw.Draw(s)
d.polygon([(32,0),(37,27),(64,32),(37,37),(32,64),(27,37),(0,32),(27,27)],fill=(255,245,200,255))
imgs['spark']=png(s.filter(ImageFilter.GaussianBlur(0.6)))
crown=Image.open(f'{A}/gifts/crown.webp').convert('RGBA'); imgs['crown']=png(crown)
coin=Image.open(f'{A}/gifts/lucky_coin.webp').convert('RGBA'); coin.thumbnail((128,128)); imgs['coin']=png(coin)
subprocess.run(['ffmpeg','-y','-loglevel','error','-i',f'{A}/sfx/g_fanfare.wav','-ac','1','-b:a','64k','fanfare.mp3'],check=True)
imgs['snd']=open('fanfare.mp3','rb').read()
def frame(alpha,x,y,w,h,a=1,b=0,c=0,d=0,tx=0,ty=0):
    lay=fl(1,x)+fl(2,y)+fl(3,w)+fl(4,h)
    tr=fl(1,a)+fl(2,b)+fl(3,c)+fl(4,d)+fl(5,tx)+fl(6,ty)
    return ld(2, fl(1,alpha)+ld(2,lay)+ld(3,tr))
def sprite(k,frames): return ld(4, ld(1,k.encode())+b''.join(frames))
def ease(t): return 1-(1-t)**3
sprites=[]
def env(i, a0=0, a1=N):  # fade in/out
    if i<a0 or i>=a1: return 0
    t=(i-a0)/max(1,(a1-a0)); return min(1,t*6, (1-t)*6)
# glow pulsing behind
fr=[]
for i in range(N):
    sc=1.6+0.15*math.sin(i/4); w=400*sc; al=env(i,0,N)*0.9
    fr.append(frame(al,0,0,400,400,sc,0,0,sc,W/2-w/2,H*0.42-w/2))
sprites.append(sprite('glow',fr))
# coins raining
random.seed(3)
for k in range(14):
    x0=random.uniform(40,W-100); st=random.randint(5,40); sp=random.uniform(18,30); rot0=random.uniform(0,6)
    fr=[]
    for i in range(N):
        if i<st: fr.append(frame(0,0,0,0,0)); continue
        y=-120+(i-st)*sp; r=rot0+(i-st)*0.25; sc=0.55
        ca,sa=math.cos(r)*sc,math.sin(r)*sc
        cx,cy=x0+60,y+60
        fr.append(frame(env(i,st,N)*(1 if y<H else 0),0,0,128,128,ca,sa,-sa,ca,cx-(ca*64-sa*64),cy-(sa*64+ca*64)))
    sprites.append(sprite('coin',fr))
# crown drops in, bounces, floats
fr=[]
cw,ch=crown.size
for i in range(N):
    t=min(1,i/18); y=-400+(H*0.42-ch*0.75-(-400))*ease(t)
    if i>18: y+=math.sin((i-18)/5)*10
    sc=1.5*(0.6+0.4*ease(t)) if i<=18 else 1.5*(1+0.03*math.sin(i/3))
    w=cw*sc; rot=math.sin(i/7)*0.06
    ca,sa=math.cos(rot)*sc,math.sin(rot)*sc
    cx,cy=W/2,y+ch*sc/2
    fr.append(frame(env(i,0,N),0,0,cw,ch,ca,sa,-sa,ca,cx-(ca*cw/2-sa*ch/2),cy-(sa*cw/2+ca*ch/2)))
sprites.append(sprite('crown',fr))
# sparkles around crown
for k in range(16):
    ang=k/16*2*math.pi; ph=random.uniform(0,6.28)
    fr=[]
    for i in range(N):
        tw=max(0,math.sin(i/3+ph)); r=230+30*math.sin(i/8+k)
        sc=0.4+0.8*tw; x=W/2+math.cos(ang+i/40)*r; y=H*0.42+math.sin(ang+i/40)*r*0.8
        fr.append(frame(env(i,15,N)*tw,0,0,64,64,sc,0,0,sc,x-32*sc,y-32*sc))
    sprites.append(sprite('spark',fr))
params=fl(1,W)+fl(2,H)+vi(3,FPS)+vi(4,N)
body=ld(1,b'2.0.0')+ld(2,params)+b''.join(ld(3,ld(1,k.encode())+ld(2,v)) for k,v in imgs.items())+b''.join(sprites)
body+=ld(5, ld(1,b'snd')+vi(2,0)+vi(3,N)+vi(4,0)+vi(5,4000))
out=zlib.compress(body,9)
open(sys.argv[1],'wb').write(out); print(len(out),'bytes')
