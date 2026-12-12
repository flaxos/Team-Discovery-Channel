extends RefCounted
## A long planning page may scroll, but each control must remain reachable and clipped.
static func scroll_parent(control: Control) -> ScrollContainer:
	var parent := control.get_parent()
	while parent != null:
		if parent is ScrollContainer: return parent as ScrollContainer
		parent = parent.get_parent()
	return null

static func reveal(tree: SceneTree, control: Control) -> bool:
	var node: Node = control
	while node.get_parent() != null:
		var parent := node.get_parent()
		if parent is TabContainer:
			var tabs := parent as TabContainer
			var index := tabs.get_tab_idx_from_control(node as Control)
			if index >= 0: tabs.current_tab = index
		node = parent
	await tree.process_frame
	await tree.process_frame
	var scroll := scroll_parent(control)
	if scroll == null: return tree.root.get_visible_rect().encloses(control.get_global_rect())
	scroll.ensure_control_visible(control)
	await tree.process_frame
	await tree.process_frame
	return control.is_visible_in_tree() and scroll.clip_contents and tree.root.get_visible_rect().encloses(scroll.get_global_rect()) and scroll.get_global_rect().intersects(control.get_global_rect()) and control.size.x <= scroll.size.x + 1.0

static func clipped_above(control: Control, bottom: Control) -> bool:
	var scroll := scroll_parent(control)
	var rect := scroll.get_global_rect() if scroll != null else control.get_global_rect()
	return rect.end.y <= bottom.get_global_rect().position.y
