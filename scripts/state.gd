extends Node
# Game rules, timers and saving. Everything runs offline on the device clock.

const D = preload("res://scripts/data.gd")
const SOLO = "user://farm.save"
const SHARED = "user://shared.save"
const ORDER_SLOTS = 6
const STAND_SLOTS = 6

var world = null
var ui = null
var d = {}
var dirty = false
var save_wait = 0.0
var tex_cache = {}
var snd_cache = {}
var players = []
var player_i = 0
var quiet = false

func _ready():
	randomize()
	for i in range(6):
		var p = AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	if not load_game():
		new_game()
	tidy()

func _process(delta):
	save_wait += delta
	if dirty and save_wait > 3.0 and world.placing == null:
		save_game()

func _notification(what):
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		save_game()

func now():
	return Time.get_unix_time_from_system() + Net.offset

func tex(id):
	if not tex_cache.has(id):
		tex_cache[id] = load("res://art/" + id + ".svg")
	return tex_cache[id]

func sfx(id, pitch = 1.0):
	if quiet:
		return
	if volume() <= 0.0:
		return
	if not snd_cache.has(id):
		snd_cache[id] = load("res://sfx/" + id + ".wav")
	var p = players[player_i]
	player_i = (player_i + 1) % players.size()
	p.stream = snd_cache[id]
	p.pitch_scale = pitch
	p.volume_db = linear_to_db(volume()) - 6.0
	p.play()

func volume():
	return d.get("vol", 0.8)

func ui_size():
	return d.get("ui", 1.0)

# Uses a portrait or landscape base size, then applies the chosen UI size.
func fit_screen():
	var root = get_tree().root
	var base = Vector2i(1280, 720)
	if root.size.y > root.size.x:
		base = Vector2i(720, 1280)
	if root.content_scale_size != base:
		root.content_scale_size = base
	var old = root.content_scale_factor
	if not is_equal_approx(old, ui_size()):
		root.content_scale_factor = ui_size()
		world.zoom *= old / ui_size()

# ---------- save ----------

func new_game():
	d = {
		"v": 1, "coins": 100, "xp": 0, "level": 1, "vol": 0.8, "ui": 1.0,
		"items": {"wheat": 4}, "cap": {"silo": 50, "barn": 50},
		"objs": [], "orders": [], "stand": [], "stats": {}, "goal": 0,
	}
	var start = [["house", 5, 1], ["barn", 8, 1], ["silo", 11, 1], ["board", 14, 5], ["stand", 14, 9]]
	for s in start:
		d["objs"].append(make_obj(s[0], s[1], s[2]))
	for i in range(6):
		var o = make_obj("field", 8 + i % 3, 6 + int(i / 3))
		if i < 4:
			o["crop"] = "wheat"
			o["end"] = now()
		d["objs"].append(o)
	for i in range(STAND_SLOTS):
		d["stand"].append({})
	for i in range(ORDER_SLOTS):
		d["orders"].append(make_order(i))
	touch()

func save_path():
	if Net.code != "":
		return SHARED
	return SOLO

func load_game():
	if not FileAccess.file_exists(save_path()):
		return false
	var f = FileAccess.open(save_path(), FileAccess.READ)
	if f == null:
		return false
	var v = f.get_var()
	f.close()
	if typeof(v) != TYPE_DICTIONARY or not v.has("objs"):
		return false
	d = v
	return true

func save_game():
	if world != null:
		world.place_cancel()
	var f = FileAccess.open(save_path(), FileAccess.WRITE)
	if f != null:
		f.store_var(d)
		f.close()
	if Net.code != "":
		Net.save_meta()
	dirty = false
	save_wait = 0.0

func touch():
	dirty = true

# ---------- shared farm ----------

func new_id():
	return str(randi()) + str(randi() % 1000)

# Adds the ids that older saves do not have.
func tidy():
	for o in d["objs"]:
		if not o.has("id"):
			o["id"] = new_id()
	for o in d["orders"]:
		if not o.has("id"):
			o["id"] = new_id()
	if not d.has("seq"):
		d["seq"] = {}

func open_farm():
	var vol = volume()
	var size = ui_size()
	ui.reset()
	if not load_game():
		new_game()
	d["vol"] = vol
	d["ui"] = size
	tidy()

func obj_by(id):
	var found = null
	for o in d["objs"]:
		if o["id"] == id:
			found = o
	return found

func shared_copy():
	var c = d.duplicate(true)
	c.erase("vol")
	c.erase("ui")
	var p = world.placing
	if p != null:
		for i in range(d["objs"].size()):
			if is_same(d["objs"][i], p["o"]):
				if p["new"]:
					c["objs"].remove_at(i)
				else:
					c["objs"][i]["x"] = p["x"]
					c["objs"][i]["y"] = p["y"]
				break
	return c

# Takes the farm from the server, then repeats our actions that it has not seen.
func set_state(farm):
	var p = world.placing
	var at = Vector2.ZERO
	if p != null:
		at = Vector2(p["o"]["x"], p["o"]["y"])
	var old = {}
	for o in d["objs"]:
		old[o["id"]] = o
	var level = d["level"]
	farm["vol"] = volume()
	farm["ui"] = ui_size()
	d = farm
	tidy()
	for i in range(d["objs"].size()):
		var o = d["objs"][i]
		if old.has(o["id"]):
			var keep = old[o["id"]]
			keep.clear()
			keep.merge(o)
			d["objs"][i] = keep
	var seen = d["seq"].get(Net.dev, 0)
	var left = []
	quiet = true
	for e in Net.pending:
		if e[0] > seen:
			left.append(e)
			callv("op_" + e[1], e[2])
			d["seq"][Net.dev] = e[0]
	quiet = false
	Net.pending = left
	if p != null:
		if p["new"]:
			d["objs"].append(p["o"])
		else:
			p["x"] = p["o"]["x"]
			p["y"] = p["o"]["y"]
			p["o"]["x"] = int(at.x)
			p["o"]["y"] = int(at.y)
	if d["level"] > level:
		sfx("level")
		ui.level_up()
	touch()

# Every change to the farm goes through here so it can be shared.
func run(op, args = []):
	var ok = callv("op_" + op, args)
	if ok and Net.code != "":
		Net.push(op, args)
	return ok

# Forces an upload without changing anything.
func op_touch():
	return true

func op_plant(id, crop):
	var o = obj_by(id)
	return o != null and plant(o, crop)

func op_harvest(id):
	var o = obj_by(id)
	return o != null and ripe(o) and harvest(o)

func op_collect(id):
	var o = obj_by(id)
	if o == null:
		return 0
	return pen_collect(o)

func op_feed(id):
	var o = obj_by(id)
	if o == null:
		return 0
	return pen_feed(o)

func op_animal(id, n):
	var o = obj_by(id)
	if o == null or o["an"].size() != n or n >= info(o)["cap"] or not pay(info(o)["ac"] * n):
		return false
	o["an"].append(0.0)
	return true

func op_make(id, r):
	var o = obj_by(id)
	return o != null and make(o, r)

func op_made(id):
	var o = obj_by(id)
	if o == null:
		return []
	return collect_made(o)

func op_slot(id, n):
	var o = obj_by(id)
	if o == null or o["slots"] != n or not pay(slot_cost(o)):
		return false
	o["slots"] += 1
	return true

func op_send(i, id):
	return d["orders"][i]["id"] == id and send_order(i)

func op_drop(i, id):
	if d["orders"][i]["id"] != id:
		return false
	drop_order(i)
	return true

func op_list(slot, id, n, price, secs):
	return list_sale(slot, id, n, price, secs)

func op_sale(slot, k):
	if not sold(slot) or d["stand"][slot].get("k", "") != k:
		return 0
	return take_sale(slot)

func op_sell(id, n):
	if have(id) < n:
		return false
	earn(n * quick_price(id))
	take_item(id, n)
	return true

func op_cap(s, cap):
	return d["cap"][s] == cap and upgrade_cap(s)

func op_goal(i):
	if d["goal"] != i or goal() == null:
		return 0
	return claim_goal()

func op_place(t, id, x, y):
	var o = make_obj(t, x, y)
	o["id"] = id
	if count(t) >= max_of(t) or not can_place(o, x, y) or not pay(cost_of(t)):
		return false
	d["objs"].append(o)
	if D.THINGS[t]["k"] == "deco":
		add_xp(2 + int(D.THINGS[t]["c"] / 20))
	return true

func op_move(id, x, y):
	var o = obj_by(id)
	if o == null or not can_place(o, x, y):
		return false
	o["x"] = x
	o["y"] = y
	touch()
	return true

func quick_price(id):
	return max(1, int(D.ITEMS[id]["p"] * 0.6))

# ---------- basics ----------

func make_obj(t, x, y):
	var o = {"t": t, "x": x, "y": y, "id": new_id()}
	var k = D.THINGS[t]["k"]
	if k == "field":
		o["crop"] = ""
		o["end"] = 0.0
	elif k == "pen":
		o["an"] = [0.0]
	elif k == "make":
		o["q"] = []
		o["slots"] = 3
	return o

func info(o):
	return D.THINGS[o["t"]]

func have(id):
	return d["items"].get(id, 0)

func used(store):
	var n = 0
	for id in d["items"]:
		if D.ITEMS[id]["s"] == store:
			n += d["items"][id]
	return n

func room(id):
	var s = D.ITEMS[id]["s"]
	return d["cap"][s] - used(s)

func add_item(id, n):
	d["items"][id] = have(id) + n
	touch()

func take_item(id, n):
	d["items"][id] = have(id) - n
	if d["items"][id] <= 0:
		d["items"].erase(id)
	touch()

func has_all(need):
	for id in need:
		if have(id) < need[id]:
			return false
	return true

func stat(id, n = 1):
	d["stats"][id] = d["stats"].get(id, 0) + n
	touch()

func xp_need():
	var l = d["level"]
	return 10 * l * l + 6 * l

func add_xp(n):
	d["xp"] += n
	var up = false
	while d["xp"] >= xp_need():
		d["xp"] -= xp_need()
		d["level"] += 1
		d["coins"] += 10 * d["level"]
		up = true
	if up:
		sfx("level")
		if ui != null and not quiet:
			ui.level_up()
	touch()

func pay(n):
	if d["coins"] < n:
		sfx("no")
		if not quiet:
			ui.toast("Not enough coins")
		return false
	d["coins"] -= n
	touch()
	return true

func earn(n):
	d["coins"] += n
	touch()

func unlocked(l):
	return d["level"] >= l

func unlocks_at(l):
	var out = []
	for id in D.CROPS:
		if D.CROPS[id]["l"] == l:
			out.append(["i_" + id, D.ITEMS[id]["n"]])
	for id in D.THINGS:
		if D.THINGS[id]["l"] == l and D.THINGS[id]["cat"] != "":
			out.append([id, D.THINGS[id]["n"]])
	for id in D.RECIPES:
		if D.RECIPES[id]["l"] == l:
			out.append(["i_" + id, D.ITEMS[id]["n"]])
	return out

# ---------- things on the farm ----------

func count(t):
	var n = 0
	for o in d["objs"]:
		if o["t"] == t:
			n += 1
	return n

func max_of(t):
	if t == "field":
		return min(6 + 3 * (d["level"] - 1), D.THINGS[t]["m"])
	return D.THINGS[t]["m"]

func cost_of(t, minus = 0):
	var c = D.THINGS[t]["c"]
	var n = count(t) - minus
	if t == "field":
		return c + 5 * max(0, n - 6)
	if D.THINGS[t]["k"] == "pen":
		return c * (1 + 2 * n)
	return c

func can_place(o, x, y):
	var z = info(o)["z"]
	if x < 0 or y < 0 or x + z > D.GRID or y + z > D.GRID:
		return false
	for b in d["objs"]:
		if is_same(b, o):
			continue
		var bz = info(b)["z"]
		if x < b["x"] + bz and b["x"] < x + z and y < b["y"] + bz and b["y"] < y + z:
			return false
	return true

func free_spot(o, cx, cy):
	var best = Vector2(-1, -1)
	var bd = 9999.0
	for x in range(D.GRID):
		for y in range(D.GRID):
			var dist = Vector2(x - cx, y - cy).length()
			if dist < bd and can_place(o, x, y):
				bd = dist
				best = Vector2(x, y)
	return best

# ---------- fields ----------

func ripe(o):
	return o["crop"] != "" and now() >= o["end"]

func plant(o, crop):
	if o["crop"] != "" or not pay(D.CROPS[crop]["c"]):
		return false
	o["crop"] = crop
	o["end"] = now() + D.CROPS[crop]["t"]
	stat("plant")
	return true

func harvest(o):
	var c = o["crop"]
	if room(c) < 2:
		return false
	add_item(c, 2)
	o["crop"] = ""
	stat("harvest")
	add_xp(D.ITEMS[c]["xp"])
	return true

# ---------- pens: each animal is 0 when hungry, else the time it finishes ----------

func pen_ready(o):
	var n = 0
	for e in o["an"]:
		if e > 0.0 and now() >= e:
			n += 1
	return n

func pen_hungry(o):
	return o["an"].count(0.0)

func pen_collect(o):
	var id = info(o)["give"]
	var n = 0
	for i in range(o["an"].size()):
		var e = o["an"][i]
		if e > 0.0 and now() >= e and room(id) > 0:
			o["an"][i] = 0.0
			add_item(id, 1)
			n += 1
	if n > 0:
		stat(id, n)
		add_xp(n * D.ITEMS[id]["xp"])
	return n

func pen_feed(o):
	var i = info(o)
	var n = 0
	for k in range(o["an"].size()):
		if o["an"][k] == 0.0 and have(i["feed"]) > 0:
			take_item(i["feed"], 1)
			o["an"][k] = now() + i["t"]
			n += 1
	return n

# ---------- production ----------

func make(o, id):
	var r = D.RECIPES[id]
	if o["q"].size() >= o["slots"] or not has_all(r["in"]):
		return false
	for k in r["in"]:
		take_item(k, r["in"][k])
	var begin = now()
	if o["q"].size() > 0:
		begin = max(begin, o["q"][-1]["end"])
	o["q"].append({"r": id, "end": begin + r["t"]})
	touch()
	return true

func made(o):
	var n = 0
	for e in o["q"]:
		if now() >= e["end"]:
			n += 1
	return n

func collect_made(o):
	var got = []
	while o["q"].size() > 0 and now() >= o["q"][0]["end"]:
		var id = o["q"][0]["r"]
		var n = D.RECIPES[id]["o"]
		if room(id) < n:
			break
		o["q"].remove_at(0)
		add_item(id, n)
		stat(id)
		stat("make")
		add_xp(D.ITEMS[id]["xp"])
		got.append(id)
	return got

func slot_cost(o):
	return 60 * (o["slots"] - 2) * (o["slots"] - 2)

# ---------- orders ----------

func orderable():
	var out = []
	for id in D.CROPS:
		if unlocked(D.CROPS[id]["l"]):
			out.append(id)
	for t in D.THINGS:
		if D.THINGS[t]["k"] == "pen" and count(t) > 0:
			out.append(D.THINGS[t]["give"])
	for id in D.RECIPES:
		var r = D.RECIPES[id]
		if r["b"] == "mill" or not unlocked(r["l"]) or count(r["b"]) == 0:
			continue
		var ok = true
		for k in r["in"]:
			if not source_ready(k):
				ok = false
		if ok:
			out.append(id)
	return out

func source_ready(id):
	if D.CROPS.has(id):
		return unlocked(D.CROPS[id]["l"])
	if D.RECIPES.has(id):
		return count(D.RECIPES[id]["b"]) > 0 and unlocked(D.RECIPES[id]["l"])
	for t in D.THINGS:
		if D.THINGS[t].get("give", "") == id:
			return count(t) > 0
	return false

func make_order(slot):
	var pool = orderable()
	pool.shuffle()
	var kinds = min(pool.size(), randi_range(1, min(3, 1 + int(d["level"] / 2))))
	var need = {}
	var value = 0
	var xp = 0
	for i in range(kinds):
		var id = pool[i]
		var p = D.ITEMS[id]["p"]
		var budget = randf_range(12.0, 24.0) + d["level"] * randf_range(5.0, 11.0)
		var n = clampi(int(budget / p), 1, 12)
		if d["level"] == 1:
			n = 3 + slot
		need[id] = n
		value += n * p
		xp += n * D.ITEMS[id]["xp"]
	return {"need": need, "coins": int(value * randf_range(1.3, 1.6)) + 3, "xp": int(xp * 0.8) + 2, "at": 0.0, "who": randi_range(0, 11), "id": new_id()}

func send_order(i):
	var o = d["orders"][i]
	if o["at"] > now() or not has_all(o["need"]):
		return false
	for id in o["need"]:
		take_item(id, o["need"][id])
	d["orders"][i] = make_order(i)
	d["orders"][i]["at"] = now() + 4.0
	earn(o["coins"])
	stat("order")
	add_xp(o["xp"])
	return true

func drop_order(i):
	d["orders"][i] = make_order(i)
	d["orders"][i]["at"] = now() + 20.0
	touch()

func orders_ready():
	var n = 0
	for o in d["orders"]:
		if o["at"] <= now() and has_all(o["need"]):
			n += 1
	return n

# ---------- farm stand ----------

func list_sale(slot, id, n, price, secs):
	if have(id) < n or not d["stand"][slot].is_empty():
		return false
	take_item(id, n)
	d["stand"][slot] = {"id": id, "n": n, "coins": price, "end": now() + secs, "k": new_id()}
	return true

func sold(slot):
	var s = d["stand"][slot]
	return not s.is_empty() and now() >= s["end"]

func stand_ready():
	var n = 0
	for i in range(STAND_SLOTS):
		if sold(i):
			n += 1
	return n

func take_sale(slot):
	var c = d["stand"][slot]["coins"]
	stat("sell")
	earn(c)
	d["stand"][slot] = {}
	return c

# ---------- storage ----------

func cap_cost(s):
	var k = int((d["cap"][s] - 50) / 25) + 1
	return 50 * k * k

func upgrade_cap(s):
	if pay(cap_cost(s)):
		d["cap"][s] += 25
		return true
	return false

# ---------- goals ----------

func goal():
	if d["goal"] >= D.GOALS.size():
		return null
	return D.GOALS[d["goal"]]

func goal_value():
	var g = goal()
	if g[1] == "level":
		return d["level"]
	if D.THINGS.has(g[1]):
		return count(g[1])
	return d["stats"].get(g[1], 0)

func claim_goal():
	var g = goal()
	if g != null and goal_value() >= g[2]:
		d["goal"] += 1
		earn(g[3])
		return g[3]
	return 0
