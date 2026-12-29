extends Node
class_name DownloadManager

signal chapter_downloaded(novel_key: String, chapter: int, is_temp: bool)
signal chapter_failed(novel_key: String, chapter: int, reason: String)
signal queue_updated(pending_count: int, state_text: String)

const EXTRACT_URL: String = "https://novelextractor.vercel.app/extract_text"
const RETRY_DELAY_SEC: float = 3.0
const COOLDOWN_SEC: float = 1200.0 # 20 minutes

enum State { IDLE, DOWNLOADING, RETRY_WAIT, PAUSED_NETWORK, PAUSED_COOLDOWN }

var queue: Array[Dictionary] = []
var current_item: Dictionary = {}
var state: State = State.IDLE
var cooldown_until_unix: int = 0

var _http: HTTPRequest
var _retry_timer: Timer
var _cooldown_timer: Timer
var _android_plugin = null
var _use_android_service: bool = false
var _android_pending: Dictionary = {} # "novel_key:chapter" -> true

func _ready() -> void:
	_http = HTTPRequest.new()
	_http.request_completed.connect(_on_request_completed)
	add_child(_http)

	_retry_timer = Timer.new()
	_retry_timer.one_shot = true
	_retry_timer.timeout.connect(_on_retry_timeout)
	add_child(_retry_timer)

	_cooldown_timer = Timer.new()
	_cooldown_timer.one_shot = true
	_cooldown_timer.timeout.connect(_on_cooldown_timeout)
	add_child(_cooldown_timer)

	if OS.has_feature("android") and Engine.has_singleton("GodotAndroidPluginTemplate"):
		var plug = Engine.get_singleton("GodotAndroidPluginTemplate")
		if plug and plug.has_method("enqueueBackgroundDownload"):
			_android_plugin = plug
			_use_android_service = true
			if plug.has_signal("background_chapter_downloaded") and not plug.background_chapter_downloaded.is_connected(_on_android_chapter_downloaded):
				plug.background_chapter_downloaded.connect(_on_android_chapter_downloaded)
			if plug.has_signal("background_download_failed") and not plug.background_download_failed.is_connected(_on_android_download_failed):
				plug.background_download_failed.connect(_on_android_download_failed)

func is_smart_download_permanent() -> bool:
	if Globals and Globals.novel_data:
		return bool(Globals.novel_data.settings.get("smart_download_permanent", false))
	return false

func get_max_temp_pool_mb() -> int:
	if Globals and Globals.novel_data:
		return max(10, int(Globals.novel_data.settings.get("temp_pool_max_mb", 50)))
	return 50

func get_pending_count() -> int:
	if _use_android_service:
		return _android_pending.size()
	return queue.size() + (0 if current_item.is_empty() else 1)

func get_status_text() -> String:
	var count: int = get_pending_count()
	match state:
		State.IDLE:
			return "Idle"
		State.DOWNLOADING:
			return "Downloading %s Ch.%d (%d left)" % [
				str(current_item.get("novel_key", "")),
				int(current_item.get("chapter", 0)),
				count
			]
		State.RETRY_WAIT:
			return "Retrying in 3s... (%d queued)" % count
		State.PAUSED_NETWORK:
			return "Paused (no network) — %d queued" % count
		State.PAUSED_COOLDOWN:
			var rem_sec: int = max(0, cooldown_until_unix - int(Time.get_unix_time_from_system()))
			var rem_min: int = int(ceil(float(rem_sec) / 60.0))
			return "Paused after failure — auto-resuming in %dm (%d queued)" % [rem_min, count]
	return "Idle"

func enqueue(novel_key: String, chapter: int, is_temp: bool = false, priority: int = 0) -> void:
	if novel_key.is_empty() or chapter <= 0:
		return
	# Skip if permanent download already exists
	if Globals and Globals.novel_data and Globals.novel_data.novels.has(novel_key):
		var nd: NovelData = Globals.novel_data.novels[novel_key]
		if nd and nd.chapters.has(chapter) and FileAccess.file_exists(str(nd.chapters[chapter])):
			return
	# Skip if temp download already exists and we only need temp
	if is_temp and Globals and Globals.novel_data and Globals.novel_data.has_any_chapter(novel_key, chapter):
		return

	if _use_android_service and _android_plugin:
		var save_permanently: bool = (not is_temp) and Globals != null and Globals.novel_data != null and Globals.novel_data.novels.has(novel_key)
		var target_dir: String = ("user://novels/%s" % novel_key) if save_permanently else ("%s/%s" % [NovelSave.TEMP_NOVELS_DIR, novel_key])
		var pkey: String = "%s:%d" % [novel_key, chapter]
		_android_pending[pkey] = true
		state = State.DOWNLOADING
		_android_plugin.enqueueBackgroundDownload(novel_key, chapter, target_dir, not save_permanently, priority, EXTRACT_URL)
		_emit_status()
		return

	# Check if currently downloading
	if not current_item.is_empty() and str(current_item["novel_key"]) == novel_key and int(current_item["chapter"]) == chapter:
		if not is_temp:
			current_item["is_temp"] = false
		return

	# Deduplicate & upgrade priority / permanence in queue
	for item in queue:
		if str(item["novel_key"]) == novel_key and int(item["chapter"]) == chapter:
			item["priority"] = max(int(item["priority"]), priority)
			if not is_temp:
				item["is_temp"] = false
			_sort_queue()
			_emit_status()
			return

	queue.append({
		"novel_key": novel_key,
		"chapter": chapter,
		"is_temp": is_temp,
		"priority": priority,
		"attempts": 0,
	})
	_sort_queue()

	# High-priority user-requested chapter wakes up network-paused queue
	if state == State.IDLE or (priority >= 10 and state == State.PAUSED_NETWORK):
		state = State.IDLE
		_process_next()
	else:
		_emit_status()

func enqueue_range(novel_key: String, chapters_arr: Array[int], is_temp: bool = false, priority: int = 0) -> void:
	for ch in chapters_arr:
		enqueue(novel_key, ch, is_temp, priority)

func resume_now() -> void:
	if _use_android_service and _android_plugin and _android_plugin.has_method("resumeBackgroundDownloads"):
		_android_plugin.resumeBackgroundDownloads()
		state = State.DOWNLOADING if not _android_pending.is_empty() else State.IDLE
		_emit_status()
		return
	if _retry_timer:
		_retry_timer.stop()
	if _cooldown_timer:
		_cooldown_timer.stop()
	cooldown_until_unix = 0
	if state != State.DOWNLOADING:
		state = State.IDLE
		_process_next()

func clear_queue() -> void:
	if _use_android_service and _android_plugin and _android_plugin.has_method("clearBackgroundDownloads"):
		_android_plugin.clearBackgroundDownloads()
		_android_pending.clear()
		state = State.IDLE
		_emit_status()
		return
	queue.clear()
	if _retry_timer:
		_retry_timer.stop()
	if _cooldown_timer:
		_cooldown_timer.stop()
	cooldown_until_unix = 0
	if state == State.DOWNLOADING and _http:
		_http.cancel_request()
	current_item = {}
	state = State.IDLE
	_emit_status()

func _sort_queue() -> void:
	queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["priority"]) > int(b["priority"])
	)

func _process_next() -> void:
	if state == State.DOWNLOADING:
		return
	if queue.is_empty():
		current_item = {}
		state = State.IDLE
		_emit_status()
		return

	current_item = queue.pop_front()
	state = State.DOWNLOADING
	_emit_status()

	var payload := JSON.stringify({
		"novel": str(current_item["novel_key"]),
		"num": str(int(current_item["chapter"])),
	})
	var err: Error = _http.request(
		EXTRACT_URL,
		["Content-Type: application/json"],
		HTTPClient.METHOD_POST,
		payload
	)
	if err != OK:
		_handle_result(HTTPRequest.RESULT_CANT_CONNECT, 0, "")

func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_handle_result(result, response_code, body.get_string_from_utf8())

func _is_network_error(result: int, response_code: int) -> bool:
	return result != HTTPRequest.RESULT_SUCCESS or response_code == 0

func _handle_result(result: int, response_code: int, body_text: String) -> void:
	if current_item.is_empty():
		state = State.IDLE
		_emit_status()
		return

	var item: Dictionary = current_item
	current_item = {}
	var novel_key: String = str(item["novel_key"])
	var chap_num: int = int(item["chapter"])
	var is_temp: bool = bool(item["is_temp"])

	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
		var parsed = JSON.parse_string(body_text)
		if typeof(parsed) == TYPE_DICTIONARY and parsed.has("text"):
			var text_content: String = str(parsed["text"])
			_store_chapter(novel_key, chap_num, text_content, is_temp)
			chapter_downloaded.emit(novel_key, chap_num, is_temp)
			state = State.IDLE
			_process_next()
			return

	# Failure path
	if _is_network_error(result, response_code):
		queue.push_front(item)
		state = State.PAUSED_NETWORK
		chapter_failed.emit(novel_key, chap_num, "Network unavailable")
		_emit_status()
		return

	# Non-network failure (server / extraction error)
	var attempts: int = int(item.get("attempts", 0)) + 1
	item["attempts"] = attempts
	if attempts == 1:
		queue.push_front(item)
		state = State.RETRY_WAIT
		chapter_failed.emit(novel_key, chap_num, "HTTP %d — retrying in 3s" % response_code)
		_emit_status()
		if _retry_timer:
			_retry_timer.start(RETRY_DELAY_SEC)
	else:
		item["attempts"] = 0
		queue.push_front(item)
		state = State.PAUSED_COOLDOWN
		cooldown_until_unix = int(Time.get_unix_time_from_system()) + int(COOLDOWN_SEC)
		chapter_failed.emit(novel_key, chap_num, "Failed again (HTTP %d) — pausing 20 min" % response_code)
		_emit_status()
		if _cooldown_timer:
			_cooldown_timer.start(COOLDOWN_SEC)

func _store_chapter(novel_key: String, chap_num: int, content: String, is_temp: bool) -> void:
	if Globals == null or Globals.novel_data == null:
		return
	var save_permanently: bool = (not is_temp) and Globals.novel_data.novels.has(novel_key)
	if save_permanently:
		var nd: NovelData = Globals.novel_data.novels[novel_key]
		Globals.novel_data.save_chapter_text(nd, chap_num, content, novel_key)
	else:
		Globals.novel_data.save_temp_chapter_text(novel_key, chap_num, content, get_max_temp_pool_mb())
	Globals.save_info()

func _on_retry_timeout() -> void:
	if state == State.RETRY_WAIT:
		state = State.IDLE
		_process_next()

func _on_cooldown_timeout() -> void:
	if state == State.PAUSED_COOLDOWN:
		cooldown_until_unix = 0
		state = State.IDLE
		_process_next()

func _emit_status() -> void:
	queue_updated.emit(get_pending_count(), get_status_text())

func _on_android_chapter_downloaded(novel_key: String, chapter_num: int, file_path: String, is_temp: bool) -> void:
	_android_pending.erase("%s:%d" % [novel_key, chapter_num])
	if Globals and Globals.novel_data:
		Globals.novel_data.register_external_chapter(novel_key, chapter_num, file_path, is_temp, get_max_temp_pool_mb())
		Globals.save_info()
	if _android_pending.is_empty():
		state = State.IDLE
	chapter_downloaded.emit(novel_key, chapter_num, is_temp)
	_emit_status()

func _on_android_download_failed(novel_key: String, chapter_num: int, reason: String) -> void:
	if reason.contains("Network"):
		state = State.PAUSED_NETWORK
	elif reason.contains("20 min"):
		state = State.PAUSED_COOLDOWN
	else:
		state = State.RETRY_WAIT
	chapter_failed.emit(novel_key, chapter_num, reason)
	_emit_status()

func reconcile_background_downloads() -> void:
	if Globals == null or Globals.novel_data == null:
		return
	var added: int = Globals.novel_data.reconcile_external_downloads(get_max_temp_pool_mb())
	if added > 0:
		Globals.save_info()
