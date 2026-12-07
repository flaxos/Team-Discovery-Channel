"""Original cosmetic glyph band: blender -b -Y --factory-startup -P this_file."""
from math import cos, sin, tau, pi
from pathlib import Path
import bpy

bpy.ops.wm.read_factory_settings(use_empty=True)
verts, faces, materials = [], [], []

def material(name, color, metallic):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color, 1)
    m.use_nodes = True
    shader = m.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = m.diffuse_color
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = 0.53
    return m

def quad(points, mat, reverse=False):
    start = len(verts)
    # Godot XY dial face, normal +Z; Blender uses Z-up.
    verts.extend((x, -z, y) for x, y, z in points)
    indices = tuple(range(start, start + 4))
    faces.append(indices[::-1] if reverse else indices)
    materials.append(mat)

def point(angle, radius, depth):
    return radius * cos(angle), radius * sin(angle), depth

for side in (1, -1):
    for i in range(156):
        a, b = i * tau / 156, (i + 1) * tau / 156
        for inner, outer, zi, zo, mat in (
            (2.765, 2.785, .151, .168, 1),
            (2.785, 3.047, .168, .168, 0),
            (3.047, 3.077, .168, .156, 1),
        ):
            quad([point(a, inner, side * zi), point(a, outer, side * zo),
                  point(b, outer, side * zo), point(b, inner, side * zi)], mat, side < 0)
    for i in range(39):
        angle = pi / 2 + side * i * tau / 39
        radial = (cos(angle), sin(angle))
        tangent = (-sin(angle), cos(angle))
        def xy(x, y):
            return (2.917 * radial[0] + side * x * tangent[0] + y * radial[0],
                    2.917 * radial[1] + side * x * tangent[1] + y * radial[1], side * .1705)
        def stroke(a, b, width=.013):
            from math import hypot
            dx, dy = b[0]-a[0], b[1]-a[1]
            scale = width / (2 * hypot(dx, dy))
            nx, ny = -dy*scale, dx*scale
            quad([xy(a[0]+nx,a[1]+ny),xy(a[0]-nx,a[1]-ny),
                  xy(b[0]-nx,b[1]-ny),xy(b[0]+nx,b[1]+ny)], 2, True)
        stroke((-.074,-.061),(.016,.070))
        stroke((.016,.070),(.079,((-1)**i)*.048))
        if i & 1: stroke((-.084,.036),(.035,.024))
        if i & 2: stroke((-.045,-.030),(.078,-.045))
        if i & 4: stroke((-.073,.060),(-.032,.092))
        if i & 8: stroke((.038,-.045),(.019,-.096))
        if i & 16: stroke((.078,-.018),(.093,.028))
        if i & 32: stroke((-.098,-.070),(-.091,.044))
mesh = bpy.data.meshes.new("SgcGlyphBand")
mesh.from_pydata(verts, [], faces)
mesh.update()
for mat in (material("Recessed alloy", (.10,.15,.17), .5),
            material("Bevel", (.24,.30,.32), .65),
            material("Glyph inlay", (.58,.64,.63), .35)):
    mesh.materials.append(mat)
for poly, mat in zip(mesh.polygons, materials):
    poly.material_index = mat
obj = bpy.data.objects.new("SgcGlyphBand", mesh)
bpy.context.collection.objects.link(obj)
out = Path(__file__).resolve().parents[2] / "client/assets/props/sgc_glyph_band.glb"
bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB", export_yup=True)
print(f"EXPORTED {out}: {len(faces)*2} triangles")
