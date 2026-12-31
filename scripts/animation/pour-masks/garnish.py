"""Give every garnish its own outline in the masks cut.py has written (blue channel of Coast/pour/<id>.webp).

    python scripts/animation/pour-masks/garnish.py <proof dir> [--write] [id ...]

Needs numpy and pillow. cut.py knows a garnish by where it leaves the outline of the glass, so a leaf or a slice is cut off
straight at the wall. Here its colours are learnt from what surely belongs to it and it is followed through the glass, inside
its boxes in rest.json, which are then drawn round whole pieces. What cut.py found stays: pale fruit has no colours to go by.
"""
import json, os, sys
import numpy as np
from PIL import Image, ImageDraw
R=os.path.abspath(os.path.dirname(os.path.abspath(__file__))+'/../../..')+'/Kit/Sources/Ink/Resources/Coast/'
N=432
rest=json.load(open(R+'rest.json')); cuts=json.load(open(R+'pour.json'))
# Peel and spice of the drink's own colour, drawn round by hand, in sides of the picture.
HAND={
 'old_fashioned':[[(.51,.25),(.53,.22),(.56,.21),(.62,.225),(.68,.27),(.73,.32),(.755,.37),(.755,.44),(.74,.50),(.70,.56),(.65,.61),(.58,.655),(.50,.685),(.43,.695),(.39,.695),(.43,.68),(.49,.64),(.55,.59),(.60,.545),(.645,.50),(.665,.45),(.675,.41),(.675,.36),(.66,.31),(.63,.27),(.58,.24),(.54,.235)]],
 'contessa':[[(.645,.285),(.645,.24),(.66,.20),(.69,.17),(.72,.16),(.76,.17),(.80,.20),(.81,.225),(.80,.26),(.775,.28),(.74,.295),(.70,.305),(.66,.33),(.64,.36),(.637,.39),(.65,.43),(.64,.43),(.62,.395),(.613,.355),(.625,.325),(.65,.295),(.69,.28),(.74,.27),(.765,.25),(.765,.215),(.745,.18),(.725,.175),(.70,.195),(.68,.225),(.665,.265),(.65,.29)]],
 'blue_hawaii':[[(.219,.132),(.24,.117),(.256,.114),(.283,.083),(.29,.073),(.315,.070),(.33,.059),(.347,.052),(.354,.033),(.359,.049),(.385,.051),(.395,.045),(.415,.050),(.42,.043),(.440,.040),(.438,.062),(.433,.095),(.426,.142),(.440,.146),(.446,.140),(.455,.115),(.470,.090),(.490,.071),(.522,.064),(.531,.067),(.528,.074),(.508,.076),(.488,.087),(.468,.112),(.456,.140),(.468,.156),(.475,.180),(.466,.192),(.450,.192),(.444,.200),(.395,.199),(.362,.194),(.3625,.23),(.358,.255),(.352,.262),(.335,.249),(.30,.220),(.262,.184),(.240,.165),(.236,.171),(.228,.162),(.236,.150),(.236,.133)],
              [(.520,.031),(.60,.033),(.665,.036),(.672,.022),(.677,.011),(.695,.018),(.686,.043),(.72,.089),(.748,.128),(.752,.150),(.756,.165),(.724,.168),(.70,.158),(.66,.144),(.63,.129),(.614,.157),(.594,.196),(.584,.196),(.606,.154),(.619,.127),(.59,.107),(.56,.084),(.542,.067),(.533,.063),(.540,.060),(.521,.046)]],
 'hot_toddy':[[(.43+.135*c,.25+.135*s) for c,s in ((float(np.cos(t)),float(np.sin(t))) for t in np.linspace(0,6.283,24,endpoint=False))],
              [(.645,.04),(.695,.04),(.70,.075),(.725,.085),(.73,.10),(.655,.27),(.60,.42),(.555,.52),(.50,.65),(.43,.66),(.48,.53),(.54,.39),(.57,.27),(.60,.17)]],
}
# What was taken for a garnish and is only the rim of the glass, ice or the drink: nothing falls there. None is all of it.
NOTHING={'boothby':None,'brown_derby':None,'income_tax':None,'jagerita':None,'mudslide_shaken':None,'treacle':None,'caffe_corretto':None,
 'boilermaker':None,'moscow_mule':[0],'coffee_julep':[1]}
def art(id):
    for p in (f'{id}.jpg',f'plates/{id}.webp',f'{id}.webp'):
        if os.path.exists(R+p): return Image.open(R+p).convert('RGB')
def blur(a,r):
    a=np.pad(a,r,mode='edge'); 
    for ax in (0,1):
        c=np.cumsum(np.insert(a,0,0,axis=ax),axis=ax); k=2*r+1
        a=(np.take(c,range(k,c.shape[ax]),axis=ax)-np.take(c,range(0,c.shape[ax]-k),axis=ax))/k
    return a
def lab(rgb):
    x=np.where(rgb>.04045,((rgb+.055)/1.055)**2.4,rgb/12.92)@np.array([[.4124,.2126,.0193],[.3576,.7152,.1192],[.1805,.0722,.9505]])
    x/=np.array([.9505,1,1.089]); f=np.where(x>.008856,np.cbrt(x),7.787*x+16/116)
    return np.stack([116*f[...,1]-16,500*(f[...,0]-f[...,1]),200*(f[...,1]-f[...,2])],-1)
def flood(ok,seed):
    out=seed&ok
    while True:
        g=out.copy(); g[1:]|=out[:-1]; g[:-1]|=out[1:]; g[:,1:]|=out[:,:-1]; g[:,:-1]|=out[:,1:]; g&=ok
        if (g==out).all(): return out
        out=g
def hist(L,w):
    q=np.stack([L[...,0]/6.25,(L[...,1]+80)/10,(L[...,2]+80)/10],-1).astype(int).clip(0,17)
    h=np.zeros((18,18,18)); np.add.at(h,(q[...,0],q[...,1],q[...,2]),w)
    for ax in range(3): h=(np.roll(h,1,ax)+2*h+np.roll(h,-1,ax))/4
    return h/h.sum()+1e-5,q
def matte(id):
    r=rest[id]; boxes=r.get('fruit') or []
    if not boxes: return None
    A=np.asarray(art(id).resize((N,N),Image.LANCZOS)).astype(float)/255
    m=np.asarray(Image.open(R+f'pour/{id}.webp').convert('RGB').resize((N,N),Image.BICUBIC)).astype(float)/255
    L=lab(A); sat=np.hypot(L[...,1],L[...,2]); y,x=np.mgrid[0:N,0:N]/N
    box=np.zeros((N,N),bool)
    for b in boxes: box|=(x>=b[0]-.004)&(x<=b[2]+.004)&(y>=b[1]-.004)&(y<=b[3]+.004)
    # A straight foot of a box is no edge of a leaf: it may go on a little below, as far as its colours do.
    rng=np.random.RandomState(7); wob=blur(blur(rng.rand(N,N),6),6); wob=(wob-wob.mean())/wob.std()
    for b in boxes: box|=(x>=b[0]-.004)&(x<=b[2]+.004)&(y>b[3]-.01)&(y<=b[3]+.045+.012*wob)
    near=np.zeros((N,N),bool)
    for b in boxes: near|=(x>=b[0]-.07)&(x<=b[2]+.07)&(y>=b[1]-.07)&(y<=b[3]+.05)
    rim=r['rim']; level=cuts[id]['profile'][0][0]/100
    paper=(L[...,0]>96.5)&(sat<5)
    # what surely belongs: coloured, in a box, marked by the cut or standing over the mouth
    e=np.clip(1-((x-rim[0])/rim[2])**2,0,1)**.5; back=rim[1]-rim[3]*e
    over=(y<back-.006)|(np.abs(x-rim[0])>rim[2]+.008)
    wash=(L[...,0]>84)&(sat<26)
    fg=box&~paper&~wash&(over|(m[...,2]>.6)&(y<level+.04))&((sat>16)|(L[...,0]<55))
    bg=(~box)&(m[...,1]>.5)|(~box)&~paper&(m[...,0]>.5)
    bgp=paper
    hf,q=hist(L,(fg&~paper).astype(float)+1e-9); hb,_=hist(L,bg.astype(float)+1e-9)
    u=np.log(hf[q[...,0],q[...,1],q[...,2]]/hb[q[...,0],q[...,1],q[...,2]]).clip(-4,4)
    u=np.where(fg&over,4,u); u=np.where(paper&over,-6,np.where(paper,u-1.5,u)); u=np.where(wash&over,u-2.5,u)
    u=np.where(near&over&~wash&~paper&(sat>26),np.maximum(u,2),u); box=box|(near&over); u=np.where(box,u,-9)
    p=1/(1+np.exp(-u))
    for _ in range(12): p=1/(1+np.exp(-(u*.8+6*(blur(p,2)-.5)+3*(blur(p,4)-.5)))); p[~box]=0
    ok=flood(p>.5,fg&(p>.5))
    # holes closed: paper-white pith belongs to its slice
    hole=~ok; edge=np.zeros_like(ok); edge[0]=edge[-1]=edge[:,0]=edge[:,-1]=True
    out=flood(hole,edge); inner=hole&~out; ok|=inner
    # Pith and pale stripes are lost to the paper: closed up between what is sure.
    def grow(a,r): return blur(a.astype(float),r)>1e-6
    shut=~grow(~grow(ok,7),7); ok|=shut&box&~(over&paper&(sat<2)&(L[...,0]>98.5)&~grow(ok,3))
    # crumbs left out
    left=ok.copy(); parts=[]
    while left.any():
        i=np.unravel_index(np.argmax(left),left.shape); one=np.zeros_like(left); one[i]=True; one=flood(left,one); left&=~one; parts.append(one)
    big=max([p.sum() for p in parts],default=0); parts=[p for p in parts if p.sum()>max(60,.05*big)]
    ok=np.any(parts,axis=0) if parts else ok&False
    s=blur(ok.astype(float),1)
    return A,np.clip((s-.3)/.45,0,1),m
# place.py found only a part of these: the box round all of it.
WHOLE={'missionarys_downfall':[[.25,0,.731,.269]],'three_dots_and_a_dash':[[.2893,.006,.7357,.1614]],'tia_mia':[[.228,.0512,.7857,.3928]],'lemon_mint':[[.3595,.0036,.606,.155]],'sherry_cobbler':[[.228,.044,.7369,.362]]}
def boxed(boxes,a,A):
    """Boxes that hold a whole piece each: two over one sprig become one, and none ends where its piece goes on."""
    L=lab(A); on=a>.5
    def part(b): x0,y0,x1,y1=[int(round(v*N)) for v in b]; return slice(max(0,y0),min(N,y1)),slice(max(0,x0),min(N,x1))
    def colour(b): s=part(b); m=on[s]; return L[s][m].mean(0) if m.sum()>30 else None
    out=[list(b) for b in boxes]
    while True:
        near=[]
        for i in range(len(out)):
            for j in range(i+1,len(out)):
                p,q=out[i],out[j]; ci,cj=colour(p),colour(q)
                gap=max(p[0],q[0])-min(p[2],q[2]); rows=min(p[3],q[3])-max(p[1],q[1])
                if ci is None or cj is None or gap>.05 or gap>-.03 and min(p[2]-p[0],q[2]-q[0])>.11 or rows<.2*min(p[3]-p[1],q[3]-q[1]): continue
                near.append((float(np.hypot(*(ci-cj)[1:]))+max(0,gap)*100,i,j))
        # The likest two first: a leaf belongs to its sprig before it belongs to the lime beside it.
        if not near or min(near)[0]>16: break
        _,i,j=min(near); p,q=out[i],out.pop(j)
        out[i]=[min(p[0],q[0]),min(p[1],q[1]),max(p[2],q[2]),max(p[3],q[3])]
    for b,first in zip(out,[list(b) for b in out]):
        for side,most in ((0,.05),(1,.05),(2,.05),(3,.05)):
            step=-1/N if side<2 else 1/N
            while abs(b[side]-first[side])<most and 0<b[side]+step<1:
                at=int(round(b[side]*N))+(-1 if side<2 else 0); at=min(N-1,max(0,at)); s=part(b)
                line=on[s[0],at] if side%2==0 else on[at,s[1]]
                near=L[s[0],at] if side%2==0 else L[at,s[1]]
                if line.sum()<2: break
                # Another piece begins here, of another colour.
                mine=colour(b)
                if mine is None or np.median(np.hypot(*(near[line]-mine).T[1:]))>32: break
                b[side]+=step
    # Two pieces that lie over each other fall together: either box alone would cut the other in a straight line.
    def through(p,q):
        """How much of a garnish the edges of p cut inside q."""
        y0,y1,x0,x1=[int(round(v*N)) for v in (max(p[1],q[1]),min(p[3],q[3]),max(p[0],q[0]),min(p[2],q[2]))]
        if y1<=y0 or x1<=x0: return 0
        return sum(int(on[y0:y1,min(N-1,int(round(v*N)))].sum()) for v in (p[0],p[2]) if q[0]<v<q[2])+sum(int(on[min(N-1,int(round(v*N))),x0:x1].sum()) for v in (p[1],p[3]) if q[1]<v<q[3])
    while True:
        pair=next(((i,j) for i in range(len(out)) for j in range(i+1,len(out)) if through(out[i],out[j])+through(out[j],out[i])>4),None)
        if not pair: break
        p,q=out[pair[0]],out.pop(pair[1])
        out[pair[0]]=[min(p[0],q[0]),min(p[1],q[1]),max(p[2],q[2]),max(p[3],q[3])]
    return [[round(v,4) for v in b] for b in out]
if __name__=='__main__':
    names=[a for a in sys.argv[2:] if not a.startswith('--')]; write='--write' in sys.argv
    ids=names or [i for i in sorted(rest) if rest[i].get('fruit')]
    S=220; W=[]; os.makedirs(sys.argv[1],exist_ok=True)
    for i in ids:
        A,a,m=matte(i); path=R+f'pour/{i}.webp'
        old=Image.open(path).convert('RGB'); side=old.size[0]
        o=np.asarray(old).copy(); new=np.asarray(Image.fromarray((a*255+.5).astype('uint8')).resize((side,side),Image.LANCZOS))
        # Run it once, on what cut.py has written: a second run learns from the first.
        # Bare paper that patch.py has taken out between leaves and glass stays out.
        paper=np.asarray(Image.fromarray((A.min(2)*255).astype('uint8')).resize((side,side),Image.LANCZOS))>=246
        new=np.where(paper&(o[...,0]==0)&(o[...,2]==0),0,new)
        o[...,2]=np.maximum(o[...,2],new)
        if i in HAND:
            page=Image.new('L',(side*4,side*4)); pen=ImageDraw.Draw(page)
            for line in HAND[i]: pen.polygon([(x*side*4,y*side*4) for x,y in line],fill=255)
            o[...,2]=np.asarray(page.resize((side,side),Image.LANCZOS))
        if write: Image.fromarray(o).save(path,lossless=True,quality=100,method=6)
        a=np.asarray(Image.fromarray(o[...,2]).resize((N,N),Image.BICUBIC)).astype(float)/255
        rest[i]['fruit']=[[round(f(p[e] for p in line),4) for f,e in ((min,0),(min,1),(max,0),(max,1))] for line in HAND[i]] if i in HAND else WHOLE.get(i) or boxed(rest[i]['fruit'],a,A)
        if i in NOTHING: rest[i]['fruit']=[b for n,b in enumerate(rest[i]['fruit']) if NOTHING[i] is not None and n not in NOTHING[i]]
        g=A*a[...,None]+np.array([.75,.8,.95])*(1-a[...,None])
        bx=rest[i]['fruit'] or [[.2,.05,.8,.4]]; x0=max(0,min(b[0] for b in bx)-.03);y0=max(0,min(b[1] for b in bx)-.03);x1=min(1,max(b[2] for b in bx)+.03);y1=min(1,max(b[3] for b in bx)+.06)
        s=max(x1-x0,y1-y0); c=[int(v*N) for v in (x0,y0,x0+s,y0+s)]; t=Image.new('RGB',(2*S,S))
        for b in bx: # the boxes themselves
            for r in range(2):
                g[int(b[1]*N):int(b[3]*N),min(N-1,int(b[2*r]*N))]=(.8,.2,.2); g[min(N-1,int(b[1+2*r]*N)),int(b[0]*N):int(b[2]*N)]=(.8,.2,.2)
        for k,z in enumerate((A,g)): t.paste(Image.fromarray((z*255).astype('uint8')).crop(c).resize((S,S)),(k*S,0))
        W.append((i,t))
    for p in range(0,len(W),40):
        w=W[p:p+40]; o=Image.new('RGB',(8*S,-(-len(w)//4)*S)); d=ImageDraw.Draw(o)
        for n,(i,t) in enumerate(w): o.paste(t,(n%4*2*S,n//4*S)); d.text((n%4*2*S+4,n//4*S+4),i,fill='black')
        o.save(f'{sys.argv[1]}/garnish{p//40}.png')
    if write:
        # One line of the file for each drink's boxes, everything else as place.py wrote it.
        text=open(R+'rest.json').read()
        for i in ids:
            at=text.index('"fruit":',text.index(f'"{i}":')); end=min(text.index(e,at)+len(e) for e in (']]','[]') if e in text[at:at+400])
            text=text[:at]+'"fruit":'+json.dumps(rest[i]['fruit'],separators=(',',':'))+text[end:]
        assert json.loads(text).keys()==json.loads(open(R+'rest.json').read()).keys(); open(R+'rest.json','w').write(text)
