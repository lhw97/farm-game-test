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
var helper_wait = 3.0
var farmer_note = ""
var hush = false
var on_duty = {}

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
	helper_wait -= delta
	if helper_wait <= 0.0 and world != null and ui != null:
		helper_wait = D.HELPERS["gap"]
		helpers_step()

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
		"objs": [], "orders": [], "stand": [], "stats": {}, "goal": 0, "land": 0, "specials": [new_special(0.0)], "sp_fast": 0, "cap100": true, "cap_ups": {"silo": 0, "barn": 0},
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
	for o in d["objs"]:
		var k = info(o)["k"]
		if (k == "make" or k == "pen") and not o.has("up"):
			o["lv"] = 1
			o["up"] = {"par": 0, "out": 0, "spd": 0, "luck": 0}
	for o in d["objs"]:
		if o.has("up") and not o["up"].has("luck"):
			o["up"]["luck"] = 0
	if not d.has("specials"):
		d["specials"] = [d.get("special", new_special(0.0))]
		d["sp_fast"] = 0
	d.erase("special")
	# One time: storage upgrades bought at +25 now count as +100.
	if not d.has("cap100"):
		d["cap100"] = true
		for s in d["cap"]:
			d["cap"][s] = 50 + int((d["cap"][s] - 50) / 25) * 100
	# One time: past storage upgrades count with the new sizes, and never lose space.
	if not d.has("cap_ups"):
		d["cap_ups"] = {}
		for s in d["cap"]:
			var ups = int((d["cap"][s] - 50) / 100)
			var size = 50
			for i in range(ups):
				size += space_step(i)
			d["cap_ups"][s] = ups
			d["cap"][s] = max(d["cap"][s], size)
	for i in range(d["specials"].size()):
		if not d["specials"][i].has("tier"):
			d["specials"][i]["tier"] = i
	if not d.has("land"):
		d["land"] = 0
	for o in d["orders"]:
		if not o.has("id"):
			o["id"] = new_id()
	# Orders 7 to 12 from before they were big.
	for i in range(ORDER_SLOTS, d["orders"].size()):
		if not d["orders"][i].has("big"):
			make_big(d["orders"][i])
	if not d.has("farmer"):
		d["farmer"] = {"crop": "", "spot": "", "at": 0.0}
	if not d.has("clerk"):
		d["clerk"] = {"hired": false, "mode": 1, "keep": {}}
	# Every assistant has the end of the paid time, and the seconds left when paused.
	for h in [d["farmer"], d["clerk"]] + d["objs"]:
		if h.has("aide"):
			h["aide"] = 1
		if (h.has("aide") or h.has("crop") and h.has("spot") or h.has("keep")) and not h.has("left"):
			h["end"] = 0.0
			h["left"] = 0
			h.erase("on")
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
	c["ver"] = D.VERSION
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

func op_fruit(id):
	var o = obj_by(id)
	if o == null or info(o)["k"] != "tree" or not fruit_ready(o) or room(info(o)["give"]) < info(o)["y"]:
		return 0
	gain(info(o)["give"], info(o)["y"])
	o["left"] -= 1
	o["end"] = now() + info(o)["t"]
	return info(o)["y"]

func op_replant(id):
	var o = obj_by(id)
	if o == null or info(o)["k"] != "tree" or o["left"] > 0 or not pay(replant_cost(o)):
		return false
	o["left"] = D.PICKS
	o["end"] = now() + info(o)["t"]
	return true

func op_clear(id):
	var o = obj_by(id)
	if o == null or info(o)["k"] != "tree" or o["left"] > 0:
		return false
	for i in range(d["objs"].size()):
		if is_same(d["objs"][i], o):
			d["objs"].remove_at(i)
			break
	touch()
	return true

func op_honey(id):
	var o = obj_by(id)
	if o == null or info(o)["k"] != "hive" or now() < o["end"] or room("honey") < info(o)["y"]:
		return 0
	gain("honey", info(o)["y"])
	o["end"] = now() + hive_time(o)
	return info(o)["y"]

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
	if o == null or o["an"].size() != n or n >= pen_cap(o) or not pay(info(o)["ac"] * n):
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

func op_level(id, lv):
	var o = obj_by(id)
	if o == null or o["lv"] != lv or lv >= max_lv(o) or not pay(level_cost(o)):
		return false
	o["lv"] += 1
	return true

func op_spend(id, k, n):
	var o = obj_by(id)
	if o == null or o["up"][k] != n or points(o) < 1 or n >= up_max(o, k) or (k == "luck" and not mastered(o)):
		return false
	o["up"][k] += 1
	if o.has("q"):
		replan(o)
	touch()
	return true

func op_land(n):
	if d["land"] != n or n >= D.LAND.size() or not pay(D.LAND[n]):
		return false
	d["land"] += 1
	return true

func op_more_orders(n):
	if d["orders"].size() != n or n >= ORDER_SLOTS + D.MORE_ORDERS.size() or not pay(D.MORE_ORDERS[n - ORDER_SLOTS]):
		return false
	d["orders"].append(make_order(n))
	return true

func op_sp_start(id):
	var i = special_by(id)
	return i >= 0 and start_special(d["specials"][i])

func op_sp_send(id):
	var i = special_by(id)
	return i >= 0 and send_special(i)

func op_sp_new(id):
	var i = special_by(id)
	if i < 0 or special_state(d["specials"][i]) != "lost":
		return false
	d["specials"][i] = new_special(d["specials"][i]["end"] + special_wait(D.SPECIAL["retry"]), i)
	touch()
	return true

func op_sp_more(n):
	if d["specials"].size() != n or n > D.MORE_SPECIALS.size() or not pay(D.MORE_SPECIALS[n - 1]):
		return false
	d["specials"].append(new_special(0.0, n))
	return true

# Orders that are already waiting get the shorter wait too.
func op_sp_fast(n):
	if d["sp_fast"] != n or n >= D.FASTER_SPECIALS.size() or not pay(D.FASTER_SPECIALS[n]):
		return false
	d["sp_fast"] += 1
	for s in d["specials"]:
		if special_state(s) == "wait":
			s["at"] = now() + (s["at"] - now()) * (10.0 - d["sp_fast"]) / (10.0 - n)
	return true

func op_send(i, id):
	return d["orders"][i]["id"] == id and send_order(i)

func op_drop(i, id):
	if d["orders"][i]["id"] != id:
		return false
	drop_order(i)
	return true

func op_more_stand(n):
	if d["stand"].size() != n or n >= STAND_SLOTS + D.MORE_STAND.size() or not pay(D.MORE_STAND[n - STAND_SLOTS]):
		return false
	d["stand"].append({})
	return true

func op_farmer(k, v):
	d["farmer"][k] = v
	touch()
	return true

# Pays an assistant for more minutes. who: "farmer", "clerk" or the id of a building.
func op_shift(who, mins):
	var h = helper(who)
	if h == null or not can_work(h) or not D.SHIFTS.has(mins) or not pay(shift_cost(who, mins)):
		return false
	h["end"] = now() + shift_left(h) + mins * 60.0
	h["left"] = 0
	return true

func op_pause(who):
	var h = helper(who)
	if h == null or not on_shift(h):
		return false
	h["left"] = int(ceil(shift_left(h)))
	h["end"] = 0.0
	touch()
	return true

func op_resume(who):
	var h = helper(who)
	if h == null or not can_work(h) or on_shift(h) or h["left"] < 1:
		return false
	h["end"] = now() + h["left"]
	h["left"] = 0
	touch()
	return true

# Harvests and replants these fields. Returns how many were done.
func op_tend(ids):
	var f = d["farmer"]
	var n = 0
	if not on_shift(f) or count("hut") == 0:
		return 0
	for id in ids:
		var o = obj_by(id)
		if o == null or tend_block(o) != "":
			continue
		var crop = next_crop(o)
		if o["crop"] != "":
			harvest(o)
		plant(o, crop)
		f["spot"] = id
		f["at"] = now()
		n += 1
	return n

# Gives back every spent point. n is the number of spent points.
func op_reset(id, n):
	var o = obj_by(id)
	if o == null or not o.has("up") or n < 1 or spent(o) != n:
		return false
	clear_up(o)
	return true

# Back to level 1 for all the coins that were paid, the assistant included.
func op_refund(id, lv):
	var o = obj_by(id)
	if o == null or not o.has("up") or lv < 2 or o["lv"] != lv:
		return false
	d["coins"] += refund_of(o)
	o["lv"] = 1
	o.erase("aide")
	o.erase("end")
	o.erase("left")
	clear_up(o)
	return true

# Hires the assistant of a fully upgraded building.
func op_aide(id):
	var o = obj_by(id)
	if o == null or o.has("aide") or not complete(o) or not pay(level_cost(o)):
		return false
	o["aide"] = 1
	o["end"] = 0.0
	o["left"] = 0
	return true

# Collects what is done and fills the queue again. Returns how many things were done.
func op_work(ids):
	var n = 0
	hush = true
	for id in ids:
		var o = obj_by(id)
		if o == null or not aide_works(o):
			continue
		n += collect_made(o).size()
		while o["q"].size() < o["slots"]:
			var r = next_recipe(o)
			if r == "" or not make(o, r):
				break
			o["last"] = r
			n += 1
	hush = false
	return n

func op_hire():
	if d["clerk"]["hired"] or not unlocked(D.CLERK["l"]) or not pay(D.CLERK["c"]):
		return false
	d["clerk"]["hired"] = true
	return true

func op_clerk_set(k, v):
	d["clerk"][k] = v
	touch()
	return true

# How many of an item the sales assistant leaves in storage. Below 0 means never sell it.
func op_keep(id, n):
	if n < 0:
		d["clerk"]["keep"].erase(id)
	else:
		d["clerk"]["keep"][id] = n
	touch()
	return true

# got: [slot, sale id] to collect. put: [slot, item, amount] to offer. Returns how many were done.
func op_clerk(got, put):
	var c = d["clerk"]
	var n = 0
	if not c["hired"] or not on_shift(c):
		return 0
	for g in got:
		if sold(g[0]) and d["stand"][g[0]].get("k", "") == g[1]:
			take_sale(g[0])
			n += 1
	for p in put:
		if c["keep"].has(p[1]) and have(p[1]) - p[2] >= c["keep"][p[1]]:
			if list_sale(p[0], p[1], p[2], sale_price(p[1], p[2], c["mode"]), sale_secs(p[2], c["mode"])):
				n += 1
	return n

func op_list(slot, id, n, price, secs):
	if n > stand_max():
		return false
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
	elif k == "tree":
		o["left"] = D.PICKS
		o["end"] = now() + D.THINGS[t]["t"]
	elif k == "hive":
		o["end"] = now() + D.THINGS[t]["t"]
	if k == "make" or k == "pen":
		o["lv"] = 1
		o["up"] = {"par": 0, "out": 0, "spd": 0, "luck": 0}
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
	if D.CLERK["l"] == l:
		out.append(["seller", "Sales assistant"])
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
		var f = D.FIELDS
		var slow = min(d["level"], f["boost_level"]) - 1
		var fast = max(0, d["level"] - f["boost_level"])
		return min(f["start"] + f["each"] * slow + f["boost"] * fast, D.THINGS[t]["m"])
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
	if x < -edge() or y < -edge() or x + z > D.GRID or y + z > D.GRID:
		return false
	for b in d["objs"]:
		if is_same(b, o):
			continue
		var bz = info(b)["z"]
		if x < b["x"] + bz and b["x"] < x + z and y < b["y"] + bz and b["y"] < y + z:
			return false
	return true

func free_spot(o, cx, cy):
	var best = Vector2(-999, -999)
	var bd = 9999.0
	for x in range(-edge(), D.GRID):
		for y in range(-edge(), D.GRID):
			var dist = Vector2(x - cx, y - cy).length()
			if dist < bd and can_place(o, x, y):
				bd = dist
				best = Vector2(x, y)
	return best

func edge():
	return d["land"] * 2

# ---------- building upgrades ----------

func up_max(o, k):
	if k == "par" and info(o)["k"] == "pen":
		return 3
	return D.UPS[k]

func max_lv(o):
	return 1 + up_max(o, "par") + up_max(o, "out") + up_max(o, "spd") + up_max(o, "luck")

func points(o):
	return o["lv"] - 1 - o["up"]["par"] - o["up"]["out"] - o["up"]["spd"] - o["up"]["luck"]

# True when the three normal upgrades are full.
func mastered(o):
	for k in ["par", "out", "spd"]:
		if o["up"][k] < up_max(o, k):
			return false
	return true

# Decided by the finish time, so both players always get the same result.
func lucky(o, end, n):
	var v = sin(fmod(end, 100000.0) * 12.9898 + n * 78.233) * 43758.5453
	return v - floor(v) < 0.05 * o["up"]["luck"]

func cheer(id):
	if not quiet and not hush:
		sfx("coin", 1.2)
		ui.toast("Lucky! Double " + D.ITEMS[id]["n"].to_lower())

func spent(o):
	var n = 0
	for k in o["up"]:
		n += o["up"][k]
	return n

func clear_up(o):
	# His paid time waits while points are being moved around.
	if o.has("aide"):
		op_pause(o["id"])
	for k in o["up"]:
		o["up"][k] = 0
	if o.has("q"):
		replan(o)
	touch()

func refund_of(o):
	var n = 0
	for lv in range(1, o["lv"]):
		n += (50 + info(o)["c"]) * lv
	if o.has("aide"):
		n += level_cost(o)
	return n

func aide_works(o):
	return o.has("aide") and on_shift(o) and complete(o)

func level_cost(o):
	return (50 + info(o)["c"]) * o["lv"]

func speed(o):
	return 1.0 + 0.1 * o["up"]["spd"]

func time_of(o, id):
	return D.RECIPES[id]["t"] / speed(o)

func out_of(o, id):
	return D.RECIPES[id]["o"] + o["up"]["out"]

func pen_cap(o):
	return info(o)["cap"] + o["up"]["par"]

func pen_time(o):
	return info(o)["t"] / speed(o)

func item_time(e):
	return e.get("dur", float(D.RECIPES[e["r"]]["t"]))

# When the next item can start: now if a place is free, else when one frees up.
func next_start(busy, lanes):
	var ends = []
	for t in busy:
		if t > now():
			ends.append(t)
	if ends.size() < lanes:
		return now()
	ends.sort()
	return ends[ends.size() - lanes]

# Starts waiting items again with the new speed and number of places.
func replan(o):
	var busy = []
	var waiting = []
	for e in o["q"]:
		if e["end"] - item_time(e) > now() + 0.05:
			waiting.append(e)
		else:
			busy.append(e["end"])
	for e in waiting:
		e["dur"] = time_of(o, e["r"])
		e["end"] = next_start(busy, 1 + o["up"]["par"]) + e["dur"]
		busy.append(e["end"])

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

# ---------- helpers ----------

# The record of an assistant, or null when not hired.
func helper(who):
	var h = null
	if who == "farmer":
		if count("hut") > 0:
			h = d["farmer"]
	elif who == "clerk":
		if d["clerk"]["hired"]:
			h = d["clerk"]
	else:
		var o = obj_by(who)
		if o != null and o.has("aide"):
			h = o
	return h

func shift_cost(who, mins):
	if D.PAY.has(who):
		return D.PAY[who] * mins
	return int((info(obj_by(who))["c"] + 50) / 10) * mins

# After a reset, a building's assistant waits until all upgrades are full.
func can_work(h):
	return not h.has("aide") or complete(h)

func on_shift(h):
	return now() < h["end"]

# Paid seconds that are left, also while paused.
func shift_left(h):
	if on_shift(h):
		return h["end"] - now()
	return float(h["left"])

# Tells the player when paid time has run out.
func shift_news():
	var busy = {}
	if on_shift(d["farmer"]):
		busy["farmer"] = "Farm assistant"
	if on_shift(d["clerk"]):
		busy["clerk"] = "Sales assistant"
	for o in d["objs"]:
		if o.has("aide") and on_shift(o):
			busy[o["id"]] = info(o)["n"] + " assistant"
	for who in on_duty:
		if not busy.has(who):
			var h = helper(who)
			if h != null and h["left"] < 1:
				ui.toast(on_duty[who] + " has finished the paid time")
	on_duty = busy

# Only one device does the work at a time, so two players do not repeat each other.
func helpers_step():
	shift_news()
	var jobs = farm_jobs()
	if not Net.helper_turn():
		return
	if jobs.size() > 0:
		var ids = []
		var crops = []
		for o in jobs:
			ids.append(o["id"])
			crops.append(o["crop"])
		if run("tend", [ids]) > 0:
			world.tended(jobs, crops)
	clerk_step()
	var ids = []
	for o in d["objs"]:
		if aide_works(o):
			ids.append(o["id"])
	if ids.size() > 0:
		run("work", [ids])

# True when every upgrade is full. Only buildings with a queue get an assistant.
func complete(o):
	return o.has("q") and mastered(o) and o["up"]["luck"] >= up_max(o, "luck")

# The recipe after the last one in the building's order, skipping any without enough ingredients.
func next_recipe(o):
	var list = []
	for id in D.RECIPES:
		if D.RECIPES[id]["b"] == o["t"] and unlocked(D.RECIPES[id]["l"]):
			list.append(id)
	var start = 0
	for i in range(list.size()):
		if list[i] == o.get("last", ""):
			start = i + 1
	for i in range(list.size()):
		var id = list[(start + i) % list.size()]
		if has_all(D.RECIPES[id]["in"]):
			return id
	return ""

func next_crop(o):
	if d["farmer"]["crop"] != "":
		return d["farmer"]["crop"]
	return o["crop"]

# Why the farm assistant can't work on a field now: "" means he can, "rest" means nothing to do.
func tend_block(o):
	if o["t"] != "field":
		return "rest"
	var crop = next_crop(o)
	if crop == "" or (o["crop"] != "" and not ripe(o)):
		return "rest"
	if o["crop"] != "" and room(o["crop"]) < 2:
		return "The silo is full"
	if d["coins"] < D.CROPS[crop]["c"]:
		return "Not enough coins for seeds"
	return ""

# The next few fields that need work, close together.
func farm_jobs():
	farmer_note = ""
	var out = []
	if not on_shift(d["farmer"]) or count("hut") == 0:
		return out
	var all = []
	for o in d["objs"]:
		if world.placing != null and is_same(world.placing["o"], o):
			continue
		var why = tend_block(o)
		if why == "":
			all.append(o)
		elif why != "rest":
			farmer_note = why
	while all.size() > 0 and out.size() < D.HELPERS["fields"]:
		var best = 0
		if out.size() > 0:
			var near = 9999.0
			for i in range(all.size()):
				var gap = Vector2(all[i]["x"] - out[0]["x"], all[i]["y"] - out[0]["y"]).length()
				if gap < near:
					near = gap
					best = i
		out.append(all[best])
		all.remove_at(best)
	return out

# Collects finished sales, then fills the free places with what brings the most coins.
func clerk_step():
	var c = d["clerk"]
	if not c["hired"] or not on_shift(c):
		return
	var got = []
	var free = []
	for i in range(d["stand"].size()):
		if sold(i):
			got.append([i, d["stand"][i].get("k", "")])
			free.append(i)
		elif d["stand"][i].is_empty():
			free.append(i)
	var extra = {}
	for id in c["keep"]:
		if have(id) > c["keep"][id]:
			extra[id] = have(id) - c["keep"][id]
	var put = []
	for i in free:
		if ui.panel == "stand" and ui.pick_slot == i:
			continue
		var best = ""
		var top = 0
		for id in extra:
			var coins = D.ITEMS[id]["p"] * min(stand_max(), extra[id])
			if coins > top:
				top = coins
				best = id
		if best == "":
			break
		var n = min(stand_max(), extra[best])
		put.append([i, best, n])
		extra[best] -= n
		if extra[best] <= 0:
			extra.erase(best)
	if got.size() + put.size() > 0 and run("clerk", [got, put]) > 0 and got.size() > 0:
		world.clerk_paid(got.size())

# Everything the farm can make at this level, plus what is in storage.
func sellable():
	var out = []
	for id in D.ITEMS:
		var l = 999
		if D.CROPS.has(id):
			l = D.CROPS[id]["l"]
		elif D.RECIPES.has(id):
			l = D.RECIPES[id]["l"]
		for t in D.THINGS:
			if D.THINGS[t].get("give", "") == id:
				l = D.THINGS[t]["l"]
		if unlocked(l) or have(id) > 0 or d["clerk"]["keep"].has(id):
			out.append(id)
	return out

# ---------- orchard ----------

func gain(id, n):
	add_item(id, n)
	stat(id, n)
	add_xp(n * D.ITEMS[id]["xp"])

func fruit_ready(o):
	return o["left"] > 0 and now() >= o["end"]

func replant_cost(o):
	return int(info(o)["c"] / 2)

func flowers_near(o):
	var n = 0
	for f in d["objs"]:
		if f["t"] == "flowers" and abs(f["x"] - o["x"]) <= D.BEE_RANGE and abs(f["y"] - o["y"]) <= D.BEE_RANGE:
			n += 1
	return min(n, 5)

func hive_time(o):
	return info(o)["t"] / (1.0 + 0.1 * flowers_near(o))

# ---------- pens: each animal is 0 when hungry, else the time it finishes ----------

func pen_ready(o):
	var n = 0
	for e in o["an"]:
		if e > 0.0 and now() >= e:
			n += 1
	return n

func pen_hungry(o):
	var n = 0
	for k in range(min(o["an"].size(), pen_cap(o))):
		if o["an"][k] == 0.0:
			n += 1
	return n

func pen_collect(o):
	var id = info(o)["give"]
	var each = 1 + o["up"]["out"]
	var n = 0
	for i in range(o["an"].size()):
		var e = o["an"][i]
		if e <= 0.0 or now() < e:
			continue
		var got = each
		if lucky(o, e, i):
			got = each * 2
		if room(id) >= got:
			o["an"][i] = 0.0
			add_item(id, got)
			n += got
			if got > each:
				cheer(id)
	if n > 0:
		stat(id, n)
		add_xp(n * D.ITEMS[id]["xp"])
	return n

func pen_feed(o):
	var i = info(o)
	var n = 0
	# After a reset, animals without a place stay but are not fed.
	for k in range(min(o["an"].size(), pen_cap(o))):
		if o["an"][k] == 0.0 and have(i["feed"]) > 0:
			take_item(i["feed"], 1)
			o["an"][k] = now() + pen_time(o)
			n += 1
	return n

# ---------- production ----------

func make(o, id):
	var r = D.RECIPES[id]
	if o["q"].size() >= o["slots"] or not has_all(r["in"]):
		return false
	for k in r["in"]:
		take_item(k, r["in"][k])
	var busy = []
	for e in o["q"]:
		busy.append(e["end"])
	var dur = time_of(o, id)
	o["q"].append({"r": id, "end": next_start(busy, 1 + o["up"]["par"]) + dur, "dur": dur})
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
	var i = 0
	while i < o["q"].size():
		var id = o["q"][i]["r"]
		var n = out_of(o, id)
		var twice = lucky(o, o["q"][i]["end"], 0)
		if twice:
			n = n * 2
		if now() < o["q"][i]["end"] or room(id) < n:
			i += 1
			continue
		o["q"].remove_at(i)
		add_item(id, n)
		stat(id)
		stat("make")
		add_xp(D.ITEMS[id]["xp"])
		got.append(id)
		if twice:
			cheer(id)
	return got

func first_made(o):
	for e in o["q"]:
		if now() >= e["end"]:
			return e["r"]
	return ""

func slot_cost(o):
	return 60 * (o["slots"] - 2) * (o["slots"] - 2)

# ---------- orders ----------

func orderable():
	var out = []
	for id in D.CROPS:
		if unlocked(D.CROPS[id]["l"]):
			out.append(id)
	for t in D.THINGS:
		if D.THINGS[t].has("give") and count(t) > 0:
			out.append(D.THINGS[t]["give"])
	for id in D.RECIPES:
		var r = D.RECIPES[id]
		if id.begins_with("feed_") or not unlocked(r["l"]) or count(r["b"]) == 0:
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

# Amounts for an order. size: 0 normal, 1 big, 2 bulk. Returns [need, value, xp].
func make_need(pool, kinds, size):
	var need = {}
	var value = 0
	var xp = 0
	for i in range(min(pool.size(), kinds)):
		var id = pool[i]
		var p = D.ITEMS[id]["p"]
		var budget = randf_range(12.0, 24.0) + d["level"] * randf_range(5.0, 11.0)
		var n = clampi(int(budget / p), 1, 12)
		if size == 1:
			n *= D.BIG_ORDER
		elif size == 2:
			n = clampi(int(budget * D.BULK_ORDER["times"] / p / 5) * 5, 5, D.BULK_ORDER["max"])
		need[id] = n
		value += n * p
		xp += n * D.ITEMS[id]["xp"]
	return [need, value, xp]

# Places 1 to 6 get normal orders, 7 to 12 big ones and 13 to 18 bulk ones.
func order_size(slot):
	return int(slot / ORDER_SLOTS)

func make_order(slot):
	var pool = orderable()
	pool.shuffle()
	var size = order_size(slot)
	var kinds = randi_range(1, min(3, 1 + int(d["level"] / 2)))
	if size == 2:
		kinds = D.BULK_ORDER["kinds"]
	var m = make_need(pool, kinds, size)
	if d["level"] == 1 and size == 0:
		var id = pool[0]
		m = [{id: 3 + slot}, (3 + slot) * D.ITEMS[id]["p"], (3 + slot) * D.ITEMS[id]["xp"]]
	var o = {"need": m[0], "coins": int(m[1] * randf_range(1.3, 1.6)) + 3, "xp": int(m[2] * 0.8) + 2, "at": 0.0, "who": randi_range(0, 11), "id": new_id()}
	if size > 0:
		o["big"] = true
	return o

func make_big(o):
	for id in o["need"]:
		o["need"][id] *= D.BIG_ORDER
	o["coins"] *= D.BIG_ORDER
	o["xp"] *= D.BIG_ORDER
	o["big"] = true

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
	for s in d["specials"]:
		if special_state(s) == "run" and has_all(s["need"]):
			n += 1
	return n

# ---------- special timed order ----------

# The 1st special order is normal, the 2nd big and the 3rd bulk.
func new_special(at, tier = 0):
	var m = D.SPECIAL["mins"][tier]
	return {"id": new_id(), "at": at, "secs": 60 * randi_range(m[0], m[1]), "who": randi_range(0, 11), "tier": tier}

# locked, wait, offer, run or lost
func special_state(s):
	if not unlocked(D.SPECIAL["l"]):
		return "locked"
	if s.has("need"):
		if now() >= s["end"]:
			return "lost"
		return "run"
	if now() < s["at"]:
		return "wait"
	return "offer"

func special_by(id):
	for i in range(d["specials"].size()):
		if d["specials"][i]["id"] == id:
			return i
	return -1

func specials_in(state):
	var n = 0
	for s in d["specials"]:
		if special_state(s) == state:
			n += 1
	return n

# The wait gets 10% shorter with each upgrade.
func special_wait(secs):
	return secs * (1.0 - 0.1 * d["sp_fast"])

# Seconds needed to get one of an item from nothing.
func effort(id):
	if D.CROPS.has(id):
		return float(D.CROPS[id]["t"])
	if D.RECIPES.has(id):
		var most = 0.0
		for k in D.RECIPES[id]["in"]:
			most = max(most, effort(k))
		return most + D.RECIPES[id]["t"]
	for t in D.THINGS:
		if D.THINGS[t].get("give", "") == id:
			if D.THINGS[t]["k"] != "pen":
				return float(D.THINGS[t]["t"])
			return effort(D.THINGS[t]["feed"]) + D.THINGS[t]["t"]
	return 99999.0

func start_special(s):
	if special_state(s) != "offer":
		return false
	var pool = []
	for id in orderable():
		if effort(id) < s["secs"] * 0.6:
			pool.append(id)
	pool.shuffle()
	var kinds = 2 + int(d["level"] >= 6)
	if s["tier"] == 2:
		kinds = D.BULK_ORDER["kinds"]
	var m = make_need(pool, kinds, s["tier"])
	s["need"] = m[0]
	s["coins"] = int(m[1] * D.SPECIAL["coins"]) + 50 * d["level"]
	s["xp"] = int(m[2] * D.SPECIAL["xp"]) + 5 * d["level"]
	s["end"] = now() + s["secs"]
	touch()
	return true

func send_special(i):
	var s = d["specials"][i]
	if special_state(s) != "run" or not has_all(s["need"]):
		return false
	for id in s["need"]:
		take_item(id, s["need"][id])
	d["specials"][i] = new_special(now() + special_wait(D.SPECIAL["rest"]), i)
	earn(s["coins"])
	stat("special")
	add_xp(s["xp"])
	return true

# ---------- farm stand ----------

# The most items in one sale.
func stand_max():
	if unlocked(D.BULK["l"]):
		return D.BULK["sizes"][D.BULK["sizes"].size() - 1]
	return D.BULK["sizes"][0]

func sale_price(id, n, mode):
	return max(1, int(round(D.ITEMS[id]["p"] * n * D.SALE[mode][1])))

func sale_secs(n, mode):
	return D.SALE[mode][2] * (1.0 + n * 0.25)

func list_sale(slot, id, n, price, secs):
	if n < 1 or slot >= d["stand"].size() or have(id) < n or not d["stand"][slot].is_empty():
		return false
	take_item(id, n)
	d["stand"][slot] = {"id": id, "n": n, "coins": price, "end": now() + secs, "k": new_id()}
	return true

func sold(slot):
	var s = d["stand"][slot]
	return not s.is_empty() and now() >= s["end"]

func stand_ready():
	var n = 0
	for i in range(d["stand"].size()):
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

# Space added by upgrade number k, counted from 0.
func space_step(k):
	return D.SPACE[min(k, D.SPACE.size() - 1)]

func cap_cost(s):
	var k = d["cap_ups"][s] + 1
	return 50 * k * k

func upgrade_cap(s):
	if pay(cap_cost(s)):
		d["cap"][s] += space_step(d["cap_ups"][s])
		d["cap_ups"][s] += 1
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
