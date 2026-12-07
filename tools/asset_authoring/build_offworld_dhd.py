"""Build the original offworld DHD casing. Coordinates below are Godot metres."""
from math import cos, sin, tau, radians
from pathlib import Path

import bpy

bpy.ops.wm.read_factory_settings(use_empty=True)
vertices, faces, materials = [], [], []
palette = [
    ("Weathered basalt", (.17, .165, .147), .92, .02),
    ("Carved stone edges", (.29, .25, .19), .78, .03),
    ("Recessed graphite", (.058, .062, .056), .81, .12),
    ("Patinated bronze", (.36, .225, .105), .54, .43),
    ("Brushed bronze edges", (.56, .36, .16), .45, .48),
    ("Verdigris channels", (.082, .205, .165), .64, .31),
]

def vertex(point, deck=False):
    x, y, z = point
    if deck:
        c, s = cos(radians(15)), sin(radians(15))
        x, y = c*x - s*y, 1.055 + s*x + c*y
    vertices.append((x, -z, y))
    return len(vertices) - 1

def band(profile, segments, angle=0, deck=False, capped=True):
    """A bevelled radial cross section, listed from bottom to top."""
    loops = [
        [vertex((r*cos(angle + tau*i/segments), y, r*sin(angle + tau*i/segments)), deck)
         for i in range(segments)]
        for r, y, _ in profile
    ]
    for k, (_, _, mat) in enumerate(profile[:-1]):
        a, b = loops[k:k+2]
        for i in range(segments):
            j = (i+1) % segments
            faces.append((a[i], b[i], b[j], a[j]))
            materials.append(mat)
    if capped:
        faces.extend((tuple(loops[0]), tuple(reversed(loops[-1]))))
        materials.extend((profile[0][2], profile[-1][2]))

def rib(angle, width, profile, mat):
    """A tapered cast rib carved around the stone body."""
    a, b = cos(angle), sin(angle)
    strips = [
        [vertex((a*(r+d)-b*w, y, b*(r+d)+a*w)) for d, w in
         ((0, -width), (.022, -width*.76), (.022, width*.76), (0, width))]
        for r, y in profile
    ]
    for lower, upper in zip(strips, strips[1:]):
        for i in range(4):
            j = (i+1) % 4
            faces.append((lower[i], upper[i], upper[j], lower[j]))
            materials.append(mat)
    faces.extend((tuple(strips[0]), tuple(reversed(strips[-1]))))
    materials.extend((mat, mat))

band(((.378,.003,0),(.416,.024,0),(.405,.074,1),(.366,.104,2),
      (.358,.123,3),(.348,.145,1),(.33,.168,0),(.292,.214,0),
      (.258,.284,1),(.235,.340,2),(.232,.363,0),(.227,.456,0),
      (.239,.593,0),(.265,.707,1),(.283,.754,3),(.289,.779,2),
      (.283,.801,3),(.308,.838,1),(.322,.874,2),(.303,.937,2),
      (.30,.995,2),(.28,1.045,2)),12,radians(15))
for i in range(6):
    a = tau*i/6
    rib(a,.040,((.293,.206),(.258,.286),(.233,.374),(.23,.464),
                 (.242,.594),(.267,.707),(.285,.754)),1)
    rib(a,.014,((.253,.336),(.251,.466),(.263,.593),(.286,.68)),5)
    rib(a,.048,((.284,.755),(.301,.783),(.3,.805),(.312,.842)),3)

band(((.298,-.114,2),(.355,-.083,0),(.431,-.054,1),(.477,-.026,3),
      (.491,.002,4),(.488,.027,3),(.475,.040,4),(.459,.052,2),
      (.426,.067,2),(.189,.067,2),(.174,.079,3),(.163,.092,4),
      (.151,.102,3)),64,deck=True)
# Hairline material divider below the raised keys, plus an outer retaining rim.
band(((.304,.067,3),(.299,.075,4),(.291,.075,3),(.285,.067,3)),
     64,deck=True,capped=False)
band(((.444,.058,3),(.441,.070,4),(.434,.072,3),(.429,.065,3)),
     64,deck=True,capped=False)

mesh = bpy.data.meshes.new("OffworldDhdBody")
mesh.from_pydata(vertices, [], faces)
mesh.update()
for name, rgb, roughness, metallic in palette:
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*rgb, 1)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = mat.diffuse_color
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    mesh.materials.append(mat)
for face, material in zip(mesh.polygons, materials):
    face.material_index = material
obj = bpy.data.objects.new("OffworldDhdBody", mesh)
bpy.context.collection.objects.link(obj)
bpy.ops.export_scene.gltf(
    filepath=str(Path(__file__).resolve().parents[2] / "client/assets/props/OffworldDhdBody.glb"),
    export_format="GLB",
)
print("Offworld DHD", len(mesh.polygons), "faces")
