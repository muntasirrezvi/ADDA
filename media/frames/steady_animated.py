from PIL import Image, ImageSequence
import numpy as np, cv2, sys
for n in sys.argv[1:]:
    im=Image.open('/tmp/fr/'+n+'.webp'); W,H=im.size
    fr=[]; dur=[]
    for f in ImageSequence.Iterator(im):
        fr.append(np.asarray(f.convert('RGBA')).astype(np.float32)); dur.append(f.info.get('duration',100))
    ref=fr[0][...,3]/255
    out=[]
    for a in fr:
        warp=np.eye(2,3,dtype=np.float32)
        try: _,warp=cv2.findTransformECC(ref,a[...,3]/255,warp,cv2.MOTION_AFFINE,(cv2.TERM_CRITERIA_EPS|cv2.TERM_CRITERIA_COUNT,200,1e-6),None,5)
        except Exception: pass
        al=a[...,3:4]/255; pm=np.dstack([a[...,:3]*al,a[...,3:4]])
        w=cv2.warpAffine(pm,warp,(W,H),flags=cv2.INTER_LINEAR|cv2.WARP_INVERSE_MAP,borderMode=cv2.BORDER_CONSTANT,borderValue=0)
        al2=np.maximum(w[...,3:4]/255,1e-6); col=np.where(w[...,3:4]>0,w[...,:3]/al2,0)
        out.append(Image.fromarray(np.dstack([np.clip(col,0,255),np.clip(w[...,3:4],0,255)]).astype(np.uint8),'RGBA'))
    out[0].save(n+'.webp',save_all=True,append_images=out[1:],duration=dur,loop=0,quality=90,method=5)
    print('done',n)
