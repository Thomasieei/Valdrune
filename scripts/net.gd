extends Node
class_name Net
## Connexion Supabase : compte invité automatique, appels RPC sécurisés et paiements.

const URL := "https://xtbolgcxyegdwpvpcupc.supabase.co"
const KEY := "sb_publishable_u2uC7CQjQ9YyMXF7Y89G8Q_Np6xKSk4"
const SESSION := "user://session.json"

signal changed(me: Dictionary)

var token := ""
var refresh := ""
var me: Dictionary = {}
var catalog: Array = []
var online := false

func _http(method: int, path: String, body: Variant = null, auth := true) -> Variant:
	var rq := HTTPRequest.new()
	rq.timeout = 15.0
	add_child(rq)
	var h := PackedStringArray(["apikey: " + KEY, "Content-Type: application/json"])
	if auth and token != "":
		h.append("Authorization: Bearer " + token)
	var err := rq.request(URL + path, h, method, "" if body == null else JSON.stringify(body))
	if err != OK:
		rq.queue_free()
		print("AUTOTEST net requete refusee %d %s" % [err, path])
		return {"error": "Pas de connexion"}
	var r: Array = await rq.request_completed
	rq.queue_free()
	var code: int = r[1]
	var txt: String = (r[3] as PackedByteArray).get_string_from_utf8()
	var data = JSON.parse_string(txt) if txt != "" else null
	if code < 200 or code >= 300:
		print("AUTOTEST net %s result=%d code=%d %s" % [path, int(r[0]), code, txt.left(160)])
		var msg := "Serveur indisponible"
		if data is Dictionary:
			msg = String(data.get("error", data.get("message", data.get("msg", msg))))
		return {"error": msg, "code": code}
	return data

func _save_session() -> void:
	var f := FileAccess.open(SESSION, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"refresh": refresh}))

func connect_game(nom: String) -> bool:
	if FileAccess.file_exists(SESSION):
		var s = JSON.parse_string(FileAccess.get_file_as_string(SESSION))
		if s is Dictionary and s.has("refresh"):
			var r = await _http(HTTPClient.METHOD_POST, "/auth/v1/token?grant_type=refresh_token", {"refresh_token": s["refresh"]}, false)
			if r is Dictionary and r.has("access_token"):
				token = r["access_token"]; refresh = r["refresh_token"]
	if token == "":
		var r2 = await _http(HTTPClient.METHOD_POST, "/auth/v1/signup", {"data": {"jeu": "royaumes"}}, false)
		if not (r2 is Dictionary and r2.has("access_token")):
			return false
		token = r2["access_token"]; refresh = r2["refresh_token"]
	_save_session()
	var m = await rpc_call("roy_join", {"p_nom": nom})
	if m is Dictionary and not m.has("error"):
		online = true
		_set_me(m)
		var c = await _http(HTTPClient.METHOD_GET, "/rest/v1/royaumes_catalog?select=*&order=sort")
		if c is Array:
			catalog = c
		# le jeton d'accès expire au bout d'une heure : on le renouvelle
		var t := Timer.new()
		t.wait_time = 1800.0
		t.autostart = true
		t.timeout.connect(_renew)
		add_child(t)
	return online

func _renew() -> void:
	var r = await _http(HTTPClient.METHOD_POST, "/auth/v1/token?grant_type=refresh_token", {"refresh_token": refresh}, false)
	if r is Dictionary and r.has("access_token"):
		token = r["access_token"]; refresh = r["refresh_token"]
		_save_session()

func _set_me(m: Dictionary) -> void:
	me = m
	changed.emit(me)

func rpc_call(name: String, args: Dictionary = {}) -> Variant:
	var r = await _http(HTTPClient.METHOD_POST, "/rest/v1/rpc/" + name, args)
	if r is Dictionary and r.has("user_id") and r.has("gems"):
		_set_me(r)
	return r

func pay(action: String, args: Dictionary) -> Variant:
	var b := args.duplicate()
	b["action"] = action
	return await _http(HTTPClient.METHOD_POST, "/functions/v1/royaumes-pay", b)

func offer(id: String) -> Dictionary:
	for o in catalog:
		if o["id"] == id:
			return o
	return {}

func owns(id: String) -> bool:
	return me.has("owned") and (me["owned"] as Array).has(id)
