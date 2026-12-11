extends SceneTree
## Verifies that modular room presets and hero modules leave no tight corner pinch traps
## (0.05 m < gap < 1.15 m) where the 0.80 m diameter production Player capsule can wedge,
## and drives a live Player capsule against Upper Security corners & Glider Bay wingtips.

const PLAYER_SCENE: PackedScene = preload("res://scenes/entities/Player.tscn")
const HATAK_LAYOUT_PATH: String = "res://resources/levels/goauld_dominion_hatak.tres"
const TIGHT_GAP_MIN: float = 0.05
const TIGHT_GAP_MAX: float = 1.15


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		push_error("FAIL test_room_corner_clearances: " + msg)
		quit(1)
	return cond


func _init() -> void:
	call_deferred(&"run")


func _module_by_id(id: String) -> LevelModuleDefinition:
	for name: String in LevelCatalogue.all_modules():
		var mod := load("res://resources/level_modules/" + name + ".tres") as LevelModuleDefinition
		if mod != null and str(mod.id) == id:
			return mod
	return null


func _attachment_xz_rect(item: LevelModuleInstance, att: LevelRoomAttachment) -> Rect2:
	var pose: Transform3D = LevelRoomComposer.pose(item, att)
	var b: AABB = att.bounds
	var min_x: float = INF
	var max_x: float = -INF
	var min_z: float = INF
	var max_z: float = -INF
	for dx: float in [b.position.x, b.end.x]:
		for dz: float in [b.position.z, b.end.z]:
			var pt: Vector3 = pose * Vector3(dx, 0.0, dz)
			min_x = minf(min_x, pt.x)
			max_x = maxf(max_x, pt.x)
			min_z = minf(min_z, pt.z)
			max_z = maxf(max_z, pt.z)
	return Rect2(min_x, min_z, max_x - min_x, max_z - min_z)


func _rect_pair_issue(id_a: String, a: Rect2, id_b: String, b: Rect2) -> String:
	var x_ov: float = minf(a.end.x, b.end.x) - maxf(a.position.x, b.position.x)
	var z_ov: float = minf(a.end.y, b.end.y) - maxf(a.position.y, b.position.y)
	var gx: float = maxf(0.0, maxf(a.position.x - b.end.x, b.position.x - a.end.x))
	var gz: float = maxf(0.0, maxf(a.position.y - b.end.y, b.position.y - a.end.y))
	if x_ov > 0.05 and z_ov > 0.05:
		return "%s <-> %s overlap (%.2f x %.2f)" % [id_a, id_b, x_ov, z_ov]
	if x_ov > 0.05 and gz > 0.02 and gz < TIGHT_GAP_MAX:
		return "%s <-> %s Z pinch %.2f m" % [id_a, id_b, gz]
	if z_ov > 0.05 and gx > 0.02 and gx < TIGHT_GAP_MAX:
		return "%s <-> %s X pinch %.2f m" % [id_a, id_b, gx]
	if gx < TIGHT_GAP_MAX and gz < TIGHT_GAP_MAX and (gx > 0.02 or gz > 0.02):
		var diag: float = sqrt(gx * gx + gz * gz)
		if diag > 0.02 and diag < TIGHT_GAP_MAX:
			return "%s <-> %s corner diag pinch %.2f m" % [id_a, id_b, diag]
	return ""


func _walk_capsule(pawn: CharacterBody3D, target_world: Vector3, ticks: int) -> void:
	for _i: int in range(ticks):
		var d: Vector3 = target_world - pawn.global_position
		d.y = 0.0
		if d.length() < 0.15:
			pawn.velocity = Vector3.ZERO
			await physics_frame
			continue
		var dir: Vector3 = d.normalized()
		pawn.velocity = Vector3(dir.x * 4.5, -0.5, dir.z * 4.5)
		pawn.move_and_slide()
		await physics_frame


func run() -> void:
	# 1. Exhaustive audit across every preset & compatible module.
	for preset_id: String in LevelPresetCatalogue.PRESETS:
		var preset := LevelPresetCatalogue.preset(preset_id)
		if not _check(preset != null, "Missing preset: " + preset_id):
			return
		for mod_id: String in preset.compatible_modules:
			var mod := _module_by_id(mod_id)
			if not _check(mod != null, "Missing module: " + mod_id):
				return
			var item := LevelModuleInstance.new()
			item.id = &"audit_room"
			item.module = mod
			item.room_preset = preset
			var wall_x0: float = mod.occupied.position.x + 0.2
			var wall_x1: float = mod.occupied.end.x - 0.2
			var wall_z0: float = mod.occupied.position.z + 0.2
			var wall_z1: float = mod.occupied.end.z - 0.2
			var solids: Array[Dictionary] = []
			for att in LevelRoomComposer.resolved(item):
				var is_solid: bool = (
					att.blocks_movement
					and (att.scene != null or att.placeholder_size != Vector3.ZERO)
				) or att.placeholder_size != Vector3.ZERO or (
					att.scene != null and att.component != &"vista" and att.component != &"spawn"
				)
				if not is_solid or att.bounds.size.x <= 0.0 or att.bounds.size.z <= 0.0:
					continue
				var pose: Transform3D = LevelRoomComposer.pose(item, att)
				var aabb: AABB = pose * att.bounds
				var rect: Rect2 = _attachment_xz_rect(item, att)
				solids.append({"id": str(att.id), "rect": rect, "aabb": aabb})
				var gaps := {
					"W": rect.position.x - wall_x0,
					"E": wall_x1 - rect.end.x,
					"N": rect.position.y - wall_z0,
					"S": wall_z1 - rect.end.y,
				}
				for side: String in gaps:
					var g: float = float(gaps[side])
					if not _check(
						not (g > TIGHT_GAP_MIN and g < TIGHT_GAP_MAX),
						"%s/%s attachment %s leaves tight %.2f m %s-wall pinch gap" % [preset_id, mod_id, str(att.id), g, side]
					):
						return
			for i: int in range(solids.size()):
				for j: int in range(i + 1, solids.size()):
					var a_id: String = solids[i]["id"]
					var b_id: String = solids[j]["id"]
					var aabb_a: AABB = solids[i]["aabb"]
					var aabb_b: AABB = solids[j]["aabb"]
					if (aabb_a.position.y >= aabb_b.end.y - 0.01) or (aabb_b.position.y >= aabb_a.end.y - 0.01):
						continue
					if (a_id == "Rings" or b_id == "Rings"):
						# TransportRings physics collider is a 2.30 m radius cylinder centered at transport anchor.
						var other: Rect2 = solids[j]["rect"] if a_id == "Rings" else solids[i]["rect"]
						var rings_rect: Rect2 = solids[i]["rect"] if a_id == "Rings" else solids[j]["rect"]
						var center: Vector2 = rings_rect.get_center()
						var nearest := Vector2(
							clampf(center.x, other.position.x, other.end.x),
							clampf(center.y, other.position.y, other.end.y)
						)
						var radial_gap: float = center.distance_to(nearest) - 2.30
						if not _check(
							radial_gap >= TIGHT_GAP_MAX,
							"%s/%s radial Rings gap %.2f m < %.2f m" % [preset_id, mod_id, radial_gap, TIGHT_GAP_MAX]
						):
							return
						continue
					var issue := _rect_pair_issue(a_id, solids[i]["rect"], b_id, solids[j]["rect"])
					if not _check(issue.is_empty(), "%s/%s: %s" % [preset_id, mod_id, issue]):
						return

	# 2. Live production Player capsule test in OB-826 Ha'tak (Upper Security + Glider Bay).
	var layout := load(HATAK_LAYOUT_PATH) as LevelLayout
	if not _check(layout != null, "Failed to load Ha'tak layout"):
		return
	var assembly := LevelAssembly.new()
	assembly.layout = layout
	root.add_child(assembly)
	while not assembly.ready_for_navigation and assembly.last_errors.is_empty():
		await process_frame
	if not _check(assembly.last_errors.is_empty(), "Assembly errors: " + str(assembly.last_errors)):
		return

	var upper_sec := assembly.get_node_or_null(^"upper_security") as LevelModule
	var glider_bay := assembly.get_node_or_null(^"glider_bay") as LevelModule
	if not _check(upper_sec != null and glider_bay != null, "Expected upper_security and glider_bay modules"):
		return

	var pawn := PLAYER_SCENE.instantiate() as CharacterBody3D
	pawn.name = "1"
	assembly.add_child(pawn)
	pawn.set_process(false)
	pawn.set_physics_process(false)
	pawn.floor_snap_length = 0.4

	# Test NE and NW corners of upper_security (the exact UAT bug location).
	var room_center: Vector3 = upper_sec.global_position
	for corner: Vector3 in [Vector3(3.5, 0.0, -3.5), Vector3(-3.5, 0.0, -3.5)]:
		pawn.global_position = room_center + Vector3(0.0, 0.05, 0.0)
		pawn.velocity = Vector3.ZERO
		await physics_frame
		await _walk_capsule(pawn, upper_sec.to_global(corner), 90)
		var local_pos: Vector3 = upper_sec.to_local(pawn.global_position)
		var stuck_behind_console: bool = (
			absf(local_pos.x) > 2.85 and local_pos.z < -3.05
		)
		if not _check(not stuck_behind_console, "Capsule entered behind flush console at %s" % str(local_pos)):
			return
		await _walk_capsule(pawn, room_center, 90)
		if not _check(
			pawn.global_position.distance_to(room_center) < 0.75,
			"Capsule failed to escape corner %s (at %s)" % [str(corner), str(pawn.global_position)]
		):
			return

	# Test passage between DeathGliderProp right wing (cargo) and cargo_right in Glider Bay.
	var lane_start: Vector3 = glider_bay.to_global(Vector3(17.025, 0.05, 17.0))
	var lane_end: Vector3 = glider_bay.to_global(Vector3(17.025, 0.05, 23.0))
	pawn.global_position = lane_start
	pawn.velocity = Vector3.ZERO
	await physics_frame
	await _walk_capsule(pawn, lane_end, 140)
	if not _check(
		pawn.global_position.distance_to(lane_end) < 0.55,
		"Glider Bay right wing <-> cargo_right lane blocked at %s" % str(pawn.global_position)
	):
		return

	pawn.queue_free()
	assembly.queue_free()
	await process_frame
	print("test_room_corner_clearances: PASS (20 presets, all compatible modules, Upper Security corners, Glider Bay lane)")
	await preload("res://tests/support/finish.gd").success(self)
