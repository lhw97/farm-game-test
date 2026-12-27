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
const SALE = [["Quick", 0.8, 8.0], ["Fair", 1.0, 25.0], ["High", 1.4, 80.0]]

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

func _ready():
	S.ui = self
	font = load("res://fonts/Poppins-Bold.ttf")

func _process(delta):
	clock += delta
	queue_redraw()

func view():
	return get_viewport_rect().size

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

# ---------- state ----------

func open(id, o = null):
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
		return Vector2(v.x - pad() - 170, 42)
	return Vector2(v.x - pad() - 48, v.y - 62)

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
	return true

func drag(p):
	if seed_drag == "":
		return
	var old = seed_pos
	seed_pos = p
	if p.y < view().y - 170.0:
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
	elif id == "open":
		open(arg)
	elif id == "mute":
		S.d["mute"] = not S.d["mute"]
		S.touch()
		S.sfx("tap")
	elif id == "goal":
		var got = S.claim_goal()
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
		S.sfx("tap")
	elif id == "store_sel":
		store_sel = arg
		S.sfx("tap")
	elif id == "store_sell":
		var n = min(arg, S.have(store_sel))
		if n > 0:
			S.earn(n * quick_price(store_sel))
			S.take_item(store_sel, n)
			S.sfx("coin")
			if S.have(store_sel) == 0:
				store_sel = ""
	elif id == "store_up":
		if S.upgrade_cap(store_tab):
			S.sfx("build")
	elif id == "make":
		if S.make(obj, arg):
			S.sfx("pop")
		else:
			S.sfx("no")
			if obj["q"].size() >= obj["slots"]:
				toast("The queue is full")
			else:
				toast("Not enough ingredients")
	elif id == "slot":
		if S.pay(S.slot_cost(obj)):
			obj["slots"] += 1
			S.sfx("build")
	elif id == "collect":
		var got = S.collect_made(obj)
		if got.size() > 0:
			S.sfx("pop")
			for g in got:
				fly("i_" + g, at, "store", D.RECIPES[g]["o"])
		elif S.made(obj) > 0:
			S.world.full(obj["q"][0]["r"])
	elif id == "animal":
		if S.pay(S.info(obj)["ac"] * obj["an"].size()):
			obj["an"].append(0.0)
			S.sfx("build")
	elif id == "feed":
		if S.pen_feed(obj) > 0:
			S.sfx("plant")
		else:
			S.sfx("no")
			toast("Make " + D.ITEMS[S.info(obj)["feed"]]["n"].to_lower() + " at the Feed mill")
	elif id == "send":
		var pay = S.d["orders"][arg]["coins"]
		if S.send_order(arg):
			S.sfx("coin")
			fly("u_coin", at, "coin", 5)
			S.world.truck_at = S.world.clock
			toast("Order sent for " + str(pay) + " coins")
		else:
			S.sfx("no")
	elif id == "drop":
		S.drop_order(arg)
		S.sfx("tap")
	elif id == "pick":
		pick_slot = arg
		pick_item = ""
		S.sfx("tap")
	elif id == "pick_item":
		pick_item = arg
		pick_n = min(5, S.have(arg))
		S.sfx("tap")
	elif id == "pick_n":
		pick_n = clampi(pick_n + arg, 1, min(10, S.have(pick_item)))
		S.sfx("tap")
	elif id == "pick_mode":
		pick_mode = arg
		S.sfx("tap")
	elif id == "pick_back":
		pick_slot = -1
		S.sfx("tap")
	elif id == "pick_ok":
		if S.list_sale(pick_slot, pick_item, pick_n, sale_price(), sale_time()):
			S.sfx("build")
			pick_slot = -1
	elif id == "sale":
		S.take_sale(arg)
		S.sfx("coin")
		fly("u_coin", at, "coin", 5)

func quick_price(id):
	return max(1, int(D.ITEMS[id]["p"] * 0.6))

func sale_price():
	return max(1, int(round(D.ITEMS[pick_item]["p"] * pick_n * SALE[pick_mode][1])))

func sale_time():
	return SALE[pick_mode][2] * (1.0 + pick_n * 0.25)

# ---------- drawing helpers ----------

func add_hit(r, id, arg = null):
	hits.append({"r": r, "id": id, "arg": arg})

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
	var r = Rect2((v.x - w) / 2.0, (v.y - h) / 2.0 + (1.0 - pop) * 40.0, w, h)
	add_hit(r, "none")
	box(r, CREAM, 28, WOOD, 8, true)
	box(Rect2(r.position + Vector2(8, 8), Vector2(w - 16.0, 62)), WOOD, 20)
	text(title, r.position + Vector2(34, 38), 32, Color.WHITE, 0, DARK)
	var c = Rect2(r.end.x - 78.0, r.position.y + 7.0, 64, 64)
	box(c, RED, 32, Color.WHITE, 4)
	icon("u_close", c.get_center(), 38)
	add_hit(c.grow(8), "close")
	return Rect2(r.position + Vector2(28, 84), Vector2(w - 56.0, h - 108.0))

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
	draw_flies()
	if level_show:
		draw_level()
	if clock < msg_until and not level_show:
		var w = text_w(msg, 24) + 56.0
		var y = 118.0
		if panel != "":
			y = 14.0
		var r = Rect2((view().x - w) / 2.0, y, w, 54)
		box(r, DARK, 27, Color("#ffe9b0"), 3, true)
		text(msg, r.get_center(), 24, Color("#fff4d6"), 1)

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
	bar(Rect2(m + 40, 26, 210, 32), float(S.d["xp"]) / S.xp_need(), Color("#58bdf2"))
	text(str(S.d["xp"]) + " / " + str(S.xp_need()), Vector2(m + 158, 42), 20, DARK, 1)
	icon("u_star", Vector2(m + 38, 42), 78)
	text(str(S.d["level"]), Vector2(m + 38, 45), 28, Color.WHITE, 1, Color("#1c5f8c"))
	box(Rect2(v.x - m - 196, 20, 196, 44), CREAM, 22, WOOD, 4)
	text(str(S.d["coins"]), Vector2(v.x - m - 18, 42), 26, DARK, 2)
	icon("u_coin", Vector2(v.x - m - 188, 42), 58)
	var sr = Rect2(v.x - m - 294, 14, 56, 56)
	box(sr, Color("#ffe9b8"), 18, WOOD, 4)
	var si = "u_sound"
	if S.d["mute"]:
		si = "u_mute"
	icon(si, sr.get_center(), 38)
	add_hit(sr.grow(8), "mute")
	var g = S.goal()
	if g != null:
		var val = min(S.goal_value(), g[2])
		var done = val >= g[2]
		var w = max(230.0, text_w(g[0], 20) + 34.0)
		var r = Rect2(m, 88, w, 72)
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
	if tray == null:
		round_button(Vector2(m + 48, v.y - 62), "u_shop", "shop", "Shop")
		round_button(Vector2(v.x - m - 48, v.y - 62), "u_store", "store", "Storage")
		round_button(Vector2(v.x - m - 158, v.y - 62), "u_orders", "orders", "Orders", S.orders_ready())

func draw_tray():
	var v = view()
	var list = []
	for id in D.CROPS:
		if D.CROPS[id]["l"] <= S.d["level"] + 1:
			list.append(id)
	var w = list.size() * 118.0 + 24.0
	var r = Rect2((v.x - w) / 2.0, v.y - 162.0, w, 150)
	var at = S.world.to_screen(S.world.center_of(tray))
	draw_arc(at, 40.0 + sin(clock * 5.0) * 3.0, 0, TAU, 32, Color(1, 1, 0.8, 0.9), 5.0)
	box(r, CREAM, 24, WOOD, 6, true)
	add_hit(r.grow(6), "none")
	text("Drag over your fields to plant", Vector2(v.x / 2.0, r.position.y - 20.0), 22, Color.WHITE, 1, DARK)
	for i in range(list.size()):
		var id = list[i]
		var c = Rect2(r.position + Vector2(12.0 + i * 118.0, 12), Vector2(118, 126))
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

func draw_tip():
	if clock > tip_until or tip["crop"] == "":
		tip = null
		return
	var at = S.world.to_screen(S.world.center_of(tip)) + Vector2(0, -92)
	var r = Rect2(at - Vector2(105, 40), Vector2(210, 80))
	box(r, CREAM, 18, WOOD, 4, true)
	icon("i_" + tip["crop"], r.position + Vector2(40, 40), 54)
	var left = tip["end"] - S.now()
	var line = "Ready!"
	if left > 0.0:
		line = fmt(left)
	text(line, r.position + Vector2(76, 26), 22)
	bar(Rect2(r.position + Vector2(76, 44), Vector2(116, 20)), 1.0 - left / D.CROPS[tip["crop"]]["t"], GREEN)

func draw_placing():
	var v = view()
	var p = S.world.placing
	var line = "Drag to move"
	if p["new"]:
		line = "Place your " + S.info(p["o"])["n"].to_lower()
	text(line, Vector2(v.x / 2.0, 44), 30, Color.WHITE, 1, DARK)
	button("place_no", null, Rect2(v.x / 2.0 - 170, v.y - 104, 150, 76), "Cancel", RED)
	var label = "Done"
	var ic = "u_check"
	if p["new"]:
		label = str(S.world.place_cost())
		ic = "u_coin"
	button("place_ok", null, Rect2(v.x / 2.0 + 20, v.y - 104, 150, 76), label, GREEN, S.world.place_ok(), ic)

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
	var w = max(560.0, min(list.size(), 8) * 126.0 + 60.0)
	var c = v / 2.0
	for i in range(12):
		var a = i * TAU / 12.0 + clock * 0.25
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -150), c + Vector2(0, -150) + Vector2.from_angle(a) * 1600.0, c + Vector2(0, -150) + Vector2.from_angle(a + 0.24) * 1600.0]), Color(1, 0.9, 0.5, 0.13))
	var r = Rect2(c.x - w / 2.0, c.y - 130, w, 370)
	box(r, CREAM, 28, WOOD, 8, true)
	var k = 1.0 + 0.5 * max(0.0, 1.0 - (clock - level_at) * 4.0)
	icon("u_goldstar", Vector2(c.x, c.y - 160), 190.0 * k)
	text(str(S.d["level"]), Vector2(c.x, c.y - 150), 64, Color.WHITE, 1, Color("#9a6408"))
	text("Level up!", Vector2(c.x, c.y - 28), 36, DARK, 1)
	if list.is_empty():
		text("More field space and bigger orders", Vector2(c.x, c.y + 62), 24, DARK, 1)
	else:
		text("New on your farm", Vector2(c.x, c.y + 8), 22, Color("#8a5a10"), 1)
		var n = min(list.size(), 8)
		for i in range(n):
			var x = c.x + (i - (n - 1) / 2.0) * 126.0
			icon(list[i][0], Vector2(x, c.y + 70), 80)
			text_fit(list[i][1], Vector2(x, c.y + 126), 18, 118.0, DARK, 1)
	button("level_ok", null, Rect2(c.x - 90, c.y + 156, 180, 62), "Great")

# ---------- menus ----------

func draw_shop():
	var r = frame("Shop")
	var tabs = [["farm", "Farm"], ["build", "Buildings"], ["deco", "Decorations"]]
	for i in range(3):
		tab("shop_tab", tabs[i][0], Rect2(r.position + Vector2(i * 212.0, 0), Vector2(200, 54)), tabs[i][1], shop_tab == tabs[i][0])
	var n = 0
	for t in D.THINGS:
		var d = D.THINGS[t]
		if d["cat"] != shop_tab:
			continue
		var cols = 3
		if shop_tab == "farm":
			cols = 4
		var cw = (r.size.x - (cols - 1) * 16.0) / cols
		var ch = 212.0
		if shop_tab == "farm":
			ch = 430.0
		var c = Rect2(r.position + Vector2((n % cols) * (cw + 16.0), 70.0 + int(n / cols) * (ch + 14.0)), Vector2(cw, ch))
		n += 1
		var open_now = S.unlocked(d["l"])
		var own = S.count(t)
		box(c, PAPER, 20, Color("#dcc592"), 3)
		var tint = Color.WHITE
		if not open_now:
			tint = Color(0.35, 0.25, 0.15, 0.4)
		icon(t, c.position + Vector2(cw / 2.0, ch / 2.0 - 42.0), min(ch - 114.0, cw - 24.0), tint)
		text(d["n"], c.position + Vector2(cw / 2.0, ch - 86.0), 22, DARK, 1)
		if d["m"] > 1 and shop_tab == "farm":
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

func draw_store():
	var r = frame("Storage")
	tab("store_tab", "silo", Rect2(r.position, Vector2(150, 54)), "Silo", store_tab == "silo")
	tab("store_tab", "barn", Rect2(r.position + Vector2(162, 0), Vector2(150, 54)), "Barn", store_tab == "barn")
	var u = S.used(store_tab)
	var cap = S.d["cap"][store_tab]
	bar(Rect2(r.position + Vector2(340, 12), Vector2(330, 32)), float(u) / cap, GOLD)
	text(str(u) + " / " + str(cap), r.position + Vector2(505, 28), 20, DARK, 1)
	var cost = S.cap_cost(store_tab)
	text("+25 space", r.position + Vector2(r.size.x - 178.0, 28), 22, DARK, 2)
	button("store_up", null, Rect2(r.position + Vector2(r.size.x - 164.0, 0), Vector2(164, 52)), str(cost), GREEN, S.d["coins"] >= cost, "u_coin")
	draw_items(r.position + Vector2(0, 74), store_tab, "store_sel", store_sel)
	var b = Rect2(r.position + Vector2(0, r.size.y - 86.0), Vector2(r.size.x, 86))
	box(b, PAPER, 20, Color("#dcc592"), 3)
	if store_sel == "":
		text("Tap an item to sell it right away. Orders and the farm stand pay more.", b.get_center(), 20, DARK, 1)
	else:
		var n = S.have(store_sel)
		icon("i_" + store_sel, b.position + Vector2(50, 43), 64)
		text(D.ITEMS[store_sel]["n"] + " x" + str(n), b.position + Vector2(96, 43), 26)
		var p = quick_price(store_sel)
		button("store_sell", 1, Rect2(b.end - Vector2(400, 72), Vector2(180, 54)), "Sell 1: " + str(p), GOLD, true, "u_coin")
		var many = min(10, n)
		button("store_sell", 10, Rect2(b.end - Vector2(206, 72), Vector2(190, 54)), "Sell " + str(many) + ": " + str(p * many), GOLD, true, "u_coin")

func draw_items(p, store, id, sel):
	var n = 0
	for it in D.ITEMS:
		if S.have(it) <= 0 or (store != "" and D.ITEMS[it]["s"] != store):
			continue
		var c = Rect2(p + Vector2((n % 10) * 102.6, int(n / 10) * 108.0), Vector2(96, 100))
		n += 1
		if sel == it:
			box(c, Color("#ffe9a0"), 16, GOLD, 5)
		else:
			box(c, PAPER, 16, Color("#dcc592"), 3)
		icon("i_" + it, c.position + Vector2(48, 42), 62)
		text(str(S.have(it)), c.position + Vector2(86, 82), 22, DARK, 2, PAPER)
		add_hit(c, id, it)
	if n == 0:
		text("Nothing here yet", p + Vector2(512, 130), 26, Color("#a98b5c"), 1)

func draw_orders():
	var r = frame("Orders")
	for i in range(S.ORDER_SLOTS):
		var o = S.d["orders"][i]
		var c = Rect2(r.position + Vector2((i % 3) * 346.0, int(i / 3) * 260.0), Vector2(332, 248))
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
		text(str(o["coins"]), c.position + Vector2(178, 28), 24)
		icon("u_star", c.position + Vector2(258, 28), 30)
		text(str(o["xp"]), c.position + Vector2(278, 28), 24)
		var k = o["need"].size()
		var n = 0
		for id in o["need"]:
			var x = c.position.x + 166.0 + (n - (k - 1) / 2.0) * 100.0
			n += 1
			icon("i_" + id, Vector2(x, c.position.y + 92.0), 70)
			var col = RED
			if S.have(id) >= o["need"][id]:
				col = Color("#3f8a22")
			text(str(S.have(id)) + "/" + str(o["need"][id]), Vector2(x, c.position.y + 148.0), 22, col, 1)
		button("send", i, Rect2(c.position + Vector2(16, 178), Vector2(224, 54)), "Send", GREEN, ok)
		var tr = Rect2(c.position + Vector2(254, 176), Vector2(62, 60))
		box(tr, Color("#ead9b0"), 16)
		icon("u_trash", tr.get_center(), 40)
		add_hit(tr, "drop", i)

func draw_stand():
	var r = frame("Farm stand")
	if pick_slot >= 0:
		draw_pick(r)
		return
	for i in range(S.STAND_SLOTS):
		var c = Rect2(r.position + Vector2((i % 3) * 346.0, int(i / 3) * 260.0), Vector2(332, 248))
		var s = S.d["stand"][i]
		var mid = c.get_center()
		if s.is_empty():
			box(c, Color("#efdfb8"), 20, Color("#dcc592"), 3)
			box(Rect2(mid - Vector2(36, 56), Vector2(72, 72)), GREEN, 36)
			icon("u_plus", mid + Vector2(0, -20), 44)
			text("Sell something", mid + Vector2(0, 52), 24, DARK, 1)
			add_hit(c, "pick", i)
		elif S.sold(i):
			box(c, Color("#f1ffd9"), 20, GREEN, 5)
			text("Sold!", mid + Vector2(0, -86), 28, Color("#3f8a22"), 1)
			icon("i_" + s["id"], mid + Vector2(0, -20), 90, Color(1, 1, 1, 0.45))
			button("sale", i, Rect2(c.position + Vector2(66, 174), Vector2(200, 56)), str(s["coins"]), GOLD, true, "u_coin")
		else:
			box(c, PAPER, 20, Color("#dcc592"), 3)
			icon("i_" + s["id"], mid + Vector2(0, -40), 104)
			text("x" + str(s["n"]), mid + Vector2(68, -4), 28, DARK, 1, PAPER)
			text(str(s["coins"]) + " coins", mid + Vector2(0, 46), 24, DARK, 1)
			text("Buyer in " + fmt(s["end"] - S.now()), mid + Vector2(0, 86), 20, Color("#8a5a10"), 1)

func draw_pick(r):
	draw_items(r.position, "", "pick_item", pick_item)
	var b = Rect2(r.position + Vector2(0, r.size.y - 164.0), Vector2(r.size.x, 164))
	box(b, PAPER, 20, Color("#dcc592"), 3)
	button("pick_back", null, Rect2(b.position + Vector2(18, 92), Vector2(130, 54)), "Back", WOOD)
	if pick_item == "":
		text("Choose what to sell", b.get_center(), 26, DARK, 1)
		return
	pick_n = clampi(pick_n, 1, max(1, min(10, S.have(pick_item))))
	icon("i_" + pick_item, b.position + Vector2(82, 46), 74)
	button("pick_n", -1, Rect2(b.position + Vector2(176, 18), Vector2(62, 58)), "-", WOOD)
	text(str(pick_n), b.position + Vector2(280, 47), 34, DARK, 1)
	button("pick_n", 1, Rect2(b.position + Vector2(322, 18), Vector2(62, 58)), "+", WOOD)
	text(D.ITEMS[pick_item]["n"], b.position + Vector2(280, 118), 22, DARK, 1)
	for i in range(3):
		tab("pick_mode", i, Rect2(b.position + Vector2(420.0 + i * 126.0, 20), Vector2(116, 54)), SALE[i][0], pick_mode == i)
	text("Sells in about " + fmt(sale_time()), b.position + Vector2(604, 118), 22, Color("#8a5a10"), 1)
	button("pick_ok", null, Rect2(b.position + Vector2(b.size.x - 208.0, 44), Vector2(188, 72)), str(sale_price()), GREEN, true, "u_coin")

func draw_make():
	var i = S.info(obj)
	var r = frame(i["n"])
	var list = []
	for id in D.RECIPES:
		if D.RECIPES[id]["b"] == obj["t"]:
			list.append(id)
	var cw = 332.0
	var x0 = (r.size.x - list.size() * (cw + 14.0) + 14.0) / 2.0
	for n in range(list.size()):
		var id = list[n]
		var d = D.RECIPES[id]
		var c = Rect2(r.position + Vector2(x0 + n * (cw + 14.0), 0), Vector2(cw, 330))
		box(c, PAPER, 20, Color("#dcc592"), 3)
		var open_now = S.unlocked(d["l"])
		var tint = Color.WHITE
		if not open_now:
			tint = Color(0.35, 0.25, 0.15, 0.4)
		icon("i_" + id, c.position + Vector2(76, 72), 100, tint)
		text_fit(D.ITEMS[id]["n"], c.position + Vector2(142, 46), 24, 178.0)
		if d["o"] > 1:
			text("Makes " + str(d["o"]), c.position + Vector2(142, 76), 20, Color("#8a5a10"))
		icon("u_clock", c.position + Vector2(154, 106), 26)
		text(fmt(d["t"]), c.position + Vector2(174, 106), 20)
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
	var y = r.position.y + 350.0
	var total = obj["slots"]
	if obj["slots"] < 6:
		total += 1
	var sx = r.position.x + (r.size.x - total * 142.0 + 12.0) / 2.0
	var prev = 0.0
	for n in range(total):
		var c = Rect2(sx + n * 142.0, y, 130, 150)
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
		var dur = D.RECIPES[e["r"]]["t"]
		var left = e["end"] - S.now()
		icon("i_" + e["r"], c.position + Vector2(65, 56), 78)
		if left <= 0.0:
			box(c, Color(0.42, 0.72, 0.25, 0.2), 18, GREEN, 5)
			text("Collect", c.position + Vector2(65, 122), 22, Color("#3f8a22"), 1)
			add_hit(c, "collect")
		elif left <= dur:
			bar(Rect2(c.position + Vector2(12, 102), Vector2(106, 16)), 1.0 - left / dur, GREEN)
			text(fmt(left), c.position + Vector2(65, 132), 20, DARK, 1)
		else:
			text("Waiting", c.position + Vector2(65, 122), 20, Color("#8a5a10"), 1)

func draw_pen():
	var i = S.info(obj)
	var r = frame(i["n"], 820.0, 480.0)
	var n = obj["an"].size()
	for k in range(i["cap"]):
		var c = Rect2(r.position + Vector2((r.size.x - i["cap"] * 148.0 + 12.0) / 2.0 + k * 148.0, 0), Vector2(136, 200))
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
		if e == 0.0:
			text("Hungry", c.position + Vector2(68, 154), 22, RED, 1)
		else:
			var left = e - S.now()
			bar(Rect2(c.position + Vector2(14, 134), Vector2(108, 18)), 1.0 - left / i["t"], GREEN)
			var line = "Ready"
			if left > 0.0:
				line = fmt(left)
			text(line, c.position + Vector2(68, 172), 20, DARK, 1)
	var b = Rect2(r.position + Vector2(0, 226), Vector2(r.size.x, 130))
	box(b, Color("#f3e4bf"), 20)
	icon("i_" + i["feed"], b.position + Vector2(66, 65), 90)
	text(D.ITEMS[i["feed"]]["n"], b.position + Vector2(126, 46), 24)
	text("You have " + str(S.have(i["feed"])), b.position + Vector2(126, 82), 22, Color("#8a5a10"))
	icon("i_" + i["give"], b.position + Vector2(420, 65), 80)
	text(fmt(i["t"]), b.position + Vector2(470, 65), 24)
	button("feed", null, Rect2(b.position + Vector2(b.size.x - 200.0, 32), Vector2(180, 64)), "Feed all", GREEN, S.pen_hungry(obj) > 0)
