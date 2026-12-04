#!/usr/bin/env python3
"""Blender 4.2.23 LTS generator for Jaffa lamellar pauldrons, officer crest, and belt pylon (GEN-03)."""
import math
from pathlib import Path
import sys

# If invoked directly via python3, re-launch inside Blender --background --python.
if "bpy" not in sys.modules:
    import subprocess
    blender = Path("/home/flax/bin/blender")
    if not blender.is_file():
        blender = Path("blender")
    cmd = [str(blender), "--background", "--python", __file__]
    raise SystemExit(subprocess.run(cmd, check=False).returncode)

import bpy
import bmesh
from mathutils import Matrix, Vector

REPO = Path(__file__).resolve().parents[1]
OUT_DIR = REPO / "client/assets/characters"
OUT_DIR.mkdir(parents=True, exist_ok=True)


def clear_scene() -> None:
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for block in (bpy.data.meshes, bpy.data.materials, bpy.data.images):
        for item in list(block):
            if item.users == 0:
                block.remove(item)


def make_pbr_mat(name: str, rgba: tuple[float, float, float, float], metallic: float, roughness: float, emission=None, emit_strength: float = 0.0) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission is not None and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = emission
        bsdf.inputs["Emission Strength"].default_value = emit_strength
    return mat


def add_curved_plate(name: str, mat: bpy.types.Material, radius_x: float, radius_z: float, y_top: float, y_bot: float, angle_span: float, thick: float, seg_u: int = 8, seg_v: int = 4) -> bpy.types.Object:
    """Create a double-sided curved lamellar shoulder plate shell wrapped outward along +X."""
    bm = bmesh.new()
    verts_outer = []
    verts_inner = []
    for iv in range(seg_v + 1):
        tv = iv / seg_v
        y = y_top * (1.0 - tv) + y_bot * tv
        flare = 1.0 + 0.14 * tv
        row_out = []
        row_in = []
        for iu in range(seg_u + 1):
            tu = (iu / seg_u) - 0.5
            ang = tu * angle_span
            # Center bulge along +X (outward), wrapping over front/back Z
            px = math.cos(ang) * radius_x * flare
            pz = math.sin(ang) * radius_z * flare
            nx = math.cos(ang)
            nz = math.sin(ang)
            row_out.append(bm.verts.new((px, y, pz)))
            row_in.append(bm.verts.new((px - nx * thick, y, pz - nz * thick)))
        verts_outer.append(row_out)
        verts_inner.append(row_in)
    for iv in range(seg_v):
        for iu in range(seg_u):
            bm.faces.new((verts_outer[iv][iu], verts_outer[iv][iu + 1], verts_outer[iv + 1][iu + 1], verts_outer[iv + 1][iu]))
            bm.faces.new((verts_inner[iv][iu + 1], verts_inner[iv][iu], verts_inner[iv + 1][iu], verts_inner[iv + 1][iu + 1]))
    # Cap perimeter
    for iu in range(seg_u):
        bm.faces.new((verts_inner[0][iu], verts_inner[0][iu + 1], verts_outer[0][iu + 1], verts_outer[0][iu]))
        bm.faces.new((verts_outer[seg_v][iu], verts_outer[seg_v][iu + 1], verts_inner[seg_v][iu + 1], verts_inner[seg_v][iu]))
    for iv in range(seg_v):
        bm.faces.new((verts_outer[iv][0], verts_outer[iv + 1][0], verts_inner[iv + 1][0], verts_inner[iv][0]))
        bm.faces.new((verts_inner[iv][seg_u], verts_inner[iv + 1][seg_u], verts_outer[iv + 1][seg_u], verts_outer[iv][seg_u]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    for poly in mesh.polygons:
        poly.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    obj.data.materials.append(mat)
    bpy.context.collection.objects.link(obj)
    return obj


def export_selected(path: Path) -> None:
    bpy.ops.export_scene.gltf(
        filepath=str(path),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_materials="EXPORT",
    )


def build_pauldron() -> None:
    clear_scene()
    mat_iron = make_pbr_mat("GoauldIron", (0.14, 0.13, 0.12, 1.0), metallic=0.82, roughness=0.40)
    mat_bronze = make_pbr_mat("GoauldBronze", (0.62, 0.43, 0.22, 1.0), metallic=0.90, roughness=0.28)
    mat_gold = make_pbr_mat("GoauldGold", (0.86, 0.68, 0.25, 1.0), metallic=0.96, roughness=0.20)

    parts = [
        # Base dark obsidian-iron shoulder cup
        add_curved_plate("PauldronCore", mat_iron, 0.115, 0.135, 0.082, -0.025, math.pi * 0.92, 0.014, 8, 3),
        # Overlapping upper bronze lamellar tier
        add_curved_plate("PauldronUpperBronze", mat_bronze, 0.126, 0.146, 0.092, 0.028, math.pi * 0.86, 0.015, 8, 3),
        # Lower flared bronze tier
        add_curved_plate("PauldronLowerBronze", mat_bronze, 0.134, 0.152, 0.032, -0.048, math.pi * 0.82, 0.014, 8, 3),
        # Raised gold rim trim ridge
        add_curved_plate("PauldronGoldCrest", mat_gold, 0.142, 0.158, 0.042, 0.018, math.pi * 0.78, 0.010, 8, 2),
        # Edge lower gold piping
        add_curved_plate("PauldronGoldEdge", mat_gold, 0.142, 0.158, -0.036, -0.056, math.pi * 0.76, 0.010, 8, 2),
    ]
    bpy.ops.object.select_all(action="DESELECT")
    for obj in parts:
        obj.select_set(True)
    export_selected(OUT_DIR / "jaffa_pauldron.glb")


def build_crest() -> None:
    clear_scene()
    mat_gold = make_pbr_mat("GoauldGold", (0.90, 0.72, 0.26, 1.0), metallic=0.96, roughness=0.18)
    mat_amber = make_pbr_mat(
        "GoauldAmberJewel",
        (0.95, 0.62, 0.15, 1.0),
        metallic=0.2,
        roughness=0.12,
        emission=(1.0, 0.65, 0.18, 1.0),
        emit_strength=1.4,
    )

    objs = []
    # Curved brow crescent pointing +Z in attachment frame
    bm = bmesh.new()
    segs = 10
    ring_a = []
    ring_b = []
    for i in range(segs + 1):
        t = (i / segs) - 0.5
        ang = t * (math.pi * 0.65)
        r = 0.098
        x = math.sin(ang) * r
        z = math.cos(ang) * r
        h = 0.022 * (1.0 - abs(t) * 0.8)
        ring_a.append(bm.verts.new((x, h * 0.5, z)))
        ring_b.append(bm.verts.new((x, -h * 0.5, z)))
    for i in range(segs):
        bm.faces.new((ring_a[i], ring_a[i + 1], ring_b[i + 1], ring_b[i]))
    bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.010)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("BrowCrescent_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    crescent = bpy.data.objects.new("BrowCrescent", mesh)
    crescent.data.materials.append(mat_gold)
    bpy.context.collection.objects.link(crescent)
    objs.append(crescent)

    # Central cobra-finial tapered prism pointing up (+Y) & slightly forward (+Z)
    bm2 = bmesh.new()
    bmesh.ops.create_cone(bm2, cap_ends=True, cap_tris=False, segments=6, radius1=0.026, radius2=0.008, depth=0.095)
    bmesh.ops.scale(bm2, vec=(0.75, 1.0, 0.42), verts=bm2.verts)
    bmesh.ops.translate(bm2, vec=(0.0, 0.045, 0.104), verts=bm2.verts)
    mesh2 = bpy.data.meshes.new("CobraFinial_Mesh")
    bm2.to_mesh(mesh2)
    bm2.free()
    finial = bpy.data.objects.new("CobraFinial", mesh2)
    finial.data.materials.append(mat_gold)
    bpy.context.collection.objects.link(finial)
    objs.append(finial)

    # Central inlaid sun-jewel
    bm3 = bmesh.new()
    bmesh.ops.create_icosphere(bm3, subdivisions=2, radius=0.014)
    bmesh.ops.scale(bm3, vec=(1.0, 1.35, 0.55), verts=bm3.verts)
    bmesh.ops.translate(bm3, vec=(0.0, 0.016, 0.112), verts=bm3.verts)
    mesh3 = bpy.data.meshes.new("SunJewel_Mesh")
    bm3.to_mesh(mesh3)
    bm3.free()
    jewel = bpy.data.objects.new("SunJewel", mesh3)
    jewel.data.materials.append(mat_amber)
    bpy.context.collection.objects.link(jewel)
    objs.append(jewel)

    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    export_selected(OUT_DIR / "jaffa_crest.glb")


def build_pylon() -> None:
    clear_scene()
    mat_bronze = make_pbr_mat("GoauldBronze", (0.52, 0.36, 0.18, 1.0), metallic=0.88, roughness=0.30)
    mat_gold = make_pbr_mat("GoauldGold", (0.86, 0.68, 0.25, 1.0), metallic=0.95, roughness=0.22)
    mat_plasma = make_pbr_mat(
        "ShockPlasmaCore",
        (0.25, 0.85, 1.0, 1.0),
        metallic=0.1,
        roughness=0.15,
        emission=(0.25, 0.85, 1.0, 1.0),
        emit_strength=1.6,
    )

    objs = []
    # Hexagonal armored canister housing
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=6, radius1=0.044, radius2=0.036, depth=0.145)
    m = bpy.data.meshes.new("PylonBody_Mesh")
    bm.to_mesh(m)
    bm.free()
    body = bpy.data.objects.new("PylonBody", m)
    body.data.materials.append(mat_bronze)
    bpy.context.collection.objects.link(body)
    objs.append(body)

    # Top and bottom gold collar caps
    for idx, y_off in enumerate((-0.068, 0.068)):
        bm_cap = bmesh.new()
        bmesh.ops.create_cone(bm_cap, cap_ends=True, cap_tris=False, segments=6, radius1=0.048, radius2=0.048, depth=0.018)
        bmesh.ops.translate(bm_cap, vec=(0.0, y_off, 0.0), verts=bm_cap.verts)
        mc = bpy.data.meshes.new(f"PylonCap{idx}_Mesh")
        bm_cap.to_mesh(mc)
        bm_cap.free()
        cap = bpy.data.objects.new(f"PylonCap{idx}", mc)
        cap.data.materials.append(mat_gold)
        bpy.context.collection.objects.link(cap)
        objs.append(cap)

    # Glowing inner shock core visible between collars
    bm_core = bmesh.new()
    bmesh.ops.create_cone(bm_core, cap_ends=True, cap_tris=False, segments=8, radius1=0.042, radius2=0.042, depth=0.056)
    m_core = bpy.data.meshes.new("PylonPlasmaCore_Mesh")
    bm_core.to_mesh(m_core)
    bm_core.free()
    core = bpy.data.objects.new("PylonPlasmaCore", m_core)
    core.data.materials.append(mat_plasma)
    bpy.context.collection.objects.link(core)
    objs.append(core)

    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    export_selected(OUT_DIR / "jaffa_pylon.glb")


def main() -> None:
    build_pauldron()
    build_crest()
    build_pylon()
    print("GEN-03 Jaffa GLBs exported:", [str(p.relative_to(REPO)) for p in sorted(OUT_DIR.glob("jaffa_*.glb"))])


if __name__ == "__main__":
    main()
