# Level design helper: picks build slots that cover the most road within tower range.
# python3 tools/design_slots.py level_sketch.json 16   (sketch = routes + world.river + world.objective)
import json, math, sys
import numpy as np

def chaikin(pts, n=2):
    pts=[np.array(p,float) for p in pts]
    for _ in range(n):
        out=[pts[0]]
        for a,b in zip(pts[:-1],pts[1:]):
            out+= [a*0.75+b*0.25, a*0.25+b*0.75]
        out.append(pts[-1]); pts=out
    return np.array(pts)

def seg_dist(p, poly):
    best=1e9
    for a,b in zip(poly[:-1],poly[1:]):
        ab=b-a; t=np.clip(np.dot(p-a,ab)/max(np.dot(ab,ab),1e-9),0,1)
        best=min(best,np.linalg.norm(a+ab*t-p))
    return best

def sample(poly, step):
    out=[]
    for a,b in zip(poly[:-1],poly[1:]):
        L=np.linalg.norm(b-a); n=max(1,int(L/step))
        for i in range(n): out.append((a+(b-a)*i/n, (b-a)/L))
    return out

def design(level, n_slots, rng_range=11.0):
    ground=[chaikin(r['points']) for r in level['routes'].values() if not r.get('air')]
    river=chaikin(level['world']['river'])
    obj=np.array(level['world']['objective']['pos'],float)
    cands=[]
    for poly in ground:
        for p,d in sample(poly,1.5):
            nrm=np.array([-d[1],d[0]])
            for off in (6.0,7.5,-6.0,-7.5):
                c=p+nrm*off
                if abs(c[0])>54 or abs(c[1])>54: continue
                if min(seg_dist(c,g) for g in ground)<5.2: continue
                if seg_dist(c,river)<7.5: continue
                if np.linalg.norm(c-obj)<20: continue
                cands.append(c)
    # coverage = route length within range
    pts=[p for g in ground for p,_ in sample(g,1.0)]
    pts=np.array(pts)
    scored=[(np.sum(np.linalg.norm(pts-c,axis=1)<rng_range),c) for c in cands]
    scored.sort(key=lambda x:-x[0])
    chosen=[]
    for s,c in scored:
        if all(np.linalg.norm(c-q)>=7.0 for q in chosen):
            chosen.append(c)
        if len(chosen)>=n_slots: break
    return [[round(float(c[0]),1),round(float(c[1]),1)] for c in chosen], [int(s) for s,_ in scored[:1]]

if __name__=='__main__':
    lv=json.load(open(sys.argv[1]))
    slots,top=design(lv,int(sys.argv[2]))
    print(json.dumps(slots)); print('top coverage',top)
    # river crossings per route
    river=chaikin(lv['world']['river'])
    for rid,r in lv['routes'].items():
        if r.get('air'): continue
        poly=chaikin(r['points'])
        d=[seg_dist(p,river) for p,_ in sample(poly,1.0)]
        cross=sum(1 for a,b in zip(d[:-1],d[1:]) if a>3 and b<=3)
        print(rid,'min river dist %.1f'%min(d),'crossings',cross)
