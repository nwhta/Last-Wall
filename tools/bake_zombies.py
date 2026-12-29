# ИЗМЕНЕНО 26.12.2026, 21:20 (Никита: «модели новых врагов и боссов по листам»). Раскраска зомби по листам ChatGPT.
# Модель (скелет и анимации Mixamo) остаётся общей, а для каждого вида печём СВОЮ текстуру: на каждую точку тела
#   переносим цвет с вида листа (спереди / сбоку / сзади), куда эта точка повёрнута. Руки в листе в другой позе —
#   их не проецируем, а перекрашиваем «в тон» (во сколько раз изменился цвет тела).
import bpy, bmesh, numpy as np, json, sys, os
from PIL import Image
from scipy import ndimage as ndi
B=json.load(open('/tmp/eboxes.json'))
JOBS={'leaper':('skeleton','t7_sheet_leaper'),'bomber':('skeleton','t7_sheet_bomber'),'toxic':('parasite','t7_sheet_toxic'),
 'gunner':('parasite','t8_sheet_gunner'),'thrower':('parasite','t8_sheet_thrower'),'spewer':('parasite','t8_sheet_spewer'),'mortar':('parasite','t8_sheet_mortar'),
 'boss1':('skeleton','t7_sheet_boss_foreman'),'boss2':('parasite','t7_sheet_boss_chemist'),'boss3':('parasite','t7_sheet_boss_furnace'),
 'boss4':('parasite','t7_sheet_boss_butcher'),'boss5':('skeleton','t7_sheet_boss_electric'),'boss6':('skeleton','t7_sheet_boss_press'),
 'boss7':('skeleton','t7_sheet_boss_alpha'),'boss8':('parasite','t7_sheet_boss_sapper'),'boss9':('parasite','t7_sheet_boss_mother'),
 # ИЗМЕНЕНО 28.12.2026, 19:20: задание 16 — у четырёх врагов вылазки появились свои листы (гнездо — не человек, у него модель-предмет)
 'riot':('parasite','t16_sheet_riot'),'screamer':('parasite','t16_sheet_screamer'),'slasher':('parasite','t16_sheet_slasher'),
 'juggernaut':('skeleton','t16_sheet_juggernaut')}
OUT='/tmp/lw6/assets/textures/zombie_skins/'
def load_model(scene):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath='/tmp/lw6/assets/models/zombies/zm_%s.glb'%scene)
    o=max([x for x in bpy.data.objects if x.type=='MESH'],key=lambda x:len(x.data.polygons))
    me=o.data; uv=me.uv_layers.active.data
    V=np.array([v.co for v in me.vertices]); M=np.array(o.matrix_world)[:3,:3]; V=V@M.T
    arm=np.zeros(len(V),bool)
    gid={g.index:g.name for g in o.vertex_groups}
    for v in me.vertices:
        w=sum(g.weight for g in v.groups if any(k in gid[g.group] for k in ('Arm','Hand','Shoulder')))
        arm[v.index]=w>0.5
    tris=[]
    for p in me.polygons:
        li=list(p.loop_indices); vi=list(p.vertices)
        for k in range(1,len(li)-1):
            tris.append((p.material_index,[uv[li[0]].uv[:],uv[li[k]].uv[:],uv[li[k+1]].uv[:]],[vi[0],vi[k],vi[k+1]]))
    mats=[]
    for ms in me.materials:
        img=None
        for n in ms.node_tree.nodes:
            if n.type=='TEX_IMAGE' and 'diffuse' in n.image.name.lower(): img=n.image
        a=np.array(img.pixels[:]).reshape(img.size[1],img.size[0],4)[::-1,:,:3]
        mats.append((ms.name,img.name,a))
    return V,arm,tris,mats
def sheet(name):
    im=np.asarray(Image.open('/tmp/esheets/%s.png'%name).convert('RGB')).astype(np.float32)/255
    d=np.abs(im-im[5,5]).sum(2); al=ndi.binary_erosion(d>40/255,iterations=3)
    # ИЗМЕНЕНО 28.12.2026: у новых листов прозрачный фон — маску берём из прозрачности (файл <лист>_mask.png),
    #   а не по отличию от цвета фона: на краях фигуры смесь с фоном давала фиолетовые пятна на коже
    mp='/tmp/esheets/%s_mask.png'%name
    if os.path.exists(mp): al=ndi.binary_erosion(np.asarray(Image.open(mp))>127,iterations=3)
    return im,al
def bake(var,scene,sh,cache={}):
    if scene not in cache: cache[scene]=load_model(scene)
    V,arm,tris,mats=cache[scene]
    im,al=sheet(sh); fr,sd,bk=B[sh]
    zmin,zmax=V[:,2].min(),V[:,2].max(); yc=(V[:,1].min()+V[:,1].max())/2
    def sample(box,P,mode):
        x0,y0,x1,y1=box; s=(y1-y0)/(zmax-zmin); cx=(x0+x1)/2
        h={'f':P[:,0],'b':-P[:,0],'r':(P[:,1]-yc),'l':-(P[:,1]-yc)}[mode]
        px=cx+h*s; py=y1-(P[:,2]-zmin)*s
        ix=np.clip(px.astype(int),0,im.shape[1]-1); iy=np.clip(py.astype(int),0,im.shape[0]-1)
        ok=(px>=x0)&(px<x1)&(py>=y0)&(py<y1)&al[iy,ix]
        return im[iy,ix],ok
    for mi,(mname,iname,orig) in enumerate(mats):
        W=orig.shape[0]; acc=orig.copy(); body_p=[]; body_o=[]; arms_px=[]
        for (m,uvs,vi) in tris:
            if m!=mi: continue
            q=np.array(uvs)*[W,W]; q[:,1]=W-q[:,1]
            lo=np.maximum(np.floor(q.min(0)),0).astype(int); hi=np.minimum(np.ceil(q.max(0)),W-1).astype(int)
            xs,ys=np.meshgrid(np.arange(lo[0],hi[0]+1),np.arange(lo[1],hi[1]+1)); T=np.array([q[1]-q[0],q[2]-q[0]]).T
            if abs(np.linalg.det(T))<1e-9: continue
            a,b=np.linalg.solve(T,np.stack([xs.ravel()-q[0,0]+.5,ys.ravel()-q[0,1]+.5])); ok=(a>-.05)&(b>-.05)&(a+b<1.05)
            if not ok.any(): continue
            Pv=V[vi]; P=Pv[0]+a[ok,None]*(Pv[1]-Pv[0])+b[ok,None]*(Pv[2]-Pv[0])
            n=np.cross(Pv[1]-Pv[0],Pv[2]-Pv[0]); n=n/max(np.linalg.norm(n),1e-9)
            X=xs.ravel()[ok]; Y=ys.ravel()[ok]
            if arm[vi].mean()>0.5: arms_px.append((Y,X)); continue
            col=np.zeros((len(P),3)); ws=np.zeros(len(P))
            for box,mode,w in ((fr,'f',max(-n[1],0)),(bk,'b',max(n[1],0)),(sd,'r' if n[0]>0 else 'l',abs(n[0]))):
                w=w**2
                if w<1e-3: continue
                c,okk=sample(box,P,mode); col+=c*(w*okk)[:,None]; ws+=w*okk
            good=ws>1e-3
            if not good.any(): continue
            k=np.clip(ws[good]*1.6,0,1)[:,None]*.9
            o=orig[Y[good],X[good]]; newc=o*(1-k)+(col[good]/ws[good][:,None])*k
            acc[Y[good],X[good]]=newc; body_p.append(newc); body_o.append(o)
        if body_p:
            ratio=np.clip(np.concatenate(body_p).mean(0)/np.maximum(np.concatenate(body_o).mean(0),1e-3),.35,2.8)
            for Y,X in arms_px: acc[Y,X]=np.clip(orig[Y,X]*ratio,0,1)
        Image.fromarray((np.clip(acc,0,1)*255).astype(np.uint8)).save(OUT+'%s_%d.png'%(var,mi))
    print(var,'ok')
# ИЗМЕНЕНО 28.12.2026: можно печь выборочно — python3 tools/bake_zombies.py riot screamer (без имён — все)
only=[a for a in sys.argv[1:] if a in JOBS]
for var,(scene,sh) in JOBS.items():
    if not only or var in only: bake(var,scene,sh)
