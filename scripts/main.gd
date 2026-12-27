extends Node2D
# Routes touches: menus first, then the farm. The mouse is emulated as touch.

var touches = {}
var owner_ui = false
var pinching = false

func _input(event):
	if event is InputEventScreenTouch:
		if event.pressed:
			touches[event.index] = event.position
			if touches.size() == 1:
				pinching = false
				owner_ui = S.ui.press(event.position)
				if not owner_ui:
					S.world.press(event.position)
			elif touches.size() == 2 and not owner_ui:
				pinching = true
				S.world.cancel()
		elif touches.has(event.index):
			touches.erase(event.index)
			if touches.is_empty():
				if owner_ui:
					S.ui.release(event.position)
				elif not pinching:
					S.world.release(event.position)
				owner_ui = false
				pinching = false
	elif event is InputEventScreenDrag:
		if not touches.has(event.index):
			return
		if pinching and touches.size() == 2:
			var k = touches.keys()
			var a = touches[k[0]]
			var b = touches[k[1]]
			touches[event.index] = event.position
			var a2 = touches[k[0]]
			var b2 = touches[k[1]]
			S.world.pinch((a + b) / 2.0, (a2 + b2) / 2.0, a2.distance_to(b2) / max(1.0, a.distance_to(b)))
			return
		var old = touches[event.index]
		touches[event.index] = event.position
		if touches.size() > 1 or pinching:
			return
		if owner_ui:
			S.ui.drag(event.position)
		else:
			S.world.drag(event.position, event.position - old)
	elif event is InputEventMouseButton:
		if event.pressed and S.ui.panel == "":
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				S.world.pinch(event.position, event.position, 1.1)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				S.world.pinch(event.position, event.position, 1.0 / 1.1)
	elif event is InputEventMagnifyGesture:
		if S.ui.panel == "":
			S.world.pinch(event.position, event.position, event.factor)
	elif event is InputEventKey:
		if event.pressed and event.keycode == KEY_ESCAPE:
			S.ui.back()

func _notification(what):
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if not S.ui.back():
			S.save_game()
			get_tree().quit()
