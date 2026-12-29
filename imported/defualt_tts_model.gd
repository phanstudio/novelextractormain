extends BaseTTSModel
class_name DefualtTTSModel

var _rate: float = 1.0
var _pitch: float = 1.0
var _volume: int = 100
var _suppress_utterance_end: bool = false
var _waiting_for_chapter: int = -1

func tts_load():
	_refresh_voice_and_params()
	DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_ENDED, _stopped)
	if not active_novel_key.is_empty():
		load_novel()

func _refresh_voice_and_params() -> void:
	var cfg: Dictionary = get_tts_settings()
	_rate = float(cfg["rate"])
	_pitch = float(cfg["pitch"])
	_volume = int(cfg["tts_volume"])
	var wanted_voice: String = str(cfg["voice"])
	var voices: PackedStringArray = DisplayServer.tts_get_voices_for_language("en")
	if not wanted_voice.is_empty() and wanted_voice in voices:
		voice_id = wanted_voice
	elif not voices.is_empty():
		voice_id = voices[0]
	else:
		voice_id = wanted_voice

func apply_tts_settings() -> void:
	_refresh_voice_and_params()
	if play_pressed and is_playing and not is_paused and tts_index < tts_chunks.size():
		_stop_engine_quietly()
		_speak_current_chunk()

func _on_session_configured(_chap_paths: Array[String], _base_url: String) -> void:
	_stop_engine_quietly()
	play_pressed = false
	is_playing = false
	is_paused = false
	_waiting_for_chapter = -1
	_refresh_voice_and_params()
	load_novel()

func _on_chapter_downloaded_for_session(chapter: int, _is_temp: bool) -> void:
	if chapter == _waiting_for_chapter and play_pressed and not is_paused:
		_waiting_for_chapter = -1
		selected_chapter = chapter
		load_novel()
		if not tts_chunks.is_empty():
			is_playing = true
			playing_changed.emit(true)
			_speak_current_chunk()
			prefetch_upcoming(3)

func load_novel():
	if active_novel_key.is_empty():
		tts_chunks = []
		tts_index = 0
		return
	pos = max(0, chapter_list.find(selected_chapter))
	var loaded_text: String = Globals.novel_data.load_any_chapter_text(active_novel_key, selected_chapter)
	tts_chunks = TextFormater.format_text(loaded_text)
	tts_index = 0

func _stop_engine_quietly() -> void:
	if DisplayServer.tts_is_speaking() or DisplayServer.tts_is_paused():
		_suppress_utterance_end = true
		DisplayServer.tts_stop()

func next():
	if pos < chapter_list.size() - 1:
		var was_playing: bool = play_pressed and is_playing
		_stop_engine_quietly()
		pos += 1
		selected_chapter = chapter_list[pos]
		load_novel()
		change_chapter.emit(pos)
		session_changed.emit()
		if was_playing:
			is_paused = false
			_speak_current_chunk()

func prev():
	if pos > 0:
		var was_playing: bool = play_pressed and is_playing
		_stop_engine_quietly()
		pos -= 1
		selected_chapter = chapter_list[pos]
		load_novel()
		change_chapter.emit(pos)
		session_changed.emit()
		if was_playing:
			is_paused = false
			_speak_current_chunk()

func seek():
	if tts_chunks.is_empty():
		return
	tts_index = clampi(tts_index, 0, tts_chunks.size() - 1)
	_stop_engine_quietly()
	play_pressed = true
	is_playing = true
	is_paused = false
	playing_changed.emit(true)
	session_changed.emit()
	_speak_current_chunk()

func stop():
	_stop_engine_quietly()
	play_pressed = false
	is_playing = false
	is_paused = false
	tts_index = 0
	playing_changed.emit(false)
	session_changed.emit()

func _on_pause_pressed() -> void:
	if not play_pressed:
		return
	if DisplayServer.tts_is_paused() or is_paused:
		DisplayServer.tts_resume()
		is_paused = false
		is_playing = true
	else:
		DisplayServer.tts_pause()
		is_paused = true
		is_playing = false
	playing_changed.emit(is_playing)
	session_changed.emit()

func _on_play_toggled(toggled_on: bool) -> void:
	if toggled_on:
		_refresh_voice_and_params()
		if tts_chunks.is_empty():
			load_novel()
		if tts_chunks.is_empty():
			return
		play_pressed = true
		is_playing = true
		is_paused = false
		tts_index = clampi(tts_index, 0, tts_chunks.size() - 1)
		playing_changed.emit(true)
		session_changed.emit()
		_speak_current_chunk()
	else:
		stop()

func play_audio():
	_speak_current_chunk()

func _stopped(_v):
	if _suppress_utterance_end:
		_suppress_utterance_end = false
		return
	if not play_pressed or is_paused:
		return
	tts_index += 1
	if tts_index < tts_chunks.size():
		_speak_current_chunk()
	elif pos < chapter_list.size() - 1:
		var finished_ch: int = selected_chapter
		if Globals and not active_novel_key.is_empty():
			var nd: NovelData = Globals.get_novel_data_any(active_novel_key)
			if nd:
				nd.mark_chapter_read(finished_ch)
				Globals.save_info()
		pos += 1
		selected_chapter = chapter_list[pos]
		load_novel()
		change_chapter.emit(pos)
		session_changed.emit()
		prefetch_upcoming(3)
		if tts_chunks.is_empty():
			_waiting_for_chapter = selected_chapter
			if Globals and Globals.download_manager:
				var is_temp: bool = (not Globals.download_manager.is_smart_download_permanent()) or (not Globals.novel_data.novels.has(active_novel_key))
				Globals.download_manager.enqueue(active_novel_key, selected_chapter, is_temp, 10)
		else:
			_speak_current_chunk()
	else:
		if Globals and not active_novel_key.is_empty():
			var nd: NovelData = Globals.get_novel_data_any(active_novel_key)
			if nd:
				nd.mark_chapter_read(selected_chapter)
				Globals.save_info()
		stop()

func _speak_current_chunk():
	if tts_index >= 0 and tts_index < tts_chunks.size():
		verse_changed.emit(tts_index)
		if voice_id.is_empty():
			_refresh_voice_and_params()
		if not voice_id.is_empty():
			DisplayServer.tts_speak(tts_chunks[tts_index], voice_id, _volume, _pitch, _rate)
