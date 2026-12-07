#!/usr/bin/env python3
"""Deterministic generator for client/assets/vehicles/death_glider.glb (Sprint 63).

Outer Python paints 1024x1024 lossless RGB8 PBR maps into /tmp/tdc-asset-intake/death_glider/
using NumPy + Pillow, then invokes Blender 4.2.23 LTS (--background --python) to construct
GliderHull_LOD0, GliderHull_LOD1, six named socket Empties, and a single shared glTF PBR
material before exporting a self-contained binary glTF 2.0 (.glb).
"""
from __future__ import annotations

import argparse
import math
from pathlib import Path
import sys

REPO = Path(__file__).resolve().parents[1]
DEFAULT_STAGING = Path("/tmp/tdc-asset-intake/death_glider")
DEFAULT_OUTPUT = REPO / "client/assets/vehicles/death_glider.glb"
TEX_SIZE = 1024

# Godot / glTF (+Y up, -Z forward) authoritative socket positions (metres).
SOCKETS_GLTF = {
    "CanopyCore": (0.0, 1.55, -0.35),
    "MuzzleLeft": (-1.35, 0.42, -2.25),
    "MuzzleRight": (1.35, 0.42, -2.25),
    "ThrusterLeft": (-0.95, 0.78, 2.35),
    "ThrusterRight": (0.95, 0.78, 2.35),
    "C4Mount": (0.0, 0.72, -1.55),
}


def paint_maps(staging: Path) -> dict[str, Path]:
    """Generate 1024x1024 lossless RGB8 PNG textures in UV quadrants (U, V in [0, 1])."""
    import numpy as np
    from PIL import Image

    staging.mkdir(parents=True, exist_ok=True)
    n = TEX_SIZE
    u = (np.arange(n, dtype=np.float64)[None, :] + 0.5) / n
    # Axis 0 is bottom-to-top V before flipud at save time so image rows match OpenGL +Y normals.
    v = (np.arange(n, dtype=np.float64)[:, None] + 0.5) / n

    rng = np.random.default_rng(6301)
    grain = rng.normal(0.0, 1.0, (n, n))
    micro = (
        0.55 * grain
        + 0.30 * np.sin(2.0 * np.pi * (48.0 * u + 7.0 * v))
        + 0.15 * np.cos(2.0 * np.pi * (11.0 * u - 39.0 * v))
    )

    albedo = np.zeros((n, n, 3), dtype=np.float64)
    height = np.zeros((n, n), dtype=np.float64)
    rough = np.full((n, n), 0.62, dtype=np.float64)
    metal = np.full((n, n), 0.18, dtype=np.float64)
    ao = np.full((n, n), 0.94, dtype=np.float64)
    emission = np.zeros((n, n, 3), dtype=np.float64)

    # ------------------------------------------------------------------
    # Q0 (U < 0.5, V < 0.5): Crescent Wing & Main Hull Goa'uld Armor
    # ------------------------------------------------------------------
    q0 = (u < 0.5) & (v < 0.5)
    lu = np.clip(u * 2.0, 0.0, 1.0)
    lv = np.clip(v * 2.0, 0.0, 1.0)

    # Stepped panel grid + diagonal wing rib bevels
    seams_u = np.maximum.reduce(
        [np.exp(-((lu - p) / 0.0065) ** 2) for p in (0.14, 0.30, 0.50, 0.70, 0.86)]
    )
    seams_v = np.maximum.reduce(
        [np.exp(-((lv - p) / 0.0075) ** 2) for p in (0.16, 0.36, 0.58, 0.80)]
    )
    panel_groove = np.clip(np.maximum(seams_u, seams_v), 0.0, 1.0)
    chevron_rib = np.exp(-((np.abs(lu - 0.5) - lv * 0.42) / 0.022) ** 2)
    gold_inlay = np.clip(
        np.maximum(
            np.exp(-((lv - 0.09) / 0.018) ** 2),
            chevron_rib * ((lv > 0.18) & (lv < 0.76)),
        ),
        0.0,
        1.0,
    )
    basalt_hull = np.array([50.0, 47.0, 44.0]) + micro[:, :, None] * 6.0
    bronze_trim = np.array([106.0, 82.0, 48.0]) + micro[:, :, None] * 5.0
    gold_trim = np.array([164.0, 130.0, 62.0]) + micro[:, :, None] * 4.0

    q0_col = basalt_hull * (1.0 - 0.25 * panel_groove[:, :, None])
    rib_blend = np.clip(seams_v * 0.35 + ((lv > 0.78) & (lv < 0.84)).astype(np.float64) * 0.65, 0.0, 1.0)
    q0_col = q0_col * (1.0 - rib_blend[:, :, None]) + bronze_trim * rib_blend[:, :, None]
    q0_col = q0_col * (1.0 - 0.85 * gold_inlay[:, :, None]) + gold_trim * (0.85 * gold_inlay[:, :, None])

    q0_h = 0.14 * micro - 0.85 * panel_groove + 0.55 * gold_inlay + 0.25 * rib_blend
    q0_rough = np.clip(0.68 - 0.22 * gold_inlay + 0.16 * panel_groove + 0.04 * micro, 0.32, 0.88)
    q0_metal = np.clip(0.16 + 0.35 * rib_blend + 0.68 * gold_inlay, 0.05, 0.90)
    q0_ao = np.clip(0.95 - 0.36 * panel_groove + 0.03 * gold_inlay, 0.45, 1.0)

    # ------------------------------------------------------------------
    # Q1 (U >= 0.5, V < 0.5): Canopy Obsidian Glass & Cockpit Trim
    # ------------------------------------------------------------------
    q1 = (u >= 0.5) & (v < 0.5)
    lu1 = np.clip((u - 0.5) * 2.0, 0.0, 1.0)
    lv1 = np.clip(v * 2.0, 0.0, 1.0)

    mullion_u = np.maximum.reduce([np.exp(-((lu1 - p) / 0.025) ** 2) for p in (0.18, 0.50, 0.82)])
    mullion_v = np.maximum.reduce([np.exp(-((lv1 - p) / 0.028) ** 2) for p in (0.12, 0.88)])
    mullion = np.clip(np.maximum(mullion_u, mullion_v), 0.0, 1.0)
    hud_slit = np.exp(-((lv1 - 0.36) / 0.015) ** 2) * ((lu1 > 0.28) & (lu1 < 0.72)) * (1.0 - mullion)

    glass_col = np.array([22.0, 32.0, 42.0]) + micro[:, :, None] * 2.5
    frame_col = np.array([124.0, 96.0, 52.0]) + micro[:, :, None] * 4.0
    q1_col = glass_col * (1.0 - mullion[:, :, None]) + frame_col * mullion[:, :, None]
    q1_col += hud_slit[:, :, None] * np.array([22.0, 92.0, 118.0])

    q1_h = 0.04 * micro + 0.75 * mullion
    q1_rough = np.clip(0.24 + 0.32 * mullion + 0.02 * micro, 0.18, 0.75)
    q1_metal = np.clip(0.10 + 0.62 * mullion, 0.05, 0.85)
    q1_ao = np.clip(0.96 - 0.24 * mullion, 0.55, 1.0)
    q1_emit = hud_slit[:, :, None] * np.array([46.0, 188.0, 224.0])

    # ------------------------------------------------------------------
    # Q2 (U < 0.5, V >= 0.5): Twin Cannon Pods & Landing Skids
    # ------------------------------------------------------------------
    q2 = (u < 0.5) & (v >= 0.5)
    lu2 = np.clip(u * 2.0, 0.0, 1.0)
    lv2 = np.clip((v - 0.5) * 2.0, 0.0, 1.0)

    barrel_rings = np.maximum.reduce(
        [np.exp(-((lv2 - p) / 0.018) ** 2) for p in (0.18, 0.34, 0.50, 0.66, 0.80)]
    )
    coil_glow = np.exp(-((lv2 - 0.88) / 0.028) ** 2) * (0.55 + 0.45 * np.cos(2.0 * np.pi * lu2 * 4.0))
    fluting = np.sin(2.0 * np.pi * lu2 * 8.0) * 0.5 + 0.5

    pod_col = np.array([62.0, 54.0, 45.0]) + micro[:, :, None] * 4.5 + fluting[:, :, None] * 8.0
    ring_col = np.array([148.0, 116.0, 58.0])
    q2_col = pod_col * (1.0 - 0.75 * barrel_rings[:, :, None]) + ring_col * (0.75 * barrel_rings[:, :, None])
    q2_col += coil_glow[:, :, None] * np.array([80.0, 56.0, 18.0])

    q2_h = 0.10 * micro + 0.65 * barrel_rings + 0.12 * fluting
    q2_rough = np.clip(0.55 - 0.18 * barrel_rings + 0.05 * micro, 0.28, 0.82)
    q2_metal = np.clip(0.28 + 0.52 * barrel_rings, 0.15, 0.88)
    q2_ao = np.clip(0.92 - 0.22 * barrel_rings * 0.5 - 0.08 * (1.0 - fluting), 0.50, 1.0)
    q2_emit = np.clip(coil_glow, 0.0, 1.0)[:, :, None] * np.array([255.0, 168.0, 52.0])

    # ------------------------------------------------------------------
    # Q3 (U >= 0.5, V >= 0.5): Aft Thrusters & Undercarriage C4 Service Bay
    # ------------------------------------------------------------------
    q3 = (u >= 0.5) & (v >= 0.5)
    lu3 = np.clip((u - 0.5) * 2.0, 0.0, 1.0)
    lv3 = np.clip((v - 0.5) * 2.0, 0.0, 1.0)

    # Radial glow centred at (lu3=0.5, lv3=0.65) for thruster cores, plus hazard stripes at lv3 < 0.35
    rad = np.sqrt((lu3 - 0.5) ** 2 + (lv3 - 0.68) ** 2)
    thruster_core = np.clip(np.exp(-(rad / 0.19) ** 2), 0.0, 1.0) * (lv3 > 0.38)
    louver_ribs = np.exp(-((np.sin(2.0 * np.pi * lv3 * 12.0)) / 0.25) ** 2) * (lv3 <= 0.36)
    bay_stripe = (((np.floor((lu3 + lv3) * 14.0) % 2) == 0) & (lv3 < 0.22)).astype(np.float64)

    q3_col = np.array([42.0, 44.0, 48.0]) + micro[:, :, None] * 4.0
    q3_col = q3_col * (1.0 - 0.65 * bay_stripe[:, :, None]) + np.array([154.0, 118.0, 42.0]) * (0.65 * bay_stripe[:, :, None])
    q3_col += thruster_core[:, :, None] * np.array([58.0, 198.0, 232.0])

    q3_h = 0.08 * micro - 0.55 * louver_ribs + 0.30 * bay_stripe
    q3_rough = np.clip(0.58 - 0.24 * thruster_core + 0.08 * louver_ribs, 0.22, 0.85)
    q3_metal = np.clip(0.24 + 0.25 * bay_stripe - 0.18 * thruster_core, 0.05, 0.80)
    q3_ao = np.clip(0.92 - 0.32 * louver_ribs, 0.45, 1.0)
    q3_emit = thruster_core[:, :, None] * np.array([72.0, 218.0, 255.0])

    for mask, c, h, r, m, a, e in (
        (q0, q0_col, q0_h, q0_rough, q0_metal, q0_ao, np.zeros_like(q0_col)),
        (q1, q1_col, q1_h, q1_rough, q1_metal, q1_ao, q1_emit),
        (q2, q2_col, q2_h, q2_rough, q2_metal, q2_ao, q2_emit),
        (q3, q3_col, q3_h, q3_rough, q3_metal, q3_ao, q3_emit),
    ):
        mask3 = mask[:, :, None]
        albedo = np.where(mask3, c, albedo)
        height = np.where(mask, h, height)
        rough = np.where(mask, r, rough)
        metal = np.where(mask, m, metal)
        ao = np.where(mask, a, ao)
        emission = np.where(mask3, e, emission)

    # Tangent-space OpenGL normal map: +X right (+U), +Y up (+V), +Z out of surface.
    dv, du = np.gradient(height)
    strength = 1.85
    nx = -strength * du
    ny = -strength * dv
    nz = np.ones_like(du)
    norm_len = np.sqrt(nx * nx + ny * ny + nz * nz)
    normal_rgb = np.stack([nx / norm_len, ny / norm_len, nz / norm_len], axis=-1) * 0.5 + 0.5
    orm_rgb = np.stack([ao, rough, metal], axis=-1)

    outputs = {
        "albedo": np.clip(np.rint(np.flipud(albedo)), 0, 255).astype(np.uint8),
        "normal": np.clip(np.rint(np.flipud(normal_rgb * 255.0)), 0, 255).astype(np.uint8),
        "orm": np.clip(np.rint(np.flipud(orm_rgb * 255.0)), 0, 255).astype(np.uint8),
        "emission": np.clip(np.rint(np.flipud(emission)), 0, 255).astype(np.uint8),
    }
    paths: dict[str, Path] = {}
    for key, arr in outputs.items():
        path = staging / f"{key}.png"
        Image.fromarray(arr, mode="RGB").save(path, format="PNG")
        paths[key] = path
    return paths


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--staging", type=Path, default=DEFAULT_STAGING)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    return parser.parse_args(argv)


# If invoked directly via python3, paint textures first then relaunch inside Blender.
if "bpy" not in sys.modules:
    import subprocess

    cli_args = parse_args(sys.argv[1:])
    paint_maps(cli_args.staging)

    blender = Path("/home/flax/bin/blender")
    if not blender.is_file():
        blender = Path("blender")
    cmd = [
        str(blender),
        "--background",
        "--python",
        __file__,
        "--",
        "--staging",
        str(cli_args.staging),
        "--output",
        str(cli_args.output),
    ]
    raise SystemExit(subprocess.run(cmd, check=False).returncode)

# ----------------------------------------------------------------------
# Blender 4.2.23 LTS Build & Export
# ----------------------------------------------------------------------
import bpy
import bmesh
from mathutils import Vector

if "--" in sys.argv:
    blender_cli = parse_args(sys.argv[sys.argv.index("--") + 1 :])
else:
    blender_cli = parse_args([])


def clear_scene() -> None:
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for block in (bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.node_groups):
        for item in list(block):
            if item.users == 0:
                block.remove(item)


def build_shared_material(staging: Path) -> bpy.types.Material:
    """Create the single opaque PBR material using staged lossless PNG maps."""
    mat = bpy.data.materials.new(name="GoauldGliderHull")
    mat.use_nodes = True
    mat.use_backface_culling = True
    nt = mat.node_tree
    nodes = nt.nodes
    links = nt.links
    nodes.clear()

    out = nodes.new("ShaderNodeOutputMaterial")
    out.location = (500, 0)
    bsdf = nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (180, 0)
    links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    def load_tex(filename: str, colorspace: str, loc: tuple[int, int]) -> bpy.types.Node:
        tex = nodes.new("ShaderNodeTexImage")
        tex.location = loc
        img = bpy.data.images.load(str(staging / filename))
        img.colorspace_settings.name = colorspace
        img.pack()
        tex.image = img
        return tex

    tex_albedo = load_tex("albedo.png", "sRGB", (-420, 260))
    links.new(tex_albedo.outputs["Color"], bsdf.inputs["Base Color"])

    tex_orm = load_tex("orm.png", "Non-Color", (-420, -20))
    sep = nodes.new("ShaderNodeSeparateColor")
    sep.location = (-160, -20)
    links.new(tex_orm.outputs["Color"], sep.inputs["Color"])
    links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])

    # Dedicated glTF Material Output node enables standard ORM packing (R = Occlusion).
    gltf_group = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
    gltf_group.interface.new_socket(name="Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    gltf_node = nodes.new("ShaderNodeGroup")
    gltf_node.node_tree = gltf_group
    gltf_node.location = (180, -280)
    links.new(sep.outputs["Red"], gltf_node.inputs["Occlusion"])

    tex_norm = load_tex("normal.png", "Non-Color", (-420, -300))
    nmap = nodes.new("ShaderNodeNormalMap")
    nmap.location = (-140, -300)
    nmap.space = "TANGENT"
    links.new(tex_norm.outputs["Color"], nmap.inputs["Color"])
    links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    tex_emit = load_tex("emission.png", "sRGB", (-420, -560))
    if "Emission Color" in bsdf.inputs:
        links.new(tex_emit.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 1.6

    return mat


def quad_uv(u01: float, v01: float, quadrant: int) -> tuple[float, float]:
    """Map local normalized [0,1]^2 UVs cleanly inside one atlas quadrant (with safe pad)."""
    pad = 0.015
    lu = pad + (1.0 - 2.0 * pad) * max(0.0, min(1.0, u01))
    lv = pad + (1.0 - 2.0 * pad) * max(0.0, min(1.0, v01))
    ox = 0.5 if quadrant in (1, 3) else 0.0
    oy = 0.5 if quadrant in (2, 3) else 0.0
    return (ox + 0.5 * lu, oy + 0.5 * lv)


def add_lofted_tube(
    bm: bmesh.types.BMesh,
    uv_layer: bmesh.types.BMLayerItem,
    rings: list[list[tuple[float, float, float]]],
    quadrant: int,
    close_caps: bool = True,
) -> None:
    """Sweep a sequence of closed vertex loops with continuous quadrant UVs."""
    ring_verts: list[list[bmesh.types.BMVert]] = []
    n_u = len(rings[0])
    for loop in rings:
        ring_verts.append([bm.verts.new(Vector(p)) for p in loop])

    n_v = len(rings)
    for iv in range(n_v - 1):
        v0 = iv / max(1, n_v - 1)
        v1 = (iv + 1) / max(1, n_v - 1)
        for iu in range(n_u):
            iu_next = (iu + 1) % n_u
            u0 = iu / n_u
            u1 = (iu + 1) / n_u
            pts = (
                ring_verts[iv][iu],
                ring_verts[iv][iu_next],
                ring_verts[iv + 1][iu_next],
                ring_verts[iv + 1][iu],
            )
            uvs = (
                quad_uv(u0, v0, quadrant),
                quad_uv(u1, v0, quadrant),
                quad_uv(u1, v1, quadrant),
                quad_uv(u0, v1, quadrant),
            )
            face = bm.faces.new(pts)
            for loop, uv in zip(face.loops, uvs):
                loop[uv_layer].uv = uv

    if close_caps:
        for cap_idx, reverse in ((0, True), (-1, False)):
            verts = list(reversed(ring_verts[cap_idx])) if reverse else ring_verts[cap_idx]
            v_pos = 0.0 if cap_idx == 0 else 1.0
            face = bm.faces.new(verts)
            for i, loop in enumerate(face.loops):
                ang = (i / len(verts)) * 2.0 * math.pi
                loop[uv_layer].uv = quad_uv(0.5 + 0.4 * math.cos(ang), 0.5 + 0.4 * math.sin(ang) * (1.0 if v_pos else 0.9), quadrant)


def add_box(
    bm: bmesh.types.BMesh,
    uv_layer: bmesh.types.BMLayerItem,
    center: tuple[float, float, float],
    size: tuple[float, float, float],
    quadrant: int,
    taper_top: float = 1.0,
) -> None:
    cx, cy, cz = center
    hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
    bot = [
        (cx - hx, cy - hy, cz - hz),
        (cx + hx, cy - hy, cz - hz),
        (cx + hx, cy + hy, cz - hz),
        (cx - hx, cy + hy, cz - hz),
    ]
    top = [
        (cx - hx * taper_top, cy - hy * taper_top, cz + hz),
        (cx + hx * taper_top, cy - hy * taper_top, cz + hz),
        (cx + hx * taper_top, cy + hy * taper_top, cz + hz),
        (cx - hx * taper_top, cy + hy * taper_top, cz + hz),
    ]
    add_lofted_tube(bm, uv_layer, [bot, top], quadrant, close_caps=True)


def add_cylinder(
    bm: bmesh.types.BMesh,
    uv_layer: bmesh.types.BMLayerItem,
    p0: tuple[float, float, float],
    p1: tuple[float, float, float],
    r0: float,
    r1: float,
    sides: int,
    quadrant: int,
    rings_count: int = 3,
    flared_collar: bool = False,
) -> None:
    v0 = Vector(p0)
    v1 = Vector(p1)
    axis = v1 - v0
    if axis.length < 1e-6:
        return
    axis.normalize()
    ref = Vector((0.0, 0.0, 1.0)) if abs(axis.z) < 0.9 else Vector((1.0, 0.0, 0.0))
    tangent_u = axis.cross(ref).normalized()
    tangent_v = axis.cross(tangent_u).normalized()

    loops: list[list[tuple[float, float, float]]] = []
    for ir in range(rings_count):
        t = ir / max(1, rings_count - 1)
        pos = v0.lerp(v1, t)
        rad = r0 * (1.0 - t) + r1 * t
        if flared_collar and ir == rings_count - 2:
            rad *= 1.14
        ring = []
        for s in range(sides):
            ang = (s / sides) * 2.0 * math.pi
            pt = pos + tangent_u * (math.cos(ang) * rad) + tangent_v * (math.sin(ang) * rad)
            ring.append((pt.x, pt.y, pt.z))
        loops.append(ring)
    add_lofted_tube(bm, uv_layer, loops, quadrant, close_caps=True)


def airfoil_ring(
    x: float,
    y_le: float,
    chord: float,
    z_mid: float,
    thick: float,
    droop_angle: float,
    n_pts: int,
) -> list[tuple[float, float, float]]:
    """Construct a closed swept Goa'uld crescent wing section in Blender (+Z up, +Y fwd)."""
    half_pts = max(4, n_pts // 2)
    pts: list[tuple[float, float, float]] = []
    sin_a = math.sin(droop_angle)
    cos_a = math.cos(droop_angle)

    def rotated(dx_local: float, dz_local: float) -> tuple[float, float]:
        return (dx_local * cos_a - dz_local * sin_a, dx_local * sin_a + dz_local * cos_a)

    # Top camber from leading edge (s=0) to trailing edge (s=1)
    for i in range(half_pts):
        s = i / max(1, half_pts - 1)
        y = y_le - s * chord
        camber = math.sin(math.pi * (s ** 0.72))
        dz = thick * (0.55 * camber + 0.14 * (1.0 - s))
        rx, rz = rotated(0.0, dz)
        pts.append((x + rx, y, z_mid + rz))
    # Bottom camber back from trailing edge to leading edge
    for i in range(half_pts):
        s = 1.0 - i / max(1, half_pts - 1)
        y = y_le - s * chord
        camber = math.sin(math.pi * (s ** 0.72))
        dz = -thick * (0.28 * camber + 0.08)
        rx, rz = rotated(0.0, dz)
        pts.append((x + rx, y, z_mid + rz))
    return pts


def build_glider_mesh(name: str, material: bpy.types.Material, high_detail: bool) -> bpy.types.Object:
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    n_span = 20 if high_detail else 8
    n_sec = 18 if high_detail else 10
    n_fus = 24 if high_detail else 12
    n_cyl = 20 if high_detail else 10

    # 1. Crescent Wings (Port -X and Starboard +X, Q0 = armor)
    for side in (-1.0, 1.0):
        wing_rings: list[list[tuple[float, float, float]]] = []
        for idx in range(n_span):
            t = idx / (n_span - 1)
            ax = 0.56 + t * (4.22 - 0.56)
            x = side * ax
            # Crescent gull curve: rises gently over shoulder then sweeps gracefully downward at wingtips
            z_mid = 1.02 + 0.28 * math.sin(t * math.pi * 0.72) - 0.92 * (t ** 2.35)
            z_mid = max(0.24, z_mid)
            # Swept crescent planform: forward edge curves outward-then-back cleanly within Y in [-2.58, +2.58]
            y_le = 1.62 + 0.24 * math.sin(t * math.pi * 0.65) - 2.35 * (t ** 1.45)
            chord = 2.65 * (1.0 - 0.68 * (t ** 1.25)) + 0.22 * math.sin(t * math.pi)
            thick = 0.24 * (1.0 - 0.64 * (t ** 1.15))
            # Wing droop roll follows derivative of z_mid(t)
            droop = side * (0.08 - 0.42 * (t ** 1.4))
            ring = airfoil_ring(x, y_le, chord, z_mid, thick, droop, n_sec)
            if side < 0.0:
                ring = list(reversed(ring))
            wing_rings.append(ring)
        add_lofted_tube(bm, uv_layer, wing_rings, quadrant=0, close_caps=True)

        if high_detail:
            # Stepped dorsal wing strake & shoulder louver trim
            add_box(bm, uv_layer, (side * 1.65, 0.52, 1.26), (1.15, 1.05, 0.09), quadrant=0, taper_top=0.82)
            # Outer wingtip blade fin anchoring silhouette width cleanly at +/-4.25 m
            add_box(bm, uv_layer, (side * 3.95, -1.25, 0.34), (0.60, 0.78, 0.16), quadrant=0, taper_top=0.72)
        else:
            # Simplified wingtip cap so LOD1 shares the exact +/-4.25 m silhouette envelope
            add_box(bm, uv_layer, (side * 3.98, -1.25, 0.34), (0.54, 0.72, 0.14), quadrant=0, taper_top=0.72)

    # 2. Central Sculpted Fuselage (Blender Y in [-2.60, +2.60], Q0 = armor)
    fuselage_stations = [
        # (y_fwd, rx, z_center, rz_up, rz_dn)
        (-2.60, 0.22, 0.96, 0.20, 0.14),
        (-2.05, 0.48, 0.95, 0.42, 0.28),
        (-1.25, 0.68, 1.02, 0.56, 0.38),
        (-0.20, 0.76, 1.04, 0.62, 0.42),
        (0.95, 0.66, 0.98, 0.54, 0.36),
        (1.85, 0.44, 0.88, 0.38, 0.24),
        (2.60, 0.14, 0.78, 0.12, 0.09),
    ]
    if not high_detail:
        fuselage_stations = [
            fuselage_stations[0],
            fuselage_stations[3],
            fuselage_stations[5],
            fuselage_stations[6],
        ]
    fus_rings: list[list[tuple[float, float, float]]] = []
    for y_pos, rx, zc, rzu, rzd in fuselage_stations:
        ring = []
        for s in range(n_fus):
            ang = (s / n_fus) * 2.0 * math.pi
            px = math.cos(ang) * rx
            sin_a = math.sin(ang)
            pz = zc + (sin_a * rzu if sin_a >= 0.0 else sin_a * rzd)
            ring.append((px, y_pos, pz))
        fus_rings.append(ring)
    add_lofted_tube(bm, uv_layer, fus_rings, quadrant=0, close_caps=True)

    # 3. Dorsal Stabilizer Spine & Crest (reaching Z = 2.35 m -> Godot Y = 2.35 m, Y = -2.45 m aft)
    add_box(bm, uv_layer, (0.0, -0.95, 1.92), (0.28, 2.25, 0.86), quadrant=0, taper_top=0.48)
    if high_detail:
        add_box(bm, uv_layer, (0.0, -1.65, 2.18), (0.16, 1.35, 0.34), quadrant=0, taper_top=0.45)

    # 4. Teardrop Canopy Dome (Q1 = obsidian glass & bronze mullions)
    canopy_stations = [
        (-0.85, 0.34, 1.48, 0.24),
        (-0.25, 0.48, 1.56, 0.38),
        (0.42, 0.46, 1.56, 0.40),
        (1.05, 0.36, 1.44, 0.30),
        (1.58, 0.20, 1.24, 0.16),
    ]
    canopy_rings: list[list[tuple[float, float, float]]] = []
    for y_pos, rx, zc, rz in canopy_stations:
        ring = []
        for s in range(n_fus):
            ang = (s / n_fus) * 2.0 * math.pi
            px = math.cos(ang) * rx
            sin_a = math.sin(ang)
            pz = zc + (sin_a * rz if sin_a >= 0.0 else sin_a * rz * 0.25)
            ring.append((px, y_pos, pz))
        canopy_rings.append(ring)
    add_lofted_tube(bm, uv_layer, canopy_rings, quadrant=1, close_caps=True)

    # 5. Underside C4 Sabotage Service Bay Collar near C4Mount (0, 1.55, 0.72) -> Q3 hazard bay
    add_box(bm, uv_layer, (0.0, 1.55, 0.68), (0.48, 0.62, 0.14), quadrant=3, taper_top=0.88)

    # 6. Twin Underslung Plasma Cannon Pods & Wing Pylons (Q2 = gunmetal/gold coil barrels)
    for side in (-1.0, 1.0):
        px = side * 1.35
        # Barrel housing & forward plasma emitter muzzle ending cleanly at Y = 2.25, Z = 0.42
        add_cylinder(bm, uv_layer, (px, 0.40, 0.42), (px, 2.25, 0.42), 0.17, 0.10, n_cyl, quadrant=2, rings_count=4 if high_detail else 2, flared_collar=high_detail)
        # Pylon strut connecting wing shoulder (~Z=1.18) down to cannon pod (Z=0.42)
        add_box(bm, uv_layer, (px, 0.92, 0.80), (0.18, 0.82, 0.68), quadrant=2, taper_top=0.85)

    # 7. Twin Aft Thruster Nacelles ending at Y = -2.60 (Q3 = cyan thruster emission core)
    for side in (-1.0, 1.0):
        tx = side * 0.95
        add_cylinder(bm, uv_layer, (tx, -1.25, 0.78), (tx, -2.58, 0.78), 0.30, 0.24, n_cyl, quadrant=3, rings_count=3 if high_detail else 2)

    # 8. Grounded Landing Skids (resting cleanly on Z = 0.00 -> Godot Y = 0.00)
    add_box(bm, uv_layer, (0.0, 1.55, 0.06), (0.34, 0.85, 0.12), quadrant=2, taper_top=0.75)
    add_box(bm, uv_layer, (0.0, 1.55, 0.40), (0.20, 0.38, 0.60), quadrant=2, taper_top=0.82)
    for side in (-1.0, 1.0):
        sx = side * 1.35
        add_box(bm, uv_layer, (sx, -0.55, 0.06), (0.30, 1.05, 0.12), quadrant=2, taper_top=0.78)
        if high_detail:
            add_box(bm, uv_layer, (sx, -0.55, 0.28), (0.16, 0.34, 0.36), quadrant=2, taper_top=0.85)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    mesh.materials.append(material)
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mesh.update()

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def add_gltf_sockets() -> None:
    """Place the 6 canonical socket Empties in Blender coordinates matching glTF (+Y up, -Z fwd)."""
    for name, (gx, gy, gz) in SOCKETS_GLTF.items():
        # Inverse of glTF (x, z, -y): Blender = (gx, -gz, gy)
        empty = bpy.data.objects.new(name, None)
        empty.empty_display_type = "PLAIN_AXES"
        empty.empty_display_size = 0.25
        empty.location = (gx, -gz, gy)
        bpy.context.collection.objects.link(empty)


def run_blender() -> None:
    clear_scene()
    mat = build_shared_material(blender_cli.staging)
    lod0 = build_glider_mesh("GliderHull_LOD0", mat, high_detail=True)
    lod1 = build_glider_mesh("GliderHull_LOD1", mat, high_detail=False)
    add_gltf_sockets()

    out_path = blender_cli.output
    out_path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_normals=True,
        export_tangents=True,
        export_texcoords=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_apply=True,
        export_extras=False,
    )
    lod0_tris = sum(len(p.vertices) - 2 for p in lod0.data.polygons)
    lod1_tris = sum(len(p.vertices) - 2 for p in lod1.data.polygons)
    print(f"DEATH_GLIDER_EXPORTED path={out_path} lod0_tris={lod0_tris} lod1_tris={lod1_tris}")


run_blender()
