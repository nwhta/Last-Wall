import sys,os,json; sys.path.insert(0,'/home/claude/work'); import heroes as hh, people2 as pp, numpy as np, bpy, bmesh
from PIL import Image
OUT='/tmp/lw6/assets/models/people/'
# ИЗМЕНЕНО 26.12.2026, 20:40: раскраска по листам ChatGPT t8_<герой>_body.png (см. people2.project)
from scipy import ndimage as ndi
HB=json.load(open('/tmp/hboxes.json'))
def sheet(kind):
    im=np.asarray(Image.open('/tmp/hsheets/t8_%s_body.png'%kind).convert('RGB')).astype(np.float32)/255
    d=np.abs(im-im[5,5]).sum(2); al=ndi.binary_erosion(d>40/255,iterations=2).astype(np.float32)
    return np.dstack([im,al])
def proj_for(kind,co):
    im=sheet(kind); b=HB[kind]; mn=co.min(0); mx=co.max(0)
    def V(box,dirv,h,sign,center,hs,yr=1,top=False,vs=None,vmin=None):
        return {'img':im,'box':box,'dir':dirv,'h':h,'sign':sign,'hr':(center,hs),'yr':yr,'top':top,
                'vs':vs if vs is not None else (box[3]-box[1])/(mx[1]-mn[1]),'vmin':mn[1] if vmin is None else vmin}
    if kind=='rex':
        fr,bk,top,sd=b[0],b[1],b[2],b[3]
        vsf=(fr[3]-fr[1])/(mx[1]-mn[1]); sz=(sd[2]-sd[0])/(mx[2]-mn[2]); zc=(mx[2]+mn[2])/2
        return {'views':[V(fr,(0,0,-1),0,-1,0.0,vsf),V(bk,(0,0,1),0,1,0.0,(bk[3]-bk[1])/(mx[1]-mn[1])),
            V(sd,(-1,0,0),2,1,zc,sz,vs=(sd[3]-sd[1])/(mx[1]-mn[1])),V(sd,(1,0,0),2,1,zc,sz,vs=(sd[3]-sd[1])/(mx[1]-mn[1])),
            V(top,(0,1,0),2,1,zc,(top[2]-top[0])/(mx[2]-mn[2]),yr=0,top=True,vs=(top[3]-top[1])/(mx[0]-mn[0]))]}
    fr,lf,bk,rt=b
    s=lambda bx:(bx[3]-bx[1])/(mx[1]-mn[1])
    return {'views':[V(fr,(0,0,-1),0,-1,0.0,s(fr)),V(bk,(0,0,1),0,1,0.0,s(bk)),V(lf,(-1,0,0),2,1,0.0,s(lf)),V(rt,(1,0,0),2,-1,0.0,s(rt))]}
for kind in sys.argv[1:]:
    pp.KIND=kind; m,bones,tri=hh.build(kind); bpy.ops.wm.read_factory_settings(use_empty=True)
    v,f=pp.mesh(m,.006 if kind!='rex' else .005); me=bpy.data.meshes.new('Hero'); me.from_pydata([(a,-c,b) for a,b,c in v.tolist()],[],[tuple(t) for t in f.tolist()]); o=bpy.data.objects.new('Hero',me); bpy.context.collection.objects.link(o); bpy.context.view_layer.objects.active=o; o.select_set(True)
    bm=bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=1e-5); bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
    # мелкие оторванные кусочки убрать
    bm.to_mesh(me); bm.free(); d=o.modifiers.new('d','DECIMATE'); d.ratio=tri/len(me.polygons); bpy.ops.object.modifier_apply(modifier='d')
    for q in o.data.polygons: q.use_smooth=True
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=1.25,island_margin=.004,area_weight=.3); bpy.ops.uv.average_islands_scale(); bpy.ops.uv.pack_islands(margin=.004); bpy.ops.object.mode_set(mode='OBJECT')
    uv=o.data.uv_layers.active.data; co=np.array([q.co for q in o.data.vertices])[:,[0,2,1]]*[1,1,-1]
    pp.PROJ=proj_for(kind,co[(co[:,1]>-0.5)])
    t=pp.texture({'Hero':(m,)},[('Hero',np.array([uv[l].uv for l in q.loop_indices]),co[list(q.vertices)]) for q in o.data.polygons]); png=OUT+'hero_%s_skin.png'%kind; Image.fromarray((t*255).astype(np.uint8)).save(png)
    mat=bpy.data.materials.new('Skin'); mat.use_nodes=True; bs=mat.node_tree.nodes['Principled BSDF']; bs.inputs['Roughness'].default_value=.85; im=mat.node_tree.nodes.new('ShaderNodeTexImage'); im.image=bpy.data.images.load(png); im.image.name='skin'; mat.node_tree.links.new(im.outputs[0],bs.inputs[0]); o.data.materials.append(mat)
    # скелет: все кости смотрят вверх, поэтому в Godot их «нулевой» поворот — без поворота
    ad=bpy.data.armatures.new('Rig'); ao=bpy.data.objects.new('Rig',ad); bpy.context.collection.objects.link(ao); bpy.ops.object.select_all(action='DESELECT'); bpy.context.view_layer.objects.active=ao; ao.select_set(True); bpy.ops.object.mode_set(mode='EDIT')
    for n,p,par in bones:
        e=ad.edit_bones.new(n); e.head=(p[0],-p[2],p[1]); e.tail=(p[0],-p[2],p[1]+.05); e.roll=0
        if par: e.parent=ad.edit_bones[par]
    bpy.ops.object.mode_set(mode='OBJECT')
    # веса: чем ближе вершина к деталям кости, тем сильнее кость её тянет; на сгибах смешиваются 2–3 кости
    P=co.astype(np.float32); D={}
    for (fn,_,_),bn in zip(m.p,m.b): q=fn(P); D[bn]=np.minimum(D[bn],q) if bn in D else q
    names=list(D); A=np.stack([D[n] for n in names],1); W=np.exp(-(A-A.min(1,keepdims=True))/.014)
    k=np.sort(W,1)[:,-4][:,None] if W.shape[1]>4 else 0; W[W<k]=0; W[W<.02]=0; W/=W.sum(1,keepdims=True)
    for j,n in enumerate(names):
        g=o.vertex_groups.new(name=n)
        for i in np.nonzero(W[:,j])[0]: g.add([int(i)],float(W[i,j]),'REPLACE')
    o.parent=ao; mod=o.modifiers.new('a','ARMATURE'); mod.object=ao
    bpy.ops.export_scene.gltf(filepath=OUT+'hero_%s.glb'%kind,export_format='GLB',export_yup=True,export_animations=False,export_skins=True); print(kind,len(o.data.polygons),os.path.getsize(OUT+'hero_%s.glb'%kind))
