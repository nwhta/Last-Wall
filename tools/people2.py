# Люди Last Wall: SDF ("глина") -> сетка -> упрощение в Blender -> развёртка -> текстура, нарисованная в 3D.
# Координаты как в Godot: y вверх, лицом в -Z, метры.
import numpy as np, sys, json
from scipy import ndimage as nd
from skimage import measure
from PIL import Image
V3=lambda *a: np.array(a,np.float32)
rng=np.random.default_rng(3); NZ=nd.gaussian_filter(rng.standard_normal((64,64,64)),1.0,mode='wrap'); NZ/=NZ.std()
def noise(P,f):  # 3D-шум ~N(0,1), f - ячеек на метр
    return nd.map_coordinates(NZ,(P*f+100).T,order=1,mode='grid-wrap').astype(np.float32)
def cone(a,b,ra,rb):
    a,b=V3(*a),V3(*b); d=b-a; L=max(float(d@d),1e-9)
    def f(P):
        t=np.clip((P-a)@d/L,0,1); return np.linalg.norm(P-a-t[:,None]*d,axis=1)-(ra+(rb-ra)*t)
    return f
def ell(c,r):
    c,r=V3(*c),V3(*r)
    def f(P):
        q=P-c; k0=np.linalg.norm(q/r,axis=1); k1=np.linalg.norm(q/r**2,axis=1); return k0*(k0-1)/np.maximum(k1,1e-6)
    return f
def rot(ax,ay,az):
    from scipy.spatial.transform import Rotation as R
    return R.from_euler('yxz',[ay,ax,az],degrees=True).as_matrix().astype(np.float32)
def box(c,h,r=.01,a=(0,0,0)):
    c,h=V3(*c),V3(*h)-r; M=rot(*a)
    def f(P):
        q=np.abs((P-c)@M)-h; return np.linalg.norm(np.maximum(q,0),axis=1)+np.minimum(q.max(1),0)-r
    return f
def cut(f,g): return lambda P: np.maximum(f(P),g(P))
def below(y): return lambda P: P[:,1]-y
def above(y): return lambda P: y-P[:,1]
def fold(f,amp=.004,fr=22,ax=(1,.45,1)):   # складки ткани
    ax=V3(*ax); return lambda P: f(P)+amp*np.sin(noise(P*ax,fr*.35)*2.6)
class M:   # набор деталей: (sdf, материал, сглаживание с предыдущими)
    def __init__(s): s.p=[]
    def add(s,f,m,k=.004): s.p.append((f,m,k)); return s
    def d(s,P):
        r=None
        for f,m,k in s.p:
            v=f(P)
            if r is None: r=v; continue
            h=np.maximum(k-np.abs(r-v),0)/k; r=np.minimum(r,v)-h*h*k*.25
        return r
    def mat(s,P): return np.argmin(np.stack([f(P) for f,_,_ in s.p]),0)
SK,SK2='skin','skin'
def head(b,beard=.0):
    b.add(cone((0,1.45,.012),(0,1.57,0),.056,.052),'skin',.02)
    b.add(ell((0,1.665,.004),(.084,.112,.1)),'skin',.03); b.add(ell((0,1.606,-.036),(.06,.055,.062)),'skin',.05)
    b.add(cone((0,1.668,-.094),(0,1.636,-.118),.010,.0155),'skin',.014)
    for s in (-1,1):
        b.add(cone((s*.012,1.688,-.092),(s*.05,1.69,-.078),.013,.011),'skin',.016); b.add(ell((s*.045,1.638,-.076),(.022,.02,.02)),'skin',.02); b.add(ell((s*.087,1.652,.008),(.013,.032,.021)),'skin',.01)
    b.add(cone((-.02,1.603,-.092),(.02,1.603,-.092),.009,.009),'skin',.014)
def torso(b,m,big=1.0,low=None):
    b.add(cut(fold(ell((0,.955,.004),(.17,.12,.125))),below(1.0)),low or m,.004); b.add(cut(fold(ell((0,.955,.004),(.168,.12,.123))),above(.99)),m,.004); b.add(fold(ell((0,1.1,.0),(.155*big,.17,.115*big))),m,.05)
    b.add(fold(ell((0,1.3,.004),(.195*big,.18,.132*big))),m,.06); b.add(cone((-.165*big,1.415,.01),(.165*big,1.415,.01),.066,.066),m,.05)
    b.add(cone((-.05,1.485,.012),(.05,1.485,.012),.05,.05),m,.03)
def belt(b): 
    b.add(cut(cut(ell((0,1.0,.004),(.181,.4,.137)),above(.995)),below(1.035)),'leather',.004); b.add(box((0,1.015,-.133),(.028,.022,.01),.004),'metal')
def arm(b,s,E,H,cloth,bare=False,glove=False,sh=(.215,1.405,.01),fing=None,off=(0,0,0)):
    S=(s*sh[0],sh[1],sh[2]); E,H=np.array(E),np.array(H); o=np.array(off)
    b.add(cone(S,S,.07,.07),cloth,.05)
    if bare:
        m=np.array(S)*.38+E*.62; b.add(fold(cone(S,m,.066,.058),.003),cloth,.03); b.add(cone(m-(m-np.array(S))*.04,m+(m-np.array(S))*.04,.063,.063),cloth,.006)
        b.add(cone(S,E,.05,.045),'skin',.01); b.add(cone(E,E*.5+H*.5,.046,.044),'skin',.03); b.add(cone(E*.5+H*.5,H,.043,.031),'skin',.03)
    else:
        b.add(fold(cone(S,E,.064,.053)),cloth,.03); b.add(fold(cone(E,H*.93+E*.07,.053,.041)),cloth,.03); w=H*.9+E*.1; b.add(cone(w,w+(H-E)*.03,.045,.045),cloth,.006)
    d=(H-E)/np.linalg.norm(H-E); f=np.array(fing) if fing is not None else d; f=f/np.linalg.norm(f); hm='glove' if glove else 'skin'
    b.add(cone(H,H+f*.055,.034,.036),hm,.02); b.add(cone(H+f*.055,H+f*.1,.031,.024),hm,.014); b.add(cone(H+f*.02,H+f*.065+np.array([-s*.03,.022,0]),.016,.013),hm,.01)
def gun(b,A,D,up=(0,1,0),L=1.0,scope=False,mg=False):   # A - рукоять, D - куда смотрит ствол
    A=np.array(A,float); D=np.array(D,float); D/=np.linalg.norm(D); U=np.array(up,float); U-=D*(U@D); U/=np.linalg.norm(U); X=np.cross(U,D); R=np.stack([X,U,-D],1).astype(np.float32)
    def bx(c,h,r=.006,m='gun'):
        c=np.array(c,float); w=A+X*c[0]+U*c[1]+D*c[2]; h_=V3(*h)-r; ww=V3(*w)
        def f(P,ww=ww,h_=h_,r=r): q=np.abs((P-ww)@R)-h_; return np.linalg.norm(np.maximum(q,0),axis=1)+np.minimum(q.max(1),0)-r
        b.add(f,m,.003)
    pt=lambda x,y,z: tuple(A+X*x+U*y+D*z)
    bx((0,.05,.06),(.022,.034,.13)); b.add(cone(pt(0,.055,.15),pt(0,.055,.52*L),.0125,.0115),'gun'); b.add(cone(pt(0,.055,.5*L),pt(0,.055,.55*L),.017,.017),'gun')
    bx((0,.045,.26),(.022,.024,.085),.01,'wood'); bx((0,-.02,-.0),(.014,.045,.018),.008,'wood'); bx((0,.03,-.2),(.016,.036,.1),.012,'wood'); b.add(cone(pt(0,.04,-.05),pt(0,.035,-.15),.014,.016),'gun')
    if mg: bx((.0,-.045,.09),(.045,.055,.055),.01,'olive'); bx((0,.092,.06),(.02,.01,.1),.004); b.add(cone(pt(0,.02,.42),pt(-.02,.0,.27),.007,.007),'gun'); b.add(cone(pt(0,.02,.42),pt(.02,.0,.27),.007,.007),'gun')
    else: bx((0,-.05,.1),(.012,.065,.024),.006)
    if scope: b.add(cone(pt(0,.115,-.02),pt(0,.115,.17),.02,.023),'gun'); bx((0,.095,.07),(.008,.02,.03))
def cap(b,m):
    b.add(cut(ell((0,1.7,.008),(.098,.095,.114)),above(1.702)),m,.004); b.add(cut(cut(ell((0,1.71,.008),(.1,.3,.116)),above(1.698)),below(1.757)),m,.004); b.add(box((0,1.707,-.135),(.068,.007,.046),.007,(-12,0,0)),m,.012)
def pouches(b,m='pouch',y=1.09,xs=(-.1,-.035,.035,.1),big=1.0):
    for x in xs: 
        z=-.128*big+abs(x)*.25; b.add(box((x,y,z-.012),(.029,.048,.024),.009,(0,-x*160,0)),m); b.add(box((x,y+.032,z-.03),(.031,.018,.01),.005,(0,-x*160,0)),m)
def vest(b,m='vest'):
    b.add(cut(cut(ell((0,1.26,.004),(.212,.26,.152)),above(1.1)),below(1.42)),m,.012)
    for s in (-1,1): b.add(cone((s*.1,1.4,-.115),(s*.105,1.478,.01),.026,.026),m,.02); b.add(cone((s*.105,1.478,.01),(s*.1,1.38,.13),.026,.026),m,.02)
def leg(b,s,cloth,pad=True):
    x=s*.1; b.add(fold(cone((x*.95,.93,.005),(x*1.12,.52,-.012),.093,.07),.005),cloth,.01); b.add(fold(cone((x*1.12,.52,-.012),(x*1.12,.25,.012),.067,.06),.006),cloth,.04); b.add(fold(ell((x*1.12,.235,.012),(.069,.05,.073)),.004),cloth,.03)
    b.add(cone((x*1.12,.24,.012),(x*1.12,.085,.016),.055,.05),'boot',.01); b.add(cone((x*1.12,.06,.02),(x*1.18,.05,-.1),.05,.043),'boot',.03); b.add(cut(cone((x*1.12,.03,.028),(x*1.18,.03,-.105),.054,.049),below(.026)),'sole',.004)
    b.add(box((x*1.12+s*.077,.66,.0),(.022,.07,.056),.012,(0,0,-s*3)),cloth,.012); b.add(box((x*1.12+s*.084,.715,.0),(.02,.02,.06),.008),cloth,.004)
    if pad: b.add(box((x*1.12,.5,-.078),(.045,.058,.018),.016,(6,0,0)),'pad',.006)
def strap(b,a,c,m='strap',r=.017): # ремень по груди: полоса на поверхности торса
    a,c=V3(*a),V3(*c); d=(c-a)/np.linalg.norm(c-a); n=np.cross(d,V3(0,0,1)); n/=np.linalg.norm(n)
    def f(P): return np.maximum(np.maximum(ell((0,1.26,.004),(.208,.30,.146))(P),np.abs((P-a)@n)-r),np.maximum(P[:,1]-1.46,1.0-P[:,1]))
    b.add(f,m,.002)
# ---- персонажи: словарь узел -> (модель, точка поворота)
def build(kind):
    B=M(); out={'Body':(B,(0,0,0),2600)}; cl={'worker':'pants','officer':'camo2'}.get(kind,'camo')
    for n,s in (('Leg_L',1),('Leg_R',-1)):
        b=M(); leg(b,s,cl,kind not in('officer','sarge')); out[n]=(b,(s*.1,.94,0),520)
    top={'worker':'shirt','officer':'camo2'}.get(kind,'camo'); torso(B,top,1.06 if kind in('sarge','machinegunner') else 1.0,cl); head(B); belt(B)
    if kind in('officer','worker','rifleman'): B.add(cut(ell((0,1.655,.016),(.0895,.09,.105)),lambda P: np.maximum(P[:,1]-1.71,-.03-P[:,2])),'hair',.004)
    if kind=='rifleman':
        vest(B); pouches(B,y=1.13); B.add(cut(ell((0,1.7,.012),(.123,.115,.14)),above(1.688)),'helmet',.004); B.add(cut(cut(ell((0,1.7,.012),(.13,.3,.147)),above(1.683)),below(1.698)),'helmet',.006)
        for s in(-1,1): B.add(cone((s*.088,1.69,-.02),(s*.05,1.565,-.055),.007,.007),'leather')
        B.add(box((0,1.28,.19),(.125,.15,.06),.03),'pouch'); B.add(cone((-.13,1.46,.19),(.13,1.46,.19),.045,.045),'pouch')
        A=(-.13,1.2,-.17); D=(.5,-.12,-.35); gun(B,A,D); d=np.array(D)/np.linalg.norm(D)
        arm(B,-1,(-.3,1.17,.02),(-.165,1.175,-.12),top,glove=True,fing=(.6,.1,-.5)); arm(B,1,(.3,1.16,-.06),(.10,1.12,-.29),top,glove=True,fing=(-.6,.45,-.3))
    if kind in('machinegunner','sarge'):
        cap(B,'camo'); strap(B,(-.17,1.46,0),(.17,1.05,0),'ammo',.026); strap(B,(.13,1.46,0),(-.12,1.02,0),'strap',.014)
        pouches(B,y=.985,xs=(-.135,.12)); B.add(cone((-.19,.9,.05),(-.19,.98,.05),.04,.035),'olive')
        B.add(cut(ell((0,1.655,.016),(.0905,.09,.106)),lambda P: np.maximum(P[:,1]-1.71,-.03-P[:,2]+0*P[:,0])),'hair',.004)
        if kind=='sarge':
            A=(-.11,1.2,-.14); gun(B,A,(.05,.0,-1),L=1.1,mg=True); arm(B,-1,(-.31,1.17,.07),(-.135,1.165,-.09),'camo',bare=True,fing=(.35,.2,-.8)); arm(B,1,(.27,1.13,-.13),(-.03,1.205,-.40),'camo',bare=True,fing=(-.9,.35,-.2))
        else:
            arm(B,1,(.3,1.16,.03),(.3,.92,-.03),'camo',bare=True); b=M(); arm(b,-1,(-.32,1.2,-.06),(-.425,1.2,-.25),'camo',bare=True,sh=(.215,1.405,.01),fing=(-.25,.12,-.8)); out['Arm_R']=(b,(-.24,1.42,0),620)
            gun(B,(.1,1.12,.2),(-.42,-.62,.0),up=(.5,-.4,0),mg=True)
    if kind=='officer':
        B.add(cut(cut(ell((0,1.72,.01),(.1,.3,.116)),above(1.7)),below(1.742)),'camo2',.004); B.add(ell((0,1.765,.006),(.142,.034,.148)),'camo2',.01); B.add(box((0,1.7,-.128),(.062,.006,.038),.006,(-18,0,0)),'leather',.004); B.add(ell((0,1.735,-.122),(.016,.016,.008)),'brass')
        B.add(cone((0,1.03,.0),(0,.86,.0),.17,.2),top,.03); B.p[-1]=(cut(ell((0,.98,.004),(.2,.2,.15)),lambda P: np.maximum(P[:,1]-1.02,.84-P[:,1])),top,.02)
        for y in(1.1,1.19,1.28,1.37): B.add(ell((0,y,-.128 if y>1.15 else -.116),(.011,.011,.012)),'brass')
        for s in(-1,1): B.add(box((s*.09,1.31,-.12),(.04,.042,.014),.008,(0,-s*18,0)),top,.004); B.add(box((s*.16,1.482,.01),(.05,.01,.032),.006,(0,0,-s*14)),'brass',.004)
        strap(B,(.15,1.46,0),(-.15,1.03,0),'leather',.016); arm(B,-1,(-.29,1.17,.03),(-.3,.93,-.03),top); arm(B,1,(.3,1.17,-.02),(.2,1.18,-.25),top,fing=(-.35,.35,-.3)); B.add(box((.155,1.24,-.3),(.028,.062,.018),.008),'gun'); B.add(cone((.17,1.29,-.3),(.17,1.45,-.3),.006,.005),'gun'); B.add(box((-.185,.93,.0),(.022,.07,.045),.01),'leather')
    if kind=='sniper':
        hood=ell((0,1.655,.03),(.122,.155,.135)); face=ell((0,1.65,-.13),(.066,.085,.09)); B.add(lambda P: np.maximum(hood(P),-face(P))+.009*noise(P*V3(1,.35,1),42)*.6,'ghillie',.01)
        B.add(lambda P: cut(cut(ell((0,1.36,.01),(.265,.19,.18)),above(1.2)),below(1.52))(P)+.011*noise(P*V3(1,.25,1),38)*.6,'ghillie',.02)
        pouches(B,y=1.1); gun(B,(-.03,1.2,.215),(.42,.62,.0),up=(0,0,1),L=1.15,scope=True)
        for s in(-1,1): B.add(cone((s*.032,1.672,-.13),(s*.034,1.668,-.215),.023,.03),'gun',.004); arm(B,s,(s*.29,1.36,-.19),(s*.105,1.6,-.185),'camo',glove=True,fing=(-s*.55,.75,.0))
    if kind=='worker':
        B.add(cut(ell((0,1.7,.01),(.118,.11,.135)),above(1.7)),'hard',.004); B.add(cut(cut(ell((0,1.7,-.008),(.13,.3,.165)),above(1.694)),below(1.706)),'hard',.006); B.add(cone((0,1.8,-.05),(0,1.8,.07),.013,.013),'hard',.014)
        B.add(cut(cut(ell((0,1.24,.004),(.206,.28,.144)),above(1.03)),below(1.44)),'hivis',.01)
        for s in(-1,1): B.add(cone((s*.1,1.4,-.11),(s*.105,1.474,.01),.03,.03),'hivis',.02); B.add(cone((s*.105,1.474,.01),(s*.1,1.38,.12),.03,.03),'hivis',.02); arm(B,s,(s*.285,1.14,-.06),(s*.235,1.0,-.33),top,glove=True,fing=(-s*.35,-.1,-.8))
        b=M(); b.add(box((0,1.06,-.42),(.24,.125,.15),.012),'crate'); 
        for y in(.965,1.155): b.add(box((0,y,-.42),(.246,.016,.156),.006),'crate2')
        for x in(-.15,.15): b.add(box((x,1.06,-.42),(.018,.13,.156),.006),'crate2')
        out['Box']=(b,(0,1.06,-.42),420)
    return out
# ---- краски
def C(h): return np.array([int(h[i:i+2],16) for i in(0,2,4)],np.float32)/255
def paint(m,P,N,kind):
    n1=noise(P,23); n2=noise(P+7,23); f=noise(P,90)*.03+noise(P,220)*.03; n=len(P)
    def flat(h,j=.0): return C(h)*np.ones((n,1),np.float32)*(1+f+j*n1)[:,None]
    if m in('camo','camo2'):
        c=flat('5f6644' if m=='camo' else '68694a'); 
        for t,h in((n1>.45,'3b4a2c'),(n2>.75,'6e5a3c'),(noise(P+3,32)>1.15,'23281d')): c[t]=(C(h)*(1+f)[:,None])[t] if m=='camo' else c[t]*.86
        return c
    if m=='skin':
        base={'sarge':'b98262','machinegunner':'b07c5c','officer':'c49374','rifleman':'c08c6c','worker':'a5714f','sniper':'b98668'}[kind]; c=flat(base,.03); x,y,z=P[:,0],P[:,1],P[:,2]; face=(y>1.54)&(z<-.02)
        ax=np.abs(x)
        def mix(w,h): 
            w=np.clip(w,0,1)[:,None]; c[:]=c*(1-w)+C(h)*w
        mix(face*np.exp(-((ax-.045)/.022)**2-((y-1.632)/.02)**2)*.35,'c4563c'); mix((z<-.105)*(y>1.62)*(y<1.66)*.25,'b8482f')
        st={'sarge':.62,'machinegunner':.62,'worker':.5,'officer':.12,'rifleman':.22,'sniper':.2}[kind]; mix(face*np.clip((1.625-y)/.02,0,1)*np.clip((.085-ax)/.02,0,1)*(y>1.54)*(1+.4*noise(P,300))*st,'3a2c24')
        if st>.4: mix(face*np.exp(-((y-1.622)/.007)**2)*(ax<.034)*.8,'2f231c')
        mix(face*np.exp(-((ax-.036)/.021)**2-((y-1.669)/.014)**2)*.6,'4a2c22')                                   # глазница
        e=((ax-.035)/.0155)**2+((y-1.668)/.0072)**2; mix(face*(e<1),'e8e0d2'); mix(face*((((ax-.034)**2+(y-1.6685)**2)**.5)<.0062),'2a1c14'); mix(face*(e<1.7)*(y>1.6735),'2a1a14')   # белок, зрачок, веко
        mix(face*(np.abs(y-(1.689-(ax-.035)*.25))<.0058)*(ax>.012)*(ax<.06),'2e211a')                              # бровь
        mix(face*(np.abs(y-1.604)<.0032)*(ax<.027),'4a1f1a'); mix(face*(np.abs(y-1.598)<.005)*(ax<.022)*.5,'a8543f')
        return c
    T={'leather':'3a2a1d','boot':'33281f','sole':'15130f','metal':'8c8a80','gun':'24262a','wood':'5a3820','olive':'4a5236','pouch':'5b5a3c','vest':'474a35','strap':'5e4d33','pad':'2e3326','helmet':'525a40','glove':'3a352b','brass':'c9a044','hair':'3a3531','shirt':'54606c','pants':'4d4a42','hivis':'d9691c','hard':'e0a81e','crate':'5b6b3e','crate2':'424d2e','ghillie':'59603a','ammo':'5a4a2c'}
    c=flat(T[m],.05)
    if m=='ammo':   # патроны ленты
        d=V3(.34,-.41,0); d/=np.linalg.norm(d); t=((P@d)*52)%1; w=(t>.22)*(t<.8); c[w>0]=(C('c89a3c')*(1+.35*np.sin(t*np.pi))[:,None])[w>0]
    if m=='hivis': w=(np.abs(P[:,1]-1.13)<.02)|((np.abs(np.abs(P[:,0])-.1)<.017)&(P[:,1]>1.13)); c[w]=C('d6d9cc')*(1+f)[w][:,None]
    if m=='ghillie': w=noise(P*V3(1,.2,1),50); c=np.where((w>.6)[:,None],C('8a7d4c'),np.where((w<-.7)[:,None],C('2f3a1f'),c))
    if m in('helmet','hard','gun','metal','olive','crate','crate2'): w=np.clip(noise(P+5,60)-1.5,0,1)[:,None]; c=c*(1-w*.6)+C('9a948a')*w*.6
    if m=='boot': w=np.clip((.09-P[:,1])*9+.25*n1,0,.6)[:,None]; c=c*(1-w)+C('6a5a44')*w
    if m in('pants','camo','camo2'): pass
    return c
PROJ=None   # {'views': [(img, box, axis_h, sign, cx_axis)], 'ext': ...} — см. make_heroes2.py
def project(P,N):
    """Цвет с листа для точек P (модель: +y вверх, лицом в −z). Возвращает (цвет, вес 0..1 — нашёлся ли рисунок)."""
    out=np.zeros((len(P),3),np.float32); wsum=np.zeros(len(P),np.float32)
    for v in PROJ['views']:
        im,(x0,y0,x1,y1),hax,sgn,dirv,yr,hr=v['img'],v['box'],v['h'],v['sign'],v['dir'],v['yr'],v['hr']
        w=np.clip(N@np.array(dirv,np.float32),0,1)**2
        if not w.any(): continue
        # по горизонтали: координата модели hax (0=x, 2=z) → пиксели; по вертикали: yr — какая ось модели вверх на картинке
        hv=P[:,hax]; vv=P[:,yr]
        H=im.shape[0]; W=im.shape[1]
        px=(x0+x1)/2+sgn*(hv-hr[0])*hr[1]
        py=y1-(vv-v['vmin'])*v['vs'] if not v.get('top') else (y0+y1)/2+(vv)*v['vs']
        ix=np.clip(px.astype(int),0,W-1); iy=np.clip(py.astype(int),0,H-1)
        col=im[iy,ix,:3]; al=im[iy,ix,3]
        ok=(px>=x0)&(px<x1)&(py>=y0)&(py<y1)&(al>0.5)
        ww=w*ok
        out+=col*ww[:,None]; wsum+=ww
    return out/np.maximum(wsum,1e-6)[:,None], np.clip(wsum*2.5,0,1)
def texture(parts,tris,W=512):
    # tris: [(узел, uv(3,2), pos(3,3))]; заливаем каждый треугольник точками
    img=np.zeros((W,W,3),np.float32); has=np.zeros((W,W),bool); by={}
    for node,uv,pos in tris:
        q=np.stack([uv[:,0]*W-.5,(1-uv[:,1])*W-.5],1); lo=np.maximum(np.floor(q.min(0)-1),0).astype(int); hi=np.minimum(np.ceil(q.max(0)+1),W-1).astype(int)
        xs,ys=np.meshgrid(np.arange(lo[0],hi[0]+1),np.arange(lo[1],hi[1]+1)); T=np.array([q[1]-q[0],q[2]-q[0]]).T; det=np.linalg.det(T)
        if abs(det)<1e-9: continue
        ab=np.linalg.solve(T,np.stack([xs.ravel()-q[0,0],ys.ravel()-q[0,1]])); a,b=ab; ok=(a>-.12)&(b>-.12)&(a+b<1.12)
        if not ok.any(): continue
        p=pos[0]+a[ok,None]*(pos[1]-pos[0])+b[ok,None]*(pos[2]-pos[0]); by.setdefault(node,[]).append((ys.ravel()[ok],xs.ravel()[ok],p))
    for node,l in by.items():
        Y=np.concatenate([t[0] for t in l]); X=np.concatenate([t[1] for t in l]); P=np.concatenate([t[2] for t in l]).astype(np.float32); m=parts[node][0]; e=.003
        for _ in range(2):   # притянуть к настоящей "глине"
            g=np.stack([m.d(P+V3(*(e*(np.arange(3)==i))))-m.d(P-V3(*(e*(np.arange(3)==i)))) for i in range(3)],1); N=g/np.maximum(np.linalg.norm(g,axis=1),1e-6)[:,None]; P=P-N*np.clip(m.d(P),-.02,.02)[:,None]
        ao=np.ones(len(P),np.float32)
        for h,wt in((.012,14),(.035,6),(.08,2.2)): ao-=np.clip(h-m.d(P+N*h),0,None)*wt
        ao=np.clip(ao,.32,1); mi=m.mat(P); names=[q[1] for q in m.p]; c=np.zeros((len(P),3),np.float32)
        for u in set(names):
            s=np.isin(mi,[i for i,nm in enumerate(names) if nm==u])
            if s.any(): c[s]=paint(u,P[s],N[s],KIND)
        sh=(.86+.2*N[:,1]-.1*N[:,2])*ao
        # ИЗМЕНЕНО 26.12.2026, 20:40: РИСУНОК С ЛИСТА ChatGPT (PROJ задаёт make_heroes2.py). Каждую точку тела красим цветом
        #   с того вида листа, куда она смотрит: спереди/сзади/слева/справа (у собаки ещё сверху). Вес вида — насколько точка к нему повёрнута.
        #   Руки, кисти и оружие в листе в другой позе (А-поза), поэтому их оставляем своей краской.
        if PROJ:
            bones=np.array(getattr(m,'b',['']*len(names)))[mi] if hasattr(m,'b') else np.array(['']*len(P))
            skip=np.array([str(b).startswith(('arm_','fore_','hand_','gun')) for b in bones])
            pc,pw=project(P,N)
            k=np.clip(pw*(~skip),0,1)[:,None]*.9
            c0=c.copy(); c=c*(1-k)+pc*k; sh=sh*(1-k[:,0])+np.sqrt(np.clip(sh,0,2))*k[:,0]
            # рукава и перчатки: та же ткань, что и на теле, — переносим её новый цвет (во сколько раз изменился цвет ткани на теле)
            for u in set(names):
                s_all=np.isin(mi,[i for i,nm in enumerate(names) if nm==u]); a=s_all&~skip&(k[:,0]>.3); b=s_all&skip
                if a.sum()>30 and b.any():
                    ratio=np.clip(c[a].mean(0)/np.maximum(c0[a].mean(0),1e-3),.4,2.5); c[b]=np.clip(c[b]*ratio,0,1)
        img[Y,X]=c*sh[:,None]*1.12; has[Y,X]=True
    idx=nd.distance_transform_edt(~has,return_distances=False,return_indices=True); return np.clip(img[tuple(idx)],0,1)
def mesh(m,h=.0065):
    lo=V3(-.62,-.02,-.78); hi=V3(.62,1.9,.42); ax=[np.arange(lo[i],hi[i],h,np.float32) for i in range(3)]
    # сначала грубая сетка, чтобы не считать пустоту
    H=h*6; cx=[np.arange(lo[i],hi[i]+H,H,np.float32) for i in range(3)]; G=np.stack(np.meshgrid(*cx,indexing='ij'),-1); D=m.d(G.reshape(-1,3)).reshape(G.shape[:3]); near=np.abs(D)<H*1.9+.02
    ijk=[np.minimum(np.round((ax[i]-lo[i])/H).astype(int),len(cx[i])-1) for i in range(3)]; mask=near[np.ix_(*ijk)]; vol=np.where(D[np.ix_(*ijk)]<0,-1,1).astype(np.float32)*.05
    I=np.argwhere(mask); P=I.astype(np.float32)*h+lo; o=np.empty(len(P),np.float32)
    for s in range(0,len(P),400000): o[s:s+400000]=m.d(P[s:s+400000])
    vol[mask]=o; v,f,_,_=measure.marching_cubes(vol,0,spacing=(h,)*3); return v+lo,f
