class_name SGCDecals
extends Node3D
## Procedural military-industrial decals (hazard thresholds, Kawoosh blast-zone markings,
## SGC chevron floor emblem, bulkhead level stencils, drain grates, and traffic wear)
## projected cleanly onto the SGC surfaces with zero collision geometry.

const GLYPHS: Dictionary = {
	"A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
	"B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
	"C": ["01111", "10000", "10000", "10000", "10000", "10000", "01111"],
	"D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
	"E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
	"F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
	"G": ["01111", "10000", "10000", "10111", "10001", "10001", "01111"],
	"H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
	"I": ["11111", "00100", "00100", "00100", "00100", "00100", "11111"],
	"K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
	"L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
	"M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
	"N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
	"O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
	"P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
	"R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
	"S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
	"T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
	"U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
	"V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
	"X": ["10001", "01010", "00100", "00100", "00100", "01010", "10001"],
	"Y": ["10001", "01010", "00100", "00100", "00100", "00100", "00100"],
	"Z": ["11111", "00001", "00010", "00100", "01000", "10000", "11111"],
	"0": ["01110", "10011", "10101", "10101", "11001", "10001", "01110"],
	"2": ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
	"6": ["01110", "10000", "10000", "11110", "10001", "10001", "01110"],
	"7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
	"8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
	"/": ["00001", "00010", "00010", "00100", "01000", "01000", "10000"],
	"-": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
	" ": ["00000", "00000", "00000", "00000", "00000", "00000", "00000"],
}

## Instance-owned texture cache cleared on exit so Godot's ObjectDB stays leak-free.
var _textures: Dictionary = {}


func _ready() -> void:
	_build_textures()
	_populate_floor_markings()
	_populate_wall_stencils()


func _exit_tree() -> void:
	_textures.clear()


func _build_textures() -> void:
	_textures["hazard_stripe"] = _make_hazard_stripe_texture(256, 64)
	_textures["blast_zone"] = _make_blast_zone_texture(256, 128)
	_textures["sgc_emblem"] = _make_sgc_emblem_texture(256, 256)
	_textures["floor_grate"] = _make_floor_grate_texture(128, 128)
	_textures["floor_scuff"] = _make_scuff_texture(128, 128)
	_textures["stencil_lvl28"] = _make_wall_stencil_texture("LVL 28 // GATE", Color(0.86, 0.72, 0.24, 0.92))
	_textures["stencil_lvl27"] = _make_wall_stencil_texture("LVL 27 // CMD", Color(0.75, 0.85, 0.92, 0.90))
	_textures["stencil_lvl26"] = _make_wall_stencil_texture("LVL 26 // SUP", Color(0.78, 0.74, 0.56, 0.90))
	_textures["stencil_armory"] = _make_wall_stencil_texture("ARMORY 28", Color(0.90, 0.68, 0.22, 0.92))
	_textures["stencil_lab"] = _make_wall_stencil_texture("SCIENCE LAB", Color(0.45, 0.84, 0.95, 0.90))
	_textures["stencil_control"] = _make_wall_stencil_texture("GATE CONTROL", Color(0.62, 0.88, 0.72, 0.90))


func _populate_floor_markings() -> void:
	# Stargate ramp foot & platform warning stripes
	_add_floor_decal("RampFootHazard", Vector3(0.0, 0.05, 0.1), Vector3(3.4, 0.4, 0.65), "hazard_stripe", 0.0, 0.88)
	_add_floor_decal("PlatformLipHazard", Vector3(0.0, 2.05, -8.35), Vector3(7.6, 0.4, 0.65), "hazard_stripe", 0.0, 0.88)
	_add_floor_decal("PlatformWestHazard", Vector3(-3.7, 2.05, -14.0), Vector3(11.4, 0.4, 0.55), "hazard_stripe", PI * 0.5, 0.82)
	_add_floor_decal("PlatformEastHazard", Vector3(3.7, 2.05, -14.0), Vector3(11.4, 0.4, 0.55), "hazard_stripe", PI * 0.5, 0.82)

	# Kawoosh blast zone stencils
	_add_floor_decal("GateRoomBlastZone", Vector3(0.0, 0.05, 2.5), Vector3(4.2, 0.4, 2.0), "blast_zone", 0.0, 0.86)
	_add_floor_decal("PlatformBlastZone", Vector3(0.0, 2.05, -10.4), Vector3(3.8, 0.4, 1.8), "blast_zone", 0.0, 0.84)

	# SGC Chevron floor emblems
	_add_floor_decal("GateRoomEmblem", Vector3(0.0, 0.05, 5.6), Vector3(2.8, 0.4, 2.8), "sgc_emblem", 0.0, 0.78)
	_add_floor_decal("ControlRoomEmblem", Vector3(0.0, 1.55, 16.5), Vector3(2.2, 0.4, 2.2), "sgc_emblem", 0.0, 0.72)
	_add_floor_decal("RoundHallwayEmblem", Vector3(26.0, 0.05, 36.0), Vector3(2.6, 0.4, 2.6), "sgc_emblem", 0.0, 0.68)
	_add_floor_decal("BriefingEmblem", Vector3(0.0, 5.55, 19.6), Vector3(2.1, 0.4, 2.1), "sgc_emblem", 0.0, 0.65)

	# Blast doors, elevator thresholds & stair landings
	_add_floor_decal("CenterBlastHazard", Vector3(0.0, 0.05, 22.0), Vector3(5.8, 0.4, 0.6), "hazard_stripe", 0.0, 0.85)
	_add_floor_decal("WestBlastHazard", Vector3(-12.0, 0.05, 4.0), Vector3(3.6, 0.4, 0.55), "hazard_stripe", PI * 0.5, 0.85)
	_add_floor_decal("EastBlastHazard", Vector3(12.0, 0.05, 4.0), Vector3(3.6, 0.4, 0.55), "hazard_stripe", PI * 0.5, 0.85)
	_add_floor_decal("LiftL28Hazard", Vector3(34.9, 0.05, 18.0), Vector3(3.0, 0.4, 0.55), "hazard_stripe", PI * 0.5, 0.86)
	_add_floor_decal("LiftL27Hazard", Vector3(34.9, 5.55, 18.0), Vector3(3.0, 0.4, 0.55), "hazard_stripe", PI * 0.5, 0.86)
	_add_floor_decal("LiftL26Hazard", Vector3(34.9, 11.05, 18.0), Vector3(3.0, 0.4, 0.55), "hazard_stripe", PI * 0.5, 0.86)
	_add_floor_decal("ControlSouthStairHazard", Vector3(0.0, 1.55, 21.75), Vector3(2.2, 0.4, 0.5), "hazard_stripe", 0.0, 0.82)
	_add_floor_decal("ControlEastStairHazard", Vector3(6.75, 1.55, 15.0), Vector3(2.2, 0.4, 0.5), "hazard_stripe", PI * 0.5, 0.82)

	# Industrial floor drains & subtle scuff wear
	for idx: int in range(4):
		var gx: float = -6.2 if idx % 2 == 0 else 6.2
		var gz: float = -2.0 if idx < 2 else -10.0
		_add_floor_decal("GateRoomGrate%d" % idx, Vector3(gx, 0.05, gz), Vector3(1.5, 0.4, 1.5), "floor_grate", 0.0, 0.85)

	var scuff_spots: Array[Vector3] = [
		Vector3(0.0, 0.05, 28.0),
		Vector3(41.0, 0.05, 36.0),
		Vector3(26.0, 0.05, 50.0),
		Vector3(20.0, 0.05, 4.0),
		Vector3(-20.0, 0.05, 4.0),
	]
	for idx: int in range(scuff_spots.size()):
		_add_floor_decal("TrafficScuff%d" % idx, scuff_spots[idx], Vector3(2.8, 0.4, 2.8), "floor_scuff", float(idx) * 0.7, 0.42)


func _populate_wall_stencils() -> void:
	_add_wall_decal("GateWestStencil", Vector3(-11.82, 2.4, -4.0), Vector3(1.0, 0.0, 0.0), Vector3(2.6, 0.4, 0.7), "stencil_lvl28", 0.90)
	_add_wall_decal("GateEastStencil", Vector3(11.82, 2.4, -4.0), Vector3(-1.0, 0.0, 0.0), Vector3(2.6, 0.4, 0.7), "stencil_lvl28", 0.90)
	_add_wall_decal("ControlRearStencil", Vector3(-3.8, 3.3, 21.82), Vector3(0.0, 0.0, -1.0), Vector3(2.6, 0.4, 0.7), "stencil_control", 0.90)
	_add_wall_decal("ArmoryNorthStencil", Vector3(44.0, 2.4, 28.18), Vector3(0.0, 0.0, 1.0), Vector3(2.5, 0.4, 0.7), "stencil_armory", 0.90)
	_add_wall_decal("LabNorthStencil", Vector3(26.0, 2.4, 45.18), Vector3(0.0, 0.0, 1.0), Vector3(2.5, 0.4, 0.7), "stencil_lab", 0.90)
	_add_wall_decal("ElevatorL28Stencil", Vector3(31.0, 2.3, 10.18), Vector3(0.0, 0.0, 1.0), Vector3(2.6, 0.4, 0.7), "stencil_lvl28", 0.88)
	_add_wall_decal("ElevatorL27Stencil", Vector3(31.0, 7.8, 10.18), Vector3(0.0, 0.0, 1.0), Vector3(2.6, 0.4, 0.7), "stencil_lvl27", 0.88)
	_add_wall_decal("ElevatorL26Stencil", Vector3(31.0, 13.3, 10.18), Vector3(0.0, 0.0, 1.0), Vector3(2.6, 0.4, 0.7), "stencil_lvl26", 0.88)


func _add_floor_decal(
	label: String,
	at: Vector3,
	decal_size: Vector3,
	tex_key: String,
	yaw: float,
	mix: float
) -> void:
	var decal := Decal.new()
	decal.name = label
	decal.position = at
	decal.rotation.y = yaw
	decal.size = decal_size
	decal.texture_albedo = _textures.get(tex_key) as Texture2D
	decal.albedo_mix = mix
	decal.cull_mask = 1
	add_child(decal)


func _add_wall_decal(
	label: String,
	at: Vector3,
	inward_normal: Vector3,
	decal_size: Vector3,
	tex_key: String,
	mix: float
) -> void:
	var y_axis: Vector3 = inward_normal.normalized()
	var z_axis: Vector3 = Vector3.DOWN
	var x_axis: Vector3 = y_axis.cross(z_axis).normalized()
	var decal := Decal.new()
	decal.name = label
	decal.transform = Transform3D(Basis(x_axis, y_axis, z_axis), at)
	decal.size = decal_size
	decal.texture_albedo = _textures.get(tex_key) as Texture2D
	decal.albedo_mix = mix
	decal.cull_mask = 1
	add_child(decal)


func _make_hazard_stripe_texture(w: int, h: int) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var border_dark := Color(0.09, 0.10, 0.11, 0.94)
	var yellow := Color(0.86, 0.66, 0.12, 0.94)
	for py: int in range(h):
		for px: int in range(w):
			if py < 4 or py >= h - 4:
				img.set_pixel(px, py, border_dark)
			else:
				var stripe: int = ((px + py) / 22) % 2
				img.set_pixel(px, py, yellow if stripe == 0 else border_dark)
	return ImageTexture.create_from_image(img)


func _make_blast_zone_texture(w: int, h: int) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var amber := Color(0.88, 0.62, 0.12, 0.92)
	var dark := Color(0.08, 0.09, 0.10, 0.90)
	for py: int in range(h):
		for px: int in range(w):
			var border: bool = px < 8 or px >= w - 8 or py < 8 or py >= h - 8
			if border:
				var stripe: int = ((px + py) / 14) % 2
				img.set_pixel(px, py, amber if stripe == 0 else dark)
			elif py >= h - 18 and py < h - 14:
				img.set_pixel(px, py, amber)
	_draw_centered_text(img, "CAUTION", w / 2, 34, 4, amber)
	_draw_centered_text(img, "BLAST ZONE", w / 2, 74, 4, amber)
	return ImageTexture.create_from_image(img)


func _make_sgc_emblem_texture(w: int, h: int) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var center := Vector2(w * 0.5, h * 0.5)
	var steel := Color(0.56, 0.68, 0.78, 0.72)
	var gold := Color(0.86, 0.64, 0.18, 0.85)
	var dark := Color(0.10, 0.13, 0.16, 0.72)
	for py: int in range(h):
		for px: int in range(w):
			var d: float = Vector2(px, py).distance_to(center)
			if d <= 116.0 and d >= 104.0:
				img.set_pixel(px, py, steel)
			elif d < 104.0 and d >= 90.0:
				img.set_pixel(px, py, dark)
			elif d <= 90.0 and d >= 84.0:
				img.set_pixel(px, py, gold)
	# Earth point-of-origin pyramid & sun orb above SGC lettering
	for py: int in range(58, 128):
		var progress: float = float(py - 58) / 70.0
		var half_span: int = int(progress * 44.0)
		for px: int in range(int(center.x) - half_span, int(center.x) + half_span + 1):
			var dist_edge: int = mini(absi(px - (int(center.x) - half_span)), absi((int(center.x) + half_span) - px))
			if dist_edge < 6 or py > 120:
				img.set_pixel(px, py, gold)
	for py: int in range(38, 60):
		for px: int in range(int(center.x) - 11, int(center.x) + 12):
			if Vector2(px, py).distance_to(Vector2(center.x, 49.0)) <= 9.5:
				img.set_pixel(px, py, gold)
	_draw_centered_text(img, "SGC", int(center.x), 156, 5, steel)
	return ImageTexture.create_from_image(img)


func _make_floor_grate_texture(w: int, h: int) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var frame := Color(0.16, 0.18, 0.20, 0.90)
	var bar := Color(0.24, 0.27, 0.30, 0.92)
	var slit := Color(0.04, 0.05, 0.06, 0.94)
	for py: int in range(h):
		for px: int in range(w):
			if px < 8 or px >= w - 8 or py < 8 or py >= h - 8:
				img.set_pixel(px, py, frame)
			elif (px % 16) < 6:
				img.set_pixel(px, py, bar)
			elif (py % 32) < 6:
				img.set_pixel(px, py, frame)
			else:
				img.set_pixel(px, py, slit)
	return ImageTexture.create_from_image(img)


func _make_scuff_texture(w: int, h: int) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var center := Vector2(w * 0.5, h * 0.5)
	for py: int in range(h):
		for px: int in range(w):
			var d: float = clampf(1.0 - Vector2(px, py).distance_to(center) / (w * 0.48), 0.0, 1.0)
			var grit: float = 0.06 + 0.07 * float(((px * 13 + py * 29) % 11)) / 10.0
			var streak: float = 0.12 if ((px * 3 + py * 7) % 19) < 3 else 0.0
			img.set_pixel(px, py, Color(grit, grit * 0.96, grit * 0.92, d * d * (0.48 + streak)))
	return ImageTexture.create_from_image(img)


func _make_wall_stencil_texture(text: String, accent: Color) -> ImageTexture:
	var w: int = 384
	var h: int = 96
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.06, 0.08, 0.10, 0.72))
	for px: int in range(w):
		for b: int in range(4):
			img.set_pixel(px, b, accent)
			img.set_pixel(px, h - 1 - b, accent)
	_draw_centered_text(img, text, w / 2, 34, 4, accent)
	return ImageTexture.create_from_image(img)


func _draw_centered_text(img: Image, text: String, center_x: int, top_y: int, scale: int, color: Color) -> void:
	var upper: String = text.to_upper()
	var step_x: int = 6 * scale
	var total_w: int = maxi(0, upper.length() * step_x - scale)
	var start_x: int = center_x - total_w / 2
	for idx: int in range(upper.length()):
		var ch: String = upper.substr(idx, 1)
		var rows: Array = GLYPHS.get(ch, GLYPHS[" "]) as Array
		var gx: int = start_x + idx * step_x
		for r_idx: int in range(rows.size()):
			var row_str: String = str(rows[r_idx])
			for c_idx: int in range(row_str.length()):
				if row_str.substr(c_idx, 1) == "1":
					for sy: int in range(scale):
						for sx: int in range(scale):
							var px: int = gx + c_idx * scale + sx
							var py: int = top_y + r_idx * scale + sy
							if px >= 0 and px < img.get_width() and py >= 0 and py < img.get_height():
								img.set_pixel(px, py, color)
