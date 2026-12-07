"""Generate original DHD key banks and one reusable ring in Blender."""
import bpy
from math import cos, sin, tau
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "client/assets/props"

def gen(name, palette, build):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    v, f, ids = [], [], []
    def face(points, mat):
        start = len(v)
        v.extend((x, -z, y) for x,y,z in points)
        f.append(tuple(range(start,len(v))))
        ids.append(mat)
    def box(theta, r, y, w, d, h, mat, shift=0):
        a,b=cos(theta),sin(theta)
        pts=[(a*(r+z)-b*(x+shift),y+j,b*(r+z)+a*(x+shift))
             for x,j,z in [(-w,-h,-d),(w,-h,-d),(w,-h,d),(-w,-h,d),
                           (-w,h,-d),(w,h,-d),(w,h,d),(-w,h,d)]]
        for indices in ((0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)):
            face([pts[i] for i in indices],mat)
    build(face,box)
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(v,[],f)
    mesh.update()
    for label,rgb in palette:
        m=bpy.data.materials.new(label)
        m.diffuse_color=(*rgb,1)
        m.use_nodes=True
        m.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=m.diffuse_color
        mesh.materials.append(m)
    for poly, mat in zip(mesh.polygons,ids): poly.material_index=mat
    obj=bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(obj)
    bpy.ops.export_scene.gltf(filepath=str(ROOT / (name + '.glb')),export_format='GLB',export_yup=True)
    print(name,len(f)*2,'triangles')

def deck(face,box):
    for n,r,w,d,offset in ((24,.368,.035,.040,0),(15,.251,.033,.037,.5)):
        for i in range(n):
            a=tau*(i+offset)/n
            box(a,r,.080,w,d,.012,0)
            box(a,r,.095,w*.84,d*.85,.003,1)
            box(a,r,.100,.005,d*.51,.0015,2, -.012 if i&1 else .011)
            box(a,r-.012,.100,.017,.004,.0015,2)
            if i%3: box(a,r+.016,.100,.012,.003,.0015,2)

def ring(face,box):
    profile=((2.09,.042),(2.12,.056),(2.255,.056),(2.279,.031),
             (2.279,-.031),(2.255,-.056),(2.12,-.056),(2.09,-.042))
    for i in range(96):
        a,b=tau*i/96,tau*(i+1)/96
        for j,(r,y) in enumerate(profile):
            q,z=profile[(j+1)%len(profile)]
            p=lambda theta,r,y:(r*cos(theta),y,r*sin(theta))
            face([p(a,r,y),p(b,r,y),p(b,q,z),p(a,q,z)],0)
    for i in range(36):
        a=tau*i/36
        box(a,2.219,.052,.103,.068,.019,0)
        box(a,2.219,-.052,.103,.068,.019,0)
        box(a,2.277,0,.105,.019,.042,0)

gen("DhdKeyBanks",[("Bronze frames",(.32,.19,.082)),("Dark ceramic",(.065,.067,.060)),("Glyph inlays",(.65,.39,.13))],deck)
gen("TransportRingBand",[("Ring alloy",(.32,.25,.19))],ring)
