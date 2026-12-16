from PIL import Image
import numpy as np, cv2, json, math, sys
m=json.load(open('/tmp/fr/ring.json'))
skip={'frame_diamond_wings','frame_stardust','frame_official','frame_super_admin','frame_high_roller','frame_newbie','frame_bd','frame_moderator','frame_superintendent'}
def fit(mask,cx,cy,W,H):
    for it in range(5):
        pts=[]
        for ang in np.linspace(0,2*math.pi,360,endpoint=False):
            dx,dy=math.cos(ang),math.sin(ang)
            for d in range(5,int(W*.6)):
                x,y=int(cx+dx*d),int(cy+dy*d)
                if x<0 or y<0 or x>=W or y>=H: break
                if mask[y,x]: pts.append((d,x,y)); break
        ds=np.array([p[0] for p in pts]); r=np.percentile(ds,60)
        P=np.array([[p[1],p[2]] for p in pts if abs(p[0]-r)<r*.05],float)
        A=np.c_[2*P[:,0],2*P[:,1],np.ones(len(P))]; b=(P**2).sum(1)
        s=np.linalg.lstsq(A,b,rcond=None)[0]; cx,cy=s[0],s[1]; r=math.sqrt(s[2]+cx*cx+cy*cy)
    return cx,cy,r
out={}
for n,g in m.items():
    if n in skip: continue
    a=np.asarray(Image.open('/tmp/fr/orig/'+n+'.webp').convert('RGBA')).copy()
    W,H=g['W'],g['H']
    lum=a[...,:3].max(2).astype(int); al=a[...,3].astype(int)
    bright=(al>200)&(lum>85)
    cx,cy,rb=fit(bright,g['cx']*W,g['cy']*H,W,H)
    ra=g['r']*W
    if rb-ra < W*.012:
        continue
    # dark shadow connected to the hole, inside the bright ring
    yy,xx=np.mgrid[0:H,0:W]; dist=np.hypot(xx-cx,yy-cy)
    cand=(((lum<75)|(al<200))&(dist<rb*1.01)).astype(np.uint8)
    k,lab=cv2.connectedComponents(cand,connectivity=4)
    c=lab[int(cy),int(cx)]
    sh=(lab==c)
    # soften: fade alpha near the ring edge over 2px
    a[...,3]=np.where(sh,0,a[...,3])
    Image.fromarray(a,'RGBA').save(n+'.webp',quality=92,method=6)
    out[n]=(round(ra/W,4),round(rb/W,4),round(cx/W,4),round(cy/H,4))
    print(n,'alpha r %.3f -> bright r %.3f'%(ra/W,rb/W), 'erased',int(sh.sum()))
json.dump(out,open('/tmp/fr/shadow.json','w'))
