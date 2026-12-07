extends Marker3D
## Forwards proximity/aim interaction at C4Mount (nose bay) to the parent DeathGliderProp.
## Keeps DeathGliderProp approachable from the front nose even when PlayerController3D's
## 3.2m interaction radius is measured from the player to the nearest interactable point.

func interact(player: Node = null) -> void:
	var parent_glider := get_parent()
	if parent_glider != null and parent_glider.has_method(&"interact"):
		parent_glider.call(&"interact", player)
