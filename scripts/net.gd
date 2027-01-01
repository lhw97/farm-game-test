extends Node
# Shared farm: uploads the farm with a revision number and replays local actions after a conflict.

const C = preload("res://scripts/net_config.gd")
const J = preload("res://scripts/net_js.gd")
const D = preload("res://scripts/data.gd")
const META = "user://net.save"
const HOME = "HOMEFARM"
const LOGIN = "https://identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key="
const GOOGLE = "https://accounts.google.com/o/oauth2/v2/auth"
const RENEW = "https://securetoken.googleapis.com/v1/token?key="

var http = null
var kind = ""
var sent = 0
var sent_rev = 0
var dev = ""
var live = false
var opened = ""
var pull_at = 0.0
var beat_at = 0.0
var watch_at = 0.0
var retry_at = 0.0
var people = {}
var friends = []
var outdated = false
var chat_at = 0.0
var unread = 0
var sent_at = 0.0
var wait = 0.0
var idle = 0.0
var code = ""
var empty = false
var last_why = ""
var refresh = ""
var uid = ""
var email = ""
var google = ""
var leaving = 0.0
var note = ""
var returned = false
var token = ""
var token_end = 0.0
var offset = 0.0
var timed = false
var job = ""
var rev = 0
var pending = []
var stale = true
var online = false

func _ready():
	http = HTTPRequest.new()
	http.timeout = 12.0
	http.accept_gzip = false
	add_child(http)
	http.request_completed.connect(on_done)
	if FileAccess.file_exists(META):
		var f = FileAccess.open(META, FileAccess.READ)
		if f != null:
			var m = f.get_var()
			f.close()
			if typeof(m) == TYPE_DICTIONARY:
				code = m.get("code", "")
				refresh = m.get("refresh", "")
				uid = m.get("uid", "")
				pending = m.get("pending", [])
				email = m.get("email", "")
				dev = m.get("dev", "")
				if email == "":
					refresh = ""
	if dev == "":
		dev = str(randi()) + str(randi() % 1000)
		save_meta()
	if OS.has_feature("web"):
		JavaScriptBridge.eval(J.CODE, true)
		JavaScriptBridge.eval(J.CHAT, true)
	read_return()

func save_meta():
	var f = FileAccess.open(META, FileAccess.WRITE)
	if f != null:
		f.store_var({"code": code, "refresh": refresh, "uid": uid, "dev": dev, "email": email, "pending": pending})
		f.close()

func ready_to_use():
	return C.API_KEY != "" and C.DB_URL != ""

func signed_in():
	return email != "" and (refresh != "" or google != "")

func start_login():
	if not OS.has_feature("web"):
		S.ui.toast("Sign in from the website version of the game")
		return
	S.save_game()
	leaving = 1.0

# Leaves for Google's page. It sends the player back to SITE with the result after the # sign.
func open_google():
	var state = Crypto.new().generate_random_bytes(16).hex_encode()
	var url = GOOGLE + "?response_type=token&prompt=select_account&scope=" + "openid email".uri_encode()
	url += "&client_id=" + C.CLIENT_ID.uri_encode() + "&redirect_uri=" + C.SITE.uri_encode() + "&state=" + state
	JavaScriptBridge.eval("localStorage.setItem('farm_state','" + state + "');location.assign('" + url + "')", true)

func read_return():
	if not OS.has_feature("web"):
		return
	var js = "(function(){var h=location.hash.slice(1),s=localStorage.getItem('farm_state')||'';if(h.indexOf('state=')<0)return '';"
	js += "history.replaceState(null,'',location.pathname);localStorage.removeItem('farm_state');return s+'&'+h})()"
	var text = JavaScriptBridge.eval(js, true)
	if typeof(text) != TYPE_STRING or text == "":
		return
	var parts = text.split("&")
	var got = {}
	for i in range(1, parts.size()):
		var at = parts[i].find("=")
		if at > 0:
			got[parts[i].left(at)] = parts[i].substr(at + 1).uri_decode()
	returned = true
	if parts[0] == "" or got.get("state", "") != parts[0] or got.get("access_token", "") == "":
		note = "Google sign-in was not finished"
		return
	google = got["access_token"]

func sign_out():
	if code != "":
		leave()
	empty = false
	job = ""
	refresh = ""
	email = ""
	token = ""
	google = ""
	timed = false
	save_meta()

func push(op, args):
	# Counted per device, so one account can play on two devices.
	var n = S.d["seq"].get(dev, 0) + 1
	if pending.size() > 0:
		n = max(n, pending[-1][0] + 1)
	S.d["seq"][dev] = n
	pending.append([n, op, args])

func start_create():
	job = "create"
	wait = 0.0

func leave():
	S.save_game()
	hang_up()
	code = ""
	pending = []
	online = false
	offset = 0.0
	timed = false
	save_meta()
	S.open_farm()

func _process(delta):
	if outdated:
		return
	wait -= delta
	idle += delta
	if returned:
		returned = false
		S.ui.open("coop")
		if note != "":
			S.ui.toast(note)
	if leaving > 0.0:
		leaving -= delta
		if leaving <= 0.0:
			open_google()
	live_step(delta)
	if google != "" and kind == "" and wait <= 0.0:
		var post = "access_token=" + google.uri_encode() + "&providerId=google.com"
		google = ""
		send("login", LOGIN + C.API_KEY, HTTPClient.METHOD_POST, JSON.stringify({"postBody": post, "requestUri": C.SITE, "returnSecureToken": true}))
		return
	if refresh != "" and code != HOME and job == "" and wait <= 0.0:
		job = "join"
	if refresh != "" and kind == "" and wait <= 0.0 and ready_to_use() and (code != "" or job != ""):
		step()

func farm_url(c, tail = ""):
	return C.DB_URL.trim_suffix("/") + "/farms/" + c + tail + ".json?auth=" + token

func step():
	var t = Time.get_unix_time_from_system()
	if token == "" or t > token_end:
		send("renew", RENEW + C.API_KEY, HTTPClient.METHOD_POST, "grant_type=refresh_token&refresh_token=" + refresh.uri_encode(), "application/x-www-form-urlencoded")
	elif not timed:
		sent_at = t
		send("clock", C.DB_URL.trim_suffix("/") + "/clock/" + uid + ".json?auth=" + token, HTTPClient.METHOD_PUT, JSON.stringify({".sv": "timestamp"}))
	elif job == "create":
		send("create", farm_url(HOME) + "&print=silent", HTTPClient.METHOD_PUT, pack(1))
	elif job == "join":
		send("join", farm_url(HOME), HTTPClient.METHOD_GET, "")
	elif stale:
		send("full", farm_url(code), HTTPClient.METHOD_GET, "")
	elif pending.size() > 0:
		if idle > 0.12:
			sent = pending[-1][0]
			sent_rev = rev + 1
			send("put", farm_url(code) + "&print=silent", HTTPClient.METHOD_PUT, pack(sent_rev))
	elif idle > 20.0 or (idle > 2.0 and not live):
		send("rev", farm_url(code, "/rev"), HTTPClient.METHOD_GET, "")

func pack(n):
	return JSON.stringify({"rev": n, "data": JSON.stringify(S.shared_copy(), "", true, true)}, "", true, true)

func send(k, url, method, body, type = "application/json"):
	kind = k
	idle = 0.0
	var heads = PackedStringArray()
	if body != "":
		heads.append("Content-Type: " + type)
	if http.request(url, heads, method, body) != OK:
		kind = ""
		fail()

func fail(why = "Can't connect. Check your internet."):
	online = false
	wait = 3.0
	if job != "":
		job = ""
		if why != last_why:
			S.ui.toast(why)
	last_why = why

func on_done(result, status, _heads, body):
	var k = kind
	kind = ""
	if result != HTTPRequest.RESULT_SUCCESS or status == 0 or status >= 500 or status == 429:
		fail()
		return
	var good = status >= 200 and status < 300
	var v = null
	if good and body.size() > 0:
		v = JSON.parse_string(body.get_string_from_utf8())
	if k == "login" or k == "renew":
		if not good or typeof(v) != TYPE_DICTIONARY:
			online = false
			if k == "renew":
				refresh = ""
				job = ""
			else:
				S.ui.toast("Google sign-in failed. Please try again.")
			return
		if k == "login":
			token = v["idToken"]
			refresh = v["refreshToken"]
			if uid != v["localId"]:
				pending = []
				stale = true
			uid = v["localId"]
			email = v.get("email", "")
			timed = false
			token_end = Time.get_unix_time_from_system() + float(v["expiresIn"]) - 120.0
		else:
			token = v["id_token"]
			refresh = v["refresh_token"]
			uid = v["user_id"]
			token_end = Time.get_unix_time_from_system() + float(v["expires_in"]) - 120.0
		save_meta()
		return
	if k == "put" and code != "" and not good:
		if rev < sent_rev:
			stale = true
		return
	if k == "create" and not good:
		job = ""
		return
	if not good:
		token = ""
		fail(email + " is not on the guest list")
		wait = 30.0
		return
	if k == "clock":
		offset = float(v) / 1000.0 - (sent_at + Time.get_unix_time_from_system()) / 2.0
		timed = true
	elif k == "create" and job == "create":
		enter(1)
		S.run("touch")
	elif k == "join" and job == "join":
		if typeof(v) != TYPE_DICTIONARY:
			job = ""
			wait = 10.0
			if not empty:
				empty = true
				S.ui.open("coop")
			return
		var farm = read_farm(v)
		if farm == null:
			fail("That farm could not be read")
			return
		enter(int(v["rev"]))
		S.ui.reset()
		S.d["level"] = farm["level"]
		S.set_state(farm)
		S.save_game()
	elif (k == "full" or k == "rev") and v == null and code != "":
		gone()
	elif k == "full" and typeof(v) == TYPE_DICTIONARY and code != "":
		stale = false
		online = true
		take_farm(v)
	elif k == "put" and code != "":
		rev = max(rev, sent_rev)
		while pending.size() > 0 and pending[0][0] <= sent:
			pending.remove_at(0)
		online = true
	elif k == "rev" and code != "":
		online = true
		if int(v) != rev:
			stale = true

func take_farm(v):
	if int(v["rev"]) <= rev:
		return
	var farm = read_farm(v)
	if farm != null:
		rev = int(v["rev"])
		S.set_state(farm)

# ---------- live updates ----------

func web(line):
	return JavaScriptBridge.eval(line, true)

func live_step(delta):
	if not OS.has_feature("web") or code != HOME:
		return
	pull_at -= delta
	beat_at -= delta
	watch_at -= delta
	retry_at -= delta
	chat_at -= delta
	if token != "" and timed and opened != token and retry_at <= 0.0 and Time.get_unix_time_from_system() < token_end:
		opened = token
		web("farmNet.open('farm'," + JSON.stringify(farm_url(code)) + ")")
		watch_at = 0.0
		beat_at = 0.0
		chat_at = 0.0
	if opened != "" and chat_at <= 0.0:
		chat_at = 3600.0
		var args = [C.DB_URL.trim_suffix("/") + "/chat", token, uid, my_name()]
		web("farmChat.start(..." + JSON.stringify(args) + ")")
	if opened != "" and watch_at <= 0.0:
		watch_at = 3600.0
		web("farmNet.open('online'," + JSON.stringify(C.DB_URL.trim_suffix("/") + "/online.json?auth=" + token) + ")")
	if opened != "" and beat_at <= 0.0:
		beat_at = 15.0
		var body = JSON.stringify({"name": my_name(), "at": {".sv": "timestamp"}})
		web("farmNet.beat(" + JSON.stringify(C.DB_URL.trim_suffix("/") + "/online/" + uid + ".json?auth=" + token) + "," + JSON.stringify(body) + ")")
	if pull_at <= 0.0:
		pull_at = 0.05
		var got = web("farmNet.pull()")
		if typeof(got) == TYPE_STRING and got != "":
			for e in JSON.parse_string(got):
				on_live(e[0], e[1], e[2])
				if code == "":
					return
		count_friends()

func on_live(who, what, raw):
	if who == "chat":
		if what == "unread":
			unread = int(raw)
		elif what == "new":
			S.sfx("pop", 1.3)
			if unread == 0:
				S.ui.toast("New message from " + raw)
		elif what == "end":
			chat_at = 30.0
	elif who == "app":
		retry_at = 0.0
		beat_at = 0.0
		stale = true
		wait = 0.0
	elif who == "farm" and (what == "end" or what == "drop"):
		live = false
		if what == "end":
			opened = ""
			token = ""
			retry_at = 10.0
	elif who == "online" and what == "end":
		people = {}
		watch_at = 60.0
	elif what == "put" or what == "patch":
		var v = JSON.parse_string(raw)
		if typeof(v) != TYPE_DICTIONARY:
			return
		if who == "online":
			on_people(what, v["path"], v["data"])
			return
		live = true
		if what == "put" and v["path"] == "/":
			if v["data"] == null:
				gone()
			elif typeof(v["data"]) == TYPE_DICTIONARY and v["data"].has("rev"):
				online = true
				stale = false
				take_farm(v["data"])
		else:
			stale = true

func on_people(what, path, data):
	var at = path.split("/")
	if path == "/":
		if what == "put":
			people = {}
		if data != null:
			for k in data:
				people[k] = data[k]
	elif at.size() == 2 and what == "put":
		if data == null:
			people.erase(at[1])
		else:
			people[at[1]] = data
	elif people.has(at[1]):
		if at.size() == 3:
			people[at[1]][at[2]] = data
		else:
			for k in data:
				people[at[1]][k] = data[k]

# True when this device should do the work of the farm helpers.
func helper_turn():
	if code == "":
		return true
	if not online or outdated:
		return false
	for k in people:
		if str(k) < uid and is_here(people[k]):
			return false
	return true

func is_here(p):
	if typeof(p) != TYPE_DICTIONARY or p.get("at", null) == null:
		return false
	return S.now() - float(p["at"]) / 1000.0 < 40.0

func my_name():
	var s = email.split("@")[0]
	var short = s.rstrip("0123456789")
	if short.length() >= 2:
		s = short
	return s.left(12)

# Someone counts as online when their last heartbeat is under 40 seconds old.
func count_friends():
	var now = []
	for k in people:
		var p = people[k]
		if k != uid and is_here(p):
			now.append(str(p.get("name", "Friend")))
	if now != friends:
		var line = ""
		if now.size() > 0:
			line = ", ".join(PackedStringArray(now)) + " is online"
		web("farmChat.who(" + JSON.stringify(line) + ")")
	for s in now:
		if not friends.has(s):
			S.ui.toast(s + " is here")
	for s in friends:
		if not now.has(s):
			S.ui.toast(s + " left")
	friends = now

func hang_up():
	if OS.has_feature("web"):
		web("farmNet.bye();farmNet.u='';farmNet.shut('farm');farmNet.shut('online');farmChat.stop()")
	live = false
	opened = ""
	people = {}
	friends = []
	unread = 0

func open_chat():
	web("farmChat.show()")

# The shared farm was deleted in Firebase, so go back to the solo farm.
func gone():
	leave()
	empty = true
	wait = 10.0
	S.ui.open("coop")

func enter(n):
	S.save_game()
	code = HOME
	job = ""
	empty = false
	last_why = ""
	rev = n
	pending = []
	stale = false
	online = true
	S.save_game()
	S.ui.toast("You are on the shared farm")

func read_farm(v):
	var farm = JSON.parse_string(v.get("data", ""))
	if typeof(farm) != TYPE_DICTIONARY or not farm.has("objs"):
		return null
	if int(farm.get("ver", 0)) > D.VERSION:
		outdated = true
		online = false
		S.ui.toast("Please update the game to keep playing together")
		return null
	return whole(farm, "")

# JSON turns every number into a decimal, so whole numbers are restored here.
func whole(v, key):
	if typeof(v) == TYPE_DICTIONARY:
		for k in v.keys():
			v[k] = whole(v[k], k)
	elif typeof(v) == TYPE_ARRAY:
		for i in range(v.size()):
			v[i] = whole(v[i], key)
	elif typeof(v) == TYPE_FLOAT and key != "end" and key != "at" and key != "an" and key != "dur":
		return int(v)
	return v
