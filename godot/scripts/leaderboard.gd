extends Node
## The online leaderboard: a thin client for the Firebase callable functions
## `start`, `submit` and `scores` (source in `functions/` at the repository root).
##
## Every run asks the server for a session when it starts. Only a run with a
## session can be posted afterwards, which lets the server check that the
## reported months really took that long to play. Everything works without a
## connection: calls fail after [constant TIMEOUT] seconds and the game keeps
## its local high scores as before.
##
## The server address can be overridden for tests, e.g. to use the Firebase
## emulators: pass `--leaderboard-url=<url>` after `--` on the command line, set
## the environment variable `PISTACHIO_LEADERBOARD_URL`, or (Web build) open the
## page with `?leaderboard=off` or `?leaderboard=http://127.0.0.1:<port>/...`.
## The value `off` (or an empty [member base_url]) disables all network access.

## Emitted when a posted run comes back with its world rank (or an error).
signal run_posted(result: Dictionary)

const DEFAULT_URL := "https://europe-west3-pistachio-rocksgit-75387-5c432.cloudfunctions.net"
const URL_ARGUMENT := "--leaderboard-url="
const URL_VARIABLE := "PISTACHIO_LEADERBOARD_URL"
const TIMEOUT := 10.0
const PAGE_SIZE := 20
const MAX_NAME_LENGTH := 20

var base_url := DEFAULT_URL

var _session_id := ""
## Increases with every run so a late answer to an old `start` call is ignored.
var _run_serial := 0
var _starting := false
## The last answer of [method post_run], kept for screens opened later.
var last_post: Dictionary = {}

signal _start_finished


## In `_init` so test scripts see the override in their own `_initialize`,
## which runs before autoloads are ready.
func _init() -> void:
	var override := OS.get_environment(URL_VARIABLE)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(URL_ARGUMENT):
			override = argument.trim_prefix(URL_ARGUMENT)
	if OS.has_feature("web"):
		var query: Variant = JavaScriptBridge.eval(
			"new URLSearchParams(window.location.search).get('leaderboard') || ''", true)
		# Only "off" or a local emulator: a shared link must not be able to send
		# players' runs to some other server.
		if query is String and (query == "off" or _is_local_url(query)):
			override = query
	if not override.is_empty():
		base_url = "" if override == "off" else override


static func _is_local_url(url: String) -> bool:
	return url.begins_with("http://127.0.0.1:") or url.begins_with("http://localhost:")


func is_enabled() -> bool:
	return not base_url.is_empty()


## Starts a server session for the run that is about to begin. Fire and forget:
## the answer arrives in the background while the run is played. A Daily
## Challenge passes the `version` of its day's board (see `Daily`).
func begin_run(character_id: String, version := Consts.GAME_VERSION) -> void:
	_run_serial += 1
	_session_id = ""
	last_post = {}
	if not is_enabled():
		return
	var serial := _run_serial
	_starting = true
	var response := await call_function("start", {
		"version": version,
		"character_id": character_id,
	})
	if serial != _run_serial:
		return
	_starting = false
	if response["ok"] and response["result"] is Dictionary:
		_session_id = str(response["result"].get("session_id", ""))
	else:
		push_warning("Leaderboard: no session for this run (%s)." % response["message"])
	_start_finished.emit()


## True while the current run can still be posted.
func has_session() -> bool:
	return _starting or not _session_id.is_empty()


## Posts the finished run (the `run_over` stats of `game.gd`) under
## `player_name`. Returns `{ok, rank, total, entry}` or `{ok: false, status,
## message}` and also emits [signal run_posted]. A session is used only once.
func post_run(stats: Dictionary, player_name: String) -> Dictionary:
	if _starting:
		await _start_finished
	var result: Dictionary
	if _session_id.is_empty():
		result = _failure("NO_SESSION", "This run could not be registered online.")
	else:
		var payload := run_payload(stats, player_name)
		payload["session_id"] = _session_id
		_session_id = ""
		var response := await call_function("submit", payload)
		if response["ok"] and response["result"] is Dictionary:
			var data: Dictionary = response["result"]
			result = {
				"ok": true,
				"rank": int(data.get("rank", 0)),
				"total": int(data.get("total", 0)),
				"entry": data.get("entry", {}),
			}
		else:
			result = response
	last_post = result
	run_posted.emit(result)
	return result


## The best runs of this game version (or of the board `version`, such as a
## day's Daily Challenge): `{ok, entries, total}` or a failure.
func fetch_scores(limit := PAGE_SIZE, version := Consts.GAME_VERSION) -> Dictionary:
	var response := await call_function("scores", {
		"version": version,
		"limit": limit,
	})
	if not response["ok"]:
		return response
	var data: Dictionary = response["result"] if response["result"] is Dictionary else {}
	var entries: Array = data.get("entries", []) if data.get("entries") is Array else []
	return {
		"ok": true,
		"entries": entries.filter(func(entry): return entry is Dictionary),
		"total": int(data.get("total", entries.size())),
	}


## The fields of a run the server accepts, with plain types only.
static func run_payload(stats: Dictionary, player_name: String) -> Dictionary:
	var skills: Array[String] = []
	for skill in stats.get("acquired_skills", []):
		skills.append(str(skill["id"]) if skill is Dictionary else str(skill))
	var achievements: Array[Dictionary] = []
	for entry in stats.get("achievements", []):
		if entry is Dictionary:
			achievements.append({"id": str(entry.get("id", "")), "level": int(entry.get("level", 1))})
	var payload := {
		"name": player_name.strip_edges().substr(0, MAX_NAME_LENGTH),
		"score": int(stats.get("score", 0)),
		"year": int(stats.get("year", 0)),
		"month": int(stats.get("month", 0)),
		"month_reached": int(stats.get("month_reached", 1)),
		"rocks_destroyed": int(stats.get("rocks_destroyed", 0)),
		"drops_collected": int(stats.get("drops_collected", 0)),
		"revives": int(stats.get("revives", 0)),
		"max_health": float(stats.get("max_health", 0.0)),
		"final_speed": float(stats.get("final_speed", 0.0)),
		"acquired_skills": skills,
		"achievements": achievements,
		"character_id": str(stats.get("character_id", Characters.DEFAULT_ID)),
		"version": str(stats.get("version", Consts.GAME_VERSION)),
	}
	# Optional: how the nut was steered and how wide the field was, so the
	# leaderboard can show it. Left out when unknown.
	var input := str(stats.get("input", ""))
	if input in ["keyboard", "gamepad", "touch"]:
		payload["input"] = input
	var field_width := int(stats.get("field_width", 0))
	if field_width > 0:
		payload["field_width"] = field_width
	# Since 0.6.0: close calls, the best combo and squirrels stomped. The
	# server needs them to check scores that combos multiplied.
	for key in ["near_misses", "best_combo", "stomps"]:
		if stats.has(key):
			payload[key] = maxi(0, int(stats[key]))
	return payload


## Calls a callable function: POST `{"data": data}`, answer `{"result": ...}`
## or `{"error": {"status", "message"}}`. Returns `{ok: true, result}` or
## `{ok: false, status, message}`; never raises.
func call_function(function_name: String, data: Dictionary) -> Dictionary:
	if not is_enabled():
		return _failure("OFFLINE", "The online leaderboard is turned off.")
	if not is_inside_tree():
		# An HTTPRequest only works inside the scene tree (matters for scripts
		# that call in before the autoloads are ready).
		await ready
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT
	add_child(request)
	var url := base_url.trim_suffix("/") + "/" + function_name
	var error := request.request(
		url,
		PackedStringArray(["Content-Type: application/json"]),
		HTTPClient.METHOD_POST,
		JSON.stringify({"data": data})
	)
	if error != OK:
		request.queue_free()
		return _failure("UNAVAILABLE", "Could not reach the leaderboard.")
	var response: Array = await request.request_completed
	request.queue_free()
	var result: int = response[0]
	var code: int = response[1]
	var body: PackedByteArray = response[3]
	if result != HTTPRequest.RESULT_SUCCESS:
		var reason := "timed out" if result == HTTPRequest.RESULT_TIMEOUT else "no connection"
		return _failure("UNAVAILABLE", "Could not reach the leaderboard (%s)." % reason)
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if parsed is Dictionary:
		if code == 200 and parsed.has("result"):
			return {"ok": true, "result": parsed["result"], "status": "OK", "message": ""}
		if parsed.get("error") is Dictionary:
			var details: Dictionary = parsed["error"]
			return _failure(str(details.get("status", "INTERNAL")), str(details.get("message", "Unknown error.")))
	return _failure("INTERNAL", "Unexpected answer from the leaderboard (HTTP %d)." % code)


static func _failure(status: String, message: String) -> Dictionary:
	return {"ok": false, "status": status, "message": message, "result": null}


## A short, player-facing explanation of a failed call.
static func describe_failure(response: Dictionary) -> String:
	match str(response.get("status", "")):
		"OFFLINE":
			return "The world leaderboard is turned off."
		"UNAVAILABLE":
			return "Couldn't reach the world leaderboard. Check your connection."
		"NO_SESSION":
			return "This run started offline, so it can't be posted to the world leaderboard."
		"PERMISSION_DENIED":
			return "The world leaderboard didn't accept this run."
		"RESOURCE_EXHAUSTED":
			return "The world leaderboard is busy. Try again later."
		_:
			return "The world leaderboard is unavailable right now."
