import sys,json; sys.path.insert(0,'/home/claude/work'); import people2 as pp, numpy as np, bpy, os
from PIL import Image
TRI={'Body':4200,'Arm_R':600}
OUT='/tmp/lw6/assets/models/people/'
# ИЗМЕНЕНО 26.12.2026, 21:50 (Б4): раскраска людей базы и меню по листам ChatGPT soldier_<вид>.png (спереди, сбоку, сзади)
from scipy import ndimage as ndi
SB=json.load(open('/tmp/sboxes.json'))
def proj_for(kind,co):
    im=np.asarray(Image.open('/tmp/ssheets/soldier_%s.png'%kind).convert('RGB')).astype(np.float32)/255
    d=np.abs(im-im[5,5]).sum(2); al=ndi.binary_erosion(d>40/255,iterations=2).astype(np.float32); im=np.dstack([im,al])
    fr,sd,bk=SB[kind]; mn=co.min(0); mx=co.max(0)
    def V(box,dirv,h,sign):
        vs=(box[3]-box[1])/(mx[1]-mn[1])
        return {'img':im,'box':box,'dir':dirv,'h':h,'sign':sign,'hr':(0.0,vs),'yr':1,'top':False,'vs':vs,'vmin':mn[1]}
    return {'views':[V(fr,(0,0,-1),0,-1),V(bk,(0,0,1),0,1),V(sd,(-1,0,0),2,1),V(sd,(1,0,0),2,-1)]}
for kind in sys.argv[1:]:
    pp.KIND=kind; parts=pp.build(kind); bpy.ops.wm.read_factory_settings(use_empty=True); obs=[]
    for node,(m,piv,tri) in parts.items():
        v,f=pp.mesh(m); me=bpy.data.meshes.new(node); me.from_pydata([(a,-c,b) for a,b,c in v.tolist()],[],[tuple(t) for t in f.tolist()]); me.update(); o=bpy.data.objects.new(node,me); bpy.context.collection.objects.link(o); bpy.context.view_layer.objects.active=o; o.select_set(True)
        import bmesh; bm=bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=1e-5)
        vv=np.array([q.co for q in bm.verts]); bmesh.ops.recalc_face_normals(bm,faces=bm.faces); bm.to_mesh(me); bm.free()
        # лицо упрощаем меньше всего: вес вершин
        if node=='Body':
            g=o.vertex_groups.new(name='w'); 
            for i,q in enumerate(me.vertices):
                pass
        d=o.modifiers.new('d','DECIMATE'); d.ratio=TRI.get(node,tri)/len(me.polygons)
        bpy.ops.object.modifier_apply(modifier='d'); 
        for q in o.data.polygons: q.use_smooth=True
        obs.append(o); print(kind,node,len(o.data.polygons))
    bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=1.25,island_margin=.004,area_weight=.3); bpy.ops.uv.average_islands_scale(); bpy.ops.uv.pack_islands(margin=.004); bpy.ops.object.mode_set(mode='OBJECT')
    tris=[]
    for o in obs:
        uv=o.data.uv_layers.active.data; co=np.array([q.co for q in o.data.vertices])[:,[0,2,1]]*[1,1,-1]
        for q in o.data.polygons: tris.append((o.name,np.array([uv[l].uv for l in q.loop_indices]),co[list(q.vertices)]))
    allco=np.concatenate([np.array([q.co for q in o.data.vertices])[:,[0,2,1]]*[1,1,-1] for o in obs if o.name=='Body'])
    pp.PROJ=proj_for(kind,allco)
    t=pp.texture(parts,tris); png=OUT+'pp_%s_skin.png'%kind; Image.fromarray((t*255).astype(np.uint8)).save(png)
    mat=bpy.data.materials.new('Skin'); mat.use_nodes=True; bs=mat.node_tree.nodes['Principled BSDF']; bs.inputs['Roughness'].default_value=.85; im=mat.node_tree.nodes.new('ShaderNodeTexImage'); im.image=bpy.data.images.load(png); im.image.name='skin'; mat.node_tree.links.new(im.outputs[0],bs.inputs[0])
    for o in obs:
        o.data.materials.clear(); o.data.materials.append(mat); p=parts[o.name][1]
        for q in o.data.vertices: q.co=(q.co.x-p[0],q.co.y+p[2],q.co.z-p[1])
        o.location=(p[0],-p[2],p[1])
    if 'Arm_R' in parts:
        arm=bpy.data.objects['Arm_R']
        for n,c,h,col in(('Cig',(-.217,-.206,-.34),(.006,.006,.035),(.9,.88,.82,1)),('Ember',(-.217,-.206,-.3796),(.007,.007,.006),(1,.4,.1,1))):
            bpy.ops.mesh.primitive_cube_add(size=2,location=(0,0,0)); o=bpy.context.object; o.name=n; o.data.transform(__import__('mathutils').Matrix.Diagonal((h[0],h[2],h[1],1))); m2=bpy.data.materials.new(n+'M'); m2.use_nodes=True; m2.node_tree.nodes['Principled BSDF'].inputs[0].default_value=col; o.data.materials.append(m2); o.parent=arm; o.location=(c[0],-c[2],c[1])
    bpy.ops.export_scene.gltf(filepath=OUT+'pp_%s.glb'%kind,export_format='GLB',export_yup=True,export_animations=False,export_apply=False); os.remove(png)
