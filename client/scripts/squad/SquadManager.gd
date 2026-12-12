class_name SGCSquadManager
extends Node
## Four stable operative IDs (-1..-4), independent of real ENet ownership.
## Legacy peer-only fixtures remain supported; the deployment menu installs a profile.
signal changed
signal rejected(message: String)
var profile: Dictionary = {}
var owners: Dictionary = {}
var ready_peers: Dictionary = {}
var remembered: Dictionary = {}
var revision := 0
var actors: Dictionary = {}

func _ready() -> void:
	_net().server_started.connect(_on_server_started)
	if _net().is_dedicated_server and not _net().legacy_class_session:
		configure(SquadCatalog.default_profile())
		if _net().is_server: _on_server_started()

func active() -> bool:
	return not profile.is_empty()

func configure(raw: Dictionary) -> bool:
	if _net().is_in_active_session() and (not _net().is_server or _net().mission_started):
		return false
	var clean := SquadCatalog.sanitized(raw)
	if clean.is_empty():
		return false
	profile = clean
	ready_peers.clear()
	_broadcast()
	return true

func clear_session() -> void:
	owners.clear()
	ready_peers.clear()
	remembered.clear()
	revision = 0

func _on_server_started() -> void:
	clear_session()
	if active() and not _net().is_dedicated_server:
		owners[int(profile.play_slot)] = 1
		remembered[_net().get_local_player_identity()] = int(profile.play_slot)
	_broadcast()

func slot_for_peer(peer: int) -> int:
	for index: int in owners:
		if int(owners[index]) == peer:
			return index
	return -1

func operative_for_peer(peer: int) -> int:
	var index := slot_for_peer(peer)
	return -index - 1 if active() and index >= 0 else peer

func peer_for_operative(operative: int) -> int:
	return int(owners.get(-operative - 1, 0)) if active() and operative in [-1, -2, -3, -4] else operative

func slot_for_operative(operative: int) -> int:
	return -operative - 1 if active() and operative in [-1, -2, -3, -4] else -1

func slot(index: int) -> Dictionary:
	return (profile.slots[index] as Dictionary).duplicate(true) if active() and index in range(4) else {}

func admit_peer(peer: int, identity: String) -> bool:
	if not active():
		return true
	if not _net().is_server or (_net().is_dedicated_server and peer == 1):
		return false
	if slot_for_peer(peer) >= 0:
		return true
	var wanted := int(remembered.get(identity, -1))
	if wanted not in range(4) or int(owners.get(wanted, 0)) > 0:
		wanted = -1
		for index in range(4):
			if int(owners.get(index, 0)) == 0:
				wanted = index
				break
	if wanted < 0:
		return false
	owners[wanted] = peer
	remembered[identity] = wanted
	_broadcast()
	return true

func release_peer(peer: int) -> void:
	if not active() or not _net().is_server:
		return
	var index := slot_for_peer(peer)
	if index >= 0:
		owners[index] = 0
	ready_peers.erase(peer)
	_broadcast()

func request_claim(index: int) -> void:
	if _net().is_in_active_session() and not _net().is_server:
		server_claim.rpc_id(1, index)
	else:
		_claim(_net().local_peer_id, index)

@rpc("any_peer", "call_remote", "reliable")
func server_claim(index: int) -> void:
	if _net().is_server:
		_claim(multiplayer.get_remote_sender_id(), index)

func _claim(peer: int, index: int) -> bool:
	if not active() or index not in range(4) or not _net().peers.has(peer):
		return false
	if peer == 1 and _net().is_dedicated_server: return false
	if _net().mission_started and (peer == 1 or _net().mission_ready_peers.has(peer)):
		return false
	if int(owners.get(index, 0)) not in [0, peer]:
		return false
	var old := slot_for_peer(peer)
	if old >= 0:
		owners[old] = 0
	owners[index] = peer
	if peer == 1: profile.play_slot = index
	remembered[str(_net().peers[peer].get("identity", ""))] = index
	ready_peers.erase(peer)
	_broadcast()
	return true

func request_edit(index: int, replacement: Dictionary) -> bool:
	if _net().is_in_active_session() and not _net().is_server:
		server_edit.rpc_id(1, index, replacement, revision)
		return true
	return _edit(_net().local_peer_id, index, replacement)

@rpc("any_peer", "call_remote", "reliable")
func server_edit(index: int, replacement: Dictionary, expected_revision: int) -> void:
	if not _net().is_server: return
	var sender := multiplayer.get_remote_sender_id()
	if expected_revision == revision and _edit(sender, index, replacement): return
	send_to_peer(sender)
	if sender > 1 and _net().is_peer_transport_connected(sender):
		client_rejection.rpc_id(sender, "The squad changed or that edit is unavailable. Current roster restored.")

@rpc("authority", "call_remote", "reliable")
func client_rejection(message: String) -> void:
	if not _net().is_server: rejected.emit(message)

func _edit(peer: int, index: int, replacement: Dictionary) -> bool:
	if not active() or index not in range(4) or _net().mission_started:
		return false
	if _net().is_in_active_session() and int(owners.get(index, 0)) != peer and not (peer == 1 and int(owners.get(index, 0)) == 0):
		return false
	var trial := profile.duplicate(true)
	trial.slots[index] = replacement.duplicate(true)
	trial.slots[index].slot_id = index
	var clean := SquadCatalog.sanitized(trial)
	if clean.is_empty():
		rejected.emit("The member or equipment is not valid for this roster.")
		return false
	profile = clean
	ready_peers.clear()
	_broadcast()
	return true

func set_ready(value: bool) -> void:
	if _net().is_in_active_session() and not _net().is_server:
		server_ready.rpc_id(1, value, revision)
	elif slot_for_peer(_net().local_peer_id) >= 0:
		ready_peers[_net().local_peer_id] = value
		_broadcast()

@rpc("any_peer", "call_remote", "reliable")
func server_ready(value: bool, expected_revision: int) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if _net().is_server and expected_revision == revision and not _net().mission_started and slot_for_peer(sender) >= 0:
		ready_peers[sender] = value
		_broadcast(false)

func deployment_error() -> String:
	if not active():
		return ""
	var problems := SquadCatalog.validate_profile(profile)
	if not problems.is_empty():
		return problems[0]
	for index: int in owners:
		var peer := int(owners[index])
		if peer > 1 and not bool(ready_peers.get(peer, false)):
			return "Waiting for every human operative to mark ready"
	return ""

func send_to_peer(peer: int) -> void:
	if active() and _net().is_server and _net().is_peer_transport_connected(peer):
		sync_state.rpc_id(peer, profile, owners, ready_peers, revision)

func _broadcast(increment: bool = true) -> void:
	if increment:
		revision += 1
	if _net().is_in_active_session() and _net().is_server:
		for peer: int in multiplayer.get_peers():
			if _net().is_peer_transport_connected(peer):
				sync_state.rpc_id(peer, profile, owners, ready_peers, revision)
	_apply_live_ownership()
	changed.emit()

@rpc("authority", "call_remote", "reliable")
func sync_state(raw: Dictionary, raw_owners: Dictionary, raw_ready: Dictionary, serial: int) -> void:
	var clean := SquadCatalog.sanitized(raw)
	if clean.is_empty():
		return
	profile = clean
	owners = raw_owners.duplicate()
	ready_peers = raw_ready.duplicate()
	revision = serial
	_apply_live_ownership()
	changed.emit()

func register_actor(actor: PlayerController3D) -> void:
	actors[actor.squad_slot_id] = weakref(actor)

func unregister_actor(actor: PlayerController3D) -> void:
	var saved := actors.get(actor.squad_slot_id) as WeakRef
	if saved != null and saved.get_ref() == actor: actors.erase(actor.squad_slot_id)

func _apply_live_ownership() -> void:
	for index: int in actors.keys():
		var ref := actors[index] as WeakRef
		var actor := ref.get_ref() as PlayerController3D
		if actor != null and actor.is_inside_tree() and not actor.is_queued_for_deletion():
			actor.set_control_peer(int(owners.get(index, 0)))


func issue_order(issuer: PlayerController3D, command: int, point: Vector3, member_slot: int = -1) -> Dictionary:
	if not _net().is_server or not point.is_finite() or issuer.global_position.distance_to(point) > 40.0:
		return {"message": "SQUAD ORDER OUT OF RANGE"}
	var choices: Array[PlayerController3D] = []
	for node: Node in MissionWorld.in_group(issuer, &"squad_operatives"):
		var member := node as PlayerController3D
		if member != null and member.controller_peer() == 0 and member.squad_brain != null and not member.health_component.is_dead and not member.health_component.is_downed:
			if member_slot < 0 or member.squad_slot_id == member_slot: choices.append(member)
	if choices.is_empty(): return {"message": "NO AVAILABLE AI OPERATIVE IN THIS WORLD"}
	choices.sort_custom(func(a: PlayerController3D, b: PlayerController3D) -> bool: return a.global_position.distance_squared_to(point) < b.global_position.distance_squared_to(point))
	if command == 4:
		for member: PlayerController3D in choices: member.squad_brain.call("command", "follow", Vector3.INF)
		return {"message": "SQUAD • REGROUP", "point": issuer.global_position}
	var member := choices[0]
	var kind := "move"
	if command == 1: kind = "hold"
	elif command == 2: kind = "suppress"
	elif command in [6, 7]: kind = "gadget"
	elif command == 3:
		var turret: DeployableTurret
		var reach := 3.0
		for node: Node in MissionWorld.in_group(issuer, &"turret"):
			var gun := node as DeployableTurret
			if gun != null and gun.mounted_player == null and gun.global_position.distance_to(point) < reach:
				turret = gun
				reach = gun.global_position.distance_to(point)
		if turret == null: return {"message": "NO AVAILABLE MOUNTED WEAPON AT THE PING"}
		member.squad_brain.call("command", "mount", turret.global_position + turret.turret_head.global_basis.z * 1.2)
		member.squad_brain.set("mount_target", turret)
		return {"message": member.player_callsign + " • MAN M2", "point": turret.global_position}
	var destination := point
	if kind == "suppress": destination = member.global_position
	member.squad_brain.call("command", kind, destination, command - 6 if kind == "gadget" else -1)
	if kind == "suppress": member.squad_brain.set("suppress_point", point)
	return {"message": member.player_callsign + " • " + kind.to_upper(), "point": point}


func _net() -> SGCNetworkManager:
	return (Engine.get_main_loop() as SceneTree).root.get_node("NetworkManager") as SGCNetworkManager
