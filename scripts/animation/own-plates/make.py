"""Take the catalog's watercolours apart, so that a drink somebody made up is painted with the same hand.

    python scripts/animation/own-plates/make.py [--write]

Needs numpy, scipy, pillow and opencv. A picture on white paper is two things: ink (lines, glass, ice, shadow) and paint
(how much of the drink's colour lies on a point). Both are read off a finished plate; whatever its garnish hid is painted
as it is on the other side of the glass, and its ice is taken out. Ice, foam and fruit come from other plates in the same
way. OwnPlate.swift puts them together again in the colours of the recipe.

Coast/own/<glass>.webp      four quarters: ink; paint; the room for the drink; the object
Coast/own/<ice>.webp        four quarters in half widths of the surface: ink; paint; what it covers; what stands out
Coast/own/<garnish>.webp    a cut-out
Coast/own.json              where everything sits, in hundredths of the side
"""
import colorsys, glob, json, os, sys
from functools import lru_cache
import cv2
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd

ROOT = os.path.abspath(os.path.dirname(os.path.abspath(__file__)) + '/../../..')
A = ROOT + '/Kit/Sources/Ink/Resources/Coast/'
R = {}
for f in glob.glob(ROOT + '/Kit/Sources/Catalog/Resources/recipes-*.json'):
    d = json.load(open(f))
    for r in d if isinstance(d, list) else d.get('recipes', []): R[r['id']] = r
P, Q = (json.load(open(A + f)) for f in ('pour.json', 'rest.json'))
n = 840
Y, X = np.mgrid[0:n, 0:n] / n * 100

def art(i):
    p = A + 'plates/' + i + '.webp'
    return Image.open(p if os.path.exists(p) else A + i + '.jpg').convert('RGB')
def dens(c): return -np.log(np.clip(c,.012,1))
def load(i):
    a=np.asarray(art(i).resize((n,n),Image.LANCZOS)).astype(float)/255
    edge=np.concatenate([a[2,::4],a[-3,::4],a[::4,2],a[::4,-3]]); a=np.clip(a/np.median(edge,0),0,1)
    m=np.asarray(Image.open(A+'pour/'+i+'.webp').convert('RGB').resize((n,n),Image.BILINEAR)).astype(float)/255
    return a,m
def smooth(x,a,b): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def rows_of(i):
    s=Q[i]['rows']; return np.array([[int(s[q+k:q+k+2],16) for k in (0,2,4)] for q in range(0,96,6)])/255
def separate(i,keep_r=.25):
    """The glass with water in it, and how much paint lies on every point (1 where the drink is as deep as it mostly is)."""
    a,m=load(i); pr=np.array(P[i]['profile']); D=nd.gaussian_filter1d(dens(rows_of(i)),1.5,axis=0,mode='nearest')
    mag=np.linalg.norm(D[3:14].mean(0)); dirn=D/np.linalg.norm(D,axis=1)[:,None]
    top,foot=pr[0][0],pr[-1][0]; u=np.clip((Y[:,0]-top)/(foot-top),0,1)*15
    BB=np.broadcast_to((np.stack([np.interp(u,range(16),dirn[:,k]) for k in range(3)],1)*mag)[:,None],(n,n,3))
    d=dens(a); bb=(BB*BB).sum(2); bo=BB.sum(2); db=(d*BB).sum(2); do=d.sum(2); det=bb*3-bo*bo
    t=(db*3-do*bo)/det; g=(do*bb-db*bo)/det
    t=np.where(g<0,db/bb,t); g=np.clip(g,0,None); g=np.where(t<0,do/3,g); t=np.clip(t,0,None)
    r=d-t[...,None]*BB-g[...,None]
    return np.exp(-(g[...,None]+keep_r*r*(t[...,None]>.05)+r*(t[...,None]<=.05))),t,a,m
def ell(cx,cy,a,b): return np.sqrt(((X-cx)/a)**2+((Y-cy)/b)**2)
def poly(ps):
    m=Image.new('L',(n*2,n*2)); d=ImageDraw.Draw(m)
    for p in ps: d.polygon([(x*n/50,y*n/50) for x,y in p],fill=255)
    return np.asarray(m.resize((n,n),Image.LANCZOS))/255.
def samp(c,x,y):
    at=[y/100*n,x/100*n]
    return nd.map_coordinates(c,at,order=1,mode='nearest') if c.ndim==2 else np.stack([nd.map_coordinates(c[...,k],at,order=1,mode='nearest') for k in range(c.shape[2])],-1)
class Part:
    def __init__(s,i):
        s.ink,s.t,_,s.m=separate(i,.1); s.t=s.t.copy(); s.m=s.m.copy(); s.pr=np.array(P[i]['profile']); s.rim=[v*100 for v in Q[i]['rim']]; s.foot=P[i]['foot']; s.solid=False; s.well=None; s.fruit=[[v*100 for v in f] for f in Q[i].get('fruit',[])]
    def set(s,w,ink,t): 
        w3=w[...,None]; s.ink=s.ink*(1-w3)+ink*w3; s.t=s.t*(1-w)+t*w
    def mirror(s,boxes=None,pad=2.5):
        c=s.rim[0]; w=np.zeros((n,n))
        for l,u,r,b in boxes or s.fruit: w=np.maximum(w,((X>l-pad)&(X<r+pad)&(Y>u-pad)&(Y<b+pad)).astype(float))
        w=nd.gaussian_filter(w,4); s.set(w,samp(s.ink,2*c-X,Y),samp(s.t,2*c-X,Y)); mm=samp(s.m,2*c-X,Y); mm[...,2]=0; s.m=s.m*(1-w[...,None])+mm*w[...,None]; return s
    def ring(s,donor,lo=.86,hi=1.16,down=3):
        """The rim of another glass where this one has a crust or fruit."""
        d=Part(donor); a,b,c,e=s.rim; f,g,h,k=d.rim; r=ell(a,b,c,e)
        th=1.6
        out=ell(a,b,c+th,e+th); inn=ell(a,b,c-th,max(.6,e-th)); w=nd.gaussian_filter(((out<1)&(inn>1)).astype(float),2)
        kx=h/c; x=f+(X-a)*kx; y=g+(Y-b)*(k/e)
        # keep the line as thick as it was
        rr=np.maximum(r,1e-6); ux=(X-a)/rr; uy=(Y-b)/rr; off=np.hypot(X-a-ux,Y-b-uy)*np.sign(r-1); L=np.hypot(ux,uy)
        x=f+ux/c*h+ux/np.maximum(L,1e-6)*off; y=g+uy/e*k+uy/np.maximum(L,1e-6)*off
        t=np.where(Y>b,samp(s.t,X,Y+down),.06); s.set(w,samp(d.ink,x,y),t); return s
    def blank(s,above,soft=1.6,glass=False):
        """Bare paper, with the wash of its surroundings running on (or, inside the rim, a clean empty wall)."""
        w=nd.gaussian_filter(nd.binary_dilation(above,iterations=2).astype(float),soft); hole=nd.binary_dilation(above,iterations=5)|(s.m[...,0]>.05)|(s.m[...,2]>.05)
        a=(~hole).astype(float); wash=nd.gaussian_filter(s.t*a,14)/np.maximum(nd.gaussian_filter(a,14),.02); wash=np.minimum(wash,.4)*smooth(nd.gaussian_filter(a,14),.0,.25)
        s.set(w,np.full((n,n,3),.985 if glass else 1.),.05 if glass else wash)
        if not glass: s.m*=1-w[...,None]
        return s
    def void(s,rim=1.4):
        """Nothing over the drink: neither ice nor cream, only the wall."""
        a,b,c,e=s.rim; top=s.pr[0,0]; q=s.pr[0]; r=np.interp(Y[:,0],[b,top],[c,q[1]])[:,None]
        z=(np.abs(X-a)<r-1.3)&(((Y>=b)&(ell(a,b,c+rim*.6,e+rim*.6)>1))|(ell(a,b,c-rim,max(.5,e-rim))<1))&(Y<top)&(ell(q[2],top,q[1]+.6,q[1]*q[3]+.6)>1); return s.blank(z,1.0,True)
    def room(s,edge=.95):
        if s.solid: return 1-smooth(ell(*s.well),.96,1.02)
        pr=s.pr; top,foot=pr[0,0],pr[-1,0]; c=lambda k:np.interp(Y[:,0],pr[:,0],pr[:,k])[:,None]
        u=np.abs(X-c(2))/c(1); body=(1-smooth(u,edge-.05,edge+.03))*(Y>=top)*(1-smooth(Y-foot-pr[-1,1]*pr[-1,3]*np.sqrt(np.clip(1-u*u,0,1)),-1.2,.2))
        sur=1-smooth(ell(pr[0,2],top,pr[0,1]*edge,pr[0,1]*edge*pr[0,3]),.93,1.01); return np.maximum(body,sur*(Y<=top+.2))
    def fill(s,d='enzoni'):
        """Takes the ice out: the calm drink of another glass, drawn out to the depth of this one."""
        d=Part(d); a,b=s.pr[[0,-1],0]; e,f=d.pr[[0,-1],0]; k=d.pr[0,1]/s.pr[0,1]
        y=np.where(Y<a,e+(Y-a)*k*d.pr[0,3]/s.pr[0,3],e+(Y-a)/(b-a)*(f-e)); x=d.pr[0,2]+(X-s.pr[0,2])*k; w=s.room(.93); s.set(w,samp(d.ink,x,y),samp(d.t,x,y)); return s
    def bridge(s,l,r,u,b):
        """The wall runs on where something of the old drink still stood out."""
        w=nd.gaussian_filter(((X>l)&(X<r)&(Y>u)&(Y<b)).astype(float),1.2); k=np.clip((X-l)/(r-l),0,1); g=lambda c:(samp(c,0*X+l-1,Y).T*(1-k).T+samp(c,0*X+r+1,Y).T*k.T).T; s.set(w,g(s.ink),g(s.t))
    def quiet(s):
        """The glass takes less of the colour than the drink in it."""
        o=np.clip(s.m[...,0]*1.5-.2,0,1)*(1-s.room(1.0)); s.t=s.t*(1-o*(1 if s.solid else .45)); return s
def solid(i,well,band,clean=None):
    s=Part(i); a,_=load(i); s.solid=True; s.well=well; cx,cy,A_,B_=well
    s.ink=np.where(s.m[...,:1]>.02,a,s.ink); body=(ell(*well)>1)&(Y>cy)
    if clean: clean(s)
    # everything over the front of the rim goes, then the far rim is laid as the near one seen from behind
    top=~((Y>cy)&(ell(*well)>1)&(X>cx-A_-band-1)&(X<cx+A_+band+1))&(Y<cy+B_+1)&((s.m[...,0]>.02)|(s.m[...,2]>.02)|(ell(*well)<1.1))
    top=nd.binary_dilation(top&(Y<cy),iterations=6)&(Y<cy)|(ell(*well)<1)
    front=s.ink.copy(); s.blank(top,1.2)
    back=((ell(cx,cy,A_+band,B_+band)<1)&(ell(*well)>1)&(Y<=cy)); w=nd.gaussian_filter(back.astype(float),1); s.set(w,samp(front,X,2*cy-Y),np.zeros((n,n))); s.m[...,0]=np.maximum(s.m[...,0],w)
    inn=nd.gaussian_filter((ell(*well)<1).astype(float),1); s.set(inn,np.ones((n,n,3))*.97,1-.0*Y); s.m[...,0]=np.maximum(s.m[...,0],inn); s.m[...,2]=0
    shade=smooth(ell(cx,cy+B_*.9,A_*1.02,B_*1.75),.8,1.05)*inn*(Y<cy); s.ink*=1-.35*shade[...,None]; s.t*=1-.3*shade
    s.pr=np.vstack([[cy,A_,cx,B_/A_],[s.pr[-1,0],s.pr[-1,1],s.pr[-1,2],s.pr[-1,3]]]); return s
@lru_cache(None)
def vessel(g):
    if g=='hurricane': s=Part('singapore_sling').mirror([(48,0,75,32)]); a,b,c,e=s.rim; s.blank((Y<b)&(ell(a,b,c+.4,e+.4)>1)&((np.abs(X-a)<c*.94)|(Y<b-e-1))&(s.m.max(2)>.03)|(Y<10)&(np.abs(X-a)<c+9)); s.ring('bacardi_cocktail',down=2); s.fill().void()
    elif g=='margarita': s=Part('margarita'); a,b,c,e=s.rim; s.blank((ell(a,b,c+1.4,e+1.4)>1)&(ell(a,b,c+4,e+4)<1)&(Y<b+.5),1); s.ring('bacardi_cocktail'); s
    elif g=='irishCoffee': s=Part('hot_spiked_cider').mirror([(56,5,72,29)]).fill(); s.blank((Y<14.5)&(X>38)&(X<60))
    elif g=='collins': s=Part('el_diablo').mirror().fill(); s.blank(Y<3.4,1); s.bridge(44.2,53,11.8,16.05)
    elif g=='teacup': s=Part('yuzu_toddy'); s.blank((Y<29.2)&(X>38)&(X<62))
    elif g=='copperMug': s=solid('moscow_mule',(44,32,20.6,3.7),1.8,lambda s:None)
    elif g=='julep': s=solid('coffee_julep',(48.9,30,25.2,5.0),2.6,lambda s:s.mirror([(5,0,34,40)],1))
    elif g=='tiki': s=solid('zombie',(51.2,30.6,14.4,2.0),1.7)
    elif g=='snifter': s=snifter()
    else: s=Part(dict(coupe='bacardi_cocktail',martini='jasmine',nickAndNora='gin_pahit',flute='bellini',wine='archangel',rocks='enzoni',highball='stork_club',shot='washington_apple_shot')[g])
    return s.quiet()
def snifter():
    s=Part('archangel'); a=s.pr[-1,0]; f=s.foot; cx=s.rim[0]; kx=1.26; ky=1.10; q=.42   # the bowl grows, the stem goes
    b=a+3.2; top=s.rim[1]-s.rim[3]; T=88-(f-b-6)*q*1-6*1.0-(b-top)*ky   # so that it still stands on 88
    yb=T+(b-top)*ky; ys=yb+(f-b-6)*q
    y=np.where(Y<yb,top+(Y-T)/ky,np.where(Y<ys,b+(Y-yb)/q,f-6+(Y-ys))); 
    kk=np.where(Y<yb,kx,np.where(Y<ys,kx+(1.12-kx)*smooth(Y,yb,ys),1.12)); x=cx+(X-50)/kk
    s.ink,s.t,s.m=samp(s.ink,x,y),samp(s.t,x,y),samp(s.m,x,y); g=lambda r:T+(r-top)*ky
    s.pr=np.array([[g(r),w*kx,50+(c-cx)*kx,e*ky/kx] for r,w,c,e in s.pr]); s.rim=[50,g(s.rim[1]),s.rim[2]*kx,s.rim[3]*ky]; s.foot=88; return s
HULL=dict(perroquet_tomate=[[(38,24),(38,22.3),(41,19.2),(45,16.2),(48,17.7),(52,22),(52,25)]],ward_eight=[[(39.5,24),(41.5,16.3),(49,13),(61,18.3),(60.5,24)]],
 mexican_firing_squad=[[(25,34),(27,31),(33,28.2),(43,24.5),(48.5,31),(50,35)],[(54,35),(56,30.5),(66,26),(75,30.8),(76,34)]],fancy_free=[[(31,42),(31.5,36.5),(34,33.5),(41,30.4),(65.5,33.6),(64,42)]],
 rusty_nail=[[(32,44),(33.4,40),(37,34.6),(43,30.4),(50,29),(57,30.4),(62.5,34.6),(66.5,40),(67.5,44)]],absinthe_frappe=[[(30.5,26),(32,22),(34,19.5),(39,15.4),(43,15.8),(45,14.4),(48,13),(50.5,12),(54,12.4),(57,14.4),(60,15),(64,17.4),(67.5,22),(68.5,26)]],
 bitter_mai_tai=[[(21,37),(22,32.5),(28,30.2),(33,27.4),(41,25.8),(50,23.8),(58,26.2),(66,27.7),(71,30.2),(77,33),(78,37)]])
@lru_cache(None)
def foamed(): return Part('clover_leaf')
@lru_cache(None)
def field(i):
    s=Part(i)
    if i=='rusty_nail': s.mirror([(58,8,84,51)])
    h=poly(HULL[i]); s.lie=np.maximum(s.room(.97),h); s.rise=nd.gaussian_filter(h,1.0); return s
# ---- fruit
C=lambda l,t,s,p:[(l+x*s/483,t+y*s/483) for x,y in p]
def E(cx,cy,rx,ry): return [(cx+rx*np.cos(q),cy+ry*np.sin(q)) for q in np.linspace(0,6.2832,60)]
TR=dict(
 lemonWheel=('lemon_sour',[E(62.1,12.9,10.75,11.3)]),
 limeWheel=('tommys_margarita',[C(48,8,34,E(323,238,193,199))]),
 orangeWheel=('bicicletta',[C(50,0,30,E(228,230,197,195))]),
 orangeTwist=('planters_punch',[C(58,6,34,[(58,262),(54,232),(72,150),(110,105),(165,92),(230,115),(290,165),(325,225),(342,300),(338,370),(300,415),(240,442),(208,432),(255,412),(290,370),(312,320),(300,275),(262,222),(225,185),(170,168),(140,190),(112,232),(85,262),(72,285)])]),
 orangeSlice=('tequila_sunrise',[C(50,2,28,[(40,122),(85,85),(150,48),(230,35),(310,55),(380,105),(430,180),(450,260),(435,350),(398,430),(340,385),(280,325),(240,310),(180,260),(100,180)])]),
 grapefruitSlice=('spumoni',[C(50,2,28,[(33,88),(75,50),(150,25),(230,28),(310,65),(380,130),(420,210),(430,290),(410,380),(375,445),(330,410),(270,345),(210,320),(140,230),(90,160)])]),
 lemonWedge=('erguotou_sprite',[C(50,2,28,[(42,132),(80,90),(150,52),(230,48),(310,80),(370,140),(405,220),(415,300),(400,370),(378,410),(330,375),(285,320),(235,300),(180,255),(110,190)])]),
 limeWedge=('gin_tonic',[C(50,2,28,[(65,115),(110,65),(180,42),(260,42),(330,80),(385,150),(402,240),(390,330),(362,402),(310,370),(270,330),(215,275),(150,210),(100,160)])]),
 mint=('white_port_tonic',[C(22,0,48,[(98,140),(135,100),(200,102),(262,115),(258,75),(280,40),(318,20),(345,60),(345,120),(400,98),(468,110),(440,145),(395,175),(345,200),(350,235),(325,262),(295,262),(285,235),(245,230),(250,200),(200,200),(150,180)])]),
 cherry=('singapore_sling',[C(48,0,18,[(68,440),(75,385),(110,352),(165,345),(155,250),(175,165),(220,110),(258,85),(262,62),(285,55),(308,68),(298,98),(270,98),(225,125),(190,175),(172,250),(180,345),(235,350),(282,390),(290,440),(275,500),(230,545),(170,555),(110,540),(78,495)])]),
 candiedGinger=('penicillin',[C(40,2,24,[(20,310),(25,245),(50,215),(85,180),(130,120),(175,65),(205,62),(235,88),(310,80),(365,45),(425,22),(455,45),(455,100),(425,170),(385,205),(375,300),(345,360),(310,382),(190,375),(120,355),(60,350)]),[(17.6,14.4),(41,13.0),(41,14.7),(17.6,15.4)],[(58,12.6),(80.4,11.4),(80.4,13.5),(58,14.3)],E(82.3,12.4,2.5,2.5)]),
 olive=('mexican_martini',[C(50,4,28,[(105,310),(175,258),(172,215),(195,160),(240,125),(300,118),(345,140),(355,152),(470,62),(462,36),(470,14),(492,6),(512,16),(516,38),(500,56),(484,62),(375,165),(392,200),(385,250),(350,295),(300,312),(245,308),(205,285),(185,262),(112,312)])]),
 cucumber=('pimms_cup_new_orleans',[C(48,2,28,E(237,264,185,181))]),
 pineapple=('bay_breeze',[C(52,2,32,[(25,95),(60,85),(100,50),(115,60),(190,50),(205,42),(215,60),(290,75),(315,70),(318,95),(365,110),(378,118),(375,150),(420,180),(428,195),(425,210),(435,240),(330,300),(185,410),(130,440),(110,350),(80,230),(45,140)])]),
 strawberry=('rossini',[C(50,0,24,[(50,195),(60,150),(90,120),(130,115),(85,85),(90,80),(150,100),(130,60),(135,48),(170,95),(195,110),(210,65),(225,50),(228,90),(222,110),(270,100),(318,100),(300,125),(262,140),(300,165),(340,190),(335,200),(290,195),(300,220),(290,290),(250,350),(195,395),(140,375),(85,330),(62,270)])]),
 berries=('clover_club',[C(36,8,28,[(40,235),(50,180),(90,145),(130,128),(180,145),(178,110),(210,85),(265,82),(310,100),(335,145),(330,155),(375,150),(405,185),(414,235),(395,262),(330,268),(270,262),(238,240),(200,245),(130,248),(75,245)])]),
 coffeeBeans=('espresso_martini',[C(38,8,24,p) for p in ([(80,195),(110,172),(165,180),(215,210),(232,245),(200,262),(140,262),(95,235)],[(178,150),(215,122),(275,118),(328,145),(320,185),(270,202),(210,195)],[(265,235),(290,200),(345,178),(395,182),(415,205),(405,240),(350,268),(290,262)])]),
 appleSlice=('washington_apple',[C(52,10,34,[(38,352),(50,260),(85,180),(145,115),(220,78),(305,66),(390,85),(450,130),(480,172),(440,205),(350,255),(275,300),(215,340),(170,352),(90,358)])]),
 celery=('virgin_mary',[C(44,0,38,[(122,430),(150,330),(160,285),(165,250),(120,220),(100,195),(62,165),(40,135),(70,125),(110,130),(100,90),(118,55),(150,65),(175,110),(195,88),(230,115),(235,150),(270,110),(335,72),(332,120),(380,130),(432,140),(420,165),(370,185),(395,210),(460,255),(440,290),(415,318),(360,290),(300,270),(240,285),(225,320),(200,440)])]),
 cinnamon=('mulled_wine',[C(50,20,30,[(272,80),(295,72),(328,90),(330,105),(350,98),(375,115),(370,140),(215,450),(135,445),(135,430),(78,436),(92,400)])]),
 umbrella=('blue_hawaii',[C(50,0,30,[(33,50),(60,52),(255,55),(275,45),(285,18),(313,25),(312,65),(330,110),(395,225),(415,270),(355,275),(300,250),(245,235),(208,222),(155,330),(135,315),(185,210),(160,195),(105,165),(60,110)])]),
 flower=('tia_mia',[C(50,14,28,[(55,370),(30,290),(28,230),(55,180),(110,150),(170,150),(180,160),(185,110),(215,82),(258,68),(300,90),(330,140),(325,160),(370,148),(430,155),(470,200),(475,250),(460,320),(410,372),(425,400),(415,428),(340,430),(255,430),(200,425),(185,385),(120,385),(70,385)])]),
 lychee=('lychee_martini',[C(22,6,62,[(60,150),(190,108),(187,90),(205,65),(240,58),(265,70),(270,40),(300,25),(345,35),(370,68),(430,48),(432,35),(450,32),(456,48),(445,60),(430,58),(372,78),(365,115),(330,130),(295,128),(280,145),(235,145),(200,130),(195,118),(66,158)])]),
 jasmine=('jasmine_breeze',[C(36,12,24,[(98,130),(100,118),(165,115),(215,160),(228,175),(240,110),(275,60),(295,52),(330,110),(328,170),(300,212),(350,212),(405,240),(410,250),(360,310),(300,320),(285,310),(290,360),(270,400),(240,425),(200,390),(180,330),(195,305),(140,325),(85,322),(50,295),(80,250),(130,235),(185,235),(140,200)])]),
 basil=('basil_julep',[C(8,0,44,[(103,255),(115,215),(165,165),(215,130),(270,125),(315,140),(285,118),(272,103),(320,115),(355,145),(370,80),(410,50),(470,35),(470,90),(440,145),(395,175),(410,200),(395,230),(340,265),(320,215),(300,225),(230,250),(150,255)])]),
 chili=('spicy_fifty',[C(68,0,40,[(48,215),(45,180),(60,140),(85,125),(95,115),(110,70),(140,35),(175,25),(180,40),(150,45),(125,75),(115,125),(150,150),(168,215),(160,300),(130,380),(85,450),(85,430),(118,370),(128,300),(125,230),(112,185),(95,175),(78,220),(55,222)])]),
 passionFruit=('dons_special_daiquiri',[C(40,2,26,[(52,230),(60,170),(110,100),(180,60),(250,48),(330,55),(400,90),(430,150),(435,220),(415,290),(370,330),(280,350),(240,320),(200,330),(150,315),(90,270)])]),
 grapes=('transfusion',[C(26,0,46,[(15,95),(105,85),(110,50),(140,28),(180,30),(205,55),(235,38),(270,45),(290,55),(315,32),(350,35),(375,65),(378,78),(450,75),(460,58),(480,54),(500,64),(500,88),(480,98),(460,94),(450,85),(378,90),(365,125),(330,140),(295,130),(280,120),(250,135),(215,120),(190,135),(150,140),(115,120),(108,95),(15,100)])]),
 straw=('painkiller',[C(56,0,24,[(128,345),(232,25),(250,15),(278,25),(278,42),(180,330),(170,350)])]),
 lemonTwist=('dry_martini',[C(56,2,32,[(72,225),(85,180),(130,120),(180,90),(240,88),(290,115),(325,150),(342,200),(335,240),(300,285),(255,310),(225,340),(230,370),(258,400),(230,408),(195,370),(193,335),(225,300),(270,270),(285,235),(275,190),(270,165),(255,130),(215,130),(165,165),(135,200),(130,230)])]),
)
LESS=dict(mint=(Y>22.6),cinnamon=(Y>46.2)|(X<56.4)&(Y<45),grapes=(Y>12.4),celery=(Y>33.6),chili=(Y>18)&(X<74.4),limeWedge=(Y>18.6)&(X<66.6),orangeSlice=(Y>18.4)&(X<66),lemonWedge=(Y>18.6)&(X<66.2),grapefruitSlice=(Y>19)&(X<66),strawberry=(X>63.6)&(Y>16.6),orangeTwist=(Y>22.8)&(X<64),passionFruit=(Y>20))
ROUND=dict(orangeWheel=(64.2,14.3,(Y>18.4)&(X<67.6+(Y-19.6)*.32)),cucumber=(61.7,17.3,(Y>20.4)&(X<65.6)),limeWheel=(70.7,24.8,(Y>31.6)&(X<74.4)),lemonWheel=(62.1,12.9,(Y>18.9)&(X<63.9)))
def cut(name):
    i,shapes=TR[name]; a,m=load(i)
    if name in ROUND:  # below the drink's surface a wheel is what it is on its other side
        cx,cy,hid=ROUND[name]; w=nd.gaussian_filter(hid.astype(float),1.5)[...,None]; a=a*(1-w)+samp(a,2*cx-X,2*cy-Y)*w
    if name=='jasmine':  # the rim it stood behind runs over a petal
        r=(slice(int(.147*n),int(.172*n)),slice(int(.48*n),int(.54*n))); b=nd.gaussian_filter1d(a[r[0].stop+4,r[1]],3,axis=0); u=b*.97; t=np.linspace(0,1,r[0].stop-r[0].start)[:,None,None]; a=a.copy(); a[r]=u*(1-t)+b*t
    s=Image.new('L',(n*2,n*2)); d=ImageDraw.Draw(s)
    for pl in shapes: d.polygon([(x*n/50,y*n/50) for x,y in pl],fill=255)
    p=np.asarray(s.resize((n,n),Image.LANCZOS))/255.>.5
    inn=nd.binary_erosion(p,iterations=6); near=nd.binary_dilation(p,iterations=4)
    g=np.full((n,n),cv2.GC_BGD,np.uint8); g[near]=cv2.GC_PR_BGD; g[p]=cv2.GC_PR_FGD; g[inn]=cv2.GC_FGD
    ys,xs=np.where(near); l,r,u,b=max(0,xs.min()-14),min(n,xs.max()+14),max(0,ys.min()-14),min(n,ys.max()+14); sub=(a[u:b,l:r]*255).astype(np.uint8).copy(); gg=g[u:b,l:r].copy()
    cv2.grabCut(cv2.cvtColor(sub,cv2.COLOR_RGB2BGR),gg,None,np.zeros((1,65)),np.zeros((1,65)),4,cv2.GC_INIT_WITH_MASK)
    f=np.zeros((n,n),bool); f[u:b,l:r]=(gg==1)|(gg==3); f=nd.binary_fill_holes(f|inn) if name not in('orangeTwist','lemonTwist') else f|inn
    f=nd.binary_opening(f,iterations=1)|inn; lab,k=nd.label(f); sz=nd.sum(f,lab,range(1,k+1)); f=np.isin(lab,1+np.where(sz>(60 if name!='olive' else sz.max()*.5))[0])
    if name in LESS: f&=~LESS[name]
    if name not in('lemonWheel','jasmine','lychee','appleSlice','straw','umbrella','berries','olive'):
        white=nd.gaussian_filter(dens(a).sum(2),.8)<.13; lab,k=nd.label(white&nd.binary_dilation(p,iterations=5)); sz=nd.sum(white,lab,range(1,k+1)); f&=~np.isin(lab,1+np.where(sz>70)[0])
    al=nd.gaussian_filter(f.astype(float),1.0); al=np.clip((al-.25)/.6,0,1)
    # the edge takes its colour from within, not from the paper beside it
    core=nd.binary_erosion(f,iterations=2); core=core if core.sum()>40 else f; idx=nd.distance_transform_edt(~core,return_indices=True)[1]; edge=~core&(al>0)
    col=a.copy(); q=a[idx[0],idx[1]]; dark=a.sum(2)<q.sum(2); col[edge]=np.where(dark[...,None],a,q*.75+a*.25)[edge]; return col,al

def turned(name,shift,sat,val,other=None):
    """The same peel from another fruit."""
    a,al=cut(name); h,b,v=[c.copy() for c in np.moveaxis(cv2.cvtColor(a.astype(np.float32),cv2.COLOR_RGB2HSV),-1,0)]
    pith=1-smooth(b,.25,.6); h=(h+shift*(1-pith))%360; c=cv2.cvtColor(np.stack([h,np.clip(b*sat,0,1),np.clip(v*(1-(1-val)*(1-pith)),0,1)],-1).astype(np.float32),cv2.COLOR_HSV2RGB); return c,al
def rosemary():
    """No plate has any: a sprig drawn needle by needle, in the greens of the mint."""
    k=4; m=Image.new('RGBA',(n*k,n*k),(90,120,70,0)); d=ImageDraw.Draw(m); rng=np.random.default_rng(4); at=lambda q:(50+4*np.sin(q*1.5)+3*q,40-24*q); px=lambda p:(p[0]*n*k/100,p[1]*n*k/100)
    for j in range(46):
        q=.1+.9*j/46; x,y=at(q); side=1 if j%2 else -1; L=(4.6-2.2*q)*rng.uniform(.8,1.1); g=np.radians(rng.uniform(28,58)); ux,uy=side*np.sin(g)+.15,-np.cos(g); w=.42; f=rng.uniform(.75,1.2)
        tip=(x+ux*L,y+uy*L); mid=(x+ux*L*.45,y+uy*L*.45); c=tuple(int(v*f) for v in (104,142,84)); pts=[px(p) for p in ((x,y),(mid[0]-uy*w,mid[1]+ux*w),tip,(mid[0]+uy*w,mid[1]-ux*w))]
        d.polygon(pts,fill=c+(255,)); d.line(pts+[pts[0]],fill=(52,78,46,255),width=2*k//2); d.line([px((x,y)),px((x+ux*L*.85,y+uy*L*.85))],fill=(170,196,138,255),width=k)
    d.line([px(at(q)) for q in np.linspace(-.12,1,40)],fill=(112,92,58,255),width=3*k)
    a=np.asarray(m.resize((n,n),Image.LANCZOS)).astype(float)/255; tone=nd.gaussian_filter(rng.normal(size=(n,n)),5)*6*.06; return np.clip(a[...,:3]+tone[...,None],0,1),a[...,3]
def tool(name,l,t,side):
    m=Image.open(A+'tool-'+name+'.webp').convert('RGBA'); w=int(side*n/100); c=Image.new('RGBA',(n,n),(200,190,150,0)); c.paste(m.resize((w,w),Image.LANCZOS),(int(l*n/100),int(t*n/100))); a=np.asarray(c).astype(float)/255; return a[...,:3],a[...,3]
def crust(i,box=None):
    s=Part(i); a,m=load(i); al=m[...,0]
    if box: s.mirror(box); a=s.ink*np.exp(-s.t[...,None]*np.array([.05,.09,.16])); al=np.maximum(al,samp(al,2*s.rim[0]-X,Y)); a=1-(1-a)*1.5
    r=s.rim; band=nd.gaussian_filter(((ell(r[0],r[1],r[2]+2.4,r[3]+2.2)<1)&(ell(r[0],r[1],r[2]-1.5,max(.4,r[3]-1.4))>1)).astype(float),1); grey=1-smooth(a.max(2)-a.min(2),.2,.34); return a,band*al*grey
def nutmeg():
    a,_=load('alexander'); d=dens(a).sum(2); far=d-nd.median_filter(d,19); w=((X>30)&(X<67)&(Y>15.2)&(Y<20.8)); return np.full((n,n,3),(.60,.33,.16)),nd.gaussian_filter(np.clip(far/.8,0,1)*w,.4)
def steam():
    a,_=load('yuzu_toddy'); d=dens(a).sum(2); w=smooth(X,38,42)*(1-smooth(X,56,60))*smooth(Y,5,9)*(1-smooth(Y,26,33)); return np.full((n,n,3),(.74,.71,.67)),np.clip(d*.9,0,.6)*w
def leaves():
    s=Part('mojito'); a,_=load('mojito'); h=cv2.cvtColor(a.astype(np.float32),cv2.COLOR_RGB2HSV); g=nd.gaussian_filter(((h[...,1]>.36)&(h[...,0]>70)&(h[...,0]<125)).astype(float),1.6)>.5
    lab,k=nd.label(g); sz=nd.sum(g,lab,range(1,k+1)); g=np.isin(lab,1+np.where(sz>400)[0]); return a,np.clip(nd.gaussian_filter(nd.binary_fill_holes(g).astype(float),1)*1.2-.1,0,1)*s.room(.96)*smooth(Y,24,27)
def crown():
    a,m=load('ramos_gin_fizz'); s=samp(a,X+6.4,Y); w=nd.gaussian_filter(((X>46.6)&(X<51.6)&(Y<16)).astype(float),2)[...,None]; a=a*(1-w)+s*w
    p=poly([[(36.8,28.4),(36.2,25),(36.8,19.5),(39.2,14.8),(43.2,11.6),(48,10.4),(54,11),(58.6,13.6),(61.6,17.3),(62.6,22),(62.4,26),(61.6,28.6),(56,30.6),(50,31.2),(43,30.6)]]); return a,nd.gaussian_filter(p,.8)
# name: how to get it, the plate its size is measured on, where it touches, how it sits, and where on the drink that is
# wall: hangs on the rim; drink: stands on the drink; across: lies over the glass; whole: as wide as the glass
SITS={k:(lambda k=k:cut(k),TR[k][0],None,'wall',None) for k in ('lemonWheel','limeWheel','orangeWheel','lemonWedge','limeWedge','orangeSlice','grapefruitSlice','orangeTwist','lemonTwist','cucumber','pineapple','strawberry','appleSlice','chili')}
SITS.update({k:(lambda k=k:cut(k),TR[k][0],at,how,to) for k,at,how,to in [('mint',(53,22.4),'drink',(-.2,-.1)),('cherry',(54.6,20.4),'drink',(.05,.7)),('berries',(50,22),'drink',(0,.45)),('coffeeBeans',(50,18),'drink',(0,.05)),
 ('celery',(56,33),'drink',(.4,.1)),('cinnamon',(58,46),'drink',(.4,.1)),('umbrella',(59.3,20.2),'drink',(.5,-.1)),('jasmine',(47.5,24),'drink',(.05,.1)),('basil',(41,23),'drink',(-.15,0)),('straw',(63.5,17),'drink',(.45,-.2)),
 ('passionFruit',(53,19.5),'drink',(.12,.5)),('flower',(56,34),'drink',(.55,.1)),('candiedGinger',(53,14.5),'across',(0,.2)),('olive',(63,20),'across',(.05,.2)),('lychee',(53,18),'across',(0,.2)),('grapes',(50,8.8),'across',(0,.2))]})
SITS.update(limeTwist=(lambda:turned('lemonTwist',30,.86,.86),'dry_martini',None,'wall',None),grapefruitTwist=(lambda:turned('orangeTwist',-21,.72,1),'planters_punch',None,'wall',None),
 coriander=(lambda:(lambda c,a:(c,a*(1-smooth(Y,20.5,22.5))))(*turned('celery',18,1.05,.74)),'virgin_mary',(58,22),'drink',(-.1,0)),rosemary=(rosemary,'negroni',(50,42),'drink',(.1,.1)),onion=(lambda:tool('onion',40,20,24),'dry_martini',(52,33),'across',(0,.2)),
 saltRim=(lambda:crust('batanga'),'batanga',None,'whole',None),sugarRim=(lambda:crust('brandy_crusta',[(56,3,76,20)]),'brandy_crusta',None,'whole',None),nutmeg=(nutmeg,'alexander',(49,17.6),'dust',None),steam=(steam,'yuzu_toddy',(48.6,32),'drink',(0,-.6)),
 leaves=(leaves,'mojito',None,'within',None),crown=(crown,'ramos_gin_fizz',(49.4,30),'heap',None))
SMALL=dict(jasmine=(.95,.68),coriander=(.62,.62),flower=(.9,.9))
DIAM=dict(coupe=9.5,martini=10.5,nickAndNora=7,rocks=8.5,highball=7,collins=6.2,copperMug=8.5,wine=7.5,flute=5.5,hurricane=7.5,tiki=8,shot=5.2,margarita=11,snifter=7,irishCoffee=7.5,julep=8.8,teacup=8.5)  # cm across the mouth
ICE=dict(cubes='mexican_firing_squad',cubesTall='perroquet_tomate',cubesBowl='ward_eight',bigCube='fancy_free',sphere='rusty_nail',crushed='bitter_mai_tai',crushedTall='absinthe_frappe')
GLASSES=list(DIAM)
def sheets(path,ink,t,room,thing):
    """The ink; the paint on it; and, half as large, where the drink can be beside where the thing is."""
    g=lambda v:np.repeat(np.clip(v,0,1)[...,None],3,2); im(ink).save(path+'.webp',quality=90,method=6); im(g(t)).save(path+'-t.webp',quality=90,method=6)
    a,b=[im(g(v)) for v in (room,thing)]; s=(a.width//2,a.height//2); m=Image.new('RGB',(s[0]*2,s[1])); [m.paste(v.resize(s,Image.BOX),(k*s[0],0)) for k,v in enumerate((a,b))]; m.save(path+'-m.webp',quality=90,method=6)
def im(a): return Image.fromarray((np.clip(a,0,1)*255+.5).astype('uint8'))
def main(out):
    os.makedirs(out,exist_ok=True); J=dict(glasses={},ice={},fruit={},lumps={}); lying=json.load(open(A+'rest.json')); f=lambda v:[round(float(q),2) for q in v]
    for g in GLASSES:
        v=vessel(g); sheets(f'{out}/{g}',v.ink,v.t/2.5,v.room(.95),v.m[...,0])
        o=v.m[...,0]>.5; ys,xs=np.where(o); J['glasses'][g]=dict(rim=f(v.rim if not v.solid else [v.well[0],v.well[1],v.well[2]+1.5,v.well[3]+1.2]),profile=[f(r) for r in np.array([[y,*[np.interp(y,v.pr[:,0],v.pr[:,k]) for k in (1,2,3)]] for y in np.linspace(v.pr[0,0],v.pr[-1,0],13)])],
            box=f([xs.min()/n*100,ys.min()/n*100,xs.max()/n*100,ys.max()/n*100]),across=DIAM[g],**(dict(solid=1) if v.solid else {}))
        Image.fromarray(np.dstack([np.clip(v.m[...,0],0,1)*255,np.clip(v.m[...,1],0,1)*255,np.zeros((n,n))]).astype('uint8')).resize((270,270),Image.LANCZOS).save(f'{out}/{g}-cut.webp',quality=80)
    for k,i in [*ICE.items(),('foam','clover_leaf')]:
        d=field(i) if i in HULL else Part(i); p=d.pr[0]; a=p[1]; low=min(3.4,(d.pr[-1,0]-p[0])/a+.1) if k!='foam' else .6; W=460; H=int(W*(low+.78)/2.12); x=p[2]+a*(-1.06+2.12*np.arange(W)/W)[None].repeat(H,0); y=p[0]+a*(-.78+(low+.78)*np.arange(H)/H)[:,None].repeat(W,1)
        fade=1-smooth(y,d.pr[-1,0]-4,d.pr[-1,0]+1); lie=samp(d.lie,x,y)*fade if k!='foam' else np.ones((H,W)); rise=samp(d.rise,x,y) if k!='foam' else np.zeros((H,W))
        sheets(f'{out}/{k}',samp(d.ink,x,y),samp(d.t,x,y)/2.5,lie,rise); J['ice'][k]=[round(low,3),round(float(p[3]),3)]
        if k in('cubes','cubesTall','cubesBowl','bigCube','sphere'): J['lumps'][k]=[[round(float(v),4) for v in ((q[0]*100-p[2])/a,(q[1]*100-p[0])/a,q[2]*100/a,*q[3:])] for q in lying[i].get('ice',[])]
    for k,(get,plate,at,how,to) in SITS.items():
        a,al=get(); ys,xs=np.where(al>.05); l,r,u,b=max(0,xs.min()-2),min(n,xs.max()+3),max(0,ys.min()-2),min(n,ys.max()+3); rm=[v*100 for v in Q[plate]['rim']]; at=at or (rm[0]+rm[2],rm[1]-(3.6 if k=='appleSlice' else 0)); sx,sy=SMALL.get(k,(1,1))
        if how in('whole','heap'): at=(rm[0],rm[1]) if how=='whole' else at; unit=[rm[2],rm[3]]
        elif how in('within','dust'): q=P[plate]['profile'][0]; at=(q[2],q[0]) if how=='within' else at; unit=[q[1],q[1]*q[3]]
        else: unit=[2*rm[2]/DIAM[R[plate]['glass']]]*2
        Image.fromarray(np.dstack([np.clip(a,0,1)*255,np.clip(al,0,1)*255]).astype('uint8'),'RGBA').crop((l,u,r,b)).save(f'{out}/{k}.webp',quality=88,method=6)
        J['fruit'][k]=dict(box=[round(v,3) for v in ((l/n*100-at[0])*sx,(u/n*100-at[1])*sy,(r-l)/n*100*sx,(b-u)/n*100*sy)],unit=[round(v,3) for v in unit],sits=how,**(dict(at=list(to)) if to else {}))
    json.dump(J,open(out+'.json','w'),separators=(',',':'),sort_keys=True); print(sum(os.path.getsize(f) for f in glob.glob(out+'/*'))//1024,'KB')
if __name__=='__main__': main(A+'own' if '--write' in sys.argv else sys.argv[1])
