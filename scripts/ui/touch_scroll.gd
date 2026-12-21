class_name TouchScroll
extends RefCounted
## Phone-style scrolling: lists scroll by swiping anywhere on them, with no scrollbar shown.
## Godot buttons and panels stop a drag from reaching the list behind them, so pass_drags()
## lets drags through (they still get their taps).


## Hides the scrollbar; swiping still scrolls.
static func setup(scroll: ScrollContainer) -> void:
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12


## Lets swipes that start on any button, panel or row under `node` scroll the list.
static func pass_drags(node: Node) -> void:
	for c in node.get_children():
		if c is Control and not c is ScrollContainer and not c is LineEdit:
			var ctl := c as Control
			if ctl.mouse_filter == Control.MOUSE_FILTER_STOP:
				ctl.mouse_filter = Control.MOUSE_FILTER_PASS
		pass_drags(c)
