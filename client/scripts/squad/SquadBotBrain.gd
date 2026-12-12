extends RefCounted
## Drives the production operative pawn. No secondary damage/ammo implementation.
## Navigation and cover anchors are shared with facility Airmen and Jaffa.
var actor: PlayerController3D
var navigator: SGCNavigator
var order := "follow"
var destination := Vector3.INF
var suppress_point := Vector3.INF
var selected_gadget := -1
var revive_target: PlayerController3D
var revive_time := 0.0
var scan_timer := 0.0
var target: Node3D
var burst_shots := 0
var suppress_time := 0.0
var pause_time := 0.0
var cover_timer := 0.0
var aid_sequence := 0
var transit_goal := Vector3.INF
var mount_target: DeployableTurret
var leader: PlayerController3D
var steering_point := Vector3.INF
var steering_goal := Vector3.INF
var steering_elapsed := 0.0

func _init(body: PlayerController3D) -> void:
	actor = body
	navigator = SGCNavigator.new(body)
	# Spread squad perception/route searches across ticks rather than aligning
	# every vacancy's periodic work on the same physics frame.
	scan_timer = float(maxi(0, body.squad_slot_id)) * 0.08
	cover_timer = float(maxi(0, body.squad_slot_id)) * 0.8

func command(kind: String, point: Vector3, gadget: int = -1) -> void:
	if is_instance_valid(actor.mounted_turret) and kind != "mount": actor.mounted_turret.dismount()
	order = kind
	destination = point
	selected_gadget = gadget
	suppress_point = point if kind == "suppress" else Vector3.INF
	suppress_time = 3.0 if kind == "suppress" else 0.0
	navigator.reset()
	steering_point = Vector3.INF
	steering_goal = Vector3.INF

func _standing(member: PlayerController3D) -> bool:
	return member.health_component != null and not member.health_component.is_dead and not member.health_component.is_downed and not member.health_component.is_stunned

func _leader() -> PlayerController3D:
	var nearest: PlayerController3D
	var distance := INF
	for node: Node in MissionWorld.in_group(actor, &"squad_operatives"):
		var member := node as PlayerController3D
		if member == null or member == actor or member.controller_peer() <= 0 or not _standing(member): continue
		var d := actor.global_position.distance_squared_to(member.global_position)
		if d < distance:
			nearest = member
			distance = d
	return nearest

func _visible(enemy: Node3D) -> bool:
	var from := actor.global_position + Vector3.UP * 1.25
	var to := enemy.global_position + Vector3.UP
	var query := PhysicsRayQueryParameters3D.create(from, to, 1 | 2 | 4 | 128, [actor.get_rid()])
	var hit := actor.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit.get("collider") == enemy

func _scan() -> void:
	target = null
	var best := 32.0
	var world := MissionWorld.of(actor)
	var enemies := world.get_node_or_null("Enemies") if world != null else null
	if enemies == null: return
	for node: Node in enemies.get_children():
		var enemy := node as Node3D
		if enemy == null: continue
		var health := enemy.get_node_or_null("HealthComponent") as HealthComponent
		if health == null or health.is_dead or health.is_downed or health.is_stunned: continue
		var distance := actor.global_position.distance_to(enemy.global_position)
		if distance < best and _visible(enemy):
			target = enemy
			best = distance

func _casualty() -> PlayerController3D:
	var nearest: PlayerController3D
	var distance := 16.0
	var world := MissionWorld.of(actor)
	if world == null: return null
	for child: Node in world.get_node("Players").get_children():
		var member := child as PlayerController3D
		if member == null or member == actor or member.health_component == null: continue
		if not member.health_component.is_downed or member.health_component.is_dead: continue
		var d := actor.global_position.distance_to(member.global_position)
		# Closest standing vacancy bot performs rescue; others provide cover.
		var better := false
		for peer: Node in world.get_node("Players").get_children():
			var other := peer as PlayerController3D
			if other != null and other != actor and other.controller_peer() == 0 and _standing(other):
				var od := other.global_position.distance_to(member.global_position)
				if od < d - 0.05 or (is_equal_approx(od, d) and other.peer_id < actor.peer_id): better = true
		if not better and d < distance:
			nearest = member
			distance = d
	return nearest

func tick(delta: float) -> void:
	var health := actor.health_component
	if health == null: return
	if not actor.is_on_floor(): actor.velocity.y -= actor.gravity * delta
	actor.is_firing = false
	if not _standing(actor) or MissionWorld.combat_ended(actor) or _net().is_player_paused_for_transfer(actor):
		actor.velocity.x = 0.0
		actor.velocity.z = 0.0
		actor.move_and_slide()
		return
	if suppress_time > 0.0:
		suppress_time -= delta
		if suppress_time <= 0.0:
			suppress_point = Vector3.INF
			order = "hold"
	scan_timer -= delta
	cover_timer -= delta
	pause_time = maxf(0.0, pause_time - delta)
	if scan_timer <= 0.0:
		scan_timer = 0.35
		_scan()
		leader = _leader()
		revive_target = _casualty()
	if is_instance_valid(actor.mounted_turret):
		if order != "mount": actor.mounted_turret.dismount()
		else:
			actor.velocity = Vector3.ZERO
			var aim := target.global_position + Vector3.UP if is_instance_valid(target) else actor.mounted_turret.global_position - actor.mounted_turret.global_basis.z * 20.0
			actor.mounted_turret.receive_player_input(aim, is_instance_valid(target) and _visible(target))
			return
	if order == "mount" and is_instance_valid(mount_target) and mount_target.mounted_player == null and actor.global_position.distance_to(mount_target.global_position) < 2.0:
		mount_target.request_mount(actor)
		if is_instance_valid(actor.mounted_turret): return
	var goal := destination
	if is_instance_valid(revive_target):
		goal = revive_target.global_position
		if actor.global_position.distance_to(goal) < 2.25:
			goal = actor.global_position
			revive_time += delta
			if revive_time >= actor.revive_duration_s():
				revive_target.health_component.revive(actor)
				revive_target = null
				revive_time = 0.0
		else: revive_time = 0.0
	elif order == "follow":
		if is_instance_valid(leader) and (not _standing(leader) or MissionWorld.of(leader) != MissionWorld.of(actor)): leader = null
		if not is_instance_valid(leader) and transit_goal.is_finite(): goal = transit_goal
		if is_instance_valid(leader):
			transit_goal = Vector3.INF
			var offset := Vector3(float(actor.squad_slot_id % 2) * 2.2 - 1.1, 0, 2.2 + float(actor.squad_slot_id / 2) * 1.5)
			goal = leader.global_transform * offset
			if actor.global_position.distance_to(goal) < 2.0: goal = actor.global_position
	if is_instance_valid(target) and cover_timer <= 0.0 and order == "follow" and not is_instance_valid(revive_target):
		cover_timer = 3.0
		var level := LevelNavigator.find_level(actor)
		if level != null:
			var cover := LevelNavigator.cover_position(level, actor, target.global_position)
			if cover.is_finite(): destination = cover
	if order == "follow" and destination.is_finite() and is_instance_valid(target) and not is_instance_valid(revive_target): goal = destination
	if goal.is_finite() and actor.global_position.distance_to(goal) > 0.7:
		# Continue physical steering each tick; route/avoidance queries need 10 Hz
		# unless the destination changes or the next waypoint is already reached.
		steering_elapsed += delta
		if not steering_point.is_finite() or steering_goal.distance_squared_to(goal) > 0.25 or steering_elapsed >= 0.1 or actor.global_position.distance_squared_to(steering_point) < 0.09:
			steering_point = navigator.next_position(goal, steering_elapsed)
			steering_goal = goal
			steering_elapsed = 0.0
		var heading := steering_point - actor.global_position
		heading.y = 0.0
		var speed := actor.base_speed * actor.disorientation_speed_scale
		var movement := heading.normalized() * speed if heading.length() > 0.15 else Vector3.ZERO
		actor.velocity.x = move_toward(actor.velocity.x, movement.x, actor.acceleration * delta)
		actor.velocity.z = move_toward(actor.velocity.z, movement.z, actor.acceleration * delta)
		if heading.length_squared() > 0.01 and not is_instance_valid(target): actor.rotation.y = lerp_angle(actor.rotation.y, atan2(-heading.x, -heading.z), delta * 8.0)
	else:
		actor.velocity.x = move_toward(actor.velocity.x, 0.0, actor.friction * delta)
		actor.velocity.z = move_toward(actor.velocity.z, 0.0, actor.friction * delta)
		if order == "gadget" and selected_gadget >= 0:
			_use_gadget(selected_gadget)
			selected_gadget = -1
			order = "hold"
	if actor.external_impulse_velocity.length_squared() > 0.01:
		actor.velocity.x += actor.external_impulse_velocity.x
		actor.velocity.z += actor.external_impulse_velocity.z
		actor.external_impulse_velocity = actor.external_impulse_velocity.move_toward(Vector3.ZERO, 24.0 * delta)
	else: actor.external_impulse_velocity = Vector3.ZERO
	actor.move_and_slide()
	if not is_instance_valid(revive_target): _combat(delta)
	if actor.has_squad_item("medkit") and actor.medkit_charges > 0:
		var recipient := _aid_recipient(0.55)
		if recipient != null: _treat(recipient)

func _aid_recipient(max_ratio: float) -> PlayerController3D:
	var recipient: PlayerController3D
	var lowest := max_ratio
	for node: Node in actor.get_parent().get_children():
		var member := node as PlayerController3D
		if member == null or not _standing(member) or actor.global_position.distance_to(member.global_position) > actor.MEDKIT_REACH: continue
		var ratio := member.health_component.current_health / member.health_component.max_health
		if ratio < lowest and float(actor.field_aid_offer(member).heal) > 0.0:
			lowest = ratio
			recipient = member
	return recipient

func _treat(recipient: PlayerController3D) -> void:
	aid_sequence += 1
	var path := NodePath() if recipient == actor else actor.get_parent().get_path_to(recipient)
	actor.server_request_field_aid(aid_sequence, actor.ammo_share_incarnation, path, recipient.ammo_share_incarnation)

func _combat(delta: float) -> void:
	var aim := suppress_point
	if is_instance_valid(target): aim = target.global_position + Vector3.UP
	if not aim.is_finite() or actor.current_weapon == null: return
	var heading := aim - (actor.global_position + Vector3.UP)
	if heading.length_squared() < 0.01: return
	actor.rotation.y = lerp_angle(actor.rotation.y, atan2(-heading.x, -heading.z), delta * 12.0)
	actor.presentation_aim_pitch = atan2(heading.y, Vector2(heading.x, heading.z).length())
	if pause_time > 0.0 or (is_instance_valid(target) and not _visible(target)): return
	var weapon := actor.current_weapon
	if actor.active_slot == 1 and ((weapon.uses_heat and weapon.is_overheated) or (not weapon.uses_heat and weapon.current_ammo <= 0 and weapon.reserve_ammo <= 0)):
		actor._equip_slot_local(2)
		actor._broadcast_weapon_state()
		weapon = actor.current_weapon
	elif actor.active_slot == 2:
		var primary := actor._weapon_inventory.get(actor.primary_weapon_id) as WeaponBase
		if primary != null and not primary.is_reloading and not primary.is_overheated and (primary.uses_heat or primary.current_ammo > 0):
			actor._equip_slot_local(1)
			actor._broadcast_weapon_state()
			weapon = actor.current_weapon
	if not weapon.uses_heat and weapon.current_ammo <= 0:
		weapon.reload()
		return
	var origin := weapon.muzzle_point.global_position if weapon.muzzle_point != null else weapon.global_position
	var spread := 1.35 if actor.velocity.length() > 0.5 else 1.0
	if weapon.try_fire(spread, (aim - origin).normalized()):
		actor.is_firing = true
		burst_shots += 1
		if burst_shots >= 4:
			burst_shots = 0
			pause_time = 0.65

func _use_gadget(index: int) -> void:
	var item := str(actor.squad_loadout.gadgets[index])
	match item:
		"medkit":
			var recipient := _aid_recipient(1.0)
			if recipient != null: _treat(recipient)
		"turret": actor._deploy_turret_on_server()
		_:
			var actions := {"c4": 0, "claymore": 1, "smoke": 2, "shield": 3, "knife": 4}
			if actions.has(item): actor._use_field_kit_on_server(int(actions[item]), 1 if item == "c4" else 0)


func _net() -> SGCNetworkManager:
	return (Engine.get_main_loop() as SceneTree).root.get_node("NetworkManager") as SGCNetworkManager
