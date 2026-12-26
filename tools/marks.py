# Следы боя для панелей: считаем РЕЛЬЕФ (карту высот), из него — свет слева-сверху. Прозрачный слой: тёмное = тень, светлое = блик/металл.
import numpy as np, os
from scipy import ndimage as nd
from PIL import Image
O='/home/claude/Last-Wall/assets/ui/damage/'; N=512
yy,xx=np.mgrid[0:N,0:N].astype(np.float32); U=(xx-N/2)/(N/2); V=(yy-N/2)/(N/2)
def noise(rng,s): 
    n=nd.gaussian_filter(rng.standard_normal((N,N)),s); return (n/np.abs(n).max()).astype(np.float32)
def light(h,k):   # яркость склона относительно плоской панели; свет из левого верхнего угла
    gx=nd.sobel(h,1)*k; gy=nd.sobel(h,0)*k; n=np.sqrt(gx**2+gy**2+1); L=np.array([-.5,-.65,.57]); return (-gx*L[0]-gy*L[1]+L[2])/n-L[2]
def compose(shade,metal=None,black=None,rgbm=(205,200,188)):
    a=np.clip(np.abs(shade)*1.7,0,.85); c=np.where(shade[...,None]>0,np.array([238,232,216.]),np.array([6,6,8.]))
    def over(c,a,c2,a2): 
        ao=a2+a*(1-a2); return (c2*a2[...,None]+c*(a*(1-a2))[...,None])/np.maximum(ao,1e-4)[...,None],ao
    if metal is not None:
        mc=np.clip(np.array(rgbm)*(1+shade[...,None]*.9),0,255); c,a=over(c,a,mc,metal)
    if black is not None: c,a=over(c,a,np.array([5,5,7.])*np.ones_like(c),black)
    return c,a
def save(n,c,a,size=192):
    im=Image.fromarray(np.dstack([np.clip(c,0,255),np.clip(a,0,1)*255]).astype(np.uint8)); im=im.resize((size,size),Image.LANCZOS); im.save(O+n+'.png'); return im
ims=[]
def dent(n,seed,parts,crease=0):
    r=np.random.default_rng(seed); w1=noise(r,40)*.13; w2=noise(r,38)*.13; h=np.zeros((N,N),np.float32)
    for (cx,cy,rx,ry,ang,d) in parts:
        x=U-cx+w1; y=V-cy+w2; X=(x*np.cos(ang)+y*np.sin(ang))/rx; Y=(-x*np.sin(ang)+y*np.cos(ang))/ry
        q=np.sqrt(X*X+Y*Y); h=np.minimum(h,-d*np.clip(1-q**2.4,0,1)**.8); h+=.10*d*np.exp(-((q-1.08)/.10)**2)      # ямка + валик по краю
    if crease: 
        x=U*np.cos(crease)+V*np.sin(crease)+w1*.6; y=-U*np.sin(crease)+V*np.cos(crease); h-=.25*np.exp(-(x/.03)**2)*np.clip(1-(y/.6)**2,0,1)
    h=nd.gaussian_filter(h,7); s=light(h,11)*.8; s*=np.clip((1-np.maximum(np.abs(U),np.abs(V)))*8,0,1)
    fleck=np.clip(noise(r,2.6)*3-1.0,0,1)*np.clip(np.abs(s)*2.5,0,1)    # краска облупилась на изгибе
    s=s+np.clip(h,-1,0)*.1
    c,a=compose(s,fleck); ims.append(save(n,c,a))
dent('dent_1',1,[(0,0,.62,.55,.3,.8)]); dent('dent_2',2,[(0,0,.8,.3,.35,.7)]); dent('dent_3',3,[(-.05,.05,.6,.45,-.5,.85)],crease=.9); dent('dent_4',4,[(-.32,-.12,.36,.34,0,.7),(.32,.2,.42,.33,.4,.75)])
def scratch(n,seed,lines):
    r=np.random.default_rng(seed); h=np.zeros((N,N),np.float32); m=np.zeros((N,N),np.float32); jag=nd.gaussian_filter1d(r.standard_normal((len(lines),N*3)),60,axis=1)*8
    for i,(p0,p1,bow,wd) in enumerate(lines):
        t=np.linspace(0,1,2600); x=(p0[0]+(p1[0]-p0[0])*t+bow[0]*np.sin(np.pi*t)+1)*N/2; y=(p0[1]+(p1[1]-p0[1])*t+bow[1]*np.sin(np.pi*t)+1)*N/2
        w=wd*np.sin(np.pi*np.clip(t*.93+.05,0,1))**.45*(1+.22*np.interp(t*N*3,np.arange(N*3),jag[i])); lift=np.interp(t,np.linspace(0,1,40),r.random(40))>.1
        acc=np.full((N,N),9.,np.float32)
        for X,Y,W,k in zip(x[::6],y[::6],w[::6],lift[::6]):
            if not k: continue
            x0,x1,y0,y1=[int(np.clip(v,0,N)) for v in (X-16,X+17,Y-16,Y+17)]
            acc[y0:y1,x0:x1]=np.minimum(acc[y0:y1,x0:x1],np.hypot(xx[y0:y1,x0:x1]-X,yy[y0:y1,x0:x1]-Y)/max(W,.6))
        m=np.maximum(m,np.clip(1.25-acc,0,1)); h-=np.clip(1-acc/1.1,0,1)*.6; h+=np.exp(-((acc-1.35)/.3)**2)*.3
    s=light(nd.gaussian_filter(h,1.2),5); c,a=compose(s,np.clip(m*1.3,0,.92)*(0.75+.25*noise(r,3)),rgbm=(188,183,172)); ims.append(save(n,c,a))
scratch('scratch_1',5,[((-.92,.25),(.92,-.2),(0,.08),3.4)])
scratch('scratch_2',6,[((-.7,-.75),(.35,.75),(.12,0),6),((-.35,-.85),(.62,.8),(.12,0),7.5),((.02,-.72),(.85,.6),(.12,0),5)])
scratch('scratch_3',7,[((-.8,.5),(.75,.35),(0,-.75),5),((-.6,.55),(.4,.2),(0,-.6),2.4)])
rr=np.random.default_rng(8); scratch('scratch_4',8,[((x:=rr.uniform(-.7,.4)),0) and ((x,(y:=rr.uniform(-.45,.45))),(x+rr.uniform(.15,.5),y+rr.uniform(-.05,.1)),(0,rr.uniform(-.02,.02)),rr.uniform(1.4,3)) for _ in range(26)])
def hole(n,seed,R,tears):
    r=np.random.default_rng(seed); th=np.arctan2(V,U); q=np.hypot(U,V); k=np.linspace(-np.pi,np.pi,721)
    pet=np.zeros(721); rag=nd.gaussian_filter1d(r.standard_normal(721),5,mode='wrap')*.12
    for a0 in np.linspace(-np.pi,np.pi,tears,endpoint=False)+r.uniform(-.25,.25,tears): 
        d=np.abs((k-a0+np.pi)%(2*np.pi)-np.pi); pet=np.maximum(pet,np.clip(1-d/.16,0,1)*r.uniform(.35,1.0))
    f=np.interp(th,k,pet); g=np.interp(th,k,rag); rad=R*(1+g+.55*f); rim=R*(1.75+g*2.2-.25*f)
    hb=1/(1+np.exp(-(rad-q)*90)); mt=1/(1+np.exp(-(rim-q)*60))
    h=np.where(q<rim,.55*np.clip(1-np.abs((q-rad*1.18)/(rim-rad*.9+1e-3)),0,1),0)-.16*np.exp(-((q-rim*1.0)/(R*.55))**2)*(q>rim)
    h+=noise(r,6)*.05*mt; s=light(nd.gaussian_filter(h,2),13); soot=np.clip(1-(q/(R*3.4))**1.3,0,1)*.55*(.8+.5*noise(r,16))
    c,a=compose(s,mt*.95,hb,(150,147,140)); sa=soot*(1-a); ao=a+sa; c=(c*a[...,None]+np.array([16,11,8.])*sa[...,None])/np.maximum(ao,1e-4)[...,None]
    ims.append(save(n,c,ao*np.clip((1-q)*9,0,1)))
hole('hole_1',9,.2,5); hole('hole_2',10,.33,8); hole('hole_3',12,.16,3)
def blood(n,seed,kind):
    r=np.random.default_rng(seed); f=np.zeros((N,N),np.float32); w=noise(r,20)*.07+noise(r,7)*.03
    def el(x,y,rx,ry,k=1): 
        global_=k*np.clip(1.5-np.hypot((U-x+w)/rx,(V-y+w)/ry)*1.0,0,1.5); np.maximum(f,global_,out=f)
    if kind=='hand':      # ладонь мазнула вправо-вниз: 4 пальца тянут полосы
        for i in range(4):
            y=-.42+i*.23; L=r.uniform(.9,1.25); el(-.55,y,.12,.1)
            st=np.clip(1-np.abs((V-y-(U+.55)*.18+w*.7)/(.085-.02*(U+.55))),0,1)*((U>-.55)&(U<-.55+L))*np.clip(1.25-(U+.55)/L,0,1); st*=np.clip(.75+1.6*nd.gaussian_filter(r.standard_normal((N,N)),(1.2,45))*8,0,1.3); np.maximum(f,st*1.3,out=f)
        el(-.72,.05,.17,.4)
    else:
        el(0,-.45,.34,.25)
        for i in range(6):
            x=r.uniform(-.3,.3); L=r.uniform(.35,1.2); st=np.clip(1.3-np.abs((U-x+w*.3)/(.035)),0,1.2)*((V>-.45)&(V<-.45+L)); np.maximum(f,st,out=f); el(x,-.45+L,.05,.075)
        for i in range(26): a=r.uniform(0,6.28); d=r.uniform(.35,.85); s_=r.uniform(.012,.045); el(d*np.cos(a),-.35+d*np.sin(a)*.7,s_,s_)
    a=np.clip(nd.gaussian_filter(f,1.6)*3-1.0,0,1); th=np.clip(nd.gaussian_filter(f,6),0,1.3); s=light(th*a,14)
    c=np.array([92,6,12.])*(1.15-.5*th[...,None])+np.clip(s,0,1)[...,None]*120+np.clip(s,-1,0)[...,None]*40; a*=np.clip((1-np.maximum(np.abs(U),np.abs(V)))*12,0,1); ims.append(save(n,c,a*.93))
blood('smear_1',11,'hand'); blood('smear_2',13,'drip')
p=Image.new('RGB',(192*5,192*3),(58,64,74))
for i,m in enumerate(ims): p.paste(m,(i%5*192,i//5*192),m)
p.save('/home/claude/gd/m.png'); print(len(ims))
