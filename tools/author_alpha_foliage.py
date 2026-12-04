#!/usr/bin/env python3
"""Blender 4.2.23 LTS + pack_model_glb generator for Alpha-Cut Conifer Pine Trees (GEN-04 / MAT-01)."""
import json
import math
import subprocess
import sys
from pathlib import Path

if "bpy" not in sys.modules:
    import numpy as np
    from PIL import Image, ImageDraw

    REPO = Path(__file__).resolve().parents[1]
    STAGE_DIR = REPO / "build/assets/alpha_pine"
    STAGE_DIR.mkdir(parents=True, exist_ok=True)
    OUT_GLB = REPO / "client/assets/props/alpha_pine.glb"
    OUT_GLB.parent.mkdir(parents=True, exist_ok=True)

    def build_pine_textures() -> None:
        # 512x512 RGBA8 feathered conifer branch card (transparent background, dense evergreen needles)
        size = 512
        img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        norm = Image.new("RGB", (size, size), (128, 128, 255))
        rough = Image.new("RGB", (size, size), (215, 215, 215))
        draw = ImageDraw.Draw(img)
        ndraw = ImageDraw.Draw(norm)
        rng = np.random.default_rng(7704)

        # Central woody stem from bottom-center (256, 502) toward top-center (256, 36)
        draw.line([(256, 504), (256, 48)], fill=(72, 52, 34, 255), width=14)
        ndraw.line([(256, 504), (256, 48)], fill=(128, 138, 255), width=14)

        # Side twigs + radiating crisp conifer needle clusters
        for y in range(470, 56, -24):
            t = (470 - y) / 414.0
            span = int(198 * (1.0 - 0.72 * t) + 28)
            for side in (-1, 1):
                tip_x = 256 + side * span
                tip_y = y - int(38 + 18 * (1.0 - t))
                draw.line([(256, y), (tip_x, tip_y)], fill=(66, 48, 30, 255), width=6)
                steps = max(14, span // 7)
                for s in range(steps):
                    f = s / float(steps)
                    bx = int(256 + side * span * f)
                    by = int(y + (tip_y - y) * f)
                    for _ in range(7):
                        n_len = int(rng.integers(24, 48) * (1.0 - 0.35 * f * t))
                        ang = math.atan2(tip_y - y, side * span) + float(rng.uniform(-0.85, 0.85))
                        nx = int(bx + math.cos(ang) * n_len)
                        ny = int(by + math.sin(ang) * n_len)
                        shade = int(rng.integers(-16, 22))
                        col = (
                            int(np.clip(40 + shade + int(24 * t), 18, 92)),
                            int(np.clip(78 + shade + int(28 * t), 42, 134)),
                            int(np.clip(36 + shade // 2, 16, 70)),
                            255,
                        )
                        draw.line([(bx, by), (nx, ny)], fill=col, width=int(rng.integers(3, 6)))
                        n_gx = int(np.clip(128 + math.cos(ang) * 42, 60, 200))
                        n_gy = int(np.clip(128 + math.sin(ang) * 42, 60, 200))
                        ndraw.line([(bx, by), (nx, ny)], fill=(n_gx, n_gy, 240), width=4)

        # Crown tuft near stem tip
        for _ in range(36):
            ang = float(rng.uniform(-math.pi * 0.85, -math.pi * 0.15))
            n_len = int(rng.integers(22, 46))
            draw.line([(256, 68), (256 + int(math.cos(ang) * n_len), 68 + int(math.sin(ang) * n_len))], fill=(52, 98, 46, 255), width=4)

        img.save(STAGE_DIR / "pine_branch_albedo.png", format="PNG")
        norm.save(STAGE_DIR / "pine_branch_normal.png", format="PNG")
        rough.save(STAGE_DIR / "pine_branch_rough.png", format="PNG")

        # 256x256 rugged conifer bark
        bsize = 256
        by = np.linspace(0.0, 1.0, bsize, endpoint=False)[:, None]
        bx = np.linspace(0.0, 1.0, bsize, endpoint=False)[None, :]
        ridges = 0.5 + 0.5 * np.sin(bx * 28.0 * math.pi + np.sin(by * 8.0 * math.pi) * 2.5)
        jitter = rng.random((bsize, bsize), dtype=np.float32) * 0.25
        bark_h = np.clip(0.55 * ridges + 0.35 * jitter, 0.0, 1.0)
        bark_rgb = np.stack([
            (0.22 + 0.12 * bark_h) * 255.0,
            (0.15 + 0.08 * bark_h) * 255.0,
            (0.10 + 0.05 * bark_h) * 255.0,
        ], axis=-1).clip(0, 255).astype(np.uint8)
        Image.fromarray(bark_rgb, mode="RGB").save(STAGE_DIR / "pine_bark_albedo.png", format="PNG")
        dx = (np.roll(bark_h, -1, axis=1) - np.roll(bark_h, 1, axis=1)) * 1.8
        dy = (np.roll(bark_h, -1, axis=0) - np.roll(bark_h, 1, axis=0)) * 1.8
        inv = 1.0 / np.sqrt(dx * dx + dy * dy + 1.0)
        bn = np.stack([(-dx * inv) * 0.5 + 0.5, (-dy * inv) * 0.5 + 0.5, inv * 0.5 + 0.5], axis=-1)
        Image.fromarray((bn * 255.0).clip(0, 255).astype(np.uint8), mode="RGB").save(STAGE_DIR / "pine_bark_normal.png", format="PNG")
        Image.new("RGB", (bsize, bsize), (230, 230, 230)).save(STAGE_DIR / "pine_bark_rough.png", format="PNG")

    def main() -> None:
        build_pine_textures()
        blender = Path("/home/flax/bin/blender")
        raw_glb = STAGE_DIR / "pine_geom.glb"
        res = subprocess.run(
            [str(blender), "--background", "--python", __file__, "--", str(raw_glb)],
            check=False,
        )
        if res.returncode != 0:
            raise SystemExit(res.returncode)
        recipe = {
            "source": str(raw_glb),
            "output": str(OUT_GLB),
            "image_format": "PNG",
            "max_texture_size": 512,
            "materials": {
                "PineBark": {
                    "albedo": str(STAGE_DIR / "pine_bark_albedo.png"),
                    "normal": str(STAGE_DIR / "pine_bark_normal.png"),
                    "roughness": str(STAGE_DIR / "pine_bark_rough.png"),
                },
                "PineBranch": {
                    "albedo": str(STAGE_DIR / "pine_branch_albedo.png"),
                    "normal": str(STAGE_DIR / "pine_branch_normal.png"),
                    "roughness": str(STAGE_DIR / "pine_branch_rough.png"),
                    "preserve_alpha": True,
                    "alpha_mode": "scissor",
                    "alpha_scissor_threshold": 0.42,
                    "cull_disabled": True,
                },
            },
        }
        recipe_path = STAGE_DIR / "recipe.json"
        recipe_path.write_text(json.dumps(recipe, indent=2) + "\n")
        pack_res = subprocess.run(
            [
                "godot", "--headless",
                "--path", str(REPO / "client"),
                "--script", "res://scripts/assets/pack_model_glb.gd",
                "--", str(recipe_path),
            ],
            check=False,
        )
        raise SystemExit(pack_res.returncode)

    if __name__ == "__main__":
        main()

else:
    # Blender execution mode: build low-poly layered pine trunk + radiating UV frond cards
    import bpy
    import bmesh
    from mathutils import Vector

    out_path = Path(sys.argv[sys.argv.index("--") + 1])
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)

    mat_bark = bpy.data.materials.new("PineBark")
    mat_branch = bpy.data.materials.new("PineBranch")

    # Tapered conifer trunk (height 5.8m, Y-up in glTF via Blender Z-up export)
    bm_trunk = bmesh.new()
    segs = 8
    rings = 5
    grid = []
    for ir in range(rings):
        t = ir / (rings - 1)
        z = t * 5.6
        r = 0.22 * (1.0 - 0.84 * t)
        row = []
        for iseg in range(segs):
            a = 2.0 * math.pi * iseg / segs
            row.append(bm_trunk.verts.new((math.cos(a) * r, math.sin(a) * r, z)))
        grid.append(row)
    uv_layer = bm_trunk.loops.layers.uv.new("UVMap")
    for ir in range(rings - 1):
        for iseg in range(segs):
            nxt = (iseg + 1) % segs
            f = bm_trunk.faces.new((grid[ir][iseg], grid[ir][nxt], grid[ir + 1][nxt], grid[ir + 1][iseg]))
            u0 = iseg / segs
            u1 = (iseg + 1) / segs
            v0 = ir * 0.5
            v1 = (ir + 1) * 0.5
            uvs = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
            for loop, uv in zip(f.loops, uvs):
                loop[uv_layer].uv = uv
    bmesh.ops.recalc_face_normals(bm_trunk, faces=bm_trunk.faces)
    m_trunk = bpy.data.meshes.new("PineTrunk_Mesh")
    bm_trunk.to_mesh(m_trunk)
    bm_trunk.free()
    for p in m_trunk.polygons:
        p.use_smooth = True
    trunk_obj = bpy.data.objects.new("PineTrunk", m_trunk)
    trunk_obj.data.materials.append(mat_bark)
    bpy.context.collection.objects.link(trunk_obj)

    # 6 vertical tiers of crossed/drooping UV branch cards around trunk (z=1.35..5.65m in Blender Z-up)
    bm_fol = bmesh.new()
    f_uv = bm_fol.loops.layers.uv.new("UVMap")
    tiers = [
        (1.40, 1.95, 5, 0.0, -0.34),
        (2.20, 1.72, 5, 0.35, -0.30),
        (3.00, 1.44, 4, 0.15, -0.25),
        (3.75, 1.15, 4, 0.52, -0.20),
        (4.45, 0.85, 3, 0.25, -0.14),
        (5.05, 0.56, 3, 0.70, -0.04),
    ]
    for tz, length, arms, phase, droop in tiers:
        half_w = length * 0.56
        for ia in range(arms):
            yaw = phase + 2.0 * math.pi * ia / arms
            cx, cy = math.cos(yaw), math.sin(yaw)
            rx, ry = -cy * half_w, cx * half_w
            # Inner base at trunk, outer tip splayed & drooped, slight pitch roll for 3D canopy silhouette
            roll_z = 0.24 * half_w * (1.0 if ia % 2 == 0 else -1.0)
            p_bl = Vector((-rx * 0.35, -ry * 0.35, tz - roll_z * 0.4))
            p_br = Vector((rx * 0.35, ry * 0.35, tz + roll_z * 0.4))
            tip_z = tz + droop * length
            p_tl = Vector((cx * length - rx, cy * length - ry, tip_z - roll_z))
            p_tr = Vector((cx * length + rx, cy * length + ry, tip_z + roll_z))
            v_bl = bm_fol.verts.new(p_bl)
            v_br = bm_fol.verts.new(p_br)
            v_tr = bm_fol.verts.new(p_tr)
            v_tl = bm_fol.verts.new(p_tl)
            face = bm_fol.faces.new((v_bl, v_br, v_tr, v_tl))
            # Stem at V=0 (bottom), tip at V=1 (top) matching PIL top->bottom branch image
            for loop, uv in zip(face.loops, [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)]):
                loop[f_uv].uv = uv
    # Vertical crown spire crossed cards at apex
    for yaw in (0.0, math.pi * 0.5):
        ux, uy = math.cos(yaw) * 0.42, math.sin(yaw) * 0.42
        f_top = bm_fol.faces.new((
            bm_fol.verts.new((-ux, -uy, 5.10)),
            bm_fol.verts.new((ux, uy, 5.10)),
            bm_fol.verts.new((ux * 0.7, uy * 0.7, 6.05)),
            bm_fol.verts.new((-ux * 0.7, -uy * 0.7, 6.05)),
        ))
        for loop, uv in zip(f_top.loops, [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)]):
            loop[f_uv].uv = uv
    bmesh.ops.recalc_face_normals(bm_fol, faces=bm_fol.faces)
    m_fol = bpy.data.meshes.new("PineCanopy_Mesh")
    bm_fol.to_mesh(m_fol)
    bm_fol.free()
    fol_obj = bpy.data.objects.new("PineCanopy", m_fol)
    fol_obj.data.materials.append(mat_branch)
    bpy.context.collection.objects.link(fol_obj)

    bpy.ops.object.select_all(action="DESELECT")
    trunk_obj.select_set(True)
    fol_obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(out_path), export_format="GLB", use_selection=True, export_materials="EXPORT")
