extends Node
# Shared farm: uploads the farm with a revision number and replays local actions after a conflict.

const C = preload("res://scripts/net_config.gd")
const META = "user://net.save"
const ABC = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const LOGIN = "https://identitytoolkit.googleapis.com/v1/accounts:signUp?key="
const RENEW = "https://securetoken.googleapis.com/v1/token?key="

var http = null
var kind = ""
var sent = 0
var sent_at = 0.0
var wait = 0.0
var idle = 0.0
var code = ""
var last_code = ""
var refresh = ""
var uid = ""
var token = ""
var token_end = 0.0
var offset = 0.0
var timed = false
var job = ""
var job_code = ""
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
				last_code = m.get("last", "")
				refresh = m.get("refresh", "")
				uid = m.get("uid", "")
				pending = m.get("pending", [])

func save_meta():
	var f = FileAccess.open(META, FileAccess.WRITE)
	if f != null:
		f.store_var({"code": code, "last": last_code, "refresh": refresh, "uid": uid, "pending": pending})
		f.close()

func ready_to_use():
	return C.API_KEY != "" and C.DB_URL != ""

func push(op, args):
	var n = S.d["seq"].get(uid, 0) + 1
	S.d["seq"][uid] = n
	pending.append([n, op, args])

func start_create():
	var bytes = Crypto.new().generate_random_bytes(8)
	job_code = ""
	for b in bytes:
		job_code += ABC[b % 32]
	begin_job("create")

func start_join(c):
	job_code = c
	begin_job("join")

func begin_job(j):
	job = j
	wait = 0.0

func leave():
	S.save_game()
	last_code = code
	code = ""
	pending = []
	online = false
	offset = 0.0
	timed = false
	save_meta()
	S.open_farm()

func _process(delta):
	wait -= delta
	idle += delta
	if kind == "" and wait <= 0.0 and ready_to_use() and (code != "" or job != ""):
		step()

func farm_url(c, tail = ""):
	return C.DB_URL.trim_suffix("/") + "/farms/" + c + tail + ".json?auth=" + token

func step():
	var t = Time.get_unix_time_from_system()
	if token == "" or t > token_end:
		if refresh != "":
			send("renew", RENEW + C.API_KEY, HTTPClient.METHOD_POST, "grant_type=refresh_token&refresh_token=" + refresh.uri_encode(), "application/x-www-form-urlencoded")
		else:
			send("login", LOGIN + C.API_KEY, HTTPClient.METHOD_POST, JSON.stringify({"returnSecureToken": true}))
	elif not timed:
		sent_at = t
		send("clock", C.DB_URL.trim_suffix("/") + "/clock/" + uid + ".json?auth=" + token, HTTPClient.METHOD_PUT, JSON.stringify({".sv": "timestamp"}))
	elif job == "create":
		send("create", farm_url(job_code) + "&print=silent", HTTPClient.METHOD_PUT, pack(1))
	elif job == "join":
		send("join", farm_url(job_code), HTTPClient.METHOD_GET, "")
	elif stale:
		send("full", farm_url(code), HTTPClient.METHOD_GET, "")
	elif pending.size() > 0:
		if idle > 0.6:
			sent = pending.size()
			send("put", farm_url(code) + "&print=silent", HTTPClient.METHOD_PUT, pack(rev + 1))
	elif idle > 2.0:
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
	wait = 4.0
	if job != "":
		job = ""
		S.ui.toast(why)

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
			if k == "renew":
				refresh = ""
			else:
				fail("Firebase sign-in is not set up yet")
			return
		if k == "login":
			token = v["idToken"]
			refresh = v["refreshToken"]
			uid = v["localId"]
			token_end = Time.get_unix_time_from_system() + float(v["expiresIn"]) - 120.0
		else:
			token = v["id_token"]
			refresh = v["refresh_token"]
			uid = v["user_id"]
			token_end = Time.get_unix_time_from_system() + float(v["expires_in"]) - 120.0
		save_meta()
		return
	if k == "put" and code != "" and not good:
		stale = true
		return
	if not good:
		token = ""
		fail("Firebase blocked this. Check the database rules.")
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
			S.ui.toast("No farm found with that code")
			return
		var farm = read_farm(v)
		if farm == null:
			fail("That farm could not be read")
			return
		enter(int(v["rev"]))
		S.ui.reset()
		S.ui.typing = false
		S.d["level"] = farm["level"]
		S.set_state(farm)
		S.save_game()
	elif k == "full" and typeof(v) == TYPE_DICTIONARY and code != "":
		var farm = read_farm(v)
		if farm != null:
			rev = int(v["rev"])
			stale = false
			online = true
			S.set_state(farm)
	elif k == "put" and code != "":
		rev += 1
		pending = pending.slice(sent)
		online = true
	elif k == "rev" and code != "":
		online = v != null
		if v != null and int(v) != rev:
			stale = true

func enter(n):
	S.save_game()
	code = job_code
	last_code = job_code
	job = ""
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
	return whole(farm, "")

# JSON turns every number into a decimal, so whole numbers are restored here.
func whole(v, key):
	if typeof(v) == TYPE_DICTIONARY:
		for k in v.keys():
			v[k] = whole(v[k], k)
	elif typeof(v) == TYPE_ARRAY:
		for i in range(v.size()):
			v[i] = whole(v[i], key)
	elif typeof(v) == TYPE_FLOAT and key != "end" and key != "at" and key != "an":
		return int(v)
	return v
