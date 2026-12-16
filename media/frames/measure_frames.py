from PIL import Image, ImageSequence
import numpy as np, cv2, glob, json, math
res={}
for f in sorted(glob.glob('frame_*.webp')+glob.glob('pframe_*.webp')):
    name=f[:-5]
    im=Image.open(f); frames=[fr.copy() for fr in ImageSequence.Iterator(im)]
    W,H=im.size
    mx=None
    for fr in frames:
        a=np.asarray(fr.convert('RGBA'))[...,3]; mx=a if mx is None else np.maximum(mx,a)
    a0=np.asarray(frames[0].convert('RGBA'))[...,3]
    src = a0 if name in ('frame_diamond_wings',) else mx
    solid=src>60
    ys,xs=np.nonzero(mx>40)
    if name=='frame_stardust':
        cx,cy,r=W/2,H/2,153.0*W/400
    else:
        cx,cy=W/2,H/2
        for it in range(6):
            pts=[]
            for ang in np.linspace(0,2*math.pi,360,endpoint=False):
                dx,dy=math.cos(ang),math.sin(ang)
                for d in range(5,int(W*.6)):
                    x,y=int(cx+dx*d),int(cy+dy*d)
                    if x<0 or y<0 or x>=W or y>=H: break
                    if solid[y,x]: pts.append((ang,d,x,y)); break
            ds=np.array([p[1] for p in pts]); r=np.percentile(ds,60)
            good=[p for p in pts if abs(p[1]-r)<r*.06]
            P=np.array([[p[2],p[3]] for p in good],float)
            # algebraic circle fit
            A=np.c_[2*P[:,0],2*P[:,1],np.ones(len(P))]; b=(P**2).sum(1)
            sol=np.linalg.lstsq(A,b,rcond=None)[0]; ncx,ncy=sol[0],sol[1]; r=math.sqrt(sol[2]+ncx**2+ncy**2)
            cx,cy=ncx,ncy
    half=max(cx-xs.min(), xs.max()+1-cx, cy-ys.min(), ys.max()+1-cy)
    res[name]=dict(W=W,H=H,cx=round(cx/W,4),cy=round(cy/H,4),r=round(r/W,4),half=round(half/W,4))
    print(name, res[name], 'ring/half=%.3f'%(r/half))
json.dump(res,open('/tmp/fr/ring.json','w'),indent=0)
