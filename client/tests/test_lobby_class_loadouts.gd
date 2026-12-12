extends SceneTree
## Deployment personnel cards describe the same four operative pawns; old archetype API remains usable.
func _init() -> void: call_deferred("run")
func run() -> void:
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	var squad := root.get_node("SquadManager") as SGCSquadManager
	var scene := preload("res://scenes/main/Lobby.tscn")
	var player_scene := preload("res://scenes/entities/Player.tscn")
	var lobby := scene.instantiate() as LobbyUI
	root.add_child(lobby)
	squad.configure(SquadCatalog.default_profile())
	for index in range(4):
		lobby.deployment_controller._select(index)
		var slot := squad.slot(index)
		var player := player_scene.instantiate() as PlayerController3D
		player.name = str(-index - 1)
		root.add_child(player)
		player.set_physics_process(false)
		assert(lobby.class_option_button.get_selected_metadata() == player.squad_member_id)
		assert(lobby.class_desc_label.text.contains(SquadCatalog.member(player.squad_member_id).role.to_upper()))
		assert((lobby.get_node("%PrimaryOption") as OptionButton).get_selected_metadata() == player.current_weapon.weapon_id)
		assert(player.primary_weapon_id == slot.primary and player.secondary_weapon_id == slot.secondary)
		assert(lobby.class_desc_label.text.contains("%.0f HP  •  %.1f m/s" % [player.health_component.max_health, player.base_speed]))
		player.free()
	lobby.free()
	squad.profile = {}
	net.disconnect_game()
	for id: String in SGCNetworkManager.CLASS_PROFILES:
		var player := player_scene.instantiate() as PlayerController3D
		player.class_id = id
		root.add_child(player)
		player.set_physics_process(false)
		var stats: Dictionary = SGCNetworkManager.CLASS_PROFILES[id]
		assert(player.squad_slot_id == -1 and player.current_weapon.weapon_id == stats.primary)
		assert(player.health_component.max_health == stats.health and player.base_speed == stats.speed)
		player.free()
	print("PASS deployment cards match actual squad loadouts; legacy class stat API remains intact")
	await preload("res://tests/support/finish.gd").success(self)
