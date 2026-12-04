#!/usr/bin/env python3
"""Generate deterministic seamless tileable PBR texture kits for Goa'uld and SGC surfaces."""
from __future__ import annotations

import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

REPO = Path(__file__).resolve().parents[1]
GOAULD_DIR = REPO / "client/assets/materials/goauld"
SGC_DIR = REPO / "client/assets/materials/sgc"
SPACE_DIR = REPO / "client/assets/materials/space"
VILLAGE_DIR = REPO / "client/assets/materials/village"
MAT_SPACE_DIR = REPO / "client/resources/materials/space"
MAT_VILLAGE_DIR = REPO / "client/resources/materials/village"


def periodic_fbm(size: int, seed: int, octaves: tuple[tuple[int, float], ...]) -> np.ndarray:
    """Zero-seam tileable 2D value noise via bicubic/bilinear periodic grids."""
    rng = np.random.default_rng(seed)
    acc = np.zeros((size, size), dtype=np.float32)
    weight_sum = 0.0
    for freq, amp in octaves:
        grid = rng.random((freq, freq), dtype=np.float32)
        y = np.linspace(0.0, freq, size, endpoint=False, dtype=np.float32)
        x = np.linspace(0.0, freq, size, endpoint=False, dtype=np.float32)
        yi = np.floor(y).astype(np.int32)
        xi = np.floor(x).astype(np.int32)
        yf = (y - yi)[:, None]
        xf = (x - xi)[None, :]
        # Smoothstep for C1 continuity across wraparound edges
        sy = yf * yf * (3.0 - 2.0 * yf)
        sx = xf * xf * (3.0 - 2.0 * xf)
        y0 = yi % freq
        y1 = (yi + 1) % freq
        x0 = xi % freq
        x1 = (xi + 1) % freq
        v00 = grid[np.ix_(y0, x0)]
        v01 = grid[np.ix_(y0, x1)]
        v10 = grid[np.ix_(y1, x0)]
        v11 = grid[np.ix_(y1, x1)]
        top = v00 * (1.0 - sx) + v01 * sx
        bot = v10 * (1.0 - sx) + v11 * sx
        acc += (top * (1.0 - sy) + bot * sy) * amp
        weight_sum += amp
    return np.clip(acc / max(weight_sum, 1e-6), 0.0, 1.0)


def height_to_normal(height: np.ndarray, strength: float = 3.2) -> np.ndarray:
    """Convert periodic [0,1] heightmap into OpenGL tangent-space RGB normal map."""
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5 * strength
    nx = -dx
    ny = -dy
    nz = np.ones_like(height, dtype=np.float32)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    rgb = np.stack([(nx * inv_len) * 0.5 + 0.5, (ny * inv_len) * 0.5 + 0.5, (nz * inv_len) * 0.5 + 0.5], axis=-1)
    return np.clip(rgb * 255.0 + 0.5, 0, 255).astype(np.uint8)


def save_rgb(path: Path, arr: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), mode="RGB").save(path, format="PNG")


def save_orm(path: Path, ao: np.ndarray, rough: np.ndarray, metal: np.ndarray) -> None:
    target = np.broadcast_shapes(ao.shape, rough.shape, metal.shape)
    orm = np.stack([
        np.clip(np.broadcast_to(ao, target), 0.0, 1.0),
        np.clip(np.broadcast_to(rough, target), 0.0, 1.0),
        np.clip(np.broadcast_to(metal, target), 0.0, 1.0),
    ], axis=-1)
    save_rgb(path, orm * 255.0 + 0.5)


def make_basalt(size: int = 512) -> None:
    fbm = periodic_fbm(size, 5001, ((4, 0.45), (12, 0.30), (32, 0.17), (64, 0.08)))
    speckle = periodic_fbm(size, 5009, ((48, 0.6), (128, 0.4)))
    y = np.linspace(0.0, 1.0, size, endpoint=False)[:, None]
    x = np.linspace(0.0, 1.0, size, endpoint=False)[None, :]
    row = np.floor(y * 4.0)
    ux = (x * 2.0 + (row % 2.0) * 0.5) % 1.0
    uy = (y * 4.0) % 1.0
    edge_x = np.minimum(ux, 1.0 - ux)
    edge_y = np.minimum(uy, 1.0 - uy)
    seam = np.clip(np.minimum(edge_x * 16.0, edge_y * 12.0), 0.0, 1.0)
    bevel = seam * seam * (3.0 - 2.0 * seam)
    block_var = (((row * 17.0 + np.floor(x * 2.0 + (row % 2.0) * 0.5) * 31.0) % 7.0) / 7.0) * 0.14 - 0.07

    height = np.clip(0.25 + 0.55 * bevel + 0.14 * fbm + 0.06 * speckle, 0.0, 1.0)
    tone = np.clip(0.14 + 0.08 * fbm + 0.04 * speckle + block_var + 0.06 * bevel, 0.04, 0.36)
    albedo = np.stack([tone * 1.06, tone * 0.94, tone * 0.84], axis=-1) * 255.0
    albedo *= (0.45 + 0.55 * bevel)[:, :, None]

    ao = np.clip(0.38 + 0.62 * bevel - 0.10 * (1.0 - fbm), 0.25, 1.0)
    rough = np.clip(0.80 + 0.14 * (1.0 - bevel) + 0.08 * (0.5 - fbm), 0.68, 0.96)
    metal = np.zeros_like(ao)

    save_rgb(GOAULD_DIR / "basalt_albedo.png", albedo)
    save_rgb(GOAULD_DIR / "basalt_normal.png", height_to_normal(height, 4.2))
    save_orm(GOAULD_DIR / "basalt_orm.png", ao, rough, metal)


def make_bronze(size: int = 512) -> None:
    y = np.linspace(0.0, 1.0, size, endpoint=False)[:, None]
    x = np.linspace(0.0, 1.0, size, endpoint=False)[None, :]
    grain = periodic_fbm(size, 5011, ((4, 0.5), (16, 0.35), (48, 0.15)))
    brush_h = periodic_fbm(size, 5013, ((6, 0.3), (24, 0.4), (96, 0.3)))
    brush = 0.65 * brush_h + 0.35 * np.mean(brush_h, axis=1, keepdims=True)

    # Coffered trapezoidal/stepped bronze hull panels
    ux = (x * 2.0) % 1.0
    uy = (y * 2.0) % 1.0
    dist_edge = np.minimum(np.minimum(ux, 1.0 - ux), np.minimum(uy, 1.0 - uy))
    panel = np.clip(dist_edge * 14.0, 0.0, 1.0)
    # Recessed decorative secondary step inside panel
    inner_rib = np.clip(1.0 - np.abs(dist_edge - 0.14) * 32.0, 0.0, 1.0)
    diag = np.abs((ux - 0.5) - (uy - 0.5))
    diag2 = np.abs((ux - 0.5) + (uy - 0.5))
    inlay_groove = np.clip(np.minimum(diag, diag2) * 28.0, 0.0, 1.0)

    height = np.clip(0.30 + 0.48 * panel - 0.16 * inner_rib * 0.5 + 0.12 * inlay_groove + 0.08 * brush, 0.0, 1.0)
    patina = np.clip((1.0 - panel) * 0.7 + (1.0 - inlay_groove) * 0.4 + 0.25 * (1.0 - grain), 0.0, 1.0)

    base_r = np.where(patina > 0.45, 0.42, 0.68) * (0.88 + 0.22 * brush)
    base_g = np.where(patina > 0.45, 0.30, 0.49) * (0.88 + 0.22 * brush)
    base_b = np.where(patina > 0.45, 0.18, 0.27) * (0.86 + 0.22 * brush)
    albedo = np.stack([base_r, base_g, base_b], axis=-1) * 255.0

    ao = np.clip(0.45 + 0.55 * np.minimum(panel, inlay_groove), 0.35, 1.0)
    rough = np.clip(0.26 + 0.20 * patina + 0.08 * (1.0 - brush), 0.22, 0.56)
    metal = np.clip(0.92 - 0.22 * patina, 0.62, 0.96)

    save_rgb(GOAULD_DIR / "bronze_albedo.png", albedo)
    save_rgb(GOAULD_DIR / "bronze_normal.png", height_to_normal(height, 3.6))
    save_orm(GOAULD_DIR / "bronze_orm.png", ao, rough, metal)


def make_gold_frieze(size: int = 512) -> None:
    """Embossed Goa'uld glyph & frieze relief strip with dark obsidian inlay & subtle sconce glow."""
    mask_img = Image.new("L", (size, size), 36)
    emit_img = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(mask_img)
    edraw = ImageDraw.Draw(emit_img)

    # Top and bottom gold border moldings
    draw.rectangle([0, 0, size, 42], fill=225)
    draw.rectangle([0, 48, size, 64], fill=185)
    draw.rectangle([0, size - 42, size, size], fill=225)
    draw.rectangle([0, size - 64, size, size - 48], fill=185)

    # Four tileable geometric cartouche / Ra-sun medallions across X
    step = size // 4
    cy = size // 2
    for i in range(4):
        cx = i * step + step // 2
        # Outer stepped frame
        draw.rectangle([i * step + 10, 82, (i + 1) * step - 10, size - 82], outline=210, width=8)
        # Raised sun-disc medallion
        draw.ellipse([cx - 34, cy - 34, cx + 34, cy + 34], outline=245, width=7)
        draw.ellipse([cx - 14, cy - 14, cx + 14, cy + 14], fill=250)
        # Wing / serpent chevrons flanking disc
        draw.polygon([(cx - 44, cy - 12), (cx - 12, cy - 110), (cx + 12, cy - 110), (cx + 44, cy - 12),
                      (cx + 22, cy - 12), (cx, cy - 84), (cx - 22, cy - 12)], fill=235)
        draw.polygon([(cx - 44, cy + 12), (cx - 12, cy + 110), (cx + 12, cy + 110), (cx + 44, cy + 12),
                      (cx + 22, cy + 12), (cx, cy + 84), (cx - 22, cy + 12)], fill=235)
        # Side pillar ticks
        for tick_y in range(106, size - 106, 26):
            draw.rectangle([i * step + 22, tick_y, i * step + 34, tick_y + 12], fill=200)
            draw.rectangle([(i + 1) * step - 34, tick_y, (i + 1) * step - 22, tick_y + 12], fill=200)
        # Subtle recessed amber sconce halo around inner solar ring
        edraw.ellipse([cx - 22, cy - 22, cx + 22, cy + 22], outline=190, width=4)
        edraw.rectangle([i * step + 16, 70, (i + 1) * step - 16, 74], fill=135)
        edraw.rectangle([i * step + 16, size - 74, (i + 1) * step - 16, size - 70], fill=135)

    relief = np.asarray(mask_img, dtype=np.float32) / 255.0
    emit_mask = np.asarray(emit_img, dtype=np.float32) / 255.0
    grain = periodic_fbm(size, 5021, ((16, 0.5), (64, 0.5)))

    height = np.clip(relief * 0.88 + 0.06 * grain, 0.0, 1.0)
    is_gold = np.clip((relief - 0.35) * 3.0, 0.0, 1.0)

    gold_col = np.stack([0.86 + 0.08 * grain, 0.67 + 0.06 * grain, 0.25 + 0.04 * grain], axis=-1)
    enamel_col = np.stack([0.14 + 0.04 * grain, 0.11 + 0.03 * grain, 0.09 + 0.02 * grain], axis=-1)
    albedo = (is_gold[:, :, None] * gold_col + (1.0 - is_gold[:, :, None]) * enamel_col) * 255.0

    ao = np.clip(0.35 + 0.65 * relief, 0.30, 1.0)
    rough = np.clip(0.62 - 0.40 * is_gold + 0.08 * grain, 0.18, 0.72)
    metal = np.clip(0.10 + 0.86 * is_gold, 0.08, 0.98)
    emission = np.stack([emit_mask * 1.0, emit_mask * 0.66, emit_mask * 0.20], axis=-1) * 255.0

    save_rgb(GOAULD_DIR / "gold_albedo.png", albedo)
    save_rgb(GOAULD_DIR / "gold_normal.png", height_to_normal(height, 4.5))
    save_orm(GOAULD_DIR / "gold_orm.png", ao, rough, metal)
    save_rgb(GOAULD_DIR / "gold_emission.png", emission)


def make_floor_and_ceiling(size: int = 512) -> None:
    y = np.linspace(0.0, 1.0, size, endpoint=False)[:, None]
    x = np.linspace(0.0, 1.0, size, endpoint=False)[None, :]
    noise = periodic_fbm(size, 5031, ((8, 0.45), (24, 0.35), (64, 0.20)))

    # Floor runner: dark obsidian runner with geometric diamond tile border inlay
    ux = (x * 4.0) % 1.0
    uy = (y * 4.0) % 1.0
    tile_seam = np.clip(np.minimum(np.minimum(ux, 1.0 - ux), np.minimum(uy, 1.0 - uy)) * 18.0, 0.0, 1.0)
    inlay_band = np.broadcast_to(np.clip(1.0 - np.abs(np.minimum(x, 1.0 - x) - 0.10) * 45.0, 0.0, 1.0), noise.shape)
    h_runner = np.clip(0.25 + 0.55 * tile_seam + 0.12 * noise + 0.08 * inlay_band, 0.0, 1.0)
    slate = np.stack([0.19 + 0.05 * noise, 0.16 + 0.04 * noise, 0.13 + 0.03 * noise], axis=-1)
    bronze_trim = np.stack([0.55, 0.40, 0.21], axis=-1)
    albedo_r = (slate * (1.0 - inlay_band[:, :, None]) + bronze_trim * inlay_band[:, :, None]) * 255.0
    albedo_r *= (0.55 + 0.45 * tile_seam)[:, :, None]
    save_rgb(GOAULD_DIR / "floor_runner_albedo.png", albedo_r)
    save_rgb(GOAULD_DIR / "floor_runner_normal.png", height_to_normal(h_runner, 3.0))
    save_orm(
        GOAULD_DIR / "floor_runner_orm.png",
        np.clip(0.42 + 0.58 * tile_seam, 0.35, 1.0),
        np.clip(0.62 - 0.22 * inlay_band + 0.10 * (1.0 - noise), 0.32, 0.80),
        np.clip(0.06 + 0.72 * inlay_band, 0.04, 0.82),
    )

    # Floor margin: dark honed granite block border
    gx = (x * 2.0) % 1.0
    gy = (y * 2.0) % 1.0
    m_seam = np.clip(np.minimum(np.minimum(gx, 1.0 - gx), np.minimum(gy, 1.0 - gy)) * 20.0, 0.0, 1.0)
    h_margin = np.clip(0.30 + 0.55 * m_seam + 0.15 * noise, 0.0, 1.0)
    albedo_m = np.stack([0.14 + 0.04 * noise, 0.12 + 0.035 * noise, 0.11 + 0.03 * noise], axis=-1) * 255.0
    albedo_m *= (0.52 + 0.48 * m_seam)[:, :, None]
    save_rgb(GOAULD_DIR / "floor_margin_albedo.png", albedo_m)
    save_rgb(GOAULD_DIR / "floor_margin_normal.png", height_to_normal(h_margin, 2.8))
    save_orm(
        GOAULD_DIR / "floor_margin_orm.png",
        np.clip(0.45 + 0.55 * m_seam, 0.40, 1.0),
        np.clip(0.68 + 0.14 * (1.0 - noise), 0.55, 0.88),
        np.full_like(noise, 0.05),
    )

    # Ceiling: ribbed dark Goa'uld structural iron/bronze vault coffers
    cx = (x * 3.0) % 1.0
    cy = (y * 3.0) % 1.0
    coffer = np.clip(np.minimum(np.minimum(cx, 1.0 - cx), np.minimum(cy, 1.0 - cy)) * 10.0, 0.0, 1.0)
    h_ceil = np.clip(0.75 - 0.55 * coffer + 0.08 * noise, 0.0, 1.0)
    rib_mask = 1.0 - coffer
    albedo_c = np.stack([
        0.13 + 0.15 * rib_mask + 0.04 * noise,
        0.10 + 0.11 * rib_mask + 0.03 * noise,
        0.09 + 0.06 * rib_mask + 0.02 * noise,
    ], axis=-1) * 255.0
    save_rgb(GOAULD_DIR / "ceiling_albedo.png", albedo_c)
    save_rgb(GOAULD_DIR / "ceiling_normal.png", height_to_normal(h_ceil, 3.4))
    save_orm(
        GOAULD_DIR / "ceiling_orm.png",
        np.clip(0.42 + 0.58 * rib_mask, 0.38, 1.0),
        np.clip(0.46 + 0.22 * coffer, 0.34, 0.78),
        np.clip(0.42 + 0.42 * rib_mask, 0.32, 0.88),
    )


def make_sgc_blast_door_and_console(size: int = 512) -> None:
    y = np.linspace(0.0, 1.0, size, endpoint=False)[:, None]
    x = np.linspace(0.0, 1.0, size, endpoint=False)[None, :]
    brush = periodic_fbm(size, 5051, ((8, 0.4), (32, 0.4), (96, 0.2)))

    # Vertical heavy bunker stiffener ribs + panel seam
    ux = (x * 3.0) % 1.0
    rib = np.clip(np.minimum(ux, 1.0 - ux) * 14.0, 0.0, 1.0)
    # Hazard band along lower 18% of door slab
    hazard_zone = (y >= 0.76) & (y <= 0.90)
    stripes = (((x * 10.0 + y * 10.0) % 1.0) < 0.5) & hazard_zone
    hazard_bg = hazard_zone & (~stripes)

    # Rivets along rib edges
    rivet_grid = np.zeros_like(brush)
    for ry in np.linspace(0.08, 0.92, 10):
        for rx in [0.06, 0.30, 0.38, 0.62, 0.70, 0.94]:
            dist2 = (x - rx) ** 2 + (y - ry) ** 2
            rivet_grid = np.maximum(rivet_grid, np.exp(-dist2 * 5200.0))

    height = np.clip(0.25 + 0.55 * rib + 0.22 * rivet_grid + 0.05 * brush, 0.0, 1.0)
    r = np.where(stripes, 0.84, np.where(hazard_bg, 0.13, 0.36 + 0.08 * brush + 0.06 * rib))
    g = np.where(stripes, 0.66, np.where(hazard_bg, 0.14, 0.40 + 0.08 * brush + 0.07 * rib))
    b = np.where(stripes, 0.14, np.where(hazard_bg, 0.15, 0.44 + 0.08 * brush + 0.08 * rib))
    albedo = np.stack([r, g, b], axis=-1) * 255.0

    ao = np.clip(0.45 + 0.55 * rib, 0.40, 1.0)
    rough = np.where(hazard_zone, 0.56, np.clip(0.32 + 0.18 * (1.0 - rib) + 0.10 * brush, 0.26, 0.60))
    metal = np.where(hazard_zone, 0.08, np.clip(0.84 - 0.15 * (1.0 - rib), 0.62, 0.90))

    save_rgb(SGC_DIR / "blast_door_albedo.png", albedo)
    save_rgb(SGC_DIR / "blast_door_normal.png", height_to_normal(height, 3.6))
    save_orm(SGC_DIR / "blast_door_orm.png", ao, rough, metal)

    # Console steel housing
    cx = (x * 4.0) % 1.0
    cy = (y * 4.0) % 1.0
    bevel_c = np.clip(np.minimum(np.minimum(cx, 1.0 - cx), np.minimum(cy, 1.0 - cy)) * 16.0, 0.0, 1.0)
    vent = ((y > 0.20) & (y < 0.42) & (x > 0.18) & (x < 0.82) & (((y * 42.0) % 1.0) < 0.45)).astype(np.float32)
    h_con = np.clip(0.35 + 0.50 * bevel_c - 0.35 * vent + 0.05 * brush, 0.0, 1.0)
    albedo_c = np.stack([
        (0.18 + 0.05 * brush) * (1.0 - 0.55 * vent),
        (0.21 + 0.05 * brush) * (1.0 - 0.55 * vent),
        (0.24 + 0.05 * brush) * (1.0 - 0.55 * vent),
    ], axis=-1) * 255.0
    save_rgb(SGC_DIR / "console_housing_albedo.png", albedo_c)
    save_rgb(SGC_DIR / "console_housing_normal.png", height_to_normal(h_con, 3.0))
    save_orm(
        SGC_DIR / "console_housing_orm.png",
        np.clip(0.45 + 0.55 * bevel_c - 0.35 * vent, 0.25, 1.0),
        np.clip(0.42 + 0.18 * (1.0 - brush), 0.32, 0.68),
        np.clip(0.68 - 0.25 * vent, 0.35, 0.78),
    )

    # CRT telemetry phosphor display (Stargate glyph ring + iris telemetry bars)
    crt = Image.new("RGB", (size, size), (8, 22, 16))
    cd = ImageDraw.Draw(crt)
    for gx in range(32, size, 32):
        cd.line([(gx, 0), (gx, size)], fill=(12, 36, 26), width=1)
        cd.line([(0, gx), (size, gx)], fill=(12, 36, 26), width=1)
    # Gate diagnostic circle
    cx_p, cy_p = 175, 256
    cd.ellipse([cx_p - 122, cy_p - 122, cx_p + 122, cy_p + 122], outline=(62, 230, 138), width=4)
    cd.ellipse([cx_p - 96, cy_p - 96, cx_p + 96, cy_p + 96], outline=(38, 165, 102), width=2)
    cd.ellipse([cx_p - 54, cy_p - 54, cx_p + 54, cy_p + 54], outline=(240, 175, 58), width=3)
    for k in range(9):
        ang = -np.pi * 0.5 + k * (2.0 * np.pi / 9.0)
        px = int(cx_p + np.cos(ang) * 116)
        py = int(cy_p + np.sin(ang) * 116)
        col = (255, 178, 56) if k < 7 else (72, 235, 148)
        cd.rectangle([px - 8, py - 8, px + 8, py + 8], fill=col)
    # Right side signal bars + sine trace
    cd.rectangle([332, 82, 476, 114], fill=(42, 190, 110))
    for b_idx, frac in enumerate([0.82, 0.64, 0.91, 0.48, 0.73, 0.88]):
        by = 148 + b_idx * 34
        cd.rectangle([332, by, 476, by + 18], outline=(38, 128, 86), width=2)
        cd.rectangle([336, by + 3, 336 + int(136 * frac), by + 15], fill=(74, 245, 150))
    pts = [(332 + t * 2, int(398 + np.sin(t * 0.25) * 24 + np.cos(t * 0.65) * 10)) for t in range(72)]
    cd.line(pts, fill=(95, 255, 170), width=3)
    cd.rectangle([10, 10, size - 10, size - 10], outline=(50, 170, 108), width=4)
    crt.save(SGC_DIR / "console_crt_albedo.png", format="PNG")
    crt.save(SGC_DIR / "console_crt_emission.png", format="PNG")


def write_pbr_tres(
    tres_path: Path,
    res_name: str,
    tex_folder: str,
    prefix: str,
    scale: float,
    metallic: bool = False,
    normal_scale: float = 0.65,
    albedo_tint: str = "Color(1, 1, 1, 1)",
    triplanar: bool = True,
) -> None:
    tres_path.parent.mkdir(parents=True, exist_ok=True)
    lines = [
        '[gd_resource type="StandardMaterial3D" load_steps=4 format=3]',
        "",
        f'[ext_resource type="Texture2D" path="res://assets/materials/{tex_folder}/{prefix}_albedo.png" id="albedo"]',
        f'[ext_resource type="Texture2D" path="res://assets/materials/{tex_folder}/{prefix}_normal.png" id="normal"]',
        f'[ext_resource type="Texture2D" path="res://assets/materials/{tex_folder}/{prefix}_orm.png" id="orm"]',
        "",
        "[resource]",
        f'resource_name = "{res_name}"',
        f"albedo_color = {albedo_tint}",
        'albedo_texture = ExtResource("albedo")',
    ]
    if metallic:
        lines += [
            "metallic = 1.0",
            'metallic_texture = ExtResource("orm")',
            "metallic_texture_channel = 2",
        ]
    else:
        lines.append("metallic = 0.0")
    lines += [
        "roughness = 1.0",
        'roughness_texture = ExtResource("orm")',
        "roughness_texture_channel = 1",
        "normal_enabled = true",
        f"normal_scale = {normal_scale:.2f}",
        'normal_texture = ExtResource("normal")',
        "ao_enabled = true",
        'ao_texture = ExtResource("orm")',
        "ao_texture_channel = 0",
        f"uv1_scale = Vector3({scale:.2f}, {scale:.2f}, {scale:.2f})",
    ]
    if triplanar:
        lines += ["uv1_triplanar = true", "uv1_world_triplanar = true"]
    lines.append("texture_filter = 5")
    tres_path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def make_space_hatak_and_starfield(size: int = 512) -> None:
    # 1. Deep-space cosmic starfield + purple/amber nebula vista texture (unlit + emission)
    neb_lo = periodic_fbm(size, 6101, ((2, 0.55), (4, 0.30), (12, 0.15)))
    neb_hi = periodic_fbm(size, 6109, ((6, 0.50), (18, 0.35), (48, 0.15)))
    y = np.linspace(0.0, 1.0, size, endpoint=False)[:, None]
    x = np.linspace(0.0, 1.0, size, endpoint=False)[None, :]
    dust_band = np.exp(-((y - 0.50 + 0.18 * (neb_lo - 0.5)) ** 2) * 18.0)
    wisps = np.clip((neb_hi - 0.36) * 2.2, 0.0, 1.0) * dust_band
    core_glow = np.exp(-((x - 0.62) ** 2 + (y - 0.42) ** 2) * 16.0) * (0.55 + 0.45 * neb_hi)

    r = 0.02 + 0.34 * wisps + 0.30 * core_glow
    g = 0.025 + 0.12 * wisps + 0.16 * core_glow
    b = 0.06 + 0.52 * wisps + 0.24 * core_glow

    rng = np.random.default_rng(6117)
    star_albedo = np.stack([r, g, b], axis=-1)
    star_emit = np.stack([0.22 * wisps + 0.28 * core_glow, 0.08 * wisps + 0.14 * core_glow, 0.36 * wisps + 0.20 * core_glow], axis=-1)
    for _ in range(380):
        sx = int(rng.integers(2, size - 2))
        sy = int(rng.integers(2, size - 2))
        rad = 2 if rng.random() < 0.12 else 1
        col = np.array([1.0, 0.96, 0.88]) if rng.random() < 0.5 else np.array([0.82, 0.92, 1.0])
        bright = float(rng.uniform(0.55, 1.0))
        for dy in range(-rad, rad + 1):
            for dx in range(-rad, rad + 1):
                falloff = max(0.0, 1.0 - np.hypot(dx, dy) / (rad + 0.5))
                star_albedo[sy + dy, sx + dx] = np.clip(star_albedo[sy + dy, sx + dx] + col * bright * falloff, 0.0, 1.0)
                star_emit[sy + dy, sx + dx] = np.clip(star_emit[sy + dy, sx + dx] + col * bright * falloff, 0.0, 1.0)

    save_rgb(SPACE_DIR / "starfield_nebula_albedo.png", star_albedo * 255.0)
    save_rgb(SPACE_DIR / "starfield_nebula_emission.png", star_emit * 255.0)
    MAT_SPACE_DIR.mkdir(parents=True, exist_ok=True)
    star_tres = "\n".join([
        '[gd_resource type="StandardMaterial3D" load_steps=3 format=3]',
        "",
        '[ext_resource type="Texture2D" path="res://assets/materials/space/starfield_nebula_albedo.png" id="albedo"]',
        '[ext_resource type="Texture2D" path="res://assets/materials/space/starfield_nebula_emission.png" id="emission"]',
        "",
        "[resource]",
        'resource_name = "Ha\'tak Deep Space Starfield & Nebula"',
        "shading_mode = 0",
        "albedo_color = Color(1, 1, 1, 1)",
        'albedo_texture = ExtResource("albedo")',
        "emission_enabled = true",
        "emission = Color(1, 1, 1, 1)",
        "emission_energy_multiplier = 1.15",
        'emission_texture = ExtResource("emission")',
        "texture_filter = 5",
    ]) + "\n"
    (MAT_SPACE_DIR / "starfield_nebula.tres").write_text(star_tres, encoding="utf-8")

    # 2. Ha'tak exterior hull plating (interlocking dark bronze-slate + gold hull channels)
    fbm = periodic_fbm(size, 6203, ((6, 0.45), (18, 0.35), (48, 0.20)))
    ux = (x * 6.0) % 1.0
    uy = (y * 6.0) % 1.0
    diag = ((x * 3.0 + y * 3.0) % 1.0)
    plate_seam = np.clip(np.minimum(np.minimum(ux, 1.0 - ux), np.minimum(uy, 1.0 - uy)) * 18.0, 0.0, 1.0)
    gold_inlay = ((np.abs(ux - 0.5) < 0.03) & (uy > 0.15) & (uy < 0.85)) | (np.abs(diag - 0.5) < 0.015)
    hull_h = np.clip(0.28 + 0.55 * plate_seam + 0.12 * fbm + np.where(gold_inlay, 0.10, 0.0), 0.0, 1.0)

    r_h = np.where(gold_inlay, 0.72, 0.22 + 0.09 * fbm + 0.05 * plate_seam)
    g_h = np.where(gold_inlay, 0.54, 0.18 + 0.07 * fbm + 0.04 * plate_seam)
    b_h = np.where(gold_inlay, 0.20, 0.14 + 0.06 * fbm + 0.03 * plate_seam)
    save_rgb(SPACE_DIR / "hatak_hull_albedo.png", np.stack([r_h, g_h, b_h], axis=-1) * 255.0)
    save_rgb(SPACE_DIR / "hatak_hull_normal.png", height_to_normal(hull_h, 4.0))
    save_orm(
        SPACE_DIR / "hatak_hull_orm.png",
        np.clip(0.40 + 0.60 * plate_seam, 0.30, 1.0),
        np.where(gold_inlay, 0.32, np.clip(0.50 + 0.20 * (1.0 - plate_seam) + 0.10 * fbm, 0.38, 0.78)),
        np.where(gold_inlay, 0.88, 0.62),
    )
    write_pbr_tres(MAT_SPACE_DIR / "hatak_hull.tres", "Ha'tak Hull Armor Plating", "space", "hatak_hull", 0.18, metallic=True, normal_scale=0.72)


def make_village_pbr(size: int = 512) -> None:
    y = np.linspace(0.0, 1.0, size, endpoint=False)[:, None]
    x = np.linspace(0.0, 1.0, size, endpoint=False)[None, :]

    # Alpine Meadow Turf
    f_m = periodic_fbm(size, 7001, ((6, 0.40), (16, 0.30), (48, 0.20), (128, 0.10)))
    blade = periodic_fbm(size, 7009, ((64, 0.6), (128, 0.4)))
    h_m = np.clip(0.35 + 0.40 * f_m + 0.25 * blade, 0.0, 1.0)
    albedo_m = np.stack([0.16 + 0.11 * f_m + 0.05 * blade, 0.23 + 0.14 * f_m + 0.07 * blade, 0.12 + 0.07 * f_m], axis=-1) * 255.0
    save_rgb(VILLAGE_DIR / "meadow_albedo.png", albedo_m)
    save_rgb(VILLAGE_DIR / "meadow_normal.png", height_to_normal(h_m, 3.0))
    save_orm(VILLAGE_DIR / "meadow_orm.png", np.clip(0.55 + 0.45 * h_m, 0.40, 1.0), np.clip(0.84 + 0.12 * (1.0 - f_m), 0.72, 0.96), np.zeros_like(h_m))
    write_pbr_tres(MAT_VILLAGE_DIR / "meadow.tres", "Offworld Alpine Meadow", "village", "meadow", 0.30, metallic=False, normal_scale=0.58)

    # Packed Dirt Path
    f_d = periodic_fbm(size, 7013, ((6, 0.45), (20, 0.32), (64, 0.23)))
    pebble = periodic_fbm(size, 7019, ((40, 0.55), (96, 0.45)))
    h_d = np.clip(0.30 + 0.45 * f_d + 0.25 * np.clip((pebble - 0.55) * 3.0, 0.0, 1.0), 0.0, 1.0)
    albedo_d = np.stack([0.27 + 0.12 * f_d + 0.06 * pebble, 0.22 + 0.10 * f_d + 0.05 * pebble, 0.17 + 0.08 * f_d + 0.04 * pebble], axis=-1) * 255.0
    save_rgb(VILLAGE_DIR / "packed_dirt_albedo.png", albedo_d)
    save_rgb(VILLAGE_DIR / "packed_dirt_normal.png", height_to_normal(h_d, 3.4))
    save_orm(VILLAGE_DIR / "packed_dirt_orm.png", np.clip(0.50 + 0.50 * f_d, 0.38, 1.0), np.clip(0.86 + 0.10 * (1.0 - pebble), 0.76, 0.96), np.zeros_like(h_d))
    write_pbr_tres(MAT_VILLAGE_DIR / "packed_dirt.tres", "Offworld Packed Dirt", "village", "packed_dirt", 0.36, metallic=False, normal_scale=0.65)

    # Cobble Path (staggered dressed stone pavers with natural chiseled joints)
    edge_x = periodic_fbm(size, 7031, ((12, 0.70), (32, 0.30))) - 0.5
    edge_y = periodic_fbm(size, 7033, ((12, 0.70), (32, 0.30))) - 0.5
    row_f = y * 5.0 + 0.04 * edge_y
    row_c = np.floor(row_f)
    col_f = x * 4.0 + (row_c % 2.0) * 0.48 + 0.04 * edge_x
    col_c = np.floor(col_f)
    ux_c = col_f % 1.0
    uy_c = row_f % 1.0
    f_c = periodic_fbm(size, 7027, ((8, 0.48), (24, 0.32), (64, 0.20)))
    dx_c = np.minimum(ux_c, 1.0 - ux_c) * 1.25
    dy_c = np.minimum(uy_c, 1.0 - uy_c) * 1.0
    bevel = np.clip(np.minimum(dx_c, dy_c) * 10.5, 0.0, 1.0)
    cobble_smooth = bevel * bevel * (3.0 - 2.0 * bevel)
    tile_hash = (np.mod(row_c, 5.0) * 13.0 + np.mod(col_c, 4.0) * 29.0) % 11.0
    tone_v = (tile_hash / 11.0) * 0.10 - 0.05
    h_c = np.clip(0.14 + 0.68 * cobble_smooth + 0.18 * f_c, 0.0, 1.0)
    base_c = np.clip(0.24 + 0.15 * cobble_smooth + 0.09 * f_c + tone_v, 0.09, 0.48)
    warmth = ((tile_hash % 3.0) - 1.0) * 0.025
    albedo_c = np.stack([base_c * (1.03 + warmth), base_c * 0.99, base_c * (0.93 - warmth)], axis=-1) * 255.0
    save_rgb(VILLAGE_DIR / "cobble_path_albedo.png", albedo_c)
    save_rgb(VILLAGE_DIR / "cobble_path_normal.png", height_to_normal(h_c, 4.4))
    save_orm(VILLAGE_DIR / "cobble_path_orm.png", np.clip(0.36 + 0.64 * cobble_smooth, 0.26, 1.0), np.clip(0.76 + 0.18 * (1.0 - cobble_smooth), 0.64, 0.94), np.zeros_like(h_c))
    write_pbr_tres(MAT_VILLAGE_DIR / "cobble_path.tres", "Offworld Village Cobblestone", "village", "cobble_path", 0.52, metallic=False, normal_scale=0.72)

    # Slate Shingle Roof
    row_s = np.floor(y * 8.0)
    ux_s = (x * 6.0 + (row_s % 2.0) * 0.5) % 1.0
    uy_s = (y * 8.0) % 1.0
    f_s = periodic_fbm(size, 7039, ((10, 0.45), (36, 0.35), (80, 0.20)))
    gap_x = np.clip(np.minimum(ux_s, 1.0 - ux_s) * 20.0, 0.0, 1.0)
    overlap_y = np.clip(uy_s * 1.15, 0.0, 1.0)
    h_s = np.clip(0.20 + 0.58 * overlap_y * gap_x + 0.14 * f_s, 0.0, 1.0)
    sh_v = (((row_s * 19.0 + np.floor(x * 6.0) * 23.0) % 7.0) / 7.0) * 0.08 - 0.04
    base_s = np.clip(0.18 + 0.10 * overlap_y + 0.06 * f_s + sh_v, 0.08, 0.34)
    save_rgb(VILLAGE_DIR / "slate_roof_albedo.png", np.stack([base_s * 0.96, base_s * 0.98, base_s * 1.06], axis=-1) * 255.0)
    save_rgb(VILLAGE_DIR / "slate_roof_normal.png", height_to_normal(h_s, 3.8))
    save_orm(VILLAGE_DIR / "slate_roof_orm.png", np.clip(0.40 + 0.60 * overlap_y * gap_x, 0.28, 1.0), np.clip(0.72 + 0.18 * (1.0 - f_s), 0.60, 0.92), np.zeros_like(h_s))
    write_pbr_tres(MAT_VILLAGE_DIR / "slate_roof.tres", "Offworld Slate Shingle Roof", "village", "slate_roof", 0.48, metallic=False, normal_scale=0.68)

    # Granite Cliff & Boulder Rock
    f_r = periodic_fbm(size, 7043, ((4, 0.45), (12, 0.30), (32, 0.17), (96, 0.08)))
    strata = np.sin((y * 6.0 + f_r * 1.8) * 2.0 * np.pi) * 0.5 + 0.5
    h_r = np.clip(0.25 + 0.45 * f_r + 0.30 * strata, 0.0, 1.0)
    base_r = np.clip(0.24 + 0.14 * f_r + 0.08 * strata, 0.12, 0.46)
    save_rgb(VILLAGE_DIR / "cliff_rock_albedo.png", np.stack([base_r * 1.03, base_r * 0.99, base_r * 0.93], axis=-1) * 255.0)
    save_rgb(VILLAGE_DIR / "cliff_rock_normal.png", height_to_normal(h_r, 4.4))
    save_orm(VILLAGE_DIR / "cliff_rock_orm.png", np.clip(0.42 + 0.58 * h_r, 0.30, 1.0), np.clip(0.84 + 0.12 * (1.0 - f_r), 0.72, 0.96), np.zeros_like(h_r))
    write_pbr_tres(MAT_VILLAGE_DIR / "cliff_rock.tres", "Offworld Granite Cliff", "village", "cliff_rock", 0.28, metallic=False, normal_scale=0.75)

    # Timber Planks
    plank = (y * 6.0) % 1.0
    plank_seam = np.clip(np.minimum(plank, 1.0 - plank) * 22.0, 0.0, 1.0)
    grain = periodic_fbm(size, 7057, ((4, 0.35), (32, 0.40), (96, 0.25)))
    grain_x = np.sin((y * 24.0 + grain * 4.5) * np.pi) * 0.5 + 0.5
    h_t = np.clip(0.20 + 0.55 * plank_seam + 0.25 * grain_x, 0.0, 1.0)
    rt = 0.24 + 0.10 * grain_x + 0.06 * grain
    gt = 0.16 + 0.07 * grain_x + 0.04 * grain
    bt = 0.10 + 0.05 * grain_x + 0.03 * grain
    save_rgb(VILLAGE_DIR / "timber_planks_albedo.png", (np.stack([rt, gt, bt], axis=-1) * (0.45 + 0.55 * plank_seam)[:, :, None]) * 255.0)
    save_rgb(VILLAGE_DIR / "timber_planks_normal.png", height_to_normal(h_t, 3.6))
    save_orm(VILLAGE_DIR / "timber_planks_orm.png", np.clip(0.42 + 0.58 * plank_seam, 0.30, 1.0), np.clip(0.82 + 0.12 * (1.0 - grain_x), 0.70, 0.95), np.zeros_like(h_t))
    write_pbr_tres(MAT_VILLAGE_DIR / "timber_planks.tres", "Offworld Weathered Timber", "village", "timber_planks", 0.55, metallic=False, normal_scale=0.65)

    # Terracotta Market Awning Cloth
    weave = (np.sin(x * 160.0 * np.pi) * np.sin(y * 160.0 * np.pi)) * 0.5 + 0.5
    stripe = (((x * 4.0) % 1.0) < 0.24).astype(np.float32)
    f_w = periodic_fbm(size, 7069, ((8, 0.5), (24, 0.5)))
    h_w = np.clip(0.40 + 0.35 * weave + 0.25 * f_w, 0.0, 1.0)
    rw = np.where(stripe > 0.5, 0.64, 0.46) + 0.07 * (f_w - 0.5)
    gw = np.where(stripe > 0.5, 0.48, 0.22) + 0.05 * (f_w - 0.5)
    bw = np.where(stripe > 0.5, 0.36, 0.15) + 0.04 * (f_w - 0.5)
    save_rgb(VILLAGE_DIR / "terracotta_cloth_albedo.png", np.stack([rw, gw, bw], axis=-1) * 255.0)
    save_rgb(VILLAGE_DIR / "terracotta_cloth_normal.png", height_to_normal(h_w, 2.6))
    save_orm(VILLAGE_DIR / "terracotta_cloth_orm.png", np.clip(0.65 + 0.35 * weave, 0.50, 1.0), np.clip(0.88 + 0.08 * (1.0 - f_w), 0.78, 0.96), np.zeros_like(h_w))
    write_pbr_tres(MAT_VILLAGE_DIR / "terracotta_cloth.tres", "Offworld Market Canvas", "village", "terracotta_cloth", 0.70, metallic=False, normal_scale=0.52)

    # Conifer Bark & Pine Needles (for outdoor perimeter trees in OffworldVillageMission)
    bark_f = periodic_fbm(size, 7079, ((6, 0.40), (24, 0.35), (64, 0.25)))
    furrow = np.sin((x * 10.0 + bark_f * 2.2) * 2.0 * np.pi) * 0.5 + 0.5
    h_bk = np.clip(0.25 + 0.45 * furrow + 0.30 * bark_f, 0.0, 1.0)
    save_rgb(VILLAGE_DIR / "conifer_bark_albedo.png", np.stack([0.21 + 0.10 * h_bk, 0.15 + 0.07 * h_bk, 0.10 + 0.05 * h_bk], axis=-1) * 255.0)
    save_rgb(VILLAGE_DIR / "conifer_bark_normal.png", height_to_normal(h_bk, 4.0))
    save_orm(VILLAGE_DIR / "conifer_bark_orm.png", np.clip(0.40 + 0.60 * furrow, 0.28, 1.0), np.clip(0.90 + 0.06 * (1.0 - bark_f), 0.80, 0.96), np.zeros_like(h_bk))
    write_pbr_tres(MAT_VILLAGE_DIR / "conifer_bark.tres", "Offworld Conifer Bark", "village", "conifer_bark", 0.65, metallic=False, normal_scale=0.72)

    nd_f = periodic_fbm(size, 7083, ((12, 0.40), (40, 0.35), (96, 0.25)))
    nd_s = periodic_fbm(size, 7087, ((72, 0.60), (144, 0.40)))
    h_nd = np.clip(0.25 + 0.45 * nd_f + 0.30 * nd_s, 0.0, 1.0)
    save_rgb(VILLAGE_DIR / "conifer_needles_albedo.png", np.stack([0.09 + 0.07 * h_nd, 0.20 + 0.12 * h_nd, 0.10 + 0.06 * h_nd], axis=-1) * 255.0)
    save_rgb(VILLAGE_DIR / "conifer_needles_normal.png", height_to_normal(h_nd, 3.4))
    save_orm(VILLAGE_DIR / "conifer_needles_orm.png", np.clip(0.45 + 0.55 * nd_f, 0.30, 1.0), np.clip(0.84 + 0.10 * (1.0 - nd_s), 0.72, 0.95), np.zeros_like(h_nd))
    write_pbr_tres(MAT_VILLAGE_DIR / "conifer_needles.tres", "Offworld Conifer Needles", "village", "conifer_needles", 0.55, metallic=False, normal_scale=0.65)


def main() -> None:
    make_basalt()
    make_bronze()
    make_gold_frieze()
    make_floor_and_ceiling()
    make_sgc_blast_door_and_console()
    make_space_hatak_and_starfield()
    make_village_pbr()
    summary = {}
    for directory in (GOAULD_DIR, SGC_DIR, SPACE_DIR, VILLAGE_DIR):
        for file in sorted(directory.glob("*.png")):
            rel = str(file.relative_to(REPO))
            summary[rel] = hashlib.sha256(file.read_bytes()).hexdigest()[:16]
    print(json.dumps({"generated_pbr_maps": len(summary), "files": summary}, indent=2))


if __name__ == "__main__":
    main()
