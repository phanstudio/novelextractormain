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
