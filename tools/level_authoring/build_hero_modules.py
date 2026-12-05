#!/usr/bin/env python3
"""Generate Sprint 61 at-scale hero structural modules (Room17-Room20)."""

import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_catalogue import ROOT, bake, vec


def _append_box(
    *,
    name: str,
    center: tuple[float, float, float],
    size: tuple[float, float, float],
    slot_id: str,
    parent_collision: str | None,
    group_cover: bool = False,
    sub_defs: list[str],
    nodes: list[str],
) -> None:
    """Append a shared visual (+ optional StaticBody3D collider) box entry."""
    mesh_id = f"hero_mesh_{name}"
    sub_defs.extend([f'[sub_resource type="BoxMesh" id="{mesh_id}"]', f"size = {vec(size)}"])
    nodes.extend(
        [
            f'[node name="{name}" type="MeshInstance3D" parent="Visuals"]',
            f"position = {vec(center)}",
            f'mesh = SubResource("{mesh_id}")',
            'material_override = SubResource("mat")',
            f'metadata/visual_slot = "{slot_id}"',
            f"metadata/dimensions = {vec(size)}",
        ]
    )
    if parent_collision:
        shape_id = f"hero_shape_{name}"
        sub_defs.extend([f'[sub_resource type="BoxShape3D" id="{shape_id}"]', f"size = {vec(size)}"])
        nodes.append(f'[node name="{name}" type="StaticBody3D" parent="{parent_collision}"]')
        if group_cover:
            nodes[-1] = f'[node name="{name}" type="StaticBody3D" parent="{parent_collision}" groups=["cover"]]'
        nodes.extend(
            [
                f"position = {vec(center)}",
                "collision_layer = 1",
                f'[node name="Shape" type="CollisionShape3D" parent="{parent_collision}/{name}"]',
                f'shape = SubResource("{shape_id}")',
            ]
        )


def _augment_module(
    scene_name: str,
    *,
    boxes: list[dict],
    anchors: list[tuple[str, tuple[float, float, float], tuple[float, float, float, float, float, float]]] = (),
    marker_overrides: dict[str, tuple[float, float, float]] | None = None,
    connection_default: str | None = None,
) -> None:
    """Inject architectural hero geometry, equipment anchors, and marker poses cleanly."""
    scene_path = ROOT / "scenes/level/modules" / f"{scene_name}.tscn"
    def_path = ROOT / "resources/level_modules" / f"{scene_name}.tres"

    scene_text = scene_path.read_text(encoding="utf-8")
    def_text = def_path.read_text(encoding="utf-8")

    sub_defs: list[str] = []
    extra_nodes: list[str] = []

    for box in boxes:
        _append_box(
            name=box["name"],
            center=box["center"],
            size=box["size"],
            slot_id=box.get("slot_id", box["name"]),
            parent_collision=box.get("collision"),
            group_cover=bool(box.get("cover", False)),
            sub_defs=sub_defs,
            nodes=extra_nodes,
        )

    anchor_entries: list[str] = []
    clearance_entries: list[str] = []
    for anchor_id, pos, bounds in anchors:
        xform = "Transform3D(1,0,0,0,1,0,0,0,1," + ",".join(map(str, pos)) + ")"
        extra_nodes.extend(
            [
                f'[node name="{anchor_id}" type="Marker3D" parent="Attachments/Interactions"]',
                f"transform = {xform}",
            ]
        )
        anchor_entries.append(f'"{anchor_id}": {xform}')
        clearance_entries.append(f'"{anchor_id}": AABB(' + ",".join(map(str, bounds)) + ")")

    if sub_defs:
        root_tag = f'[node name="{scene_name}" type="Node3D"]'
        scene_text = scene_text.replace(root_tag, "\n".join(sub_defs) + "\n" + root_tag, 1)

    if marker_overrides:
        for marker_id, pos in marker_overrides.items():
            pattern = rf'(\[node name="{re.escape(marker_id)}" type="Marker3D" parent="Markers"\])'
            replacement = rf'\1\nposition = {vec(pos)}'
            scene_text = re.sub(pattern, replacement, scene_text, count=1)

    if extra_nodes:
        scene_text = scene_text.rstrip() + "\n" + "\n".join(extra_nodes) + "\n"
    scene_path.write_text(scene_text, encoding="utf-8")

    if anchor_entries:
        def_text = def_text.rstrip() + "\nequipment_anchors = {" + ",".join(anchor_entries) + "}\n"
        def_text += "equipment_clearances = {" + ",".join(clearance_entries) + "}\n"
    if connection_default:
        def_text = def_text.rstrip() + f'\nconnection_default = "{connection_default}"\n'
    def_path.write_text(def_text, encoding="utf-8")


def _pillar(name: str, x: float, z: float, height: float, width: float = 1.2) -> list[dict]:
    """Full-height colonnade pillar shaft plus stepped detail collar rings."""
    return [
        {
            "name": f"Wall{name}",
            "center": (x, height / 2.0, z),
            "size": (width, height, width),
            "collision": "Structure/Collision",
        },
        {
            "name": f"Detail{name}Base",
            "center": (x, 0.25, z),
            "size": (width + 0.3, 0.5, width + 0.3),
        },
        {
            "name": f"Detail{name}Crown",
            "center": (x, height - 0.6, z),
            "size": (width + 0.35, 1.2, width + 0.35),
        },
    ]


def _cover_plinth(name: str, x: float, z: float, sx: float, sy: float, sz: float) -> dict:
    return {
        "name": f"DetailCover{name}",
        "center": (x, sy / 2.0, z),
        "size": (sx, sy, sz),
        "collision": "Attachments/Cover",
        "cover": True,
    }


def build_room17() -> None:
    sockets = [
        (0, -4, "north_00"),
        (8, -4, "north_01"),
        (16, -4, "north_02"),
        (0, 28, "south_00"),
        (8, 28, "south_01"),
        (16, 28, "south_02"),
        (-4, 0, "west_00"),
        (-4, 8, "west_01"),
        (-4, 16, "west_02"),
        (-4, 24, "west_03"),
        (20, 0, "east_00"),
        (20, 8, "east_01"),
        (20, 16, "east_02"),
        (20, 24, "east_03"),
    ]
    bake(
        ("Room17ThroneHall", 24, 32, 3, sockets, "chamber"),
        height=14.0,
        socket_sizes={"north_01": (6, 2.8), "south_01": (6, 2.8)},
    )
    boxes: list[dict] = []
    for idx, (px, pz) in enumerate(
        [(13.5, 4.0), (13.5, 12.0), (13.5, 20.0), (-1.5, 20.0), (4.0, 22.0), (10.0, 22.0)]
    ):
        boxes.extend(_pillar(f"Pillar{idx}", px, pz, height=14.0, width=1.2))
    boxes.append(_cover_plinth("PlinthEastN", 13.5, 8.0, 1.2, 1.1, 2.4))
    boxes.append(_cover_plinth("PlinthEastS", 13.5, 16.0, 1.2, 1.1, 2.4))
    boxes.extend(
        [
            {"name": "DetailMezzanineW", "center": (-2.6, 6.5, 12.0), "size": (2.2, 0.4, 28.0)},
            {"name": "DetailMezzanineE", "center": (18.6, 6.5, 12.0), "size": (2.2, 0.4, 28.0)},
        ]
    )
    _augment_module("Room17ThroneHall", boxes=boxes)


def build_room18() -> None:
    sockets = [
        (0, -4, "north_00"),
        (8, -4, "north_01"),
        (16, -4, "north_02"),
        (0, 20, "south_00"),
        (8, 20, "south_01"),
        (16, 20, "south_02"),
        (-4, 0, "west_00"),
        (-4, 8, "west_01"),
        (-4, 16, "west_02"),
        (20, 0, "east_00"),
        (20, 8, "east_01"),
        (20, 16, "east_02"),
    ]
    bake(
        ("Room18ReactorShaft", 24, 24, 3, sockets, "chamber"),
        height=16.0,
        socket_sizes={"north_01": (6, 2.8), "south_01": (6, 2.8)},
    )
    boxes: list[dict] = [
        {
            "name": "WallReactorCoreColumn",
            "center": (10.5, 8.0, 11.5),
            "size": (3.0, 16.0, 3.0),
            "collision": "Structure/Collision",
        },
        {"name": "DetailCoreRingLower", "center": (10.5, 2.5, 11.5), "size": (3.4, 0.7, 3.4)},
        {"name": "DetailCoreRingMid", "center": (10.5, 7.5, 11.5), "size": (3.4, 0.9, 3.4)},
        {"name": "DetailCoreRingUpper", "center": (10.5, 12.5, 11.5), "size": (3.4, 0.7, 3.4)},
        {"name": "DetailCatwalkRingW", "center": (4.0, 6.5, 11.5), "size": (1.8, 0.35, 18.0)},
        {"name": "DetailCatwalkRingE", "center": (17.0, 6.5, 11.5), "size": (1.8, 0.35, 18.0)},
        {"name": "DetailCatwalkBridgeS", "center": (10.5, 11.5, 16.5), "size": (14.0, 0.35, 1.8)},
    ]
    for idx, (bx, bz) in enumerate([(7.3, 8.3), (13.7, 8.3), (7.3, 14.7), (13.7, 14.7)]):
        boxes.append(_cover_plinth(f"Pylon{idx}", bx, bz, 1.1, 1.15, 1.1))
    _augment_module(
        "Room18ReactorShaft",
        boxes=boxes,
        anchors=[
            ("reactor_service", (6.0, 0.0, 11.5), (5.0, 0.02, 10.0, 2.0, 3.0, 3.0)),
        ],
    )


def build_room19() -> None:
    sockets = [
        (12, -4, "north"),
        (0, 36, "south_00"),
        (8, 36, "south_01"),
        (24, 36, "south_02"),
        (-4, 8, "west_00"),
        (-4, 16, "west_01"),
        (-4, 24, "west_02"),
        (28, 8, "east_00"),
        (28, 16, "east_01"),
        (28, 24, "east_02"),
    ]
    bake(
        ("Room19GliderBay", 32, 40, 3, sockets, "chamber"),
        height=14.0,
        socket_sizes={"north": (12, 10.0), "south_01": (6, 2.8)},
    )
    boxes: list[dict] = [
        {"name": "DetailLaunchRailW", "center": (4.0, 0.015, 12.0), "size": (0.8, 0.03, 22.0)},
        {"name": "DetailLaunchRailC", "center": (12.0, 0.015, 10.0), "size": (1.2, 0.03, 24.0)},
        {"name": "DetailLaunchRailE", "center": (20.0, 0.015, 14.0), "size": (0.8, 0.03, 24.0)},
        {"name": "DetailGantryTrussN", "center": (12.0, 10.5, 6.0), "size": (28.0, 0.7, 1.4)},
        {"name": "DetailGantryTrussS", "center": (12.0, 10.5, 22.0), "size": (28.0, 0.7, 1.4)},
        _cover_plinth("BarricadeW", 4.5, 14.5, 1.0, 1.1, 3.0),
        _cover_plinth("BarricadeE", 20.5, 15.5, 1.0, 1.1, 3.0),
    ]
    _augment_module(
        "Room19GliderBay",
        boxes=boxes,
        anchors=[
            ("cargo", (12.0, 0.0, 20.0), (6.0, 0.02, 15.0, 12.0, 11.5, 10.0)),
            ("glider_bay_0", (4.0, 0.0, 6.0), (-0.5, 0.02, 2.5, 9.0, 5.0, 7.0)),
            ("glider_bay_1", (20.0, 0.0, 6.0), (15.5, 0.02, 2.5, 9.0, 5.0, 7.0)),
            ("glider_bay_2", (20.0, 0.0, 28.0), (15.5, 0.02, 24.5, 9.0, 5.0, 7.0)),
        ],
        connection_default="open",
    )


def build_room20() -> None:
    sockets = [
        (0, -4, "north_00"),
        (8, -4, "north_01"),
        (16, -4, "north_02"),
        (0, 20, "south_00"),
        (8, 20, "south_01"),
        (16, 20, "south_02"),
        (-4, 8, "west_00"),
        (20, 8, "east_00"),
    ]
    bake(
        ("Room20PyramidVestibule", 24, 24, 3, sockets, "chamber"),
        height=14.0,
        socket_sizes={"north_01": (12, 10.0), "south_01": (6, 2.8)},
    )
    boxes: list[dict] = []
    for idx, (ox, oz) in enumerate([(1.5, 1.5), (14.5, 1.5), (1.5, 17.5), (14.5, 17.5)]):
        boxes.extend(_pillar(f"Obelisk{idx}", ox, oz, height=14.0, width=1.4))
    boxes.append(_cover_plinth("VestibuleW", 2.5, 10.5, 1.2, 1.1, 2.2))
    boxes.append(_cover_plinth("VestibuleE", 16.5, 6.0, 1.2, 1.1, 2.2))
    _augment_module(
        "Room20PyramidVestibule",
        boxes=boxes,
        anchors=[
            ("gate", (8.0, 3.5, 6.0), (4.5, 0.02, 4.0, 7.0, 7.2, 8.0)),
        ],
        marker_overrides={"entry": (8.0, 0.0, 15.5), "destination": (8.0, 0.0, 15.5)},
        connection_default="open",
    )


def main() -> None:
    build_room17()
    build_room18()
    build_room19()
    build_room20()
    print("Generated Room17ThroneHall, Room18ReactorShaft, Room19GliderBay, Room20PyramidVestibule.")


if __name__ == "__main__":
    main()
