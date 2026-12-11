#!/usr/bin/env python3
"""Generate bounded RoomPlaceholder-derived bespoke prop scenes for all 12 placeholder-only room preset slots.

Every generated scene inherits res://scenes/level/RoomPlaceholder.tscn so LevelPlaceholderProp
contracts, D-010 collision/navigation parity, and exact placeholder bounds remain intact.
"""
from __future__ import annotations

import math
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CLIENT = ROOT / "client"
PROPS_DIR = CLIENT / "scenes" / "props"


@dataclass(frozen=True)
class MatSpec:
    mat_id: str
    albedo: tuple[float, float, float]
    metallic: float = 0.0
    roughness: float = 0.65
    tex_prefix: str | None = None
    uv_scale: float = 0.5
    normal_scale: float = 0.6
    emission: tuple[float, float, float] | None = None
    emission_energy: float = 0.0


@dataclass(frozen=True)
class PartSpec:
    name: str
    kind: str  # "box", "cyl", "sphere"
    mat_id: str
    pos: tuple[float, float, float]
    rot: tuple[float, float, float] = (0.0, 0.0, 0.0)
    size: tuple[float, float, float] = (0.1, 0.1, 0.1)  # for box
    top_r: float = 0.1
    bot_r: float = 0.1
    height: float = 0.2
    radius: float = 0.05  # for sphere
    segs: int = 12


def _euler_xyz_matrix(rx: float, ry: float, rz: float) -> tuple[tuple[float, float, float], ...]:
    cx, sx = math.cos(rx), math.sin(rx)
    cy, sy = math.cos(ry), math.sin(ry)
    cz, sz = math.cos(rz), math.sin(rz)
    # Godot Basis.from_euler(XYZ) / extrinsic ZYX standard matrix check via conservative local AABB
    # Apply Rx then Ry then Rz on local vertices for tight corner check:
    # Actually Godot default Euler order is YXZ, so compute both and take outer union just to be conservative!
    def mul(a, b):
        return tuple(
            tuple(sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3))
            for i in range(3)
        )

    mx = ((1, 0, 0), (0, cx, -sx), (0, sx, cx))
    my = ((cy, 0, sy), (0, 1, 0), (-sy, 0, cy))
    mz = ((cz, -sz, 0), (sz, cz, 0), (0, 0, 1))
    return mul(my, mul(mx, mz))


def _part_bounds(p: PartSpec) -> tuple[tuple[float, float, float], tuple[float, float, float]]:
    if p.kind == "box":
        hx, hy, hz = p.size[0] / 2.0, p.size[1] / 2.0, p.size[2] / 2.0
    elif p.kind == "cyl":
        r = max(p.top_r, p.bot_r)
        hx, hy, hz = r, p.height / 2.0, r
    elif p.kind == "sphere":
        hx = hy = hz = p.radius
    else:
        raise ValueError(f"Unknown shape kind: {p.kind}")

    m = _euler_xyz_matrix(*p.rot)
    corners = [
        (sx * hx, sy * hy, sz * hz)
        for sx in (-1.0, 1.0)
        for sy in (-1.0, 1.0)
        for sz in (-1.0, 1.0)
    ]
    xs, ys, zs = [], [], []
    for lx, ly, lz in corners:
        wx = p.pos[0] + m[0][0] * lx + m[0][1] * ly + m[0][2] * lz
        wy = p.pos[1] + m[1][0] * lx + m[1][1] * ly + m[1][2] * lz
        wz = p.pos[2] + m[2][0] * lx + m[2][1] * ly + m[2][2] * lz
        xs.append(wx)
        ys.append(wy)
        zs.append(wz)
    return (min(xs), min(ys), min(zs)), (max(xs), max(ys), max(zs))


def _validate_bounds(scene_name: str, bounds: tuple[float, float, float], parts: list[PartSpec]) -> None:
    sx, sy, sz = bounds
    margin = 0.001
    for p in parts:
        lo, hi = _part_bounds(p)
        if (
            lo[0] < -sx / 2.0 - margin
            or hi[0] > sx / 2.0 + margin
            or lo[1] < -margin
            or hi[1] > sy + margin
            or lo[2] < -sz / 2.0 - margin
            or hi[2] > sz / 2.0 + margin
        ):
            raise ValueError(
                f"{scene_name}/{p.name} out of bounds {bounds}: lo={tuple(round(v, 4) for v in lo)} hi={tuple(round(v, 4) for v in hi)}"
            )


def _vec3(v: tuple[float, float, float]) -> str:
    return "Vector3(%s)" % ", ".join(f"{x:.4f}".rstrip("0").rstrip(".") if "." in f"{x:.4f}" else f"{x}" for x in v)


def render_prop_scene(
    scene_name: str,
    size: tuple[float, float, float],
    materials: list[MatSpec],
    parts: list[PartSpec],
) -> str:
    _validate_bounds(scene_name, size, parts)
    tex_prefixes = sorted({m.tex_prefix for m in materials if m.tex_prefix})
    for prefix in tex_prefixes:
        for suffix in ("albedo", "normal", "orm"):
            assert (CLIENT / f"assets/materials/goauld/{prefix}_{suffix}.png").is_file(), f"Missing {prefix}_{suffix}.png"

    lines = [
        "[gd_scene format=3]",
        "",
        '[ext_resource type="PackedScene" path="res://scenes/level/RoomPlaceholder.tscn" id="base"]',
    ]
    for prefix in tex_prefixes:
        lines.append(f'[ext_resource type="Texture2D" path="res://assets/materials/goauld/{prefix}_albedo.png" id="{prefix}_albedo"]')
        lines.append(f'[ext_resource type="Texture2D" path="res://assets/materials/goauld/{prefix}_normal.png" id="{prefix}_normal"]')
        lines.append(f'[ext_resource type="Texture2D" path="res://assets/materials/goauld/{prefix}_orm.png" id="{prefix}_orm"]')
    lines.append("")

    for m in materials:
        r, g, b = m.albedo
        lines += [
            f'[sub_resource type="StandardMaterial3D" id="mat_{m.mat_id}"]',
            f"albedo_color = Color({r:.3f}, {g:.3f}, {b:.3f}, 1)",
        ]
        if m.tex_prefix:
            lines.append(f'albedo_texture = ExtResource("{m.tex_prefix}_albedo")')
        lines.append(f"metallic = {m.metallic:.2f}")
        if m.tex_prefix:
            lines += [
                "roughness = 1.0",
                f'roughness_texture = ExtResource("{m.tex_prefix}_orm")',
                "roughness_texture_channel = 1",
                "normal_enabled = true",
                f"normal_scale = {m.normal_scale:.2f}",
                f'normal_texture = ExtResource("{m.tex_prefix}_normal")',
                "ao_enabled = true",
                f'ao_texture = ExtResource("{m.tex_prefix}_orm")',
                "ao_texture_channel = 0",
                f"uv1_scale = Vector3({m.uv_scale}, {m.uv_scale}, {m.uv_scale})",
                "uv1_triplanar = true",
                "texture_filter = 5",
            ]
        else:
            lines.append(f"roughness = {m.roughness:.2f}")
        if m.emission is not None:
            er, eg, eb = m.emission
            lines += [
                "emission_enabled = true",
                f"emission = Color({er:.3f}, {eg:.3f}, {eb:.3f}, 1)",
                f"emission_energy_multiplier = {m.emission_energy:.2f}",
            ]
        lines.append("")

    for idx, p in enumerate(parts):
        mat_ref = f'SubResource("mat_{p.mat_id}")'
        if p.kind == "box":
            lines += [
                f'[sub_resource type="BoxMesh" id="mesh_{idx}"]',
                f"material = {mat_ref}",
                f"size = {_vec3(p.size)}",
                "",
            ]
        elif p.kind == "cyl":
            lines += [
                f'[sub_resource type="CylinderMesh" id="mesh_{idx}"]',
                f"material = {mat_ref}",
                f"top_radius = {p.top_r:.4f}",
                f"bottom_radius = {p.bot_r:.4f}",
                f"height = {p.height:.4f}",
                f"radial_segments = {p.segs}",
                "rings = 0",
                "",
            ]
        elif p.kind == "sphere":
            lines += [
                f'[sub_resource type="SphereMesh" id="mesh_{idx}"]',
                f"material = {mat_ref}",
                f"radius = {p.radius:.4f}",
                f"height = {p.radius * 2.0:.4f}",
                "radial_segments = 12",
                "rings = 6",
                "",
            ]

    lines += [
        f'[node name="{scene_name}" instance=ExtResource("base")]',
        f"size = {_vec3(size)}",
        "",
        '[node name="Mesh" parent="Visuals" index="0"]',
        "visible = false",
        "",
    ]

    for idx, p in enumerate(parts):
        lines += [
            f'[node name="{p.name}" type="MeshInstance3D" parent="Visuals"]',
            f"position = {_vec3(p.pos)}",
        ]
        if any(abs(v) > 1e-5 for v in p.rot):
            lines.append(f"rotation = {_vec3(p.rot)}")
        lines += [
            f'mesh = SubResource("mesh_{idx}")',
            "",
        ]
    return "\n".join(lines).rstrip("\n") + "\n"


# Shared Goa'uld & Tau'ri palette building blocks (all dielectric per D-015 for indoor clarity)
MAT_BASALT = MatSpec("basalt", (0.76, 0.72, 0.68), tex_prefix="basalt", uv_scale=0.38, normal_scale=0.7)
MAT_BRONZE = MatSpec("bronze", (0.76, 0.64, 0.50), tex_prefix="bronze", uv_scale=0.52, normal_scale=0.58)
MAT_BRONZE_DARK = MatSpec("bronze_dark", (0.56, 0.46, 0.36), tex_prefix="bronze", uv_scale=0.48, normal_scale=0.62)
MAT_GOLD = MatSpec("gold", (0.95, 0.82, 0.48), tex_prefix="gold", uv_scale=0.65, normal_scale=0.72, emission=(0.88, 0.62, 0.22), emission_energy=0.22)
MAT_GOLD_TRIM = MatSpec("gold_trim", (0.86, 0.72, 0.38), tex_prefix="gold", uv_scale=0.7, normal_scale=0.6)
MAT_AMBER_GLOW = MatSpec("amber_glow", (0.95, 0.62, 0.16), roughness=0.28, emission=(1.0, 0.66, 0.18), emission_energy=1.35)
MAT_CRIMSON_GLOW = MatSpec("crimson_glow", (0.88, 0.24, 0.14), roughness=0.28, emission=(0.98, 0.26, 0.14), emission_energy=1.25)
MAT_TEAL_GLOW = MatSpec("teal_glow", (0.14, 0.66, 0.62), roughness=0.26, emission=(0.18, 0.84, 0.78), emission_energy=1.40)
MAT_VELVET = MatSpec("velvet", (0.42, 0.10, 0.10), roughness=0.88)
MAT_FABRIC_SLATE = MatSpec("slate_pad", (0.20, 0.24, 0.28), roughness=0.86)
MAT_BEDROLL = MatSpec("bedroll", (0.48, 0.36, 0.24), roughness=0.88)
MAT_MED_STEEL = MatSpec("med_steel", (0.34, 0.38, 0.42), metallic=0.25, roughness=0.52)
MAT_MED_PAD = MatSpec("med_pad", (0.16, 0.30, 0.34), roughness=0.76)


def build_all() -> dict[str, str]:
    specs: list[tuple[str, tuple[float, float, float], list[MatSpec], list[PartSpec]]] = []

    # 1. GoauldSecurityConsole (1.0 x 1.0 x 0.8)
    specs.append((
        "GoauldSecurityConsole",
        (1.0, 1.0, 0.8),
        [MAT_BASALT, MAT_BRONZE, MAT_GOLD_TRIM, MAT_CRIMSON_GLOW, MAT_AMBER_GLOW],
        [
            PartSpec("Plinth", "box", "basalt", (0.0, 0.06, 0.0), size=(0.94, 0.12, 0.74)),
            PartSpec("Pedestal", "cyl", "bronze", (0.0, 0.36, 0.02), top_r=0.20, bot_r=0.28, height=0.48, segs=8),
            PartSpec("RibLeft", "box", "basalt", (-0.23, 0.36, 0.02), size=(0.08, 0.46, 0.26)),
            PartSpec("RibRight", "box", "basalt", (0.23, 0.36, 0.02), size=(0.08, 0.46, 0.26)),
            PartSpec("Cowl", "box", "basalt", (0.0, 0.70, 0.0), rot=(0.24, 0.0, 0.0), size=(0.74, 0.16, 0.50)),
            PartSpec("Bezel", "box", "gold_trim", (0.0, 0.78, -0.02), rot=(0.24, 0.0, 0.0), size=(0.66, 0.04, 0.42)),
            PartSpec("FacePlate", "box", "bronze", (0.0, 0.805, -0.025), rot=(0.24, 0.0, 0.0), size=(0.56, 0.025, 0.34)),
            PartSpec("GlyphScreen", "box", "crimson_glow", (0.0, 0.84, -0.085), rot=(0.24, 0.0, 0.0), size=(0.30, 0.024, 0.14)),
            PartSpec("CrystalKeyL", "cyl", "amber_glow", (-0.15, 0.80, 0.065), top_r=0.024, bot_r=0.028, height=0.036, segs=8),
            PartSpec("CrystalKeyC", "cyl", "amber_glow", (0.0, 0.80, 0.065), top_r=0.026, bot_r=0.030, height=0.040, segs=8),
            PartSpec("CrystalKeyR", "cyl", "amber_glow", (0.15, 0.80, 0.065), top_r=0.024, bot_r=0.028, height=0.036, segs=8),
        ],
    ))

    # 2. MothershipCargoPallet (2.0 x 2.0 x 2.0) — flanks Death Gliders in Room19GliderBay
    specs.append((
        "MothershipCargoPallet",
        (2.0, 2.0, 2.0),
        [MAT_BASALT, MAT_BRONZE, MAT_BRONZE_DARK, MAT_GOLD_TRIM, MAT_AMBER_GLOW],
        [
            PartSpec("PalletBase", "box", "basalt", (0.0, 0.08, 0.0), size=(1.92, 0.16, 1.92)),
            PartSpec("SkidRim", "box", "bronze_dark", (0.0, 0.19, 0.0), size=(1.86, 0.06, 1.86)),
            PartSpec("LowerHull", "box", "bronze", (0.0, 0.68, 0.0), size=(1.68, 0.92, 1.68)),
            PartSpec("PostNW", "box", "basalt", (-0.80, 0.68, -0.80), size=(0.18, 0.96, 0.18)),
            PartSpec("PostNE", "box", "basalt", (0.80, 0.68, -0.80), size=(0.18, 0.96, 0.18)),
            PartSpec("PostSW", "box", "basalt", (-0.80, 0.68, 0.80), size=(0.18, 0.96, 0.18)),
            PartSpec("PostSE", "box", "basalt", (0.80, 0.68, 0.80), size=(0.18, 0.96, 0.18)),
            PartSpec("MidDeck", "box", "gold_trim", (0.0, 1.18, 0.0), size=(1.74, 0.08, 1.74)),
            PartSpec("UpperPod", "box", "basalt", (0.0, 1.54, 0.0), size=(1.32, 0.64, 1.32)),
            PartSpec("UpperCap", "box", "bronze", (0.0, 1.90, 0.0), size=(1.22, 0.08, 1.22)),
            PartSpec("CanisterL", "cyl", "bronze_dark", (-0.72, 1.50, 0.0), top_r=0.14, bot_r=0.14, height=0.52, segs=10),
            PartSpec("CanisterR", "cyl", "bronze_dark", (0.72, 1.50, 0.0), top_r=0.14, bot_r=0.14, height=0.52, segs=10),
            PartSpec("AmberCellFront", "box", "amber_glow", (0.0, 0.72, 0.86), size=(0.42, 0.14, 0.04)),
            PartSpec("AmberCellBack", "box", "amber_glow", (0.0, 0.72, -0.86), size=(0.42, 0.14, 0.04)),
        ],
    ))

    # 3. GoauldBarricadeCrate (1.4 x 1.0 x 1.4) — waist cover for security_checkpoint
    specs.append((
        "GoauldBarricadeCrate",
        (1.4, 1.0, 1.4),
        [MAT_BASALT, MAT_BRONZE, MAT_GOLD_TRIM, MAT_AMBER_GLOW],
        [
            PartSpec("FootBase", "box", "basalt", (0.0, 0.06, 0.0), size=(1.36, 0.12, 1.36)),
            PartSpec("CrateHull", "box", "bronze", (0.0, 0.48, 0.0), size=(1.24, 0.72, 1.24)),
            PartSpec("RibNW", "box", "basalt", (-0.58, 0.50, -0.58), size=(0.16, 0.78, 0.16)),
            PartSpec("RibNE", "box", "basalt", (0.58, 0.50, -0.58), size=(0.16, 0.78, 0.16)),
            PartSpec("RibSW", "box", "basalt", (-0.58, 0.50, 0.58), size=(0.16, 0.78, 0.16)),
            PartSpec("RibSE", "box", "basalt", (0.58, 0.50, 0.58), size=(0.16, 0.78, 0.16)),
            PartSpec("TopCap", "box", "gold_trim", (0.0, 0.90, 0.0), size=(1.20, 0.12, 1.20)),
            PartSpec("SealFront", "box", "amber_glow", (0.0, 0.56, 0.635), size=(0.28, 0.10, 0.03)),
            PartSpec("SealBack", "box", "amber_glow", (0.0, 0.56, -0.635), size=(0.28, 0.10, 0.03)),
        ],
    ))

    # 4. GoauldThroneDais (3.0 x 0.15 x 3.0) — ceremonial dais in Room17ThroneHall
    specs.append((
        "GoauldThroneDais",
        (3.0, 0.15, 3.0),
        [MAT_BASALT, MAT_BRONZE, MAT_GOLD_TRIM],
        [
            PartSpec("LowerStep", "box", "basalt", (0.0, 0.04, 0.0), size=(2.94, 0.08, 2.94)),
            PartSpec("StepTrimN", "box", "bronze", (0.0, 0.042, -1.43), size=(2.96, 0.082, 0.10)),
            PartSpec("StepTrimS", "box", "bronze", (0.0, 0.042, 1.43), size=(2.96, 0.082, 0.10)),
            PartSpec("StepTrimW", "box", "bronze", (-1.43, 0.042, 0.0), size=(0.10, 0.082, 2.86)),
            PartSpec("StepTrimE", "box", "bronze", (1.43, 0.042, 0.0), size=(0.10, 0.082, 2.86)),
            PartSpec("UpperPlatform", "box", "basalt", (0.0, 0.115, 0.0), size=(2.36, 0.07, 2.36)),
            PartSpec("AisleInlay", "box", "gold_trim", (0.0, 0.146, -0.45), size=(0.48, 0.008, 1.42)),
            PartSpec("MedallionRing", "cyl", "gold_trim", (0.0, 0.146, 0.0), top_r=0.68, bot_r=0.72, height=0.008, segs=12),
        ],
    ))

    # 5. GoauldSystemLordThrone (1.0 x 1.8 x 1.0) — System Lord Osiris / Herak throne
    specs.append((
        "GoauldSystemLordThrone",
        (1.0, 1.8, 1.0),
        [MAT_BASALT, MAT_BRONZE, MAT_GOLD, MAT_VELVET, MAT_AMBER_GLOW],
        [
            PartSpec("BasePlinth", "box", "basalt", (0.0, 0.08, 0.0), size=(0.94, 0.16, 0.94)),
            PartSpec("SeatPedestal", "box", "bronze", (0.0, 0.34, 0.02), size=(0.68, 0.36, 0.66)),
            PartSpec("SeatCushion", "box", "velvet", (0.0, 0.56, -0.02), size=(0.54, 0.08, 0.52)),
            PartSpec("ArmPierL", "box", "basalt", (-0.36, 0.44, 0.0), size=(0.14, 0.56, 0.68)),
            PartSpec("ArmPierR", "box", "basalt", (0.36, 0.44, 0.0), size=(0.14, 0.56, 0.68)),
            PartSpec("ArmCapL", "box", "gold", (-0.36, 0.74, -0.02), size=(0.16, 0.05, 0.70)),
            PartSpec("ArmCapR", "box", "gold", (0.36, 0.74, -0.02), size=(0.16, 0.05, 0.70)),
            PartSpec("BackPanel", "box", "basalt", (0.0, 1.04, 0.24), size=(0.56, 0.96, 0.14)),
            PartSpec("BackCushion", "box", "velvet", (0.0, 0.96, 0.16), size=(0.44, 0.64, 0.05)),
            PartSpec("WingRibL", "box", "gold", (-0.30, 1.08, 0.26), rot=(0.0, 0.0, 0.14), size=(0.10, 0.92, 0.10)),
            PartSpec("WingRibR", "box", "gold", (0.30, 1.08, 0.26), rot=(0.0, 0.0, -0.14), size=(0.10, 0.92, 0.10)),
            PartSpec("SunDisc", "cyl", "gold", (0.0, 1.56, 0.24), rot=(math.pi / 2.0, 0.0, 0.0), top_r=0.21, bot_r=0.21, height=0.07, segs=16),
            PartSpec("EyeCrest", "sphere", "amber_glow", (0.0, 1.56, 0.19), radius=0.065),
        ],
    ))

    # 6. GoauldSarcophagus (1.6 x 0.9 x 2.6)
    specs.append((
        "GoauldSarcophagus",
        (1.6, 0.9, 2.6),
        [MAT_BASALT, MAT_BRONZE, MAT_GOLD, MAT_AMBER_GLOW],
        [
            PartSpec("BierStep", "box", "basalt", (0.0, 0.10, 0.0), size=(1.52, 0.20, 2.52)),
            PartSpec("ApronTrim", "box", "bronze", (0.0, 0.24, 0.0), size=(1.32, 0.10, 2.36)),
            PartSpec("CoffinTrough", "box", "bronze", (0.0, 0.48, 0.0), size=(1.04, 0.38, 2.16)),
            PartSpec("LidBase", "box", "gold", (0.0, 0.72, 0.0), size=(0.94, 0.10, 2.04)),
            PartSpec("LidRidge", "box", "gold", (0.0, 0.81, 0.04), size=(0.62, 0.09, 1.82)),
            PartSpec("CartoucheCollar", "box", "bronze", (0.0, 0.83, -0.52), size=(0.76, 0.10, 0.42)),
            PartSpec("HealStripL", "box", "amber_glow", (-0.54, 0.62, 0.0), size=(0.03, 0.05, 1.86)),
            PartSpec("HealStripR", "box", "amber_glow", (0.54, 0.62, 0.0), size=(0.03, 0.05, 1.86)),
            PartSpec("AnkhGem", "sphere", "amber_glow", (0.0, 0.85, -0.52), radius=0.045),
        ],
    ))

    # 7. EngineeringTurbineBay (2.0 x 1.5 x 3.0)
    specs.append((
        "EngineeringTurbineBay",
        (2.0, 1.5, 3.0),
        [MAT_BASALT, MAT_BRONZE, MAT_GOLD_TRIM, MAT_TEAL_GLOW],
        [
            PartSpec("SkidBase", "box", "basalt", (0.0, 0.10, 0.0), size=(1.92, 0.20, 2.92)),
            PartSpec("BedFrame", "box", "bronze", (0.0, 0.27, 0.0), size=(1.76, 0.14, 2.74)),
            PartSpec("BulkheadF", "box", "basalt", (0.0, 0.78, -1.16), size=(1.68, 0.90, 0.28)),
            PartSpec("BulkheadM", "box", "gold_trim", (0.0, 0.82, 0.0), size=(1.54, 0.98, 0.22)),
            PartSpec("BulkheadB", "box", "basalt", (0.0, 0.78, 1.16), size=(1.68, 0.90, 0.28)),
            PartSpec("TurbineCore", "cyl", "teal_glow", (0.0, 0.80, 0.0), rot=(math.pi / 2.0, 0.0, 0.0), top_r=0.34, bot_r=0.34, height=2.24, segs=16),
            PartSpec("CoilRingF", "cyl", "bronze", (0.0, 0.80, -0.58), rot=(math.pi / 2.0, 0.0, 0.0), top_r=0.42, bot_r=0.42, height=0.14, segs=14),
            PartSpec("CoilRingB", "cyl", "bronze", (0.0, 0.80, 0.58), rot=(math.pi / 2.0, 0.0, 0.0), top_r=0.42, bot_r=0.42, height=0.14, segs=14),
            PartSpec("TopBridge", "box", "bronze", (0.0, 1.32, 0.0), size=(0.92, 0.14, 2.52)),
            PartSpec("SideManifoldL", "box", "bronze", (-0.72, 0.62, 0.0), size=(0.24, 0.56, 2.12)),
            PartSpec("SideManifoldR", "box", "bronze", (0.72, 0.62, 0.0), size=(0.24, 0.56, 2.12)),
        ],
    ))

    # 8. GoauldWeaponRack (1.0 x 1.8 x 0.5)
    specs.append((
        "GoauldWeaponRack",
        (1.0, 1.8, 0.5),
        [MAT_BASALT, MAT_BRONZE, MAT_GOLD_TRIM, MAT_AMBER_GLOW],
        [
            PartSpec("RackPlinth", "box", "basalt", (0.0, 0.07, 0.0), size=(0.94, 0.14, 0.44)),
            PartSpec("BackBoard", "box", "basalt", (0.0, 0.92, 0.14), size=(0.86, 1.56, 0.08)),
            PartSpec("PostL", "box", "bronze", (-0.40, 0.94, 0.06), size=(0.08, 1.60, 0.18)),
            PartSpec("PostR", "box", "bronze", (0.40, 0.94, 0.06), size=(0.08, 1.60, 0.18)),
            PartSpec("CrownBeam", "box", "gold_trim", (0.0, 1.72, 0.06), size=(0.92, 0.10, 0.22)),
            PartSpec("CradleLower", "box", "bronze", (0.0, 0.42, -0.01), size=(0.74, 0.06, 0.12)),
            PartSpec("CradleUpper", "box", "bronze", (0.0, 1.24, -0.01), size=(0.74, 0.06, 0.12)),
            PartSpec("Staff1", "cyl", "bronze", (-0.22, 0.90, -0.04), top_r=0.025, bot_r=0.028, height=1.48, segs=8),
            PartSpec("Staff2", "cyl", "bronze", (0.0, 0.90, -0.04), top_r=0.025, bot_r=0.028, height=1.48, segs=8),
            PartSpec("Staff3", "cyl", "bronze", (0.22, 0.90, -0.04), top_r=0.025, bot_r=0.028, height=1.48, segs=8),
            PartSpec("StaffHead1", "cyl", "amber_glow", (-0.22, 1.62, -0.04), top_r=0.042, bot_r=0.028, height=0.14, segs=8),
            PartSpec("StaffHead2", "cyl", "amber_glow", (0.0, 1.62, -0.04), top_r=0.042, bot_r=0.028, height=0.14, segs=8),
            PartSpec("StaffHead3", "cyl", "amber_glow", (0.22, 1.62, -0.04), top_r=0.042, bot_r=0.028, height=0.14, segs=8),
        ],
    ))

    # 9. JaffaBarracksCot (1.3 x 0.5 x 1.8)
    specs.append((
        "JaffaBarracksCot",
        (1.3, 0.5, 1.8),
        [MAT_BASALT, MAT_BRONZE, MAT_FABRIC_SLATE, MAT_BEDROLL],
        [
            PartSpec("FootNW", "box", "bronze", (-0.54, 0.09, -0.78), size=(0.10, 0.18, 0.10)),
            PartSpec("FootNE", "box", "bronze", (0.54, 0.09, -0.78), size=(0.10, 0.18, 0.10)),
            PartSpec("FootSW", "box", "bronze", (-0.54, 0.09, 0.78), size=(0.10, 0.18, 0.10)),
            PartSpec("FootSE", "box", "bronze", (0.54, 0.09, 0.78), size=(0.10, 0.18, 0.10)),
            PartSpec("BedFrame", "box", "basalt", (0.0, 0.24, 0.0), size=(1.22, 0.12, 1.72)),
            PartSpec("Headboard", "box", "bronze", (0.0, 0.38, -0.80), size=(1.22, 0.18, 0.08)),
            PartSpec("Mattress", "box", "slate_pad", (0.0, 0.36, 0.03), size=(1.10, 0.12, 1.56)),
            PartSpec("Pillow", "box", "bedroll", (0.0, 0.45, -0.58), size=(0.86, 0.08, 0.32)),
            PartSpec("FoldedBlanket", "box", "bedroll", (0.0, 0.44, 0.46), size=(1.06, 0.06, 0.56)),
        ],
    ))

    # 10. MedicalExamTable (1.2 x 0.9 x 2.2)
    specs.append((
        "MedicalExamTable",
        (1.2, 0.9, 2.2),
        [MAT_MED_STEEL, MAT_MED_PAD, MAT_BASALT, MAT_TEAL_GLOW],
        [
            PartSpec("BasePlate", "box", "basalt", (0.0, 0.05, 0.0), size=(0.94, 0.10, 1.62)),
            PartSpec("Column", "box", "med_steel", (0.0, 0.34, 0.0), size=(0.56, 0.50, 1.12)),
            PartSpec("TableDeck", "box", "med_steel", (0.0, 0.65, 0.0), size=(1.08, 0.12, 2.06)),
            PartSpec("ExamPad", "box", "med_pad", (0.0, 0.76, 0.04), size=(0.96, 0.10, 1.88)),
            PartSpec("HeadBolster", "box", "med_pad", (0.0, 0.84, -0.72), size=(0.76, 0.07, 0.32)),
            PartSpec("VitalsRailL", "box", "teal_glow", (-0.56, 0.66, -0.35), size=(0.03, 0.05, 0.72)),
            PartSpec("VitalsRailR", "box", "teal_glow", (0.56, 0.66, -0.35), size=(0.03, 0.05, 0.72)),
        ],
    ))

    # 11. LabDiagnosticConsole (1.0 x 1.4 x 1.0)
    specs.append((
        "LabDiagnosticConsole",
        (1.0, 1.4, 1.0),
        [MAT_MED_STEEL, MAT_BASALT, MAT_BRONZE, MAT_TEAL_GLOW],
        [
            PartSpec("DeskBase", "box", "basalt", (0.0, 0.28, 0.0), size=(0.92, 0.56, 0.92)),
            PartSpec("WorkTop", "box", "med_steel", (0.0, 0.61, 0.0), size=(0.96, 0.10, 0.94)),
            PartSpec("TelemetryPad", "box", "teal_glow", (0.0, 0.68, -0.22), size=(0.54, 0.04, 0.30)),
            PartSpec("AnalyzerTower", "box", "med_steel", (0.0, 1.00, 0.26), size=(0.86, 0.68, 0.32)),
            PartSpec("VialLeft", "cyl", "teal_glow", (-0.22, 1.00, 0.04), top_r=0.09, bot_r=0.09, height=0.58, segs=12),
            PartSpec("VialRight", "cyl", "teal_glow", (0.22, 1.00, 0.04), top_r=0.09, bot_r=0.09, height=0.58, segs=12),
            PartSpec("CapBeam", "box", "bronze", (0.0, 1.34, 0.15), size=(0.88, 0.08, 0.54)),
        ],
    ))

    # 12. RingControlPedestal (0.5 x 1.0 x 0.5)
    specs.append((
        "RingControlPedestal",
        (0.5, 1.0, 0.5),
        [MAT_BASALT, MAT_BRONZE, MAT_GOLD, MAT_AMBER_GLOW],
        [
            PartSpec("BaseStep", "cyl", "bronze", (0.0, 0.06, 0.0), top_r=0.20, bot_r=0.24, height=0.12, segs=8),
            PartSpec("FlutedColumn", "cyl", "basalt", (0.0, 0.48, 0.0), top_r=0.12, bot_r=0.15, height=0.72, segs=8),
            PartSpec("ControlCollar", "cyl", "gold", (0.0, 0.87, 0.0), top_r=0.21, bot_r=0.15, height=0.08, segs=8),
            PartSpec("OrbN", "sphere", "amber_glow", (0.0, 0.93, -0.11), radius=0.032),
            PartSpec("OrbS", "sphere", "amber_glow", (0.0, 0.93, 0.11), radius=0.032),
            PartSpec("OrbW", "sphere", "amber_glow", (-0.11, 0.93, 0.0), radius=0.032),
            PartSpec("OrbE", "sphere", "amber_glow", (0.11, 0.93, 0.0), radius=0.032),
            PartSpec("OrbCenter", "sphere", "amber_glow", (0.0, 0.945, 0.0), radius=0.040),
        ],
    ))

    out: dict[str, str] = {}
    for name, sz, mats, parts in specs:
        out[name] = render_prop_scene(name, sz, mats, parts)
    return out


def main() -> int:
    PROPS_DIR.mkdir(parents=True, exist_ok=True)
    generated = build_all()
    for name, text in generated.items():
        path = PROPS_DIR / f"{name}.tscn"
        path.write_text(text)
        print(f"Wrote {path.relative_to(ROOT)}")
    print(f"Generated and bounds-verified {len(generated)} prop scenes.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
