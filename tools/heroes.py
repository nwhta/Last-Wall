# Шесть героев вылазки со скелетом. Форма и краски — people2.py; здесь ещё каждая деталь знает свою КОСТЬ (b.bone).
import sys; sys.path.insert(0,'/home/claude/work')
import numpy as np, people2 as pp
from people2 import *
class H(M):
    def __init__(s): super().__init__(); s.b=[]; s.bone='chest'
    def add(s,f,m,k=.004): s.b.append(s.bone); return super().add(f,m,k)
    def on(s,b): s.bone=b; return s
T0={}
def legs(b,cl,pad=True):
    for s,n in((1,'L'),(-1,'R')):
        i=len(b.p); leg(b,s,cl,pad)
        names=['thigh_','shin_','shin_','shin_','foot_','foot_','thigh_','thigh_','shin_']
        for k in range(i,len(b.p)): b.b[k]=names[k-i]+n
def arm3(b,s,E,Hd,cloth,**kw):
    n='L' if s>0 else 'R'; i=len(b.p); arm(b,s,E,Hd,cloth,**kw); c=len(b.p)-i
    nm=['arm_']*3+['arm_','fore_','fore_']+['hand_']*3 if kw.get('bare') else ['arm_','arm_','fore_','fore_']+['hand_']*3
    assert len(nm)==c,(len(nm),c)
    for k in range(c): b.b[i+k]=nm[k]+n
    J[n]=(np.array([s*.215,1.405,.01]),np.array(E,float),np.array(Hd,float))
J={}
def hair_back(b,m='hair'): b.add(cut(ell((0,1.655,.016),(.0905,.09,.106)),lambda P: np.maximum(P[:,1]-1.71,-.03-P[:,2])),m,.004)
def build(kind):
    b=H(); J.clear(); big=1.0
    if kind=='rex': return dog()
    cl={'sarge':'camo','hawk':'navy','roxy':'overall','bigjoe':'denim','doc':'pants'}[kind]; top={'sarge':'camo','hawk':'navy','roxy':'overall','bigjoe':'plaid','doc':'coat'}[kind]
    big={'sarge':1.06,'bigjoe':1.22,'hawk':.9,'roxy':.9,'doc':.97}[kind]
    legs(b,cl,kind in('hawk','roxy')); i=len(b.p); b.on('chest'); torso(b,top,big,cl); b.b[i]='hips'; b.b[i+1]='spine'; b.b[i+2]='spine'
    b.on('head'); i=len(b.p); head(b); b.b[i]='chest'; b.on('spine'); belt(b)
    if kind=='sarge':
        b.on('head'); cap(b,'camo'); hair_back(b); b.on('chest'); strap(b,(-.17,1.46,0),(.17,1.05,0),'ammo',.026); strap(b,(.13,1.46,0),(-.12,1.02,0),'strap',.014)
        b.on('hips'); pouches(b,y=.985,xs=(-.135,.12)); b.add(cone((-.19,.9,.05),(-.19,.98,.05),.04,.035),'olive')
        b.on('gun'); A=(-.11,1.2,-.14); gun(b,A,(.05,0,-1),L=1.1,mg=True); arm3(b,-1,(-.31,1.17,.07),(-.135,1.165,-.09),'camo',bare=True,fing=(.35,.2,-.8)); arm3(b,1,(.27,1.13,-.13),(-.03,1.205,-.40),'camo',bare=True,fing=(-.9,.35,-.2))
    if kind=='hawk':
        b.on('head'); hood=ell((0,1.66,.028),(.112,.142,.13)); face=ell((0,1.645,-.13),(.068,.09,.095)); b.add(lambda P: np.maximum(fold(hood,.005)(P),-face(P)),'cloak',.01); b.add(cone((-.06,1.7,-.07),(-.055,1.58,-.075),.018,.012),'dark',.01); b.add(cone((.055,1.72,-.065),(.065,1.6,-.07),.018,.01),'dark',.01)
        b.on('chest'); b.add(cut(cut(fold(ell((0,1.38,.02),(.245,.17,.165)),.008),above(1.24)),below(1.53)),'cloak',.02)
        cape=lambda P: np.maximum(np.maximum(ell((0,1.02,.03),(.245,.62,.2))(P),-ell((0,1.02,.03),(.215,.6,.165))(P)),np.maximum(np.maximum(.06-P[:,2],P[:,1]-1.42),.62+.05*np.sin(P[:,0]*40)-P[:,1])); b.add(fold(cape,.012,16,(1.6,.12,1)),'cloak',.03); b.b[-1]='spine'
        pouches(b,y=1.1,xs=(-.09,.0,.09),big=.92); b.on('gun'); A=(-.1,1.26,-.14); gun(b,A,(.04,0,-1),L=1.45,scope=True)
        arm3(b,-1,(-.29,1.19,.04),(-.125,1.23,-.1),top,glove=True,fing=(.35,.2,-.8),sh=(.195,1.405,.01)); arm3(b,1,(.25,1.17,-.15),(-.02,1.27,-.40),top,glove=True,fing=(-.9,.35,-.2),sh=(.195,1.405,.01))
    if kind=='roxy':
        b.on('head'); b.add(cut(ell((0,1.69,.012),(.099,.1,.118)),lambda P: 1.705-P[:,1]-np.clip((P[:,2]+.045)*3.2,0,.17)),'red_hair',.006); b.add(cone((0,1.74,.12),(0,1.6,.2),.035,.02),'red_hair',.02); b.b[-1]='head'
        b.add(cut(cut(ell((0,1.71,.004),(.105,.3,.12)),above(1.712)),below(1.732)),'leather',.004)
        for s in(-1,1): b.add(cone((s*.038,1.728,-.105),(s*.04,1.73,-.128),.03,.028),'metal',.004); b.add(ell((s*.04,1.73,-.133),(.021,.021,.008)),'glass',.002)
        b.on('chest'); 
        for s in(-1,1): b.add(cone((s*.1,1.4,-.105),(s*.105,1.478,.01),.02,.02),'strap',.008)
        b.add(box((0,1.27,-.118),(.09,.075,.012),.01),'strap',.006); b.on('hips')
        for x,m in((-.13,'pouch'),(-.05,'metal'),(.06,'leather'),(.135,'pouch')): b.add(box((x,.97,-.118+abs(x)*.25),(.027,.05,.02),.008),m)
        b.add(cone((.19,.98,.02),(.19,.76,.03),.013,.013),'metal'); b.add(box((.19,.74,.03),(.02,.035,.03),.008),'metal')
        b.on('gun'); A=(-.1,1.19,-.14); gun(b,A,(.05,0,-1),L=.72); arm3(b,-1,(-.29,1.16,.05),(-.125,1.16,-.09),top,bare=True,glove=True,fing=(.35,.2,-.8),sh=(.195,1.405,.01)); arm3(b,1,(.25,1.13,-.12),(-.02,1.2,-.35),top,bare=True,glove=True,fing=(-.9,.35,-.2),sh=(.195,1.405,.01))
    if kind=='bigjoe':
        b.on('head'); hair_back(b); b.add(cut(ell((0,1.69,.012),(.093,.092,.111)),above(1.705)),'hair',.006); b.add(ell((0,1.575,-.058),(.07,.085,.06)),'beard',.02); b.add(cone((0,1.55,-.07),(0,1.45,-.1),.055,.02),'beard',.03)
        b.on('chest'); b.add(cut(cut(ell((0,1.24,.004),(.262,.27,.182)),above(1.04)),below(1.43)),'redvest',.012)
        for s in(-1,1): b.add(cone((s*.11,1.4,-.14),(s*.12,1.485,.01),.032,.032),'redvest',.02); b.add(cone((s*.12,1.485,.01),(s*.11,1.38,.15),.032,.032),'redvest',.02)
        for x in(-.13,-.075,.075,.13): b.add(cone((x,1.13,-.185+abs(x)*.3),(x,1.27,-.185+abs(x)*.3),.021,.021),'dynamite'); b.add(cone((x,1.27,-.185+abs(x)*.3),(x+.01,1.31,-.19+abs(x)*.3),.005,.004),'metal')
        b.add(box((.17,1.5,.03),(.03,.06,.022),.008),'gun'); b.on('gun'); A=(-.12,1.17,-.16); D=(.05,0,-1); gun(b,A,D,L=.95)
        b.add(cone((-.107,1.2,-.42),(-.09,1.2,-.76),.042,.045),'olive'); b.add(cone((-.115,1.17,-.3),(-.107,1.17,-.44),.085,.085),'gun',.004)
        arm3(b,-1,(-.36,1.15,.05),(-.15,1.14,-.1),top,bare=True,fing=(.35,.2,-.8),sh=(.255,1.405,.01)); arm3(b,1,(.33,1.12,-.13),(-.03,1.17,-.5),top,bare=True,fing=(-.9,.35,-.2),sh=(.255,1.405,.01))
    if kind=='doc':
        b.on('head'); b.add(cut(ell((0,1.65,.018),(.0915,.075,.108)),lambda P: np.maximum(P[:,1]-1.69,-.01-P[:,2])),'grey',.004); b.add(ell((0,1.585,-.05),(.05,.035,.052)),'grey',.012)
        for s in(-1,1):
            t=ell((s*.036,1.668,-.098),(.023,.02,.01)); b.add(t,'glass',.001)
        b.add(cone((-.085,1.672,-.06),(-.02,1.672,-.108),.004,.004),'metal'); b.add(cone((.085,1.672,-.06),(.02,1.672,-.108),.004,.004),'metal')
        b.on('chest'); b.add(box((0,1.475,-.1),(.045,.035,.035),.02),'gun')
        for s in(-1,1): b.add(cone((s*.05,1.47,-.11),(s*.075,1.462,-.13),.022,.024),'metal')
        vest(b,'vest'); 
        coat=lambda P: np.maximum(np.maximum(ell((0,.98,.02),(.235,.6,.19))(P),-ell((0,.98,.02),(.196,.56,.152))(P)),np.maximum(P[:,1]-1.12,.55-P[:,1])); slit=lambda P: np.maximum(coat(P),.055-np.abs(P[:,0])-np.maximum(P[:,2],0)*9)
        b.add(fold(slit,.006,18,(1.2,.15,1.2)),'coat',.012); b.b[-1]='hips'
        for s in(-1,1): b.add(cone((s*.09,.8,.19),(s*.09,.8,.19),.001,.001),'coat')
        b.on('chest')
        for s in(-1,1): b.add(cone((s*.075,1.12,.2),(s*.075,1.42,.2),.066,.066),'tank',.004); b.add(cone((s*.075,1.42,.2),(s*.075,1.5,.2),.03,.02),'metal')
        b.add(cone((-.075,1.47,.2),(-.25,1.38,.12),.012,.012),'leather'); b.add(cone((-.25,1.38,.12),(-.2,1.18,-.06),.012,.012),'leather')
        b.on('hips'); [b.add(cone((x,.93,-.125),(x,1.0,-.125),.018,.014),'acid') for x in(-.12,-.07,.1)]
        b.on('gun'); b.add(cone((-.12,1.18,-.05),(-.1,1.18,-.5),.022,.02),'metal'); b.add(cone((-.1,1.18,-.5),(-.095,1.18,-.6),.02,.042),'gun'); b.add(cone((-.12,1.14,-.2),(-.115,1.14,-.32),.04,.04),'acid'); b.add(box((-.125,1.13,-.08),(.014,.045,.018),.008),'wood')
        arm3(b,-1,(-.3,1.17,.05),(-.145,1.15,-.05),top,glove=True,fing=(.35,.2,-.8)); arm3(b,1,(.26,1.13,-.13),(-.03,1.17,-.36),top,glove=True,fing=(-.9,.35,-.2))
    bones=[('hips',(0,.95,0),None),('spine',(0,1.06,0),'hips'),('chest',(0,1.24,0),'spine'),('head',(0,1.52,0),'chest'),('gun',(-.11,1.2,-.14),'chest')]
    for n,(S,E,Hd) in J.items(): bones+=[('arm_'+n,S,'chest'),('fore_'+n,E,'arm_'+n),('hand_'+n,Hd,'fore_'+n)]
    for s,n in((1,'L'),(-1,'R')): bones+=[('thigh_'+n,(s*.1,.92,0),'hips'),('shin_'+n,(s*.112,.515,-.012),'thigh_'+n),('foot_'+n,(s*.112,.09,.016),'shin_'+n)]
    return b,bones,5200
def dog():
    b=H(); f='fur'; F=lambda q,a=.004: (lambda P: q(P)+a*noise(P*V3(1,1,.45),60)*.7)
    b.on('hips'); b.add(F(ell((0,.63,.3),(.115,.135,.17))),f,.02); b.on('spine'); b.add(F(ell((0,.625,.06),(.115,.12,.26))),f,.06); b.on('chest'); b.add(F(ell((0,.61,-.2),(.13,.17,.2))),f,.06)
    b.on('neck'); b.add(F(cone((0,.69,-.3),(0,.87,-.47),.115,.09)),f,.06)
    b.on('head'); b.add(F(ell((0,.92,-.54),(.083,.08,.105)),.002),f,.04); b.add(cone((0,.905,-.62),(0,.885,-.76),.05,.034),f,.03); b.add(ell((0,.895,-.792),(.021,.017,.014)),'nose',.006)
    for s in(-1,1): b.add(cut(cone((s*.052,.97,-.5),(s*.068,1.09,-.49),.036,.008),lambda P,s=s: -(P[:,2]+.515)-.0),f,.012); b.add(ell((s*.036,.938,-.625),(.013,.012,.01)),'eye',.002)
    b.on('jaw'); b.add(cone((0,.865,-.6),(0,.85,-.73),.034,.022),f,.004); b.add(box((0,.868,-.7),(.018,.006,.045),.005),'tongue')
    b.on('tail1'); b.add(F(cone((0,.68,.45),(0,.56,.62),.04,.048),.008),f,.03); b.on('tail2'); b.add(F(cone((0,.56,.62),(0,.42,.74),.048,.015),.008),f,.03)
    bones=[('hips',(0,.63,.28),None),('spine',(0,.63,.05),'hips'),('chest',(0,.63,-.15),'spine'),('neck',(0,.7,-.3),'chest'),('head',(0,.89,-.48),'neck'),('jaw',(0,.885,-.58),'head'),('tail1',(0,.68,.44),'hips'),('tail2',(0,.56,.62),'tail1')]
    for s,n in((1,'L'),(-1,'R')):
        x=s*.085; b.on('fu_'+n); b.add(cone((x,.58,-.24),(x,.36,-.2),.065,.04),f,.03); b.on('fl_'+n); b.add(cone((x,.36,-.2),(x,.08,-.23),.036,.026),f,.02); b.on('fp_'+n); b.add(cone((x,.035,-.235),(x,.03,-.275),.034,.032),f,.02)
        x=s*.08; b.on('hu_'+n); b.add(ell((x,.55,.32),(.062,.14,.1)),f,.04); b.add(cone((x,.48,.3),(x,.36,.26),.06,.042),f,.03); b.on('hl_'+n); b.add(cone((x,.36,.26),(x,.2,.41),.04,.028),f,.02); b.add(cone((x,.2,.41),(x,.07,.37),.027,.024),f,.02); b.on('hp_'+n); b.add(cone((x,.035,.37),(x,.03,.32),.033,.032),f,.02)
        bones+=[('fu_'+n,(s*.085,.58,-.24),'chest'),('fl_'+n,(s*.085,.36,-.2),'fu_'+n),('fp_'+n,(s*.085,.08,-.23),'fl_'+n),('hu_'+n,(s*.08,.56,.31),'hips'),('hl_'+n,(s*.08,.36,.26),'hu_'+n),('hp_'+n,(s*.08,.08,.37),'hl_'+n)]
    b.on('chest'); sh=ell((0,.625,-.1),(.148,.172,.26)); b.add(cut(cut(sh,lambda P: P[:,2]-.1),lambda P: np.maximum(-.3-P[:,2],.52-P[:,1])),'yvest',.006)
    for z in(-.2,.02): b.add(cut(ell((0,.61,z),(.146,.182,.03+.3)),lambda P,z=z: np.abs(P[:,2]-z)-.016),'strap',.002)
    b.add(cone((0,.82,-.16),(0,.82,-.02),.012,.012),'strap'); b.add(cone((0,.79,-.17),(0,.82,-.15),.012,.012),'strap'); b.add(cone((0,.82,-.03),(0,.79,0),.012,.012),'strap')
    b.on('neck'); b.add(cut(cone((0,.69,-.3),(0,.87,-.47),.124,.1),lambda P: np.abs((P-V3(0,.8,-.4))@V3(0,.727,-.687))-.018),'leather',.002); b.add(ell((0,.7,-.475),(.02,.022,.012)),'brass')
    return b,bones,4600
# --- краски новых материалов
_old=pp.paint
def paint(m,P,N,kind):
    n=len(P); f=noise(P,90)*.03+noise(P,220)*.03; n1=noise(P,20)
    def flat(h,j=.05): return C(h)*np.ones((n,1),np.float32)*(1+f+j*n1)[:,None]
    if m=='skin':
        k={'hawk':'officer','roxy':'officer','bigjoe':'worker','doc':'officer','sarge':'sarge'}[kind]; c=_old(m,P,N,k); x,y,z=P[:,0],P[:,1],P[:,2]; ax=np.abs(x)
        if kind in('hawk','roxy'):
            face=(y>1.54)&(z<-.02); w=np.clip(face*((np.abs(y-1.602)<.0065)&(ax<.024)),0,1)[:,None]; c=c*(1-w)+C('a8383a')*w; w=(face*np.exp(-((ax-.05)/.018)**2-((y-1.63)/.016)**2)*.25)[:,None]; c=c*(1-w)+C('e07a62')*w
            if kind=='roxy': w=(face*(noise(P,150)>1.5)*(np.abs(y-1.64)<.02)*.35)[:,None]; c=c*(1-w)+C('8a4a2a')*w
        if kind=='bigjoe': pass
        return c
    if m=='plaid':
        c=flat('6a2320'); a=(np.sin(P[:,0]*150)>.35); b_=(np.sin(P[:,1]*150)>.35); c[a]*=.55; c[b_]*=.6; c[(np.abs(np.sin(P[:,0]*75+.4))<.07)|(np.abs(np.sin(P[:,1]*75+.4))<.07)]=C('c9b48a'); return c
    if m=='dynamite': c=flat('b3201c'); c[(np.abs(P[:,1]-1.2)<.016)]=C('d9cfae'); return c
    if m=='fur':
        x,y,z=P.T; c=flat('a9733c',.1); sad=np.clip((y-.62-np.abs(x)*.5+n1*.012)*14,0,1)*np.clip((z+.42)*9,0,1); w=sad[:,None]; c=c*(1-w)+C('241d18')*w
        mu=np.clip((-.6-z)*14,0,1)*np.clip((y-.86)*30,0,1); w=(mu*.85)[:,None]; c=c*(1-w)+C('2a211b')*w; w=((z<-.47)*(y>1.0))[:,None]*.7; c=c*(1-w)+C('2a211b')*w
        w=(np.clip((.12-y)*8,0,.4))[:,None]; c=c*(1-w)+C('d8b98a')*w; w=((z<-.3)*(y<.62)*np.clip((.09-np.abs(x))*20,0,1)*.5)[:,None]; c=c*(1-w)+C('dcbf92')*w; w=((z>.6)*.6)[:,None]; c=c*(1-w)+C('2a211b')*w
        return c*(1+noise(P*V3(1,1,.3),160)*.07)[:,None]
    if m=='eye': c=flat('2a1608',0); c[N[:,1]>.55]=C('f5efe0'); return c
    T={'navy':'33425f','cloak':'233150','overall':'c8641f','denim':'3c4a5e','coat':'c9c6b8','dark':'2a2024','red_hair':'8e3a1c','glass':'9fd8e8','beard':'4a3122','redvest':'9c2a22','grey':'a9a69e','tank':'5f8a2e','acid':'8fe02a','nose':'17120f','tongue':'c25a58','yvest':'d9a21e'}
    if m in T:
        c=flat(T[m],.08)
        if m in('coat','overall','denim'): w=(np.clip(noise(P+9,16)-.9,0,1)*.4)[:,None]; c=c*(1-w)+C('4a4034')*w
        if m=='yvest': w=(np.abs(P[:,1]-.66)<.02); c[w]=C('1e1e1e')
        if m in('red_hair','beard','grey'): c*=(1+noise(P*V3(1,.25,1),110)*.12)[:,None]
        return c
    return _old(m,P,N,'sarge' if kind not in('officer',) else kind)
pp.paint=paint
