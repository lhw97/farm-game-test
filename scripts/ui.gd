extends Node2D
# HUD and menus. Everything is redrawn each frame and registers its own tap areas.

const D = preload("res://scripts/data.gd")
const CREAM = Color("#fff4d6")
const PAPER = Color("#fffcf0")
const WOOD = Color("#9a6538")
const DARK = Color("#5a3418")
const GREEN = Color("#6cb93f")
const GOLD = Color("#f2ab27")
const RED = Color("#dd5145")
const GREY = Color("#b9ad98")
const NAMES = ["Mia", "Omar", "Wei", "Priya", "Leo", "Hana", "Tom", "Aisha", "Ben", "Lucia", "Kofi", "Ines"]

var panel = ""
var obj = null
var tray = null
var hits = []
var down = null
var down_pos = Vector2.ZERO
var seed_drag = ""
var seed_pos = Vector2.ZERO
var seed_out = false
var store_tab = "silo"
var store_sel = ""
var shop_tab = "farm"
var order_tab = "a"
var item_page = 0
var keep_sel = ""
var pick_slot = -1
var pick_item = ""
var pick_n = 1
var pick_mode = 1
var tip = null
var tip_until = 0.0
var msg = ""
var msg_until = 0.0
var flies = []
var level_show = false
var level_at = 0.0
var opened_at = 0.0
var clock = 0.0
var font = null
var boxes = {}
var slide = ""
var slide_val = 0.0
var menu_org = Vector2.ZERO
var menu_zoom = 1.0

func _ready():
	S.ui = self
	font = load("res://fonts/Poppins-Bold.ttf")

func _process(delta):
	clock += delta
	S.fit_screen()
	queue_redraw()

func view():
	return get_viewport_rect().size

func tall():
	return view().y > view().x

func pad():
	# Keeps the HUD clear of notches on phones.
	var m = 16.0
	if OS.has_feature("mobile"):
		var win = Vector2(DisplayServer.window_get_size())
		var safe = DisplayServer.get_display_safe_area()
		if win.x > 0.0:
			var k = view().x / win.x
			m = max(m, max(safe.position.x, win.x - safe.end.x) * k)
	return min(m, 90.0)

func safe_y(bottom):
	if not OS.has_feature("mobile"):
		return 0.0
	var win = Vector2(DisplayServer.window_get_size())
	var safe = DisplayServer.get_display_safe_area()
	var gap = float(safe.position.y)
	if bottom:
		gap = win.y - safe.end.y
	return clampf(gap * view().y / max(1.0, win.y), 0.0, 90.0)

# ---------- state ----------

func open(id, o = null):
	item_page = 0
	panel = id
	obj = o
	tray = null
	tip = null
	pick_slot = -1
	store_sel = ""
	opened_at = clock
	S.sfx("tap")

func close():
	panel = ""
	obj = null
	pick_slot = -1

func reset():
	S.world.place_cancel()
	S.world.cancel()
	close()
	tray = null
	tip = null
	down = null
	seed_drag = ""

func back():
	if level_show:
		level_show = false
	elif S.world.placing != null:
		S.world.place_cancel()
	elif pick_slot >= 0:
		pick_slot = -1
	elif panel != "":
		close()
	elif tray != null:
		tray = null
	else:
		return false
	return true

func open_tray(o):
	tray = o
	tip = null

func show_tip(o):
	tip = o
	tip_until = clock + 3.0

func toast(s):
	msg = s
	msg_until = clock + 2.2

func level_up():
	level_show = true
	level_at = clock

func fly(ic, src, to, n):
	for i in range(min(n, 5)):
		if flies.size() < 40:
			flies.append({"icon": ic, "a": src + Vector2(randf_range(-26, 26), randf_range(-20, 20)), "to": to, "t": clock + i * 0.07})

func fly_target(to):
	var v = view()
	if to == "coin":
		return Vector2(v.x - pad() - 170, 42.0 + safe_y(false))
	return Vector2(v.x - pad() - 48, v.y - 62.0 - safe_y(true))

# ---------- touch ----------

func hit_at(p):
	for i in range(hits.size() - 1, -1, -1):
		if hits[i]["r"].has_point(p):
			return hits[i]
	return null

func press(p):
	down = hit_at(p)
	down_pos = p
	if down == null:
		return false
	if down["id"] == "seed":
		seed_drag = down["arg"]
		seed_pos = p
		seed_out = false
	elif down["id"] == "slide":
		slide = down["arg"]
		move_slide(p)
	return true

func drag(p):
	if slide != "":
		move_slide(p)
		return
	if seed_drag == "":
		return
	var old = seed_pos
	seed_pos = p
	if p.y < tray_rect().position.y:
		seed_out = true
	if seed_out:
		var steps = 1 + int(old.distance_to(p) / 24.0)
		for i in range(steps):
			var o = S.world.field_at(old.lerp(p, (i + 1.0) / steps))
			if o != null and o["crop"] == "":
				if not S.world.sow(o, seed_drag):
					seed_drag = ""
					return

func release(p):
	var h = down
	down = null
	if h == null:
		return
	if h["id"] == "slide":
		S.d[slide] = slide_val
		slide = ""
		S.touch()
		S.sfx("pop")
		return
	if h["id"] == "seed":
		var crop = seed_drag
		seed_drag = ""
		if not seed_out and crop != "" and tray != null and h["r"].has_point(p):
			S.world.sow(tray, crop)
		if tray != null and tray["crop"] != "":
			tray = S.world.next_empty(tray)
		return
	if h["r"].has_point(p):
		act(h["id"], h["arg"], h["r"].get_center())

func act(id, arg, at):
	if id == "none":
		return
	if id == "close":
		S.sfx("tap")
		close()
	elif id == "open" and arg == "chat":
		S.sfx("tap")
		Net.open_chat()
	elif id == "open":
		open(arg)
	elif id == "mute":
		if S.volume() > 0.0:
			S.d["vol"] = 0.0
		else:
			S.d["vol"] = 0.8
		S.touch()
		S.sfx("tap")
	elif id == "goal":
		var got = S.run("goal", [S.d["goal"]])
		if got > 0:
			S.sfx("coin")
			fly("u_coin", at, "coin", 5)
	elif id == "level_ok":
		level_show = false
		S.sfx("tap")
	elif id == "place_ok":
		S.world.place_confirm()
	elif id == "place_no":
		S.world.place_cancel()
	elif id == "shop_tab":
		shop_tab = arg
		S.sfx("tap")
	elif id == "buy":
		if S.d["coins"] < S.cost_of(arg):
			S.sfx("no")
			toast("Not enough coins")
		elif S.world.begin_new(arg):
			close()
			S.sfx("tap")
	elif id == "store_tab":
		store_tab = arg
		store_sel = ""
		item_page = 0
		S.sfx("tap")
	elif id == "store_sel":
		store_sel = arg
		S.sfx("tap")
	elif id == "store_sell":
		var n = min(arg, S.have(store_sel))
		if n > 0:
			S.run("sell", [store_sel, n])
			S.sfx("coin")
			if S.have(store_sel) == 0:
				store_sel = ""
	elif id == "store_up":
		if S.run("cap", [store_tab, S.d["cap"][store_tab]]):
			S.sfx("build")
	elif id == "make":
		if S.run("make", [obj["id"], arg]):
			S.sfx("pop")
		else:
			S.sfx("no")
			if obj["q"].size() >= obj["slots"]:
				toast("The queue is full")
			else:
				toast("Not enough ingredients")
	elif id == "item_page":
		item_page += 1
		S.sfx("tap")
	elif id == "replant":
		if S.run("replant", [obj["id"]]):
			S.sfx("plant")
			S.world.pop(obj)
			close()
	elif id == "clear":
		if S.run("clear", [obj["id"]]):
			S.sfx("tap")
			close()
	elif id == "land":
		if S.run("land", [S.d["land"]]):
			S.sfx("level")
			close()
			S.world.cam_to = S.world.iso(3.0 - S.edge(), 3.0 - S.edge())
			toast("Your land is bigger now")
	elif id == "upgrade":
		S.sfx("tap")
		panel = "upgrade"
		opened_at = clock
	elif id == "reset_open":
		panel = "reset"
		S.sfx("tap")
	elif id == "reset_back":
		panel = "upgrade"
		S.sfx("tap")
	elif id == "reset":
		if S.run("reset", [obj["id"], arg]):
			panel = "upgrade"
			S.sfx("build")
	elif id == "refund":
		if S.run("refund", [obj["id"], arg]):
			panel = "upgrade"
			S.sfx("coin")
	elif id == "up_back":
		S.sfx("tap")
		panel = S.info(obj)["k"]
		opened_at = clock
	elif id == "level_up":
		if S.run("level", [obj["id"], obj["lv"]]):
			S.sfx("coin")
	elif id == "spend":
		if S.run("spend", [obj["id"], arg, obj["up"][arg]]):
			S.sfx("build")
			S.world.pop(obj)
	elif id == "slot":
		if S.run("slot", [obj["id"], obj["slots"]]):
			S.sfx("build")
	elif id == "collect":
		var got = S.run("made", [obj["id"]])
		if got.size() > 0:
			S.sfx("pop")
			for g in got:
				fly("i_" + g, at, "store", S.out_of(obj, g))
		elif S.made(obj) > 0:
			S.world.full(S.first_made(obj))
	elif id == "animal":
		if S.run("animal", [obj["id"], obj["an"].size()]):
			S.sfx("build")
	elif id == "feed":
		if S.run("feed", [obj["id"]]) > 0:
			S.sfx("plant")
		else:
			S.sfx("no")
			toast("Make " + D.ITEMS[S.info(obj)["feed"]]["n"].to_lower() + " at the Feed mill")
	elif id == "send":
		var pay = S.d["orders"][arg]["coins"]
		if S.run("send", [arg, S.d["orders"][arg]["id"]]):
			S.sfx("coin")
			fly("u_coin", at, "coin", 5)
			S.world.truck_at = S.world.clock
			toast("Order sent for " + str(pay) + " coins")
		else:
			S.sfx("no")
	elif id == "order_tab":
		order_tab = arg
		S.sfx("tap")
	elif id == "more_orders":
		if S.run("more_orders", [S.d["orders"].size()]):
			S.sfx("build")
	elif id == "sp_open":
		order_tab = "s"
		open("orders")
	elif id == "sp_start":
		if S.run("sp_start", [arg]):
			S.sfx("level")
	elif id == "sp_more":
		if S.run("sp_more", [S.d["specials"].size()]):
			S.sfx("build")
	elif id == "sp_fast":
		if S.run("sp_fast", [S.d["sp_fast"]]):
			S.sfx("build")
	elif id == "sp_new":
		S.run("sp_new", [arg])
		S.sfx("tap")
	elif id == "sp_send":
		var prize = S.d["specials"][S.special_by(arg)]["coins"]
		if S.run("sp_send", [arg]):
			S.sfx("level")
			fly("u_coin", at, "coin", 5)
			fly("u_coin", at, "coin", 5)
			S.world.truck_at = S.world.clock
			toast("Special order done! " + str(prize) + " coins")
		else:
			S.sfx("no")
	elif id == "drop":
		S.run("drop", [arg, S.d["orders"][arg]["id"]])
		S.sfx("tap")
	elif id == "pick":
		pick_slot = arg
		pick_item = ""
		item_page = 0
		S.sfx("tap")
	elif id == "pick_item":
		pick_item = arg
		pick_n = min(10, S.have(arg))
		S.sfx("tap")
	elif id == "pick_n":
		pick_n = clampi(pick_n + arg, 1, min(S.stand_max(), S.have(pick_item)))
		S.sfx("tap")
	elif id == "pick_set":
		pick_n = arg
		S.sfx("tap")
	elif id == "pick_mode":
		pick_mode = arg
		S.sfx("tap")
	elif id == "pick_back":
		pick_slot = -1
		S.sfx("tap")
	elif id == "pick_ok":
		if S.run("list", [pick_slot, pick_item, pick_n, sale_price(), sale_time()]):
			S.sfx("build")
			pick_slot = -1
		else:
			S.sfx("no")
			toast("That place or item was just used")
	elif id == "more_stand":
		if S.run("more_stand", [S.d["stand"].size()]):
			S.sfx("build")
	elif id == "farmer":
		S.run("farmer", arg)
		S.helper_wait = 0.5
		S.sfx("tap")
	elif id == "aide":
		if S.run("aide", [obj["id"]]):
			S.sfx("level")
			S.world.pop(obj)
	elif id == "shift":
		if S.run("shift", arg):
			S.sfx("coin")
			S.helper_wait = 0.5
	elif id == "pause" or id == "resume":
		S.run(id, [arg])
		S.sfx("tap")
	elif id == "hire":
		if S.run("hire"):
			S.sfx("level")
	elif id == "clerk_set":
		S.run("clerk_set", arg)
		S.sfx("tap")
	elif id == "keep_sel":
		keep_sel = arg
		S.sfx("tap")
	elif id == "keep":
		S.run("keep", [keep_sel, arg])
		# Time to finish choosing before the next sale.
		S.helper_wait = D.HELPERS["gap"]
		S.sfx("tap")
	elif id == "sale":
		if S.run("sale", [arg, S.d["stand"][arg].get("k", "")]):
			S.sfx("coin")
			fly("u_coin", at, "coin", 5)
	elif id == "co_login":
		S.sfx("tap")
		Net.start_login()
	elif id == "co_out":
		S.sfx("tap")
		Net.sign_out()
	elif id == "co_new":
		S.sfx("tap")
		Net.start_create()
	elif id == "co_retry":
		S.sfx("tap")
		Net.wait = 0.0

func sale_price():
	return S.sale_price(pick_item, pick_n, pick_mode)

func sale_time():
	return S.sale_secs(pick_n, pick_mode)

# ---------- drawing helpers ----------

func add_hit(r, id, arg = null):
	hits.append({"r": Rect2(menu_org + r.position * menu_zoom, r.size * menu_zoom), "id": id, "arg": arg})

func held_on(id, arg):
	return down != null and down["id"] == id and down["arg"] == arg

func box(r, col, rad = 16, border = null, bw = 0, shadow = false):
	var key = str(col) + str(rad) + str(border) + str(bw) + str(shadow)
	if not boxes.has(key):
		var b = StyleBoxFlat.new()
		b.bg_color = col
		b.set_corner_radius_all(rad)
		if border != null:
			b.border_color = border
			b.set_border_width_all(bw)
		if shadow:
			b.shadow_color = Color(0.2, 0.1, 0, 0.3)
			b.shadow_size = 8
			b.shadow_offset = Vector2(0, 5)
		boxes[key] = b
	draw_style_box(boxes[key], r)

func text_w(s, size):
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x

func text(s, p, size = 22, col = DARK, align = 0, line = null):
	# align: 0 left, 1 centre, 2 right. p.y is the vertical middle of the text.
	var x = p.x
	if align == 1:
		x -= text_w(s, size) / 2.0
	elif align == 2:
		x -= text_w(s, size)
	var at = Vector2(x, p.y + size * 0.35)
	if line != null:
		draw_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 8, line)
	draw_string(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

func text_fit(s, p, size, max_w, col = DARK, align = 0):
	while size > 14 and text_w(s, size) > max_w:
		size -= 1
	text(s, p, size, col, align)

func icon(id, c, size, col = Color.WHITE):
	var t = S.tex(id)
	var s = t.get_size()
	var k = size / max(s.x, s.y)
	draw_texture_rect(t, Rect2(c - s * k / 2.0, s * k), false, col)

func button(id, arg, r, label, col = GREEN, on = true, ic = ""):
	var c = col
	if not on:
		c = GREY
	var push = 0.0
	if held_on(id, arg) and on:
		push = 4.0
	box(Rect2(r.position + Vector2(0, 5), r.size), c.darkened(0.35), 16)
	var f = Rect2(r.position + Vector2(0, push), r.size)
	box(f, c, 16, c.lightened(0.25), 3)
	var size = 24
	var mid = f.get_center()
	var w = text_w(label, size)
	if ic != "":
		w += 38.0
	while w > r.size.x - 16.0 and size > 15:
		size -= 1
		w = text_w(label, size)
		if ic != "":
			w += 38.0
	var x = mid.x - w / 2.0
	if ic != "":
		icon(ic, Vector2(x + 16.0, mid.y), 32.0)
		x += 38.0
	text(label, Vector2(x, mid.y), size, Color.WHITE, 0, c.darkened(0.45))
	if on:
		add_hit(r, id, arg)

func bar(r, f, col):
	box(r, Color("#e3d3ae"), int(r.size.y / 2.0), DARK, 3)
	var w = (r.size.x - 6.0) * clampf(f, 0.0, 1.0)
	if w > 4.0:
		box(Rect2(r.position + Vector2(3, 3), Vector2(max(w, r.size.y - 6.0), r.size.y - 6.0)), col, int(r.size.y / 2.0) - 3)

func fmt(sec):
	var s = max(0, int(ceil(sec)))
	if s < 60:
		return str(s) + "s"
	if s % 60 == 0:
		return str(int(s / 60)) + "m"
	return str(int(s / 60)) + "m " + str(s % 60) + "s"

func frame(title, w = 1080.0, h = 620.0):
	var v = view()
	draw_rect(Rect2(Vector2.ZERO, v), Color(0.16, 0.1, 0.03, 0.5))
	add_hit(Rect2(Vector2.ZERO, v), "close")
	var pop = 1.0 - pow(1.0 - clampf((clock - opened_at) / 0.16, 0.0, 1.0), 3.0)
	# Shrinks a menu that would not fit the screen.
	menu_zoom = min(1.0, min((v.x - 16.0) / w, (v.y - 16.0) / h))
	menu_org = (v - Vector2(w, h) * menu_zoom) / 2.0
	draw_set_transform(menu_org, 0.0, Vector2(menu_zoom, menu_zoom))
	var r = Rect2(0, (1.0 - pop) * 40.0, w, h)
	add_hit(r, "none")
	box(r, CREAM, 28, WOOD, 8, true)
	box(Rect2(r.position + Vector2(8, 8), Vector2(w - 16.0, 62)), WOOD, 20)
	text(title, r.position + Vector2(34, 38), 32, Color.WHITE, 0, DARK)
	var c = Rect2(r.end.x - 78.0, r.position.y + 7.0, 64, 64)
	box(c, RED, 32, Color.WHITE, 4)
	icon("u_close", c.get_center(), 38)
	add_hit(c.grow(8), "close")
	return Rect2(r.position + Vector2(28, 84), Vector2(w - 56.0, h - 108.0))

func end_menu():
	menu_org = Vector2.ZERO
	menu_zoom = 1.0
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# Wide in landscape, narrow with the given height in portrait.
func big_frame(title, tall_h):
	if tall():
		return frame(title, 734.0, tall_h)
	return frame(title)

func tab(id, arg, r, label, on):
	if on:
		box(r, GOLD, 16, Color.WHITE, 3)
		text(label, r.get_center(), 24, Color.WHITE, 1, Color("#8a5a10"))
	else:
		box(r, Color("#ead9b0"), 16)
		text(label, r.get_center(), 24, DARK, 1)
		add_hit(r, id, arg)

# ---------- main draw ----------

func _draw():
	hits = []
	if S.world.placing != null:
		draw_placing()
	else:
		draw_hud()
		if tip != null and panel == "":
			draw_tip()
		if tray != null and panel == "":
			draw_tray()
	if panel == "shop":
		draw_shop()
	elif panel == "store":
		draw_store()
	elif panel == "orders":
		draw_orders()
	elif panel == "stand":
		draw_stand()
	elif panel == "make":
		draw_make()
	elif panel == "pen":
		draw_pen()
	elif panel == "upgrade":
		draw_upgrade()
	elif panel == "reset":
		draw_reset()
	elif panel == "tree":
		draw_stump()
	elif panel == "hut":
		draw_hut()
	elif panel == "clerk":
		draw_clerk()
	elif panel == "settings":
		draw_settings()
	elif panel == "coop":
		draw_coop()
	end_menu()
	draw_flies()
	if level_show:
		draw_level()
	if clock < msg_until and not level_show:
		var size = 24
		while size > 14 and text_w(msg, size) > view().x - 90.0:
			size -= 1
		var w = text_w(msg, size) + 56.0
		var y = 172.0 + safe_y(false)
		y += 52.0 * S.specials_in("run")
		if panel != "":
			y = 14.0 + safe_y(false)
		var r = Rect2((view().x - w) / 2.0, y, w, 54)
		box(r, DARK, 27, Color("#ffe9b0"), 3, true)
		text(msg, r.get_center(), size, Color("#fff4d6"), 1)

func round_button(c, ic, arg, label, badge = 0):
	var r = Rect2(c - Vector2(44, 44), Vector2(88, 88))
	var push = 0.0
	if held_on("open", arg):
		push = 4.0
	box(Rect2(r.position + Vector2(0, 5), r.size), DARK, 26)
	box(Rect2(r.position + Vector2(0, push), r.size), Color("#ffe9b8"), 26, WOOD, 5)
	icon(ic, c + Vector2(0, push - 6.0), 56)
	text(label, c + Vector2(0, 32.0 + push), 20, Color.WHITE, 1, DARK)
	if badge > 0:
		draw_circle(c + Vector2(38, -38), 18, Color.WHITE)
		draw_circle(c + Vector2(38, -38), 15, RED)
		text(str(badge), c + Vector2(38, -38), 20, Color.WHITE, 1)
	add_hit(r.grow(6), "open", arg)

func draw_hud():
	var v = view()
	var m = pad()
	var t = safe_y(false)
	var by = v.y - 62.0 - safe_y(true)
	bar(Rect2(m + 40, t + 26, 210, 32), float(S.d["xp"]) / S.xp_need(), Color("#58bdf2"))
	text(str(S.d["xp"]) + " / " + str(S.xp_need()), Vector2(m + 158, t + 42), 20, DARK, 1)
	icon("u_star", Vector2(m + 38, t + 42), 78)
	text(str(S.d["level"]), Vector2(m + 38, t + 45), 28, Color.WHITE, 1, Color("#1c5f8c"))
	box(Rect2(v.x - m - 196, t + 20, 196, 44), CREAM, 22, WOOD, 4)
	text(str(S.d["coins"]), Vector2(v.x - m - 18, t + 42), 26, DARK, 2)
	icon("u_coin", Vector2(v.x - m - 188, t + 42), 58)
	var sr = Rect2(v.x - m - 294, t + 14, 56, 56)
	if v.x < 640.0:
		sr = Rect2(v.x - m - 56, t + 84, 56, 56)
	box(sr, Color("#ffe9b8"), 18, WOOD, 4)
	icon("u_gear", sr.get_center(), 42)
	add_hit(sr.grow(8), "open", "settings")
	if Net.code != "":
		var chip = Rect2(v.x - m - 136, t + 76, 136, 42)
		if v.x < 640.0:
			chip.position.y += 72.0
		box(chip, CREAM, 21, WOOD, 4)
		var dot = GREY
		var word = "Offline"
		if Net.online:
			dot = GREEN
			word = "Shared"
		elif Net.outdated:
			word = "Update"
		elif Net.refresh == "":
			word = "Sign in"
		draw_circle(chip.position + Vector2(24, 21), 8.0, dot)
		text(word, chip.position + Vector2(40, 21), 20)
		add_hit(chip, "open", "coop")
		for f in Net.friends:
			var fw = text_w(f, 20) + 58.0
			chip = Rect2(v.x - m - fw, chip.position.y + 48.0, fw, 42)
			box(chip, Color("#f1ffd9"), 21, GREEN, 4)
			draw_circle(chip.position + Vector2(24, 21), 8.0 + sin(clock * 4.0), GREEN)
			text(f, chip.position + Vector2(40, 21), 20)
			add_hit(chip, "open", "coop")
	var g = S.goal()
	if g != null:
		var val = min(S.goal_value(), g[2])
		var done = val >= g[2]
		var w = max(230.0, text_w(g[0], 20) + 34.0)
		var r = Rect2(m, t + 88, w, 72)
		if done:
			r.position.y += sin(clock * 5.0) * 2.0
			box(r, GREEN, 18, Color.WHITE, 4)
			text("Goal done!", r.position + Vector2(18, 23), 20, Color.WHITE)
			icon("u_coin", r.position + Vector2(32, 50), 28)
			text("Collect " + str(g[3]), r.position + Vector2(54, 51), 20, Color.WHITE)
			add_hit(r, "goal")
		else:
			box(r, CREAM, 18, WOOD, 4)
			text(g[0], r.position + Vector2(17, 23), 20)
			bar(Rect2(r.position + Vector2(16, 42), Vector2(w - 110.0, 18)), float(val) / g[2], GREEN)
			text(str(val) + "/" + str(g[2]), r.position + Vector2(w - 16.0, 51), 20, DARK, 2)
	var py = t + 168.0
	for sp in S.d["specials"]:
		if S.special_state(sp) != "run":
			continue
		var left = sp["end"] - S.now()
		var pill = Rect2(m, py, 190, 46)
		py += 52.0
		var tone = CREAM
		if S.has_all(sp["need"]):
			tone = Color("#d9f2c4")
		elif left < 60.0:
			tone = Color("#ffd9d2")
		box(pill, tone, 23, GOLD, 4)
		icon("u_goldstar", pill.position + Vector2(26, 23), 32)
		text(fmt(left), pill.position + Vector2(50, 23), 22)
		add_hit(pill, "sp_open")
	if tray == null:
		round_button(Vector2(m + 48, by), "u_shop", "shop", "Shop")
		round_button(Vector2(v.x - m - 48, by), "u_store", "store", "Storage")
		round_button(Vector2(v.x - m - 158, by), "u_orders", "orders", "Orders", S.orders_ready() + S.specials_in("offer"))
		if Net.code == Net.HOME:
			round_button(Vector2(v.x - m - 48, by - 112.0), "u_chat", "chat", "Chat", Net.unread)

func tray_list():
	var list = []
	for id in D.CROPS:
		if D.CROPS[id]["l"] <= S.d["level"] + 1:
			list.append(id)
	return list

func tray_cols():
	return min(tray_list().size(), max(1, int((view().x - 40.0) / 118.0)))

func tray_rect():
	var v = view()
	var cols = tray_cols()
	var w = cols * 118.0 + 24.0
	var h = 24.0 + 126.0 * ceil(tray_list().size() / float(cols))
	return Rect2((v.x - w) / 2.0, v.y - 12.0 - h - safe_y(true), w, h)

func draw_tray():
	var v = view()
	var list = tray_list()
	var cols = tray_cols()
	var r = tray_rect()
	var at = S.world.to_screen(S.world.center_of(tray))
	draw_arc(at, 40.0 + sin(clock * 5.0) * 3.0, 0, TAU, 32, Color(1, 1, 0.8, 0.9), 5.0)
	box(r, CREAM, 24, WOOD, 6, true)
	add_hit(r.grow(6), "none")
	text("Drag over your fields to plant", Vector2(v.x / 2.0, r.position.y - 20.0), 22, Color.WHITE, 1, DARK)
	for i in range(list.size()):
		var id = list[i]
		var c = Rect2(r.position + Vector2(12.0 + (i % cols) * 118.0, 12.0 + int(i / cols) * 126.0), Vector2(118, 126))
		var mid = c.get_center()
		var open_now = S.unlocked(D.CROPS[id]["l"])
		if open_now:
			if seed_drag != id:
				icon("i_" + id, mid + Vector2(0, -24), 66)
			text(D.ITEMS[id]["n"], mid + Vector2(0, 20), 18, DARK, 1)
			var cost = D.CROPS[id]["c"]
			var secs = fmt(D.CROPS[id]["t"])
			if cost > 0:
				icon("u_coin", mid + Vector2(-45, 45), 20)
				text(str(cost), mid + Vector2(-33, 45), 18, Color("#8a5a10"))
				text(secs, mid + Vector2(54, 45), 17, Color("#8a5a10"), 2)
			else:
				text("Free  " + secs, mid + Vector2(0, 45), 18, Color("#8a5a10"), 1)
			add_hit(c, "seed", id)
		else:
			icon("i_" + id, mid + Vector2(0, -24), 66, Color(0.3, 0.2, 0.1, 0.35))
			icon("u_lock", mid + Vector2(0, -20), 40)
			text("Level " + str(D.CROPS[id]["l"]), mid + Vector2(0, 32), 18, DARK, 1)
	if seed_drag != "":
		icon("i_" + seed_drag, seed_pos + Vector2(0, -34), 84)

# Icon, seconds left, full time and a second line for a growing thing.
func tip_info(o):
	var i = S.info(o)
	if i["k"] == "tree":
		var n = o["left"]
		var words = str(n) + " harvests left"
		if n == 1:
			words = "Last harvest"
		return ["i_" + i["give"], o["end"] - S.now(), i["t"], words]
	if i["k"] == "hive":
		return ["i_honey", o["end"] - S.now(), S.hive_time(o), "Flower beds near: " + str(S.flowers_near(o)) + "/5"]
	return ["i_" + o["crop"], o["end"] - S.now(), D.CROPS[o["crop"]]["t"], ""]

func draw_tip():
	var gone = clock > tip_until
	if tip["t"] == "field" and tip["crop"] == "":
		gone = true
	if tip.get("left", 1) <= 0:
		gone = true
	if gone:
		tip = null
		return
	var f = tip_info(tip)
	var high = 80.0
	var up = 92.0
	if f[3] != "":
		high = 112.0
		up = 150.0
		if S.info(tip)["k"] == "tree":
			up = 100.0 + 140.0 * S.world.zoom
	var wide = max(210.0, text_w(f[3], 18) + 36.0)
	var at = S.world.to_screen(S.world.center_of(tip)) + Vector2(0, -up)
	var r = Rect2(at - Vector2(wide / 2.0, 40), Vector2(wide, high))
	box(r, CREAM, 18, WOOD, 4, true)
	icon(f[0], r.position + Vector2(40, 40), 54)
	var line = "Ready!"
	if f[1] > 0.0:
		line = fmt(f[1])
	text(line, r.position + Vector2(76, 26), 22)
	bar(Rect2(r.position + Vector2(76, 44), Vector2(wide - 94.0, 20)), 1.0 - f[1] / f[2], GREEN)
	if f[3] != "":
		text(f[3], r.position + Vector2(wide / 2.0, 90), 18, Color("#8a5a10"), 1)

func draw_placing():
	var v = view()
	var p = S.world.placing
	var line = "Drag to move"
	if p["new"]:
		line = "Place your " + S.info(p["o"])["n"].to_lower()
	text(line, Vector2(v.x / 2.0, 44.0 + safe_y(false)), 30, Color.WHITE, 1, DARK)
	button("place_no", null, Rect2(v.x / 2.0 - 170, v.y - 104.0 - safe_y(true), 150, 76), "Cancel", RED)
	var label = "Done"
	var ic = "u_check"
	if p["new"]:
		label = str(S.world.place_cost())
		ic = "u_coin"
	button("place_ok", null, Rect2(v.x / 2.0 + 20, v.y - 104.0 - safe_y(true), 150, 76), label, GREEN, S.world.place_ok(), ic)

func draw_flies():
	var keep = []
	for f in flies:
		var t = (clock - f["t"]) / 0.65
		if t >= 1.0:
			continue
		keep.append(f)
		if t > 0.0:
			var b = fly_target(f["to"])
			var p = f["a"].lerp(b, t * t) + Vector2(0, -sin(t * PI) * 90.0)
			icon(f["icon"], p, 54.0 - t * 14.0)
	flies = keep

func draw_level():
	var v = view()
	draw_rect(Rect2(Vector2.ZERO, v), Color(0.16, 0.1, 0.03, 0.6))
	add_hit(Rect2(Vector2.ZERO, v), "none")
	var list = S.unlocks_at(S.d["level"])
	var n = min(list.size(), 8)
	var cols = max(1, n)
	if tall():
		cols = min(cols, 4)
	var rows = max(1.0, ceil(n / float(cols)))
	var w = max(560.0, cols * 126.0 + 60.0)
	var h = 370.0 + (rows - 1.0) * 126.0
	menu_zoom = min(1.0, min((v.x - 16.0) / w, (v.y - 16.0) / (h + 130.0)))
	menu_org = (v - Vector2(w, h - 110.0) * menu_zoom) / 2.0
	draw_set_transform(menu_org, 0.0, Vector2(menu_zoom, menu_zoom))
	var c = Vector2(w / 2.0, 0)
	for i in range(12):
		var a = i * TAU / 12.0 + clock * 0.25
		draw_colored_polygon(PackedVector2Array([c, c + Vector2.from_angle(a) * 2400.0, c + Vector2.from_angle(a + 0.24) * 2400.0]), Color(1, 0.9, 0.5, 0.13))
	box(Rect2(0, 0, w, h), CREAM, 28, WOOD, 8, true)
	var k = 1.0 + 0.5 * max(0.0, 1.0 - (clock - level_at) * 4.0)
	icon("u_goldstar", c + Vector2(0, -30), 190.0 * k)
	text(str(S.d["level"]), c + Vector2(0, -20), 64, Color.WHITE, 1, Color("#9a6408"))
	text("Level up!", c + Vector2(0, 102), 36, DARK, 1)
	if n == 0:
		if S.d["level"] > D.FIELDS["boost_level"]:
			text("5 more fields and bigger orders", c + Vector2(0, 192), 24, DARK, 1)
		elif S.d["level"] == D.FIELDS["boost_level"]:
			text("From now on, 5 new fields every level", c + Vector2(0, 192), 24, DARK, 1)
		else:
			text("More field space and bigger orders", c + Vector2(0, 192), 24, DARK, 1)
	else:
		text("New on your farm", c + Vector2(0, 138), 22, Color("#8a5a10"), 1)
		for i in range(n):
			var row = int(i / cols)
			var here = min(cols, n - row * cols)
			var at = c + Vector2((i % cols - (here - 1) / 2.0) * 126.0, 200.0 + row * 126.0)
			icon(list[i][0], at, 80)
			text_fit(list[i][1], at + Vector2(0, 56), 18, 118.0, DARK, 1)
	button("level_ok", null, Rect2(c.x - 90.0, h - 84.0, 180, 62), "Great")
	end_menu()

# ---------- menus ----------

func move_slide(p):
	for h in hits:
		if h["id"] == "slide" and h["arg"] == slide:
			var edge = 20.0 * menu_fit(h["r"])
			var f = clampf((p.x - h["r"].position.x - edge) / (h["r"].size.x - edge * 2.0), 0.0, 1.0)
			if slide == "ui":
				slide_val = snappedf(0.7 + f * 0.7, 0.05)
			else:
				slide_val = snappedf(f, 0.05)

func menu_fit(r):
	return r.size.y / 72.0

func slider(id, r, val, low, high):
	var v = val
	if slide == id:
		v = slide_val
	var f = (v - low) / (high - low)
	var mid = r.get_center().y
	bar(Rect2(r.position.x, mid - 12.0, r.size.x, 24), f, GOLD)
	var c = Vector2(r.position.x + f * r.size.x, mid)
	draw_circle(c, 25.0, DARK)
	draw_circle(c, 21.0, Color.WHITE)
	draw_circle(c, 13.0, GOLD)
	add_hit(Rect2(r.position.x - 20.0, mid - 36.0, r.size.x + 40.0, 72), "slide", id)
	return str(int(round(v * 100.0))) + "%"

func draw_coop():
	var r = frame("Play together", 660.0, 440.0)
	var c = r.position + Vector2(r.size.x / 2.0, 0)
	var wide = Vector2(420, 66)
	var soft = Color("#8a5a10")
	if Net.leaving > 0.0:
		text("Opening Google...", c + Vector2(0, 150), 28, DARK, 1)
		return
	if Net.kind == "login":
		text("Connecting...", c + Vector2(0, 150), 28, DARK, 1)
		return
	if Net.refresh == "":
		text("Sign in to open the shared farm", c + Vector2(0, 40), 26, DARK, 1)
		text_fit("Only invited Google accounts can join", c + Vector2(0, 80), 20, r.size.x, soft, 1)
		button("co_login", null, Rect2(c + Vector2(-210, 124), wide), "Sign in with Google", Color("#4285d6"))
		return
	if Net.code == Net.HOME:
		var line = "Reconnecting..."
		if Net.outdated:
			line = "Close and reopen the game to update"
		elif Net.online and Net.pending.is_empty():
			line = "Everything is saved online"
		elif Net.online:
			line = "Saving..."
		text("You are on the shared farm", c + Vector2(0, 60), 28, DARK, 1)
		text(line, c + Vector2(0, 104), 22, Color("#3f8a22"), 1)
		var who = "Nobody else is online"
		if Net.friends.size() > 0:
			who = "Online now: " + ", ".join(PackedStringArray(Net.friends))
		text_fit(who, c + Vector2(0, 160), 24, r.size.x, DARK, 1)
		text_fit("It opens by itself while you are signed in", c + Vector2(0, 204), 20, r.size.x, soft, 1)
	elif Net.empty and Net.job != "create":
		text("There is no shared farm yet", c + Vector2(0, 26), 26, DARK, 1)
		text_fit("Start it with the farm on this device?", c + Vector2(0, 66), 22, r.size.x, DARK, 1)
		text("Level " + str(S.d["level"]) + ", " + str(S.d["coins"]) + " coins", c + Vector2(0, 104), 24, Color("#3f8a22"), 1)
		button("co_new", null, Rect2(c + Vector2(-210, 136), wide), "Use this farm")
		text_fit("If your friend has the farm you want, let them do this", c + Vector2(0, 232), 20, r.size.x, soft, 1)
	elif Net.job != "":
		text("Connecting...", c + Vector2(0, 120), 28, DARK, 1)
	else:
		text_fit(Net.last_why, c + Vector2(0, 60), 24, r.size.x, DARK, 1)
		button("co_retry", null, Rect2(c + Vector2(-210, 110), wide), "Try again")
	text_fit(Net.email, Vector2(r.position.x + 6.0, r.end.y - 26.0), 20, 400.0, soft)
	button("co_out", null, Rect2(r.end.x - 160.0, r.end.y - 50.0, 160, 48), "Sign out", WOOD)

func draw_settings():
	var r = frame("Settings", 660.0, 490.0)
	var a = r.position + Vector2(0, 14)
	var w = r.size.x
	icon("u_gear", a + Vector2(34, 34), 56)
	text("UI size", a + Vector2(76, 34), 26)
	text(slider("ui", Rect2(a.x + 30.0, a.y + 66.0, w - 60.0, 60), S.ui_size(), 0.7, 1.4), a + Vector2(w - 12.0, 34), 26, DARK, 2)
	var b = a + Vector2(0, 142)
	var ic = "u_sound"
	if S.volume() <= 0.0:
		ic = "u_mute"
	icon(ic, b + Vector2(34, 34), 56)
	add_hit(Rect2(b, Vector2(72, 68)), "mute")
	text("Volume", b + Vector2(76, 34), 26)
	text(slider("vol", Rect2(b.x + 30.0, b.y + 66.0, w - 60.0, 60), S.volume(), 0.0, 1.0), b + Vector2(w - 12.0, 34), 26, DARK, 2)
	button("open", "coop", Rect2(r.position.x + 30.0, r.position.y + 304.0, w - 60.0, 66), "Play together")

func draw_shop():
	var r = big_frame("Shop", 1130.0)
	var tabs = [["farm", "Farm"], ["orchard", "Orchard"], ["build", "Buildings"], ["deco", "Decor"]]
	var tw = min(200.0, (r.size.x - 36.0) / 4.0)
	for i in range(4):
		tab("shop_tab", tabs[i][0], Rect2(r.position + Vector2(i * (tw + 12.0), 0), Vector2(tw, 54)), tabs[i][1], shop_tab == tabs[i][0])
	var list = []
	for t in D.THINGS:
		if D.THINGS[t]["cat"] == shop_tab:
			list.append(t)
	if shop_tab == "farm":
		list.append("land")
	var cols = 3
	if list.size() != 6:
		cols = min(list.size(), 5)
	if list.size() > 6:
		cols = 4
	if tall():
		cols = 2
	var rows = ceil(list.size() / float(cols))
	var cw = (r.size.x - (cols - 1) * 16.0) / cols
	var ch = min(430.0, (r.size.y - 70.0 - (rows - 1.0) * 14.0) / rows)
	if tall():
		ch = min(ch, 310.0)
	for n in range(list.size()):
		var c = Rect2(r.position + Vector2((n % cols) * (cw + 16.0), 70.0 + int(n / cols) * (ch + 14.0)), Vector2(cw, ch))
		if list[n] == "land":
			draw_land_card(c)
		else:
			draw_shop_card(c, list[n])

func draw_shop_card(c, t):
	var d = D.THINGS[t]
	var cw = c.size.x
	var ch = c.size.y
	var open_now = S.unlocked(d["l"])
	var own = S.count(t)
	box(c, PAPER, 20, Color("#dcc592"), 3)
	var tint = Color.WHITE
	if not open_now:
		tint = Color(0.35, 0.25, 0.15, 0.4)
	icon(t, c.position + Vector2(cw / 2.0, ch / 2.0 - 42.0), min(ch - 114.0, cw - 24.0), tint)
	text_fit(d["n"], c.position + Vector2(cw / 2.0, ch - 86.0), 22, cw - 16.0, DARK, 1)
	if d["m"] > 1 and d["cat"] != "deco":
		text(str(own) + "/" + str(S.max_of(t)), c.position + Vector2(cw - 16.0, 24), 20, Color("#8a5a10"), 2)
	var b = Rect2(c.position + Vector2(cw / 2.0 - 85.0, ch - 66.0), Vector2(170, 50))
	if not open_now:
		icon("u_lock", b.position + Vector2(24, 25), 34)
		text("Level " + str(d["l"]), b.position + Vector2(50, 25), 22)
	elif own >= S.max_of(t):
		if t == "field":
			text("More next level", b.get_center(), 20, Color("#8a5a10"), 1)
		else:
			text("Owned", b.get_center(), 22, Color("#4c8f2f"), 1)
	else:
		button("buy", t, b, str(S.cost_of(t)), GREEN, S.d["coins"] >= S.cost_of(t), "u_coin")

# What an old fruit tree offers.
func draw_stump():
	var i = S.info(obj)
	var r = frame(i["n"], 620.0, 430.0)
	var c = r.position + Vector2(r.size.x / 2.0, 0)
	icon("stump", c + Vector2(-110, 70), 120)
	icon("i_" + i["give"], c + Vector2(90, 66), 100)
	text("This tree has given all its fruit", c + Vector2(0, 154), 24, DARK, 1)
	text("A new one gives fruit " + str(D.PICKS) + " times", c + Vector2(0, 188), 20, Color("#8a5a10"), 1)
	var cost = S.replant_cost(obj)
	button("replant", null, Rect2(c + Vector2(-250, 232), Vector2(300, 70)), "Plant: " + str(cost), GREEN, S.d["coins"] >= cost, "u_coin")
	button("clear", null, Rect2(c + Vector2(70, 232), Vector2(180, 70)), "Remove", WOOD)

# The last card on the Farm tab.
func draw_land_card(c):
	var cw = c.size.x
	var n = S.d["land"]
	box(c, PAPER, 20, Color("#dcc592"), 3)
	icon("land", c.position + Vector2(cw / 2.0, c.size.y / 2.0 - 42.0), min(c.size.y - 114.0, cw - 24.0))
	text("More land", c.position + Vector2(cw / 2.0, c.size.y - 86.0), 22, DARK, 1)
	text(str(n) + "/" + str(D.LAND.size()), c.position + Vector2(cw - 16.0, 24), 20, Color("#8a5a10"), 2)
	var b = Rect2(c.position + Vector2(cw / 2.0 - 85.0, c.size.y - 66.0), Vector2(170, 50))
	if n >= D.LAND.size():
		text("Full size", b.get_center(), 22, Color("#4c8f2f"), 1)
	else:
		button("land", null, b, str(D.LAND[n]), GREEN, S.d["coins"] >= D.LAND[n], "u_coin")

# Sits in the title bar of a building or pen.
func upgrade_button(r):
	var b = Rect2(r.end.x - 246.0, r.position.y - 74.0, 180, 46)
	button("upgrade", null, b, "Upgrade", GOLD, true, "u_up")
	if S.points(obj) > 0:
		draw_circle(b.position + Vector2(4, 6), 17, Color.WHITE)
		draw_circle(b.position + Vector2(4, 6), 14, RED)
		text(str(S.points(obj)), b.position + Vector2(4, 6), 19, Color.WHITE, 1)

func draw_upgrade():
	var i = S.info(obj)
	var pen = i["k"] == "pen"
	var high = 730.0
	if obj.has("aide"):
		high = 924.0
	elif not pen:
		high = 840.0
	var r = frame(i["n"] + " upgrades", 720.0, high)
	var w = r.size.x
	icon(obj["t"], r.position + Vector2(60, 54), 108)
	text("Level " + str(obj["lv"]), r.position + Vector2(130, 32), 28)
	var pts = S.points(obj)
	var col = Color("#8a5a10")
	if pts > 0:
		col = Color("#3f8a22")
	text("Points to spend: " + str(pts), r.position + Vector2(130, 72), 22, col)
	var lb = Rect2(r.position + Vector2(w - 220.0, 10), Vector2(220, 62))
	if obj["lv"] >= S.max_lv(obj):
		text("Top level", lb.get_center(), 24, Color("#3f8a22"), 1)
	else:
		button("level_up", null, lb, str(S.level_cost(obj)), GREEN, S.d["coins"] >= S.level_cost(obj), "u_coin")
		text("Gives 1 point", Vector2(lb.get_center().x, lb.end.y + 20.0), 18, Color("#8a5a10"), 1)
	var up = obj["up"]
	var rows = [
		["par", "u_side", "Work side by side", "Makes " + str(1 + up["par"]) + " at the same time"],
		["out", "u_batch", "Bigger batches", "+" + str(up["out"]) + " extra each time"],
		["spd", "u_speed", "Faster work", "+" + str(up["spd"] * 10) + "% speed"],
		["luck", "u_luck", "Lucky double", str(up["luck"] * 5) + "% chance to double"],
	]
	if pen:
		rows[0][2] = "More room"
		rows[0][3] = "Space for " + str(S.pen_cap(obj)) + " animals"
		rows[1][2] = "Better care"
		rows[1][3] = "+" + str(up["out"]) + " extra from each animal"
		rows[2][2] = "Quicker growth"
	for n in range(4):
		var k = rows[n][0]
		var most = S.up_max(obj, k)
		var c = Rect2(r.position + Vector2(0, 122.0 + n * 110.0), Vector2(w, 100))
		if k == "luck" and not S.mastered(obj):
			box(c, Color("#efdfb8"), 18, Color("#dcc592"), 3)
			icon("u_luck", c.position + Vector2(50, 50), 60, Color(1, 1, 1, 0.4))
			text("Lucky double", c.position + Vector2(98, 34), 24)
			text("Opens when the other three are full", c.position + Vector2(98, 66), 20, Color("#8a5a10"))
			icon("u_lock", c.position + Vector2(w - 60.0, 50), 50)
			continue
		box(c, PAPER, 18, Color("#dcc592"), 3)
		icon(rows[n][1], c.position + Vector2(50, 50), 60)
		text(rows[n][2], c.position + Vector2(98, 28), 24)
		text(rows[n][3], c.position + Vector2(98, 56), 20, Color("#8a5a10"))
		for q in range(most):
			var dot = Color("#e3d3ae")
			if q < up[k]:
				dot = GREEN
			box(Rect2(c.position + Vector2(98.0 + q * 24.0, 74), Vector2(20, 12)), dot, 6)
		if up[k] >= most:
			text("Full", c.position + Vector2(w - 100.0, 50), 24, Color("#3f8a22"), 1)
		else:
			button("spend", k, Rect2(c.position + Vector2(w - 176.0, 22), Vector2(158, 56)), "Use 1 point", GREEN, pts > 0)
	if not pen:
		draw_aide(Rect2(r.position + Vector2(0, 562), Vector2(w, 100)))
	button("up_back", null, Rect2(r.position + Vector2(0, high - 164.0), Vector2(150, 54)), "Back", WOOD)
	if obj["lv"] > 1:
		button("reset_open", null, Rect2(r.position + Vector2(w - 176.0, high - 164.0), Vector2(158, 54)), "Reset", WOOD)

# Two ways to undo upgrades: points back, or coins back.
func draw_reset():
	var r = frame("Reset " + S.info(obj)["n"], 680.0, 590.0)
	var w = r.size.x
	var n = S.spent(obj)
	var soft = Color("#8a5a10")
	var a = Rect2(r.position, Vector2(w, 176))
	box(a, PAPER, 18, Color("#dcc592"), 3)
	icon("u_up", a.position + Vector2(50, 46), 60)
	text("Take back points", a.position + Vector2(98, 34), 26)
	text_fit("Choose your upgrades again. The level stays.", a.position + Vector2(98, 68), 20, w - 116.0, soft)
	button("reset", n, Rect2(a.position + Vector2(w / 2.0 - 150.0, 102), Vector2(300, 58)), "Take back " + str(n), GREEN, n > 0)
	var high = 176.0
	var b = Rect2(r.position + Vector2(0, 190), Vector2(w, high))
	box(b, PAPER, 18, Color("#dcc592"), 3)
	icon("u_coin", b.position + Vector2(50, 46), 60)
	text("Refund everything", b.position + Vector2(98, 34), 26)
	var line = "Back to level 1, for all the coins you paid."
	if obj.has("aide"):
		line = "Back to level 1 without an assistant. All coins back."
	text_fit(line, b.position + Vector2(98, 68), 20, w - 116.0, soft)
	button("refund", obj["lv"], Rect2(b.position + Vector2(w / 2.0 - 150.0, 102), Vector2(300, 58)), "Get " + str(S.refund_of(obj)), GOLD, obj["lv"] > 1, "u_coin")
	button("reset_back", null, Rect2(r.position + Vector2(0, 392), Vector2(150, 54)), "Back", WOOD)

# The last row: an assistant who keeps the queue full.
func draw_aide(c):
	var w = c.size.x
	var b = Rect2(c.position + Vector2(w - 176.0, 22), Vector2(158, 56))
	if not obj.has("aide") and not S.complete(obj):
		box(c, Color("#efdfb8"), 18, Color("#dcc592"), 3)
		icon("worker", c.position + Vector2(50, 50), 84, Color(1, 1, 1, 0.4))
		text("Assistant", c.position + Vector2(98, 34), 24)
		text("Opens when all upgrades are full", c.position + Vector2(98, 66), 20, Color("#8a5a10"))
		icon("u_lock", c.position + Vector2(w - 60.0, 50), 50)
		return
	box(c, PAPER, 18, Color("#dcc592"), 3)
	icon("worker", c.position + Vector2(50, 50), 84)
	text("Assistant", c.position + Vector2(98, 34), 24)
	var line = "Collects and keeps the queue full"
	if obj.has("aide"):
		box(Rect2(c.position, Vector2(w, 184)), PAPER, 18, Color("#dcc592"), 3)
		icon("worker", c.position + Vector2(50, 50), 84)
		text("Assistant", c.position + Vector2(98, 34), 24)
		line = shift_line(obj)
		if not S.complete(obj):
			line = "Waits until all upgrades are full"
		elif S.on_shift(obj) or obj["left"] > 0:
			shift_switch(obj["id"], b)
		draw_shifts(obj["id"], c.position + Vector2(14, 104), w - 28.0)
	text_fit(line, c.position + Vector2(98, 66), 20, w - 290.0, Color("#8a5a10"))
	if not obj.has("aide"):
		button("aide", null, b, str(S.level_cost(obj)), GREEN, S.d["coins"] >= S.level_cost(obj), "u_coin")

func draw_store():
	var r = big_frame("Storage", 1000.0)
	var row = 0.0
	var low = 86.0
	if tall():
		row = 58.0
		low = 150.0
	tab("store_tab", "silo", Rect2(r.position, Vector2(150, 54)), "Silo", store_tab == "silo")
	tab("store_tab", "barn", Rect2(r.position + Vector2(162, 0), Vector2(150, 54)), "Barn", store_tab == "barn")
	var u = S.used(store_tab)
	var cap = S.d["cap"][store_tab]
	var br = Rect2(r.position + Vector2(340, 12), Vector2(330, 32))
	if tall():
		br = Rect2(r.position + Vector2(0, 68), Vector2(r.size.x, 32))
	bar(br, float(u) / cap, GOLD)
	text(str(u) + " / " + str(cap), br.get_center(), 20, DARK, 1)
	var cost = S.cap_cost(store_tab)
	text("+" + str(S.space_step(S.d["cap_ups"][store_tab])) + " space", r.position + Vector2(r.size.x - 178.0, 28), 22, DARK, 2)
	button("store_up", null, Rect2(r.position + Vector2(r.size.x - 164.0, 0), Vector2(164, 52)), str(cost), GREEN, S.d["coins"] >= cost, "u_coin")
	draw_items(r.position + Vector2(0, 74.0 + row), r.size.x, r.size.y - 82.0 - row - low, store_tab, "store_sel", store_sel)
	var b = Rect2(r.position + Vector2(0, r.size.y - low), Vector2(r.size.x, low))
	box(b, PAPER, 20, Color("#dcc592"), 3)
	if store_sel == "":
		text_fit("Tap an item to sell it right away. Orders and the farm stand pay more.", b.get_center(), 20, b.size.x - 30.0, DARK, 1)
	else:
		var n = S.have(store_sel)
		icon("i_" + store_sel, b.position + Vector2(50, 43), 64)
		text(D.ITEMS[store_sel]["n"] + " x" + str(n), b.position + Vector2(96, 43), 26)
		var p = S.quick_price(store_sel)
		var bx = b.end.x - 400.0
		var bw = 180.0
		if tall():
			bx = b.position.x + 16.0
			bw = (b.size.x - 46.0) / 2.0
		var many = min(10, n)
		button("store_sell", 1, Rect2(bx, b.end.y - 70.0, bw, 54), "Sell 1: " + str(p), GOLD, true, "u_coin")
		button("store_sell", 10, Rect2(bx + bw + 14.0, b.end.y - 70.0, bw, 54), "Sell " + str(many) + ": " + str(p * many), GOLD, true, "u_coin")

func draw_items(p, width, height, store, id, sel):
	var list = []
	for it in D.ITEMS:
		if S.have(it) > 0 and (store == "" or D.ITEMS[it]["s"] == store):
			list.append(it)
	if list.is_empty():
		text("Nothing here yet", p + Vector2(width / 2.0, 130), 26, Color("#a98b5c"), 1)
		return
	draw_cells(p, width, height, list, id, sel, {})

# A grid of items. keep holds the amounts that the sales assistant leaves in storage.
func draw_cells(p, width, height, list, id, sel, keep):
	var cols = int((width + 7.0) / 102.6)
	# The last place becomes a "next page" button when not everything fits.
	var spots = cols * max(1, int((height + 8.0) / 108.0))
	var first = 0
	var pages = 1
	if list.size() > spots:
		spots -= 1
		pages = int(ceil(list.size() / float(spots)))
		item_page = item_page % pages
		first = item_page * spots
	for n in range(min(spots, list.size() - first)):
		var it = list[first + n]
		var c = Rect2(p + Vector2((n % cols) * 102.6, int(n / cols) * 108.0), Vector2(96, 100))
		if sel == it:
			box(c, Color("#ffe9a0"), 16, GOLD, 5)
		else:
			box(c, PAPER, 16, Color("#dcc592"), 3)
		icon("i_" + it, c.position + Vector2(48, 42), 62)
		text(str(S.have(it)), c.position + Vector2(86, 82), 22, DARK, 2, PAPER)
		if keep.has(it):
			var label = "Keep " + str(keep[it])
			var wide = text_w(label, 16) + 14.0
			box(Rect2(c.position + Vector2(48.0 - wide / 2.0, -4), Vector2(wide, 24)), GREEN, 12, Color.WHITE, 2)
			text(label, c.position + Vector2(48, 8), 16, Color.WHITE, 1)
		add_hit(c, id, it)
	if pages > 1:
		var m = Rect2(p + Vector2((spots % cols) * 102.6, int(spots / cols) * 108.0), Vector2(96, 96))
		button("item_page", null, m, "More", GOLD)
		text(str(item_page + 1) + "/" + str(pages), m.position + Vector2(48, 78), 18, Color.WHITE, 1, Color("#8a5a10"))

func draw_orders():
	var cols = 3
	var fw = 1080.0
	var fh = 686.0
	if tall():
		cols = 2
		fw = 734.0
		fh = 992.0
	var r = frame("Orders", fw, fh)
	var tabs = [["a", "Normal"], ["b", "Big " + str(D.BIG_ORDER) + "x"], ["c", "Bulk"], ["s", "Special"]]
	var tw = min(220.0, (r.size.x - 36.0) / 4.0)
	for i in range(4):
		var tr = Rect2(r.position + Vector2(i * (tw + 12.0), 0), Vector2(tw, 54))
		tab("order_tab", tabs[i][0], tr, tabs[i][1], order_tab == tabs[i][0])
		if tabs[i][0] == "s" and S.specials_in("offer") > 0:
			draw_circle(tr.position + Vector2(tw - 8.0, 6), 11, Color.WHITE)
			draw_circle(tr.position + Vector2(tw - 8.0, 6), 8, RED)
	if order_tab == "s":
		draw_special(r)
		return
	var first = 0
	if order_tab == "b":
		first = 6
	elif order_tab == "c":
		first = 12
	for cell in range(6):
		var i = first + cell
		var c = Rect2(r.position + Vector2((cell % cols) * 346.0, 66.0 + int(cell / cols) * 260.0), Vector2(332, 248))
		if i >= S.d["orders"].size():
			box(c, Color("#efdfb8"), 20, Color("#dcc592"), 3)
			if i == S.d["orders"].size():
				var cost = D.MORE_ORDERS[i - 6]
				icon("u_orders", c.get_center() + Vector2(0, -56), 78)
				text("One more " + D.TIERS[S.order_size(i)].to_lower() + " order", c.get_center() + Vector2(0, 8), 24, DARK, 1)
				button("more_orders", null, Rect2(c.position + Vector2(76, 172), Vector2(180, 56)), str(cost), GREEN, S.d["coins"] >= cost, "u_coin")
			else:
				icon("u_lock", c.get_center(), 54, Color(1, 1, 1, 0.5))
				if i == 12:
					text("Open all big orders first", c.get_center() + Vector2(0, 62), 20, Color("#8a5a10"), 1)
			continue
		var o = S.d["orders"][i]
		var wait = o["at"] - S.now()
		if wait > 0.0:
			box(c, Color("#efdfb8"), 20)
			icon("u_clock", c.get_center() + Vector2(0, -20), 56)
			text("New order in " + fmt(wait), c.get_center() + Vector2(0, 32), 22, DARK, 1)
			continue
		var ok = S.has_all(o["need"])
		if ok:
			box(c, Color("#f1ffd9"), 20, GREEN, 5)
		else:
			box(c, PAPER, 20, Color("#dcc592"), 3)
		text(NAMES[o["who"]], c.position + Vector2(20, 28), 24)
		icon("u_coin", c.position + Vector2(158, 28), 30)
		text_fit(str(o["coins"]), c.position + Vector2(178, 28), 24, 62.0)
		icon("u_star", c.position + Vector2(258, 28), 30)
		text_fit(str(o["xp"]), c.position + Vector2(278, 28), 24, 46.0)
		var k = o["need"].size()
		var n = 0
		for id in o["need"]:
			var gap = min(100.0, 312.0 / k)
			var x = c.position.x + 166.0 + (n - (k - 1) / 2.0) * gap
			n += 1
			icon("i_" + id, Vector2(x, c.position.y + 92.0), min(70.0, gap - 10.0))
			var col = RED
			if S.have(id) >= o["need"][id]:
				col = Color("#3f8a22")
			text_fit(str(S.have(id)) + "/" + str(o["need"][id]), Vector2(x, c.position.y + 148.0), 22, gap - 6.0, col, 1)
		button("send", i, Rect2(c.position + Vector2(16, 178), Vector2(224, 54)), "Send", GREEN, ok)
		var tr = Rect2(c.position + Vector2(254, 176), Vector2(62, 60))
		box(tr, Color("#ead9b0"), 16)
		icon("u_trash", tr.get_center(), 40)
		add_hit(tr, "drop", i)

func draw_special(r):
	if not S.unlocked(D.SPECIAL["l"]):
		var mid = r.position + Vector2(r.size.x / 2.0, 250)
		icon("u_lock", mid, 90)
		text("Special orders start at level " + str(D.SPECIAL["l"]), mid + Vector2(0, 90), 26, DARK, 1)
		return
	var cols = 3
	if tall():
		cols = 2
	var own = S.d["specials"].size()
	for i in range(3):
		var b = Rect2(r.position + Vector2((i % cols) * 346.0, 66.0 + int(i / cols) * 412.0), Vector2(332, 400))
		if i < own:
			draw_special_card(b, S.d["specials"][i])
			continue
		box(b, Color("#efdfb8"), 20, Color("#dcc592"), 3)
		var c = b.get_center()
		if i == own:
			var cost = D.MORE_SPECIALS[i - 1]
			icon("u_goldstar", c + Vector2(0, -80), 96)
			text("One more special:", c + Vector2(0, 10), 24, DARK, 1)
			text(D.TIERS[i] + " size", c + Vector2(0, 42), 24, DARK, 1)
			button("sp_more", null, Rect2(b.position + Vector2(66, 320), Vector2(200, 60)), str(cost), GREEN, S.d["coins"] >= cost, "u_coin")
		else:
			icon("u_lock", c, 60, Color(1, 1, 1, 0.5))
	var n = S.d["sp_fast"]
	var w = Rect2(r.position + Vector2(0, 478), Vector2(r.size.x, 96))
	var words = w.position + Vector2(100, 0)
	var bb = Rect2(w.end - Vector2(216, 78), Vector2(200, 60))
	var ic = w.position + Vector2(52, 48)
	if tall():
		w = Rect2(r.position + Vector2(346, 478), Vector2(332, 400))
		words = w.position + Vector2(36, 160)
		bb = Rect2(w.position + Vector2(66, 320), Vector2(200, 60))
		ic = w.position + Vector2(166, 86)
	box(w, PAPER, 20, Color("#dcc592"), 3)
	icon("u_clock", ic, 64)
	text("Shorter wait", words + Vector2(0, 24), 24)
	text(fmt(S.special_wait(D.SPECIAL["rest"])) + " between orders", words + Vector2(0, 52), 20, Color("#8a5a10"))
	for q in range(D.FASTER_SPECIALS.size()):
		var dot = Color("#e3d3ae")
		if q < n:
			dot = GREEN
		box(Rect2(words + Vector2(q * 28.0, 70), Vector2(24, 12)), dot, 6)
	if n >= D.FASTER_SPECIALS.size():
		text("Full", bb.get_center(), 24, Color("#3f8a22"), 1)
	else:
		button("sp_fast", null, bb, str(D.FASTER_SPECIALS[n]), GREEN, S.d["coins"] >= D.FASTER_SPECIALS[n], "u_coin")

func draw_special_card(b, s):
	var st = S.special_state(s)
	var c = b.position + Vector2(b.size.x / 2.0, 0)
	var go = Rect2(b.position + Vector2(46, 320), Vector2(240, 60))
	var soft = Color("#8a5a10")
	if st == "run" and S.has_all(s["need"]):
		box(b, Color("#f1ffd9"), 20, GREEN, 5)
	elif st == "wait":
		box(b, Color("#efdfb8"), 20, Color("#dcc592"), 3)
	else:
		box(b, PAPER, 20, GOLD, 5)
	if st == "wait":
		text(D.TIERS[s["tier"]] + " special", c + Vector2(0, 60), 26, soft, 1)
		icon("u_clock", c + Vector2(0, 150), 76)
		text("Next one in", c + Vector2(0, 222), 24, DARK, 1)
		text(fmt(s["at"] - S.now()), c + Vector2(0, 258), 28, DARK, 1)
		return
	if st == "lost":
		icon("u_clock", c + Vector2(0, 110), 76, Color(1, 0.6, 0.55))
		text("Time ran out", c + Vector2(0, 186), 28, RED, 1)
		text("You keep your items", c + Vector2(0, 230), 20, DARK, 1)
		button("sp_new", s["id"], go, "OK")
		return
	text(NAMES[s["who"]] + " needs help fast!", c + Vector2(0, 36), 23, DARK, 1)
	if st == "offer":
		text(D.TIERS[s["tier"]] + " special", c + Vector2(0, 68), 26, soft, 1)
		icon("u_goldstar", c + Vector2(0, 130), 80.0 + sin(clock * 3.0) * 4.0)
		text("About 5x the usual pay", c + Vector2(0, 196), 22, Color("#3f8a22"), 1)
		text("Time limit: " + fmt(s["secs"]), c + Vector2(0, 232), 22, DARK, 1)
		text("The list shows when", c + Vector2(0, 268), 18, soft, 1)
		text("the clock starts", c + Vector2(0, 290), 18, soft, 1)
		button("sp_start", s["id"], go, "Start", GOLD, true, "u_clock")
		return
	var left = s["end"] - S.now()
	var tone = GREEN
	if left < 60.0:
		tone = RED
	bar(Rect2(b.position + Vector2(24, 62), Vector2(b.size.x - 48.0, 32)), left / s["secs"], tone)
	text(fmt(left), c + Vector2(0, 78), 21, DARK, 1)
	var k = s["need"].size()
	var n = 0
	for id in s["need"]:
		var gap = min(100.0, 312.0 / k)
		var x = c.x + (n - (k - 1) / 2.0) * gap
		n += 1
		icon("i_" + id, Vector2(x, b.position.y + 156.0), min(74.0, gap - 10.0))
		var col = RED
		if S.have(id) >= s["need"][id]:
			col = Color("#3f8a22")
		text_fit(str(S.have(id)) + "/" + str(s["need"][id]), Vector2(x, b.position.y + 212.0), 23, gap - 6.0, col, 1)
	icon("u_coin", c + Vector2(-112, 272), 38)
	text_fit(str(s["coins"]), c + Vector2(-88, 272), 26, 104.0)
	icon("u_star", c + Vector2(36, 272), 38)
	text_fit(str(s["xp"]), c + Vector2(60, 272), 26, 96.0)
	button("sp_send", s["id"], go, "Send", GREEN, S.has_all(s["need"]))

func draw_stand():
	var r = big_frame("Farm stand", 960.0)
	if pick_slot >= 0:
		draw_pick(r)
		return
	button("open", "clerk", Rect2(r.end.x - 246.0, r.position.y - 74.0, 180, 46), "Assistant", GOLD, true, "seller")
	var total = S.d["stand"].size()
	var cells = total
	if total < S.STAND_SLOTS + D.MORE_STAND.size():
		cells += 1
	var cols = 4
	if tall():
		cols = 3
	var rows = ceil(cells / float(cols))
	var cw = (r.size.x - (cols - 1) * 12.0) / cols
	var ch = min(248.0, (r.size.y - (rows - 1.0) * 12.0) / rows)
	for i in range(cells):
		var c = Rect2(r.position + Vector2((i % cols) * (cw + 12.0), int(i / cols) * (ch + 12.0)), Vector2(cw, ch))
		var mid = c.get_center()
		var b = Rect2(mid.x - 80.0, c.end.y - 62.0, 160, 48)
		if i >= total:
			var cost = D.MORE_STAND[total - S.STAND_SLOTS]
			box(c, Color("#efdfb8"), 20, Color("#dcc592"), 3)
			icon("stand", mid + Vector2(0, -44), ch * 0.4, Color(1, 1, 1, 0.6))
			text("One more place", Vector2(mid.x, c.end.y - 80.0), 20, DARK, 1)
			button("more_stand", null, b, str(cost), GOLD, S.d["coins"] >= cost, "u_coin")
			continue
		var s = S.d["stand"][i]
		if s.is_empty():
			box(c, Color("#efdfb8"), 20, Color("#dcc592"), 3)
			box(Rect2(mid - Vector2(36, 52), Vector2(72, 72)), GREEN, 36)
			icon("u_plus", mid + Vector2(0, -16), 44)
			text("Sell something", mid + Vector2(0, 48), 22, DARK, 1)
			add_hit(c, "pick", i)
		elif S.sold(i):
			box(c, Color("#f1ffd9"), 20, GREEN, 5)
			text("Sold!", Vector2(mid.x, c.position.y + 26.0), 26, Color("#3f8a22"), 1)
			icon("i_" + s["id"], mid + Vector2(0, -12), ch * 0.34, Color(1, 1, 1, 0.45))
			button("sale", i, b, str(s["coins"]), GOLD, true, "u_coin")
		else:
			box(c, PAPER, 20, Color("#dcc592"), 3)
			icon("i_" + s["id"], c.position + Vector2(cw / 2.0, ch * 0.33), ch * 0.46)
			text("x" + str(s["n"]), c.position + Vector2(cw / 2.0 + ch * 0.28, ch * 0.5), 26, DARK, 1, PAPER)
			text(str(s["coins"]) + " coins", Vector2(mid.x, c.end.y - 50.0), 22, DARK, 1)
			text("Buyer in " + fmt(s["end"] - S.now()), Vector2(mid.x, c.end.y - 22.0), 18, Color("#8a5a10"), 1)

# What an assistant is doing with the paid time.
func shift_line(h):
	if S.on_shift(h):
		return "Working: " + fmt(S.shift_left(h)) + " left"
	if h["left"] > 0:
		return "Paused: " + fmt(h["left"]) + " left"
	return "Pay to start"

func shift_switch(who, r):
	if S.on_shift(S.helper(who)):
		button("pause", who, r, "Pause", WOOD)
	else:
		button("resume", who, r, "Resume", GREEN)

# The four lengths of work to pay for.
func draw_shifts(who, p, width):
	var n = D.SHIFTS.size()
	var w = (width - (n - 1) * 10.0) / n
	for i in range(n):
		var mins = D.SHIFTS[i]
		var cost = S.shift_cost(who, mins)
		var c = Rect2(p + Vector2(i * (w + 10.0), 0), Vector2(w, 70))
		text(str(mins) + " min", c.position + Vector2(w / 2.0, 9), 19, DARK, 1)
		button("shift", [who, mins], Rect2(c.position + Vector2(0, 22), Vector2(w, 48)), str(cost), GOLD, S.d["coins"] >= cost and S.can_work(S.helper(who)), "u_coin")

func draw_hut():
	var r = frame("Farmer's hut", 700.0, 680.0)
	var f = S.d["farmer"]
	var p = r.position
	icon("farmer", p + Vector2(54, 66), 124)
	text("Farm assistant", p + Vector2(112, 36), 28)
	var line = "Harvests ripe crops and plants again"
	var col = Color("#8a5a10")
	if S.on_shift(f) and S.farmer_note != "":
		line = S.farmer_note
		col = RED
	text_fit(line, p + Vector2(112, 72), 20, 350.0, col)
	text_fit(shift_line(f), p + Vector2(112, 102), 20, 350.0, Color("#8a5a10"))
	if S.on_shift(f) or f["left"] > 0:
		shift_switch("farmer", Rect2(r.end.x - 158.0, p.y + 30.0, 158, 56))
	draw_shifts("farmer", p + Vector2(0, 140), r.size.x)
	p.y += 90.0
	text("After a harvest, plant", p + Vector2(0, 160), 24)
	var list = [""]
	for id in D.CROPS:
		if S.unlocked(D.CROPS[id]["l"]):
			list.append(id)
	for n in range(list.size()):
		var c = Rect2(p + Vector2((n % 6) * 109.0, 184.0 + int(n / 6) * 112.0), Vector2(99, 102))
		if f["crop"] == list[n]:
			box(c, Color("#ffe9a0"), 16, GOLD, 5)
		else:
			box(c, PAPER, 16, Color("#dcc592"), 3)
		if list[n] == "":
			text("Same", c.get_center() + Vector2(0, -14), 22, DARK, 1)
			text("crop", c.get_center() + Vector2(0, 14), 22, DARK, 1)
		else:
			icon("i_" + list[n], c.position + Vector2(49, 40), 58)
			text_fit(D.ITEMS[list[n]]["n"], c.position + Vector2(49, 86), 17, 90.0, DARK, 1)
		add_hit(c, "farmer", ["crop", list[n]])
	text_fit("If you choose a crop, he also fills empty fields with it.", p + Vector2(r.size.x / 2.0, 440), 20, r.size.x, Color("#8a5a10"), 1)

func draw_clerk():
	var c = S.d["clerk"]
	if not c["hired"]:
		var q = frame("Sales assistant", 620.0, 470.0)
		var m = q.position + Vector2(q.size.x / 2.0, 0)
		icon("seller", m + Vector2(0, 84), 160)
		text("Sells your extra goods at the stand", m + Vector2(0, 194), 24, DARK, 1)
		text("and collects the coins for you", m + Vector2(0, 226), 24, DARK, 1)
		if S.unlocked(D.CLERK["l"]):
			button("hire", null, Rect2(m + Vector2(-130, 268), Vector2(260, 70)), "Hire: " + str(D.CLERK["c"]), GREEN, S.d["coins"] >= D.CLERK["c"], "u_coin")
		else:
			icon("u_lock", m + Vector2(-60, 300), 50)
			text("Level " + str(D.CLERK["l"]), m + Vector2(-26, 300), 28)
		return
	var r = big_frame("Sales assistant", 1040.0)
	var p = r.position
	for i in range(3):
		tab("clerk_set", ["mode", i], Rect2(p + Vector2(i * 126.0, 0), Vector2(116, 54)), D.SALE[i][0], c["mode"] == i)
	var line = shift_line(c)
	var pw = r.size.x
	if not tall():
		pw = 520.0
	var low = 100.0
	var top = 146.0
	var side_x = 380.0
	if tall():
		low = 180.0
		top = 188.0
		text_fit(line + ". Sells only items marked Keep.", p + Vector2(0, 166), 20, r.size.x, Color("#8a5a10"))
		line = ""
	else:
		text_fit("Only items marked Keep are sold.", p + Vector2(540, 100), 20, r.size.x - 540.0, Color("#8a5a10"))
	if S.on_shift(c) or c["left"] > 0:
		shift_switch("clerk", Rect2(r.end.x - 120.0, p.y, 120, 54))
		text_fit(line, Vector2(p.x + side_x, p.y + 27.0), 20, r.size.x - side_x - 130.0, Color("#8a5a10"))
	else:
		text_fit(line, Vector2(p.x + side_x, p.y + 27.0), 20, r.size.x - side_x, Color("#8a5a10"))
	draw_shifts("clerk", p + Vector2(0, 66), pw)
	draw_cells(p + Vector2(0, top), r.size.x, r.size.y - top - low - 8.0, S.sellable(), "keep_sel", keep_sel, c["keep"])
	var b = Rect2(p + Vector2(0, r.size.y - low), Vector2(r.size.x, low))
	box(b, PAPER, 20, Color("#dcc592"), 3)
	if keep_sel == "":
		text_fit("Tap an item to choose how many to keep", b.get_center(), 24, b.size.x - 30.0, DARK, 1)
		return
	icon("i_" + keep_sel, b.position + Vector2(50, 50), 66)
	text_fit(D.ITEMS[keep_sel]["n"], b.position + Vector2(94, 34), 24, 230.0)
	text("You have " + str(S.have(keep_sel)), b.position + Vector2(94, 66), 20, Color("#8a5a10"))
	var side = Rect2(b.end.x - 196.0, b.position.y + 20.0, 180, 58)
	if not c["keep"].has(keep_sel):
		button("keep", 10, side, "Sell extras", GREEN)
		return
	button("keep", -1, side, "Don't sell", WOOD)
	var n = c["keep"][keep_sel]
	var x = b.position.x + 400.0
	var y = b.position.y + 20.0
	if tall():
		x = b.position.x + 130.0
		y = b.position.y + 104.0
	text("Keep", Vector2(x - 14.0, y + 29.0), 24, DARK, 2)
	button("keep", max(0, n - 10), Rect2(x, y, 74, 58), "-10", WOOD, n > 0)
	button("keep", max(0, n - 1), Rect2(x + 82.0, y, 62, 58), "-", WOOD, n > 0)
	text(str(n), Vector2(x + 186.0, y + 29.0), 32, DARK, 1)
	button("keep", n + 1, Rect2(x + 228.0, y, 62, 58), "+", WOOD)
	button("keep", n + 10, Rect2(x + 298.0, y, 74, 58), "+10", WOOD)

# Quick amounts: 10 to 50, and as many as possible.
func draw_amounts(p, width):
	var most = min(S.stand_max(), S.have(pick_item))
	var list = D.BULK["sizes"]
	var w = (width + 8.0) / (list.size() + 1.0) - 8.0
	for i in range(list.size() + 1):
		var c = Rect2(p + Vector2(i * (w + 8.0), 0), Vector2(w, 52))
		if i == list.size():
			button("pick_set", most, c, "Max", GOLD, pick_n != most)
		elif list[i] > S.stand_max():
			box(c, Color("#e3d3ae"), 16)
			icon("u_lock", c.position + Vector2(w / 2.0 - 24.0, 26), 26, Color(1, 1, 1, 0.7))
			text(str(list[i]), c.position + Vector2(w / 2.0 - 6.0, 26), 22, Color("#8a5a10"))
		else:
			button("pick_set", list[i], c, str(list[i]), GREEN, list[i] <= most)

func draw_pick(r):
	var high = 226.0
	if tall():
		high = 380.0
	draw_items(r.position, r.size.x, r.size.y - high - 8.0, "", "pick_item", pick_item)
	var b = Rect2(r.position + Vector2(0, r.size.y - high), Vector2(r.size.x, high))
	box(b, PAPER, 20, Color("#dcc592"), 3)
	button("pick_back", null, Rect2(b.position + Vector2(18, high - 74.0), Vector2(130, 56)), "Back", WOOD)
	if pick_item == "":
		text("Choose what to sell", b.get_center() - Vector2(0, 20), 26, DARK, 1)
		return
	pick_n = clampi(pick_n, 1, max(1, min(S.stand_max(), S.have(pick_item))))
	icon("i_" + pick_item, b.position + Vector2(54, 46), 70)
	var ok = Rect2(b.end.x - 206.0, b.end.y - 78.0, 188, 62)
	var x = 308.0
	var y = 150.0
	if tall():
		text_fit(D.ITEMS[pick_item]["n"], b.position + Vector2(104, 46), 26, 270.0)
		x = b.size.x - 280.0
		draw_amounts(b.position + Vector2(18, 96), b.size.x - 36.0)
		if not S.unlocked(D.BULK["l"]):
			text("20 to 50 open at level " + str(D.BULK["l"]), b.position + Vector2(b.size.x / 2.0, 172), 20, Color("#8a5a10"), 1)
		for i in range(3):
			tab("pick_mode", i, Rect2(b.position + Vector2(18.0 + i * 126.0, 200), Vector2(116, 58)), D.SALE[i][0], pick_mode == i)
		text_fit("Sells in about " + fmt(sale_time()), b.position + Vector2(408, 229), 22, 256.0, Color("#8a5a10"))
	else:
		text_fit(D.ITEMS[pick_item]["n"], b.position + Vector2(100, 46), 24, 190.0)
		draw_amounts(b.position + Vector2(600, 20), b.size.x - 618.0)
		if not S.unlocked(D.BULK["l"]):
			text("20 to 50 open at level " + str(D.BULK["l"]), b.position + Vector2(600.0 + (b.size.x - 618.0) / 2.0, 96), 18, Color("#8a5a10"), 1)
		for i in range(3):
			tab("pick_mode", i, Rect2(b.position + Vector2(172.0 + i * 126.0, y), Vector2(116, 56)), D.SALE[i][0], pick_mode == i)
		text_fit("Sells in about " + fmt(sale_time()), b.position + Vector2(562, y + 28.0), 22, 240.0, Color("#8a5a10"))
	button("pick_n", -1, Rect2(b.position + Vector2(x, 18), Vector2(70, 58)), "-", WOOD)
	text(str(pick_n), b.position + Vector2(x + 126.0, 47), 34, DARK, 1)
	button("pick_n", 1, Rect2(b.position + Vector2(x + 182.0, 18), Vector2(70, 58)), "+", WOOD)
	button("pick_ok", null, ok, str(sale_price()), GREEN, true, "u_coin")

func draw_make():
	var i = S.info(obj)
	var list = []
	for id in D.RECIPES:
		if D.RECIPES[id]["b"] == obj["t"]:
			list.append(id)
	var total = obj["slots"]
	if obj["slots"] < 6:
		total += 1
	var cols = list.size()
	var scols = total
	if tall():
		cols = min(cols, 2)
		scols = min(total, 4)
	var rows = ceil(list.size() / float(cols))
	var fw = max(1080.0, cols * 346.0 + 42.0)
	var fh = 620.0
	if tall():
		fw = 734.0
		fh = 126.0 + rows * 344.0 + ceil(total / float(scols)) * 162.0
	var r = frame(i["n"], fw, fh)
	upgrade_button(r)
	var cw = 332.0
	var x0 = (r.size.x - cols * (cw + 14.0) + 14.0) / 2.0
	for n in range(list.size()):
		var id = list[n]
		var d = D.RECIPES[id]
		var c = Rect2(r.position + Vector2(x0 + (n % cols) * (cw + 14.0), int(n / cols) * 344.0), Vector2(cw, 330))
		box(c, PAPER, 20, Color("#dcc592"), 3)
		var open_now = S.unlocked(d["l"])
		var tint = Color.WHITE
		if not open_now:
			tint = Color(0.35, 0.25, 0.15, 0.4)
		icon("i_" + id, c.position + Vector2(76, 72), 100, tint)
		text_fit(D.ITEMS[id]["n"], c.position + Vector2(142, 46), 24, 178.0)
		if S.out_of(obj, id) > 1:
			text("Makes " + str(S.out_of(obj, id)), c.position + Vector2(142, 76), 20, Color("#8a5a10"))
		icon("u_clock", c.position + Vector2(154, 106), 26)
		text(fmt(S.time_of(obj, id)), c.position + Vector2(174, 106), 20)
		if not open_now:
			icon("u_lock", c.position + Vector2(cw / 2.0, 190), 60)
			text("Level " + str(d["l"]), c.position + Vector2(cw / 2.0, 250), 24, DARK, 1)
			continue
		var k = d["in"].size()
		var m = 0
		for g in d["in"]:
			var x = c.position.x + cw / 2.0 + (m - (k - 1) / 2.0) * 98.0
			m += 1
			icon("i_" + g, Vector2(x, c.position.y + 174.0), 60)
			var col = RED
			if S.have(g) >= d["in"][g]:
				col = Color("#3f8a22")
			text(str(S.have(g)) + "/" + str(d["in"][g]), Vector2(x, c.position.y + 222.0), 22, col, 1)
		button("make", id, Rect2(c.position + Vector2(56, 254), Vector2(cw - 112.0, 58)), "Make", GREEN, S.has_all(d["in"]) and obj["q"].size() < obj["slots"])
	var y = r.position.y + 6.0 + rows * 344.0
	var sx = r.position.x + (r.size.x - scols * 142.0 + 12.0) / 2.0
	var prev = 0.0
	for n in range(total):
		var c = Rect2(sx + (n % scols) * 142.0, y + int(n / scols) * 162.0, 130, 150)
		if n >= obj["slots"]:
			box(c, Color("#efdfb8"), 18, Color("#dcc592"), 3)
			text("New slot", c.position + Vector2(65, 40), 20, DARK, 1)
			button("slot", null, Rect2(c.position + Vector2(8, 76), Vector2(114, 54)), str(S.slot_cost(obj)), GOLD, S.d["coins"] >= S.slot_cost(obj), "u_coin")
			continue
		box(c, Color("#f3e4bf"), 18, WOOD, 4)
		if n >= obj["q"].size():
			text("Empty", c.get_center(), 20, Color("#a98b5c"), 1)
			continue
		var e = obj["q"][n]
		var dur = S.item_time(e)
		var left = e["end"] - S.now()
		if left <= 0.0:
			box(c, Color("#e2f5cc"), 18, GREEN, 5)
		icon("i_" + e["r"], c.position + Vector2(65, 56), 78)
		if left <= 0.0:
			text("Collect", c.position + Vector2(65, 122), 22, Color("#3f8a22"), 1)
			add_hit(c, "collect")
		elif left <= dur + 0.05:
			bar(Rect2(c.position + Vector2(12, 102), Vector2(106, 16)), 1.0 - left / dur, GREEN)
			text(fmt(left), c.position + Vector2(65, 132), 20, DARK, 1)
		else:
			text("Waiting", c.position + Vector2(65, 122), 20, Color("#8a5a10"), 1)

func draw_pen():
	var i = S.info(obj)
	var cap = max(S.pen_cap(obj), obj["an"].size())
	var cols = min(cap, 7)
	if tall():
		cols = min(cap, 5)
	var rows = ceil(cap / float(cols))
	var r = frame(i["n"], max(820.0, cols * 148.0 + 44.0), 268.0 + rows * 212.0)
	upgrade_button(r)
	var n = obj["an"].size()
	for k in range(cap):
		var c = Rect2(r.position + Vector2((r.size.x - cols * 148.0 + 12.0) / 2.0 + (k % cols) * 148.0, int(k / cols) * 212.0), Vector2(136, 200))
		if k >= n:
			box(c, Color("#efdfb8"), 18, Color("#dcc592"), 3)
			icon(i["a"], c.position + Vector2(68, 70), 92, Color(0.35, 0.25, 0.15, 0.3))
			if k == n:
				var cost = i["ac"] * n
				button("animal", null, Rect2(c.position + Vector2(8, 130), Vector2(120, 54)), str(cost), GOLD, S.d["coins"] >= cost, "u_coin")
			continue
		box(c, PAPER, 18, Color("#dcc592"), 3)
		icon(i["a"], c.position + Vector2(68, 70), 92)
		var e = obj["an"][k]
		if e == 0.0 and k >= S.pen_cap(obj):
			text("No room", c.position + Vector2(68, 154), 22, Color("#8a5a10"), 1)
		elif e == 0.0:
			text("Hungry", c.position + Vector2(68, 154), 22, RED, 1)
		else:
			var left = e - S.now()
			bar(Rect2(c.position + Vector2(14, 134), Vector2(108, 18)), 1.0 - left / S.pen_time(obj), GREEN)
			var line = "Ready"
			if left > 0.0:
				line = fmt(left)
			text(line, c.position + Vector2(68, 172), 20, DARK, 1)
	var b = Rect2(r.position + Vector2(0, 14.0 + rows * 212.0), Vector2(r.size.x, 130))
	box(b, Color("#f3e4bf"), 20)
	icon("i_" + i["feed"], b.position + Vector2(66, 65), 90)
	text(D.ITEMS[i["feed"]]["n"], b.position + Vector2(126, 46), 24)
	text("You have " + str(S.have(i["feed"])), b.position + Vector2(126, 82), 22, Color("#8a5a10"))
	icon("i_" + i["give"], b.position + Vector2(420, 65), 80)
	text(fmt(S.pen_time(obj)), b.position + Vector2(470, 65), 24)
	button("feed", null, Rect2(b.position + Vector2(b.size.x - 200.0, 32), Vector2(180, 64)), "Feed all", GREEN, S.pen_hungry(obj) > 0)
