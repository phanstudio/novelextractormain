extends Node
class_name BaseTTSModel

var active_novel_key: String = ""
var pos: int = 0
var chapter_list: Array = []
var queue_chapter_nums: Array[int] = []
var voice_id: String = ""
var tts_chunks: Array = []
var tts_index: int = 0
var selected_chapter: int = 1
var chapters: Array[String] = []
var is_playing: bool = false
var is_paused: bool = false
var play_pressed: bool = false
var skip_chapters: int = 0

@warning_ignore("unused_signal")
signal change_chapter(current_chapter: int)
@warning_ignore("unused_signal")
signal verse_changed(current_verse: int)
@warning_ignore("unused_signal")
signal playing_changed(value: bool)
@warning_ignore("unused_signal")
signal session_changed()

func _ready() -> void:
	tts_load()
	if Globals and Globals.download_manager:
		if not Globals.download_manager.chapter_downloaded.is_connected(_on_download_manager_chapter_downloaded):
			Globals.download_manager.chapter_downloaded.connect(_on_download_manager_chapter_downloaded)

func _on_download_manager_chapter_downloaded(novel_key: String, chapter: int, is_temp: bool) -> void:
	if novel_key == active_novel_key:
		_on_chapter_downloaded_for_session(chapter, is_temp)

func _on_chapter_downloaded_for_session(_chapter: int, _is_temp: bool) -> void:
	pass

func prefetch_upcoming(ahead_count: int = 2, behind_count: int = 1) -> void:
	if Globals == null or Globals.download_manager == null or active_novel_key.is_empty():
		return
	var is_temp: bool = (not Globals.download_manager.is_smart_download_permanent()) or (not Globals.novel_data.novels.has(active_novel_key))
	# Sliding onion-skin window: +1 (prio 6), +2.. (prio 4), -1.. (prio 3)
	var offsets: Array[Dictionary] = []
	for offset in range(1, ahead_count + 1):
		offsets.append({"offset": offset, "priority": 6 if offset == 1 else 4})
	for offset in range(1, behind_count + 1):
		offsets.append({"offset": -offset, "priority": 3})
	for entry in offsets:
		var target_idx: int = pos + int(entry["offset"])
		if target_idx >= 0 and target_idx < chapter_list.size():
			var target_ch: int = int(chapter_list[target_idx])
			if not Globals.novel_data.has_any_chapter(active_novel_key, target_ch):
				Globals.download_manager.enqueue(active_novel_key, target_ch, is_temp, int(entry["priority"]))

func has_active_session() -> bool:
	return not active_novel_key.is_empty() and (play_pressed or is_playing or is_paused)

func is_same_session(novel_key: String, chapter_num: int) -> bool:
	return not novel_key.is_empty() and active_novel_key == novel_key and selected_chapter == chapter_num

func get_tts_settings() -> Dictionary:
	var s: Dictionary = Globals.novel_data.settings if (Globals and Globals.novel_data) else {}
	return {
		"voice": str(s.get("tts_voice", Globals.voice_id if (Globals and Globals.voice_id) else "")),
		"rate": clampf(float(s.get("tts_rate", 1.0)), 0.5, 2.5),
		"pitch": clampf(float(s.get("tts_pitch", 1.0)), 0.5, 2.0),
		"tts_volume": clampi(int(s.get("tts_volume", 100)), 0, 100),
		"music_volume": clampi(int(s.get("music_volume", 50)), 0, 100),
		"interrupt_calls": str(s.get("interrupt_calls", "pause")),
		"interrupt_audio": str(s.get("interrupt_audio", "pause")),
	}

## Template method: configures or re-attaches a reading session.
## Returns true if re-attached to an already-active session for the same novel & chapter.
func configure_session(
	novel_key: String,
	chapters_arr: Array,
	start_chapter: int,
	chap_paths: Array[String] = [],
	base_url: String = ""
) -> bool:
	if is_same_session(novel_key, start_chapter) and has_active_session():
		chapter_list = chapters_arr
		pos = max(0, chapter_list.find(selected_chapter))
		return true

	active_novel_key = novel_key
	chapter_list = chapters_arr
	selected_chapter = start_chapter
	pos = max(0, chapter_list.find(selected_chapter))
	_on_session_configured(chap_paths, base_url)
	prefetch_upcoming(3)
	session_changed.emit()
	return false

func _on_session_configured(_chap_paths: Array[String], _base_url: String) -> void:
	load_novel()

func tts_load():
	pass

func apply_tts_settings() -> void:
	pass

func load_novel():
	pass

func _on_nextbutton_pressed() -> void:
	next()

func next():
	pass

func prev():
	pass

func seek():
	pass

func stop():
	pass

func _on_prevbutton_pressed() -> void:
	prev()

func _on_pause_pressed() -> void:
	pass

func _on_play_toggled(_toggled_on: bool) -> void:
	pass

func play_audio():
	pass

func _stopped(_v):
	pass
