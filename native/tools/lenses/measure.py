"""Track original screen landmarks, without writing a single source pixel.

Uses supplied 24fps R1 reels only, in memory. Sixty Hz interaction can be
interpolated from the 4-frame samples while the captured camera remains at 24.
"""
from pathlib import Path
import argparse,hashlib,json,subprocess
import cv2
import numpy as np

TOOLS=Path(__file__).resolve().parent
PROJECT=TOOLS.parents[1]/'project'
ANCHORS=json.loads((TOOLS/'anchors.json').read_text())
cv2.setNumThreads(2)
cv2.setRNGSeed(222)
W,H=1280,720


def read_frames(path):
    with subprocess.Popen(['ffmpeg','-nostdin','-loglevel','error','-threads','2',
                           '-i',str(path),'-an','-f','rawvideo','-pix_fmt','gray',
                           '-threads','1','-'],stdout=subprocess.PIPE) as ff:
        for i in range(192):
            raw=ff.stdout.read(W*H)
            if len(raw)!=W*H:
                raise ValueError((path,i,len(raw)))
            if i%4==0 or i==191:
                yield i,np.frombuffer(raw,np.uint8).reshape(H,W)
        if ff.stdout.read(1):
            raise ValueError("Unexpected frames")
        if ff.wait()!=0:
            raise ValueError("Decoder failure")


def points(quad):
    return np.array(quad,np.float32).reshape(-1,1,2)


def warp(pts, hom):
    return cv2.perspectiveTransform(pts, hom)


def flat(pts):
    return pts.reshape(-1,2).astype(np.float64).round(2).tolist()


def measure(name):
    reel=PROJECT/'reels'/f'{name}.ogv'
    a=ANCHORS[name]
    initial=points(a['corners'])
    overlap=[points(p) for p in a['occlusions']]
    prev=np.eye(3,dtype=float)
    keys=[]
    metrics=[]
    lk=dict(winSize=(21,21), maxLevel=3, minEigThreshold=1.0e-5,
            criteria=(cv2.TERM_CRITERIA_EPS|cv2.TERM_CRITERIA_COUNT,30,0.005))
    for i,gray in read_frames(reel):
        if not i:
            origin=gray
            # Restrict measurement to the active display, not hands or bezel.
            mask=np.zeros((H,W),np.uint8)
            cv2.fillConvexPoly(mask,np.int32(initial),255)
            for contour in overlap: cv2.fillPoly(mask,[np.int32(contour)],0)
            if name=='ganesha':
                # The foreshortened paper has few marks. Fit to the bezel,
                # excluding the stylus and moving hand, not the ink strokes.
                mask[:]=0
                border=initial.reshape(4,2)
                cv2.polylines(mask,[np.int32(border)],True,255,23)
                mask[:,547:626]=0
                mask[704:,:]=0
            else:
                mask=cv2.erode(mask,np.ones((15,15),np.uint8))
            refs=cv2.goodFeaturesToTrack(origin,450,.004,4,mask=mask,blockSize=5)
            keys.append(dict(frame=i,**a))
            continue
        initial_guess=warp(refs,prev)
        current,s,err=cv2.calcOpticalFlowPyrLK(origin,gray,refs,initial_guess,
                      flags=cv2.OPTFLOW_USE_INITIAL_FLOW,**lk)
        back,t,be=cv2.calcOpticalFlowPyrLK(gray,origin,current,refs.copy(),
                      flags=cv2.OPTFLOW_USE_INITIAL_FLOW,**lk)
        cycle=np.linalg.norm((refs-back).reshape(-1,2),axis=-1)
        keep=(s[:,0]==1)&(t[:,0]==1)&(cycle<.85)&(err[:,0]<18)&(be[:,0]<18)
        start,end=refs[keep],current[keep]
        if len(start)<12: raise ValueError(f"{name} frame {i} needs manual calibration, {len(start)} landmarks")
        affine,inside=cv2.estimateAffinePartial2D(start,end,method=cv2.RANSAC,
                    ransacReprojThreshold=1.35,confidence=.999,refineIters=12)
        motion=np.vstack((affine,[0.0,0.0,1.0]))
        inside=inside[:,0].astype(bool)
        residual=np.linalg.norm((warp(start,motion)-end).reshape(-1,2),axis=-1)
        # Additional perspective parameters must improve residuals without
        # sending an unobserved edge across the camera frame.
        if np.median(residual)>.45 and len(start)>48:
            projective,mask2=cv2.findHomography(start,end,cv2.RANSAC,1.35,confidence=.999)
            if projective is not None:
                reprojected=np.linalg.norm((warp(start,projective)-end).reshape(-1,2),axis=-1)
                disagreement=np.max(np.linalg.norm((warp(initial,projective)-warp(initial,motion)).reshape(-1,2),axis=-1))
                if (np.median(reprojected)<np.median(residual)*.8 and mask2.sum()>=inside.sum() and disagreement<12):
                    motion=projective
                    inside=mask2[:,0].astype(bool)
                    residual=reprojected
        if inside.sum() < 10: raise ValueError("Insufficient projective support")
        corners=warp(initial,motion)
        metrics.append(dict(frame=i,valid=len(start),inliers=int(inside.sum()),
                        median_px=round(float(np.median(residual[inside])),4),
                        p95_px=round(float(np.percentile(residual[inside],95)),4),
                        drift_px=round(float(np.max(np.linalg.norm(corners-initial,axis=2))),3)))
        keys.append(dict(frame=i,corners=flat(corners),
                         occlusions=[flat(warp(o,motion)) for o in overlap]))
        prev=motion
    peak=max(m['drift_px'] for m in metrics)
    summary=dict(reel=hashlib.sha256(reel.read_bytes()).hexdigest(),peak=peak,
                 min_inliers=min(m['inliers'] for m in metrics),
                 p95_peak=max(m['p95_px'] for m in metrics),samples=metrics)
    print(name,peak,'px peak /',summary['min_inliers'],'inliers min / p95 peak',summary['p95_peak'],flush=True)
    out=dict(**a,notes="Owner reference with a separate local display. First frame anchor reviewed by hand. Tracking evidence is relative to those anchors.")
    if peak>=0.25: out['keyframes']=keys
    return out,summary


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--out',type=Path,required=True)
    parser.add_argument('--only',choices=sorted(ANCHORS))
    opts=parser.parse_args()
    opts.out.mkdir(exist_ok=True,parents=True)
    sources={}
    report={}
    for name in [opts.only] if opts.only else sorted(ANCHORS):
        try:
            sources[name],report[name]=measure(name)
        except ValueError as exc:
            print("REVIEW",name,exc,flush=True)
            report[name]={'review':str(exc)}
    (opts.out/'registration.json').write_text(json.dumps(report,indent=2)+'\n')
    (opts.out/'lenses.json').write_text(json.dumps(dict(version=1,size=[W,H],sources=sources),indent=2)+'\n')
    if len(report)!=len(sources): raise SystemExit(2)
