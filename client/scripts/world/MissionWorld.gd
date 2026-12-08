class_name MissionWorld
extends RefCounted
## Finds the world an actor belongs to. A world is one self-contained place (the SGC, an
## offworld site) and two can be loaded side by side: docs/plans/gate-travel-split-worlds.md.
## An actor looks for its surroundings through these functions, never by searching the whole
## game: `get_tree().root.find_child("Players", ...)` returns whichever world loaded first.
##
## The functions do not name this class: a script that names its own class from a static
## function is never freed.
const GROUP := &"mission_world"
const FIND_CACHE_META := &"_world_find_cache"
const FIND_MISS_CACHE_META := &"_world_find_miss_cache"


## The nearest ancestor of `node` (or `node` itself) that is a world. Outside any world it
## is the top of the game, so a bare scene in a test behaves as it always did.
static func of(node: Node) -> Node:
	var at := node
	while at != null:
		if at.is_in_group(GROUP):
			return at
		at = at.get_parent()
	return node.get_tree().root if node != null and node.is_inside_tree() else null


## A node by name in the actor's own world. A world answers to "GateRoom" itself.
static func find(node: Node, wanted: String) -> Node:
	var world := of(node)
	if world == null:
		return null
	if wanted == "GateRoom" and world.is_in_group(GROUP):
		return world
	var direct := world.get_node_or_null(NodePath(wanted))
	if direct != null:
		return direct
	var cache: Dictionary
	if world.has_meta(FIND_CACHE_META):
		cache = world.get_meta(FIND_CACHE_META) as Dictionary
	else:
		cache = {}
		world.set_meta(FIND_CACHE_META, cache)
	var cached_ref := cache.get(wanted) as WeakRef
	if cached_ref != null:
		var cached := cached_ref.get_ref() as Node
		if cached != null and cached.is_inside_tree() and world.is_ancestor_of(cached) and str(cached.name) == wanted:
			return cached
		cache.erase(wanted)
	var miss_cache: Dictionary
	if world.has_meta(FIND_MISS_CACHE_META):
		miss_cache = world.get_meta(FIND_MISS_CACHE_META) as Dictionary
	else:
		miss_cache = {}
		world.set_meta(FIND_MISS_CACHE_META, miss_cache)
	var now_msec: int = Time.get_ticks_msec()
	var child_sig: int = world.get_child_count()
	var miss_entry: Variant = miss_cache.get(wanted)
	if miss_entry is Vector2i:
		var me := miss_entry as Vector2i
		if me.x == child_sig and now_msec < me.y:
			return null
	var found := world.find_child(wanted, true, false)
	if found != null:
		cache[wanted] = weakref(found)
		miss_cache.erase(wanted)
	else:
		miss_cache[wanted] = Vector2i(child_sig, now_msec + 500)
	return found


## The members of a group that an actor can meet: those in its own world and those in no
## world. With one world loaded that is every member, as before.
static func in_group(node: Node, group: StringName) -> Array[Node]:
	var found: Array[Node] = []
	if node == null or not node.is_inside_tree():
		return found
	var members := node.get_tree().get_nodes_in_group(group)
	var mine := of(node)
	if node.get_tree().get_nodes_in_group(GROUP).size() < 2 or not mine.is_in_group(GROUP):
		found.assign(members)
		return found
	for member in members:
		var theirs := of(member)
		if theirs == mine or not theirs.is_in_group(GROUP):
			found.append(member)
	return found


## A point in the game's space as a `position` under `parent`. A world can stand far from
## the origin, so a node spawned into one must not be given a game position as its own.
static func local(parent: Node, point: Vector3) -> Vector3:
	var space := parent as Node3D
	return space.to_local(point) if space != null and space.is_inside_tree() else point


static func first_in_group(node: Node, group: StringName) -> Node:
	var members := in_group(node, group)
	return null if members.is_empty() else members[0]


## Whether this peer draws and hears the actor's world. Sound that has no position asks.
static func presented(node: Node) -> bool:
	var world := of(node)
	return world == null or not world.is_in_group(GROUP) or bool(world.get(&"is_presented"))


static func combat_ended(node: Node) -> bool:
	var world := of(node)
	return world != null and world.is_in_group(GROUP) and int(world.get(&"mission_result")) >= 0


## Owning world (or SceneTree root fallback) for ephemeral combat VFX/tracers so retry/unload frees them cleanly.
static func fx_parent(node: Node) -> Node:
	if node == null or not node.is_inside_tree():
		return null
	var world := of(node)
	return world if world != null else node.get_tree().root
