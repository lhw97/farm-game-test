extends Node2D
# The isometric farm: camera, drawing and field gestures.

const D = preload("res://scripts/data.gd")
const TW = 64.0
const TH = 32.0
const PLANTS = [Vector2(0.27, 0.27), Vector2(0.73, 0.27), Vector2(0.27, 0.73), Vector2(0.5, 0.5), Vector2(0.73, 0.73)]

# Visible height of each plant drawing, used for tapping.
const TALL = {"wheat": 80.0, "corn": 80.0, "carrot": 62.0, "cane": 78.0, "potato": 50.0, "pumpkin": 50.0, "strawberry": 52.0, "blueberry": 46.0, "raspberry": 46.0, "grape": 72.0}

var sow_dir = Vector2(1, 0)
var cam = Vector2(0, 520)
var cam_to = null
var zoom = 1.0
var clock = 0.0
var mode = ""
var held = null
var held_time = 0.0

# Seconds to hold a ripe plant before a swipe harvests instead of moving the map.
const HOLD = 0.25

var start = Vector2.ZERO
var placing = null
var grab = Vector2.ZERO
var truck_at = -99.0
var forest = []
var all_trees = []
var cleared = 0
var pops = {}
var farmer_at = null
var farmer_face = 1.0

func _ready():
	S.world = self
	cam = iso(10.0, 6.5)
	for x in range(-20, 31):
		for y in range(-20, 31):
			var r = noise(x, y)
			var inside = x >= -1 and y >= -1 and x <= 16 and y <= 16
			var road = x >= 15 and x <= 19
			var river = y >= 15 and y <= 21
			var clearing = x > 0 and x < 25 and y > 0 and y < 14
			if inside or road or river or clearing or r > 0.42:
				continue
			var kind = "tree"
			if r < 0.13:
				kind = "pine"
			elif r < 0.19:
				kind = "bush"
			elif r < 0.21:
				kind = "rock"
			var p = Vector2(x + noise(y, x) * 0.6, y + noise(x + 7, y) * 0.6)
			forest.append({"k": kind, "p": iso(p.x, p.y), "x": p.x, "y": p.y, "d": p.x + p.y, "s": 0.95 + noise(x, y + 9) * 0.35, "back": x < 0 or y < 0})
	forest.sort_custom(by_depth)
	all_trees = forest

func by_depth(a, b):
	return a["d"] < b["d"]

func noise(x, y):
	var v = sin(x * 12.9898 + y * 78.233) * 43758.5453
	return v - floor(v)

func iso(x, y):
	return Vector2((x - y) * TW, (x + y) * TH)

func un_iso(p):
	return Vector2((p.x / TW + p.y / TH) / 2.0, (p.y / TH - p.x / TW) / 2.0)

func view():
	return get_viewport_rect().size

func to_world(p):
	return (p - view() / 2.0) / zoom + cam

func to_screen(p):
	return (p - cam) * zoom + view() / 2.0

func center_of(o):
	var z = S.info(o)["z"] / 2.0
	return iso(o["x"] + z, o["y"] + z)

func _process(delta):
	clock += delta
	if cam_to != null:
		cam = cam.lerp(cam_to, min(1.0, delta * 9.0))
		if cam.distance_to(cam_to) < 1.0:
			cam_to = null
	if mode == "maybe" and held != null:
		held_time += delta
		if held_time > HOLD and can_pick(held, to_world(start)):
			mode = "harvest"
			reap(held)
		elif held_time > 0.5 and held["t"] != "board" and held["t"] != "stand":
			mode = ""
			begin_move(held)
	walk_farmer(delta)
	clamp_cam()
	queue_redraw()

func clamp_cam():
	var more = S.edge() * 64.0
	cam = Vector2(clampf(cam.x, -950.0 - more, 1000.0 + more), clampf(cam.y, 60.0 - more, 1000.0))

# Removes the trees that stand on land the player has bought.
func clear_trees():
	cleared = S.edge()
	forest = []
	for f in all_trees:
		if f["x"] < -cleared - 0.9 or f["y"] < -cleared - 0.9 or f["x"] > 16.5 or f["y"] > 16.5:
			forest.append(f)

func focus(o, dy = 0.0):
	cam_to = center_of(o) + Vector2(0, dy)

# ---------- gestures ----------

func growth(o):
	return clampf(1.0 - (o["end"] - S.now()) / D.CROPS[o["crop"]]["t"], 0.0, 1.0)

func crop_scale(f):
	if f < 0.3:
		return 0.35 + f * 1.1
	if f >= 1.0:
		return 0.74
	return 0.42 + f * 0.24

func on_plant(o, w):
	if o["t"] != "field" or o["crop"] == "":
		return false
	var s = crop_scale(growth(o))
	for v in PLANTS:
		var b = iso(o["x"] + v.x, o["y"] + v.y)
		if abs(w.x - b.x) < 28.0 * s and w.y < b.y + 5.0 and w.y > b.y - TALL[o["crop"]] * s - 6.0:
			return true
	return false

func field_at(p):
	var g = un_iso(to_world(p))
	for o in S.d["objs"]:
		if o["t"] == "field" and int(floor(g.x)) == o["x"] and int(floor(g.y)) == o["y"]:
			return o
	return null

func object_at(p):
	var w = to_world(p)
	var g = un_iso(w)
	var best = null
	var depth = -9999.0
	for o in S.d["objs"]:
		var i = S.info(o)
		var behind = 0.0
		var z = i["z"]
		var hit = g.x >= o["x"] and g.y >= o["y"] and g.x < o["x"] + z and g.y < o["y"] + z
		if not hit and i["k"] == "field":
			hit = on_plant(o, w)
		elif not hit and i["k"] != "pen" and o["t"] != "pond" and o["t"] != "flowers":
			var c = center_of(o)
			var tall = 120.0
			if z == 1:
				tall = 60.0
			hit = abs(w.x - c.x) < z * 36.0 and w.y < c.y and w.y > c.y - tall
			if i["k"] == "tree" and o["left"] > 0:
				# The crown is wide, but taps beside the trunk reach what stands behind.
				var high = c.y - w.y
				hit = (abs(w.x - c.x) < 48.0 and high > 35.0 and high < 138.0) or (abs(w.x - c.x) < 12.0 and high > 0.0 and high <= 35.0)
				if not S.fruit_ready(o):
					# A crown with nothing to pick lets taps through to what is behind it.
					behind = 1000.0
		var dd = o["x"] + o["y"] + z - behind
		if hit and dd > depth:
			depth = dd
			best = o
	return best

# Ripe plants and fruit trees can be picked by a tap, or by holding and then swiping.
func can_pick(o, w):
	if o == null:
		return false
	if S.info(o)["k"] == "tree":
		return S.fruit_ready(o)
	return o["t"] == "field" and S.ripe(o) and on_plant(o, w)

func press(p):
	start = p
	cam_to = null
	held_time = 0.0
	held = object_at(p)
	S.ui.tray = null
	if placing != null:
		mode = "pan"
		if held != null and is_same(held, placing["o"]):
			mode = "place"
			grab = un_iso(to_world(p)) - Vector2(held["x"], held["y"])
		return
	mode = "maybe"

func drag(p, delta):
	if mode == "maybe" and p.distance_to(start) > 16.0:
		mode = "pan"
	if mode == "pan":
		cam -= delta / zoom
	elif mode == "harvest":
		var a = p - delta
		var steps = 1 + int(delta.length() / 24.0)
		for i in range(steps):
			var q = a.lerp(p, (i + 1.0) / steps)
			var o = object_at(q)
			if mode == "harvest" and can_pick(o, to_world(q)):
				reap(o)
	elif mode == "place":
		var o = placing["o"]
		var g = un_iso(to_world(p)) - grab
		var z = S.info(o)["z"]
		o["x"] = clampi(int(round(g.x)), -S.edge(), D.GRID - z)
		o["y"] = clampi(int(round(g.y)), -S.edge(), D.GRID - z)

func release(_p):
	if mode == "maybe":
		if can_pick(held, to_world(start)):
			reap(held)
		elif held != null:
			tap(held)
	mode = ""
	held = null

func cancel():
	mode = ""
	held = null

func pinch(src, to, factor):
	var w = to_world(src)
	cam_to = null
	zoom = clampf(zoom * factor, 0.6 / S.ui_size(), 1.8 / S.ui_size())
	cam = w - (to - view() / 2.0) / zoom
	clamp_cam()

func pop(o):
	pops[key_of(o)] = clock

func key_of(o):
	return o["x"] * 1000 + o["y"]

func reap(o):
	if S.info(o)["k"] == "tree":
		pick_fruit(o)
		return
	var c = o["crop"]
	if S.run("harvest", [o["id"]]):
		pop(o)
		S.sfx("reap", randf_range(0.9, 1.15))
		S.ui.fly("i_" + c, to_screen(center_of(o)), "store", 2)
	else:
		full(c)
		mode = "pan"

func pick_fruit(o):
	var id = S.info(o)["give"]
	var n = S.run("fruit", [o["id"]])
	if n > 0:
		pop(o)
		S.sfx("reap", randf_range(0.8, 1.0))
		S.ui.fly("i_" + id, to_screen(center_of(o)) + Vector2(0, -80.0 * zoom), "store", n)
		if o["left"] <= 0:
			S.ui.toast("This tree is done. Tap the stump to plant again.")
	else:
		full(id)
		mode = "pan"

func full(id):
	S.sfx("no")
	if D.ITEMS[id]["s"] == "silo":
		S.ui.toast("The silo is full. Sell crops or upgrade it.")
	else:
		S.ui.toast("The barn is full. Sell goods or upgrade it.")

func empty_field(x, y):
	for o in S.d["objs"]:
		if o["t"] == "field" and o["crop"] == "" and o["x"] == x and o["y"] == y:
			return o
	return null

# Follows the row, snakes into the next row at its end, then falls back to the nearest plot.
func next_empty(last):
	var side = Vector2(sow_dir.y, sow_dir.x)
	for v in [sow_dir, sow_dir * -1.0, side, side * -1.0]:
		var o = empty_field(last["x"] + int(v.x), last["y"] + int(v.y))
		if o != null:
			if v == sow_dir * -1.0 or v == side or v == side * -1.0:
				sow_dir = sow_dir * -1.0
			return o
	var best = null
	var score = 9999.0
	for o in S.d["objs"]:
		if o["t"] == "field" and o["crop"] == "":
			var gap = Vector2(o["x"] - last["x"], o["y"] - last["y"])
			var n = gap.length()
			if gap.x != 0.0 and gap.y != 0.0:
				n += 0.5
			if n < score:
				score = n
				best = o
	return best

func sow(o, crop):
	if o != null and o["t"] == "field" and o["crop"] == "" and S.run("plant", [o["id"], crop]):
		pop(o)
		S.sfx("plant", randf_range(0.9, 1.15))
		return true
	return false

func tap(o):
	var i = S.info(o)
	var at = to_screen(center_of(o))
	if i["k"] == "field":
		if o["crop"] == "":
			sow_dir = Vector2(1, 0)
			S.ui.open_tray(o)
			S.sfx("tap")
			if at.y > S.ui.tray_rect().position.y - 90.0:
				focus(o, 60.0)
		else:
			S.ui.show_tip(o)
	elif i["k"] == "pen":
		var n = S.run("collect", [o["id"]])
		if n > 0:
			S.sfx("pop")
			pop(o)
			S.ui.fly("i_" + i["give"], at, "store", n)
		elif S.pen_ready(o) > 0:
			S.ui.open("pen", o)
			full(i["give"])
		elif S.pen_hungry(o) > 0 and S.have(i["feed"]) > 0:
			var fed = S.run("feed", [o["id"]])
			S.sfx("plant")
			pop(o)
			S.ui.toast("Fed " + str(fed))
		else:
			S.ui.open("pen", o)
	elif i["k"] == "make" and S.aide_works(o):
		# The assistant collects, so a tap always opens the menu.
		S.ui.open("make", o)
	elif i["k"] == "make":
		var got = S.run("made", [o["id"]])
		if got.size() > 0:
			S.sfx("pop")
			pop(o)
			for id in got:
				S.ui.fly("i_" + id, at, "store", S.out_of(o, id))
		elif S.made(o) > 0:
			S.ui.open("make", o)
			full(S.first_made(o))
		else:
			S.ui.open("make", o)
	elif i["k"] == "tree":
		if o["left"] > 0:
			S.ui.show_tip(o)
		else:
			S.ui.open("tree", o)
	elif i["k"] == "hive":
		var honey = S.run("honey", [o["id"]])
		if honey > 0:
			S.sfx("pop")
			pop(o)
			S.ui.fly("i_honey", at, "store", honey)
		elif S.now() >= o["end"]:
			full("honey")
		else:
			S.ui.show_tip(o)
	elif i["k"] == "barn" or i["k"] == "silo":
		S.ui.store_tab = i["k"]
		S.ui.open("store")
	elif i["k"] == "board":
		S.ui.open("orders")
	elif i["k"] == "stand":
		S.ui.open("stand")
	elif i["k"] == "hut":
		S.ui.open("hut", o)
	else:
		pop(o)
		S.sfx("tap")

# ---------- helpers ----------

func tended(list, crops):
	for n in range(list.size()):
		pop(list[n])
		if crops[n] != "" and S.ui.panel == "" and seen(center_of(list[n]), 0.0):
			S.ui.fly("i_" + crops[n], to_screen(center_of(list[n])), "store", 1)

func clerk_paid(n):
	for o in S.d["objs"]:
		if o["t"] == "stand" and S.ui.panel == "" and seen(center_of(o), 0.0):
			S.ui.fly("u_coin", to_screen(center_of(o)), "coin", n)

func hut():
	var found = null
	for o in S.d["objs"]:
		if o["t"] == "hut":
			found = o
	return found

# Walks to the field he worked on last, and back to his hut when there is nothing to do.
func walk_farmer(delta):
	var h = hut()
	if h == null:
		farmer_at = null
		return
	var to = Vector2(h["x"] + 1.95, h["y"] + 1.95)
	var f = S.d["farmer"]
	if S.on_shift(f) and S.now() - f["at"] < 7.0:
		var o = S.obj_by(f["spot"])
		if o != null:
			to = Vector2(o["x"] + 0.5, o["y"] + 0.9)
	if farmer_at == null:
		farmer_at = to
	var way = to - farmer_at
	var side = way.x - way.y
	if abs(side) > 0.05:
		farmer_face = sign(side)
	farmer_at = farmer_at.move_toward(to, delta * max(3.0, way.length() * 1.2))

func draw_farmer():
	var hop = abs(sin(clock * 2.0)) * 1.5
	if S.on_shift(S.d["farmer"]) and S.now() - S.d["farmer"]["at"] < 7.0:
		hop = abs(sin(clock * 9.0)) * 5.0
	sprite("farmer", iso(farmer_at.x, farmer_at.y) + Vector2(0, 4.0 - hop), 0.66 * farmer_face, 0.66)

func draw_worker(o):
	sprite("worker", iso(o["x"] + 0.5, o["y"] + 1.95) + Vector2(0, 2.0 - abs(sin(clock * 5.0 + o["x"])) * 3.0), 0.62, 0.62)

func draw_seller(o):
	sprite("seller", iso(o["x"] + 0.3, o["y"] + 1.95) + Vector2(0, 2.0 - abs(sin(clock * 2.0 + 1.0)) * 1.5), 0.66, 0.66)

# ---------- placing ----------

func begin_move(o):
	S.sfx("tap")
	S.ui.tray = null
	placing = {"o": o, "new": false, "x": o["x"], "y": o["y"]}
	mode = "place"
	grab = un_iso(to_world(start)) - Vector2(o["x"], o["y"])

func begin_new(t, near = null):
	var o = S.make_obj(t, 0, 0)
	var g = un_iso(cam)
	if near != null:
		g = near
	var z = S.info(o)["z"] / 2.0
	var at = S.free_spot(o, g.x - z, g.y - z)
	if at.x < -900.0:
		S.ui.toast("No free space on the farm")
		return false
	o["x"] = int(at.x)
	o["y"] = int(at.y)
	S.d["objs"].append(o)
	placing = {"o": o, "new": true, "x": o["x"], "y": o["y"]}
	focus(o)
	return true

func place_ok():
	var o = placing["o"]
	return S.can_place(o, o["x"], o["y"])

func place_cost():
	# The piece being placed is already on the map, so leave it out of the count.
	return S.cost_of(placing["o"]["t"], 1)

func place_confirm():
	var o = placing["o"]
	if not place_ok():
		S.sfx("no")
		return
	if placing["new"]:
		if S.d["coins"] < place_cost():
			S.pay(place_cost())
			return
		placing = null
		erase_obj(o)
		if not S.run("place", [o["t"], o["id"], o["x"], o["y"]]):
			S.sfx("no")
			return
		S.sfx("build")
		pop(o)
		if o["t"] == "field" and S.count("field") < S.max_of("field") and S.d["coins"] >= S.cost_of("field"):
			begin_new("field", Vector2(o["x"] + 0.5, o["y"] + 1.5))
	else:
		var x = o["x"]
		var y = o["y"]
		o["x"] = placing["x"]
		o["y"] = placing["y"]
		placing = null
		S.run("move", [o["id"], x, y])
		S.sfx("build")
	S.touch()

func place_cancel():
	if placing == null:
		return
	var o = placing["o"]
	if placing["new"]:
		erase_obj(o)
	else:
		o["x"] = placing["x"]
		o["y"] = placing["y"]
	placing = null
	S.sfx("tap")

func erase_obj(o):
	for i in range(S.d["objs"].size()):
		if is_same(S.d["objs"][i], o):
			S.d["objs"].remove_at(i)
			return

# ---------- drawing ----------

func quad(x0, y0, x1, y1, col):
	draw_colored_polygon(PackedVector2Array([iso(x0, y0), iso(x1, y0), iso(x1, y1), iso(x0, y1)]), col)

func to_cam():
	draw_set_transform(view() / 2.0 - cam * zoom, 0.0, Vector2(zoom, zoom))

func sprite(id, p, sx = 1.0, sy = 1.0, rot = 0.0, col = Color.WHITE):
	# Art is drawn at double size and anchored at its bottom centre.
	var t = S.tex(id)
	var sz = t.get_size() / 2.0
	draw_set_transform(to_screen(p), rot, Vector2(sx * zoom, sy * zoom))
	draw_texture_rect(t, Rect2(-sz.x / 2.0, -sz.y, sz.x, sz.y), false, col)

func seen(p, pad):
	var s = to_screen(p)
	var v = view()
	return s.x > -pad and s.y > -pad and s.x < v.x + pad and s.y < v.y + pad * 1.6

func _draw():
	if cleared != S.edge():
		clear_trees()
	to_cam()
	var far = -S.edge()
	quad(far - 0.6, far - 0.6, 16.6, 16.6, Color("#84c04c"))
	quad(far - 0.4, far - 0.4, 16.4, 16.4, Color("#a5dc68"))
	for i in range(8 + S.edge() / 2):
		quad(far + i * 2.0, far, far + i * 2.0 + 1.0, 16, Color("#9bd55d"))
	quad(-30, 17.4, 40, 20.6, Color("#dcc68c"))
	quad(-30, 17.7, 40, 20.3, Color("#4fb0d8"))
	quad(-30, 18.0, 40, 19.2, Color("#66c3e6"))
	for i in range(26):
		var wx = fmod(i * 2.7 + clock * 0.35, 70.0) - 30.0
		var wy = 18.1 + noise(i, 3) * 1.8
		quad(wx, wy, wx + 0.9, wy + 0.06, Color(1, 1, 1, 0.45))
	quad(16.9, -30, 19.3, 40, Color("#c9ad74"))
	quad(17.05, -30, 19.15, 40, Color("#dcc48f"))
	quad(17.5, -30, 17.68, 40, Color("#cbb079"))
	quad(18.5, -30, 18.68, 40, Color("#cbb079"))
	quad(16.75, 17.2, 19.45, 20.8, Color("#8a5a34"))
	for i in range(9):
		quad(16.8, 17.25 + i * 0.39, 19.4, 17.57 + i * 0.39, Color("#c08a55"))
	quad(14.0, 6.6, 16.9, 7.4, Color("#dcc48f"))
	quad(14.0, 10.6, 16.9, 11.4, Color("#dcc48f"))
	draw_forest(true)
	if placing != null:
		draw_grid()
	var list = []
	for o in S.d["objs"]:
		if seen(center_of(o), 260.0 * zoom):
			list.append({"d": o["x"] + o["y"] + S.info(o)["z"], "o": o})
	if farmer_at != null:
		list.append({"d": farmer_at.x + farmer_at.y + 0.11, "o": null})
	list.sort_custom(by_depth)
	for e in list:
		if e["o"] == null:
			draw_farmer()
			continue
		draw_obj(e["o"])
		if e["o"]["t"] == "stand" and S.d["clerk"]["hired"]:
			draw_seller(e["o"])
		elif S.aide_works(e["o"]):
			draw_worker(e["o"])
	draw_truck()
	draw_forest(false)
	for i in range(4):
		var cx = fmod(i * 900.0 + clock * 14.0, 3800.0) - 1900.0
		sprite("cloud", Vector2(cx, 180.0 + noise(i, 1) * 900.0), 4.5, 4.5, 0.0, Color(1, 1, 1, 0.07))
	for e in list:
		if e["o"] != null:
			draw_bubble(e["o"])
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func draw_forest(back):
	for f in forest:
		if f["back"] == back and seen(f["p"], 170.0 * zoom):
			var r = 0.0
			if f["k"] != "rock":
				r = sin(clock * 0.9 + f["p"].x * 0.01) * 0.012
			sprite(f["k"], f["p"], f["s"], f["s"], r)

func draw_grid():
	to_cam()
	var far = -S.edge()
	for i in range(far, D.GRID + 1):
		draw_line(iso(i, far), iso(i, D.GRID), Color(1, 1, 1, 0.35), 1.5)
		draw_line(iso(far, i), iso(D.GRID, i), Color(1, 1, 1, 0.35), 1.5)
	var o = placing["o"]
	var z = S.info(o)["z"]
	var col = Color(0.95, 0.25, 0.2, 0.65)
	if place_ok():
		col = Color(1, 1, 0.75, 0.8)
	quad(o["x"] - 0.1, o["y"] - 0.1, o["x"] + z + 0.1, o["y"] + z + 0.1, col)

func squash(o):
	var t = clock - pops.get(key_of(o), -9.0)
	if t < 0.35:
		return 1.0 + sin(t / 0.35 * PI) * 0.09
	return 1.0

func draw_obj(o):
	var i = S.info(o)
	var z = i["z"]
	var base = iso(o["x"] + z, o["y"] + z)
	var k = squash(o)
	var col = Color.WHITE
	if placing != null and is_same(placing["o"], o):
		base += Vector2(0, -8.0 - sin(clock * 5.0) * 3.0)
		if not place_ok():
			col = Color(1, 0.6, 0.55)
	if i["k"] == "field":
		sprite("field", base, 1, 1, 0.0, col)
		if o["crop"] != "":
			draw_crop(o, k)
	elif i["k"] == "pen":
		sprite(o["t"], base, 1, 1, 0.0, col)
		draw_animals(o, i, base)
		sprite(o["t"] + "_front", base, 1, 1, 0.0, col)
	elif i["k"] == "tree":
		draw_tree(o, i, base, k, col)
	elif i["k"] == "hive":
		sprite("hive", base, k, k, 0.0, col)
		to_cam()
		for n in range(3):
			var a = clock * (1.3 + n * 0.3) + n * 2.1 + o["x"]
			var bee = base + Vector2(cos(a) * 42.0, -58.0 + sin(a * 1.7) * 20.0)
			draw_circle(bee, 4.2, Color("#5a3418"))
			draw_circle(bee, 2.9, Color("#ffcf3a"))
	elif o["t"] == "bush" or o["t"] == "appletree":
		sprite(o["t"], base + Vector2(0, -22), k, k, sin(clock + o["x"]) * 0.012, col)
	elif i["k"] == "make" and o["q"].size() > S.made(o):
		var w = sin(clock * 7.0) * 0.012
		sprite(o["t"], base, k + w, k - w, 0.0, col)
		for n in range(3):
			var f = fmod(clock * 0.45 + n / 3.0, 1.0)
			to_cam()
			draw_circle(base + Vector2(-34.0 + f * 22.0, -210.0 - f * 60.0), 6.0 + f * 12.0, Color(1, 1, 1, 0.55 * (1.0 - f)))
	else:
		sprite(o["t"], base, k, k, 0.0, col)

func draw_tree(o, i, base, k, col):
	var at = base + Vector2(0, -22)
	if o["left"] <= 0:
		sprite("stump", at, k, k, 0.0, col)
		return
	var sway = sin(clock + o["x"]) * 0.012
	if S.fruit_ready(o):
		sprite(o["t"], at, k, k, sway, col)
		return
	var s = 1.0
	if o["left"] == D.PICKS:
		# A new tree grows up before its first fruit.
		s = 0.4 + 0.5 * clampf(1.0 - (o["end"] - S.now()) / i["t"], 0.0, 1.0)
	sprite("tree_green", at, k * s, k * s, sway, col)

func draw_crop(o, k):
	var f = growth(o)
	var id = "crop_" + o["crop"]
	var s = crop_scale(f)
	var col = Color(0.72, 0.95, 0.62)
	if f < 0.3:
		id = "crop_sprout"
		col = Color.WHITE
	elif f >= 1.0:
		col = Color.WHITE
	for n in range(PLANTS.size()):
		var p = iso(o["x"] + PLANTS[n].x, o["y"] + PLANTS[n].y) + Vector2(0, -3)
		sprite(id, p, s * k, s * k, sin(clock * 1.8 + o["x"] * 0.8 + n) * 0.05, col)

func draw_animals(o, i, base):
	var z = i["z"]
	var list = []
	for n in range(o["an"].size()):
		var a = n * 2.4 + 0.7
		var t = clock * 0.16 + n * 1.9
		var px = 0.5 + 0.27 * cos(a) + 0.09 * sin(t)
		var py = 0.58 + 0.24 * sin(a) + 0.07 * sin(t * 1.3)
		list.append({"d": px + py, "x": px, "y": py, "n": n, "face": cos(t) - 0.7 * cos(t * 1.3)})
	list.sort_custom(by_depth)
	for a in list:
		var p = base + iso((a["x"] - 1.0) * z, (a["y"] - 1.0) * z)
		var flip = 1.0
		if a["face"] < 0.0:
			flip = -1.0
		var e = o["an"][a["n"]]
		var hop = 0.0
		if e > 0.0 and S.now() < e:
			hop = abs(sin(clock * 3.0 + a["n"])) * 2.5
		sprite(i["a"], p + Vector2(0, 6.0 - hop), flip, 1.0)

func draw_truck():
	var t = clock - truck_at
	var y = 6.0
	if t < 2.2:
		y = 6.0 + 24.0 * (t / 2.2) * (t / 2.2)
	elif t < 4.6:
		var f = 1.0 - (t - 2.2) / 2.4
		y = 6.0 - 22.0 * f * f
	var jig = 0.0
	if t < 4.6:
		jig = abs(sin(clock * 20.0)) * 2.0
	sprite("truck", iso(16.95 + 2.0, y + 2.0) + Vector2(0, -jig))

func draw_bubble(o):
	if placing != null:
		return
	var i = S.info(o)
	var icon = ""
	var up = 150.0
	var mark = false
	if i["k"] == "pen":
		up = 60.0
		if S.pen_ready(o) > 0:
			icon = "i_" + i["give"]
			mark = true
		elif S.pen_hungry(o) > 0:
			icon = "i_" + i["feed"]
	elif i["k"] == "make" and S.made(o) > 0:
		icon = "i_" + S.first_made(o)
		mark = true
	elif i["k"] == "hive" and S.now() >= o["end"]:
		icon = "i_honey"
		up = 95.0
		mark = true
	elif i["k"] == "board" and S.orders_ready() > 0:
		icon = "u_check"
		up = 125.0
	elif i["k"] == "hut" and S.farmer_note != "":
		icon = "u_store"
		if S.farmer_note.begins_with("Not"):
			icon = "u_coin"
	elif i["k"] == "stand" and S.stand_ready() > 0:
		icon = "u_coin"
		up = 140.0
		mark = true
	if icon == "":
		return
	var p = center_of(o) + Vector2(0, -up)
	if mark:
		p += Vector2(0, -abs(sin(clock * 3.5)) * 9.0)
	draw_set_transform(to_screen(p), 0.0, Vector2(zoom, zoom))
	var fill = Color("#fffaf0")
	if icon == "u_check":
		fill = Color("#7cc94a")
	draw_colored_polygon(PackedVector2Array([Vector2(-10, 22), Vector2(10, 22), Vector2(0, 38)]), Color("#6b4320"))
	draw_circle(Vector2.ZERO, 30.0, Color("#6b4320"))
	draw_circle(Vector2.ZERO, 27.0, fill)
	draw_texture_rect(S.tex(icon), Rect2(-20, -20, 40, 40), false)
