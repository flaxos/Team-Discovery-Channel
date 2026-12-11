#!/usr/bin/env python3
"""Prepare ambientCG Carpet001 PNG maps; never execute its bundled source files."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
from PIL import Image, ImageChops, ImageOps

ROOT = Path(__file__).resolve().parents[2]

def prepare(source: Path, output: Path, asset_id: str = "Carpet001") -> dict:
    def read(suffix: str, mode: str) -> Image.Image:
        image = Image.open(source / f"{asset_id}_1K-PNG_{suffix}.png")
        if image.size != (1024, 1024):
            raise ValueError(f"Unexpected {suffix} map size: {image.size}")
        return image.convert(mode)
    output.mkdir(parents=True, exist_ok=True)
    normal = read("NormalGL", "RGB")
    directx = read("NormalDX", "RGB")
    # Prove the provider's conventions agree after 16-to-8-bit quantization.
    delta = ImageChops.difference(normal.getchannel("G"), ImageOps.invert(directx.getchannel("G")))
    if delta.getextrema()[1] > 1:
        raise ValueError("Provider GL/DX green channels do not agree")
    maps = {
        "command_carpet_albedo.png": read("Color", "RGB"),
        "command_carpet_normal.png": normal,
        "command_carpet_orm.png": Image.merge("RGB", (
            read("AmbientOcclusion", "L") if (source / f"{asset_id}_1K-PNG_AmbientOcclusion.png").exists()
            else Image.new("L", (1024, 1024), 255),
            read("Roughness", "L"), Image.new("L", (1024, 1024), 0))),
    }
    records = {}
    for filename, image in maps.items():
        path = output / filename
        image.save(path, format="PNG", optimize=True)
        records[str(path.relative_to(ROOT))] = {
            "sha256": hashlib.sha256(path.read_bytes()).hexdigest(), "bytes": path.stat().st_size,
            "size": list(image.size), "mode": image.mode, "channel_ranges": image.getextrema(),
        }
    return {"source_id": asset_id, "prepared_files": records, "normal_gl_dx_green_max_error": delta.getextrema()[1],
            "processing": "Provider 1K PNGs decoded to RGB8/L8, GL orientation retained; ORM R=constant 255 when source AO is absent, G=source roughness, B=constant zero metal. PNG lossless after any 16-to-8-bit decoder quantization. No displacement/collision or downloaded scripts used."}

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("--asset-id", choices=["Carpet001", "Carpet004"], default="Carpet001")
    parser.add_argument("--output", type=Path, default=ROOT / "client/assets/materials/sgc")
    args = parser.parse_args()
    print(json.dumps(prepare(args.source, args.output, args.asset_id), indent=2))
