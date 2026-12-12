extends Node
## Retire replicated actors while their MultiplayerSpawners still exist.
## Godot 4.4.1 release templates report invalid disconnects if a spawner exits
## with tracked nodes. This guard runs first during world teardown.
var armed := true

func _exit_tree() -> void:
	if not armed: return
	var world := get_parent()
	for child: Node in world.get_children():
		if not child is MultiplayerSpawner: continue
		var container := child.get_node_or_null(child.spawn_path)
		if container == null or container == world or container.get_parent() != world: continue
		for actor: Node in container.get_children(): actor.free()
