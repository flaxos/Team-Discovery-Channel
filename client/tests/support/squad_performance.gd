extends "res://tests/test_sprint68_dominion_benchmark.gd"
## Same five seeds, acts, warmup/sample counts, live-load assertions and 16.6 ms
## budget as the existing benchmark, with one human and three production bots.
func _host_session(net: SGCNetworkManager) -> Error:
	var squad := root.get_node("SquadManager") as SGCSquadManager
	var profile := SquadCatalog.default_profile()
	# M9s are an allowed kit choice. Avoid Zat's canonical two-hit kill bypassing
	# the high-health target protection and shrinking the required live workload.
	profile.slots[1].secondary = "m9"
	profile.slots[3].secondary = "m9"
	squad.configure(profile)
	return net.host_squad_game(0, true)

func _spawn_players(mission: ModularMission, anchors: Array[Vector3]) -> void:
	_check(mission.players_container.get_child_count() == 4, "Production squad has four actors")
	for index in range(4):
		var actor := mission.players_container.get_node(str(-index - 1)) as PlayerController3D
		if index > 0:
			actor.global_position = anchors[index % anchors.size()]
			actor.velocity = Vector3.ZERO
		_check(actor.controller_peer() == (1 if index == 0 else 0), "Actual human / AI control split")
		actor.health_component.max_health = 100000.0
		actor.health_component.current_health = 100000.0

func _top_up_jaffa(mission: ModularMission, anchors: Array[Vector3]) -> void:
	super._top_up_jaffa(mission, anchors)
	# Bots really fire, unlike idle human input. Keep all targets alive so damage
	# cannot silently reduce the required 24-combatant measured workload.
	for node: Node in mission.enemies.get_children():
		var jaffa := node as JaffaAI
		if jaffa != null:
			jaffa.health_component.max_health = 100000.0
			jaffa.health_component.current_health = 100000.0
