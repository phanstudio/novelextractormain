extends BaseTTSModel
class_name AndriodTTSModel

var _plugin_name: String = "GodotAndroidPluginTemplate"
var media_notification_plugin
var current_title: String = ""
var current_chapter: String = ""
var chap_path_list: Array[String] = []
var chap_url: String = ""

## for loading
func tts_load():
	setup_media_notification()

func _on_session_configured(chap_paths: Array[String], base_url: String) -> void:
	chap_path_list = chap_paths
	chap_url = base_url
	tts_index = 0
	play_pressed = false
	is_playing = false
	is_paused = false
	if media_notification_plugin:
		_push_chapter_queue()
		_push_smart_download_config()
		apply_tts_settings()
		update_media_notification()

func _push_smart_download_config() -> void:
	if not media_notification_plugin or not media_notification_plugin.has_method("setSmartDownloadConfig"):
		return
	if active_novel_key.is_empty() or chap_url.is_empty():
		return
	var is_temp: bool = true
	if Globals and Globals.download_manager:
		is_temp = (not Globals.download_manager.is_smart_download_permanent()) or (not Globals.novel_data.novels.has(active_novel_key))
	var max_ch: int = int(chapter_list[-1]) if not chapter_list.is_empty() else 0
	media_notification_plugin.setSmartDownloadConfig(
		active_novel_key,
		chap_url,
		max_ch,
		is_temp,
		DownloadManager.EXTRACT_URL,
		true
	)

func _on_chapter_downloaded_for_session(chapter: int, _is_temp: bool) -> void:
	if chapter in queue_chapter_nums:
		return
	var fname: String = "chapter_%d.txt" % chapter
	var file_path: String = Globals.novel_data.get_any_chapter_path(active_novel_key, chapter) if Globals and Globals.novel_data else ""
	if not chap_url.is_empty() and not file_path.is_empty() and not file_path.begins_with(chap_url.trim_suffix("/") + "/"):
		return
	queue_chapter_nums.append(chapter)
	queue_chapter_nums.sort()
	chap_path_list.clear()
	for qn in queue_chapter_nums:
		chap_path_list.append("chapter_%d.txt" % qn)
	if media_notification_plugin and media_notification_plugin.has_method("appendChaptersToQueue"):
		media_notification_plugin.appendChaptersToQueue(PackedStringArray([fname]))

func _push_chapter_queue() -> void:
	if media_notification_plugin and not chap_path_list.is_empty():
		var queue_idx: int = queue_chapter_nums.find(selected_chapter)
		if queue_idx < 0:
			# Fallback: parse chapter number from filename if queue_chapter_nums wasn't populated
			var target_file := "chapter_%d.txt" % selected_chapter
			queue_idx = chap_path_list.find(target_file)
		if queue_idx < 0:
			queue_idx = 0
		pos = max(0, chapter_list.find(selected_chapter))
		media_notification_plugin.setChapterQueue(
			PackedStringArray(chap_path_list),
			chap_url,
			queue_idx,
			chap_url + "/cover.jpg"
		)

func setup_media_notification():
	if Engine.has_singleton(_plugin_name):
		media_notification_plugin = Engine.get_singleton(_plugin_name)
		print(media_notification_plugin)
		if not media_notification_plugin.media_button_pressed.is_connected(_on_media_button_pressed):
			media_notification_plugin.media_button_pressed.connect(_on_media_button_pressed)
		if not media_notification_plugin.playback_state_changed.is_connected(_on_playback_state_changed):
			media_notification_plugin.playback_state_changed.connect(_on_playback_state_changed)
		if not media_notification_plugin.reading_progress_updated.is_connected(_on_reading_progress_updated):
			media_notification_plugin.reading_progress_updated.connect(_on_reading_progress_updated)
		if not media_notification_plugin.chapter_changed.is_connected(_on_change_chapter):
			media_notification_plugin.chapter_changed.connect(_on_change_chapter)
		if not chap_path_list.is_empty():
			_push_chapter_queue()
		apply_tts_settings()
		update_media_notification()
	else:
		print("MediaStyle notification plugin not available")

func apply_tts_settings() -> void:
	if not media_notification_plugin:
		return
	var cfg: Dictionary = get_tts_settings()
	if media_notification_plugin.has_method("setVoiceSettings"):
		media_notification_plugin.setVoiceSettings(
			str(cfg["voice"]),
			float(cfg["rate"]),
			float(cfg["pitch"])
		)
	if media_notification_plugin.has_method("setAudioVolumes"):
		media_notification_plugin.setAudioVolumes(
			float(cfg["tts_volume"]) / 100.0,
			float(cfg["music_volume"]) / 100.0
		)
	if media_notification_plugin.has_method("setInterruptionBehavior"):
		media_notification_plugin.setInterruptionBehavior(
			str(cfg["interrupt_calls"]),
			str(cfg["interrupt_audio"])
		)

func _on_reading_progress_updated(main_chapter: int, total_chapters: int, current_chunk: int, total_chunks: int, is_queue_mode: bool, _chapter_title: String):
	if is_queue_mode:
		var chapter_progress = float(main_chapter) / float(total_chapters) if total_chapters > 0 else 0.0
		var chunk_progress = float(current_chunk) / float(total_chunks) if total_chunks > 0 else 0.0
		var current_chapter_contribution = chunk_progress / float(total_chapters) if total_chapters > 0 else 0.0
		var overall_progress = chapter_progress + current_chapter_contribution
		print("Reading progress: Chapter %d/%d, Chunk %d/%d (%.1f%%)" % [
			main_chapter + 1, total_chapters,
			current_chunk + 1, total_chunks,
			overall_progress * 100.0
		])
		tts_index = current_chunk
		verse_changed.emit(current_chunk)

func update_media_notification():
	if media_notification_plugin:
		var novel_key: String = active_novel_key if not active_novel_key.is_empty() else Globals.selected_novel
		var novel_display_name: String = novel_key
		if Globals.novel_data and Globals.novel_data.novels.has(novel_key):
			var nd: NovelData = Globals.novel_data.novels[novel_key]
			if not nd.name.is_empty():
				novel_display_name = nd.name
		media_notification_plugin.setMediaMetadata(
			"",
			novel_display_name,
			"NovelFlow"
		)

func show_media_notification_if_playing():
	if play_pressed and media_notification_plugin:
		update_media_notification()

func next() -> void:
	if pos < chapter_list.size() - 1:
		var prev_ch: int = selected_chapter
		pos += 1
		selected_chapter = chapter_list[pos]
		var prev_q: int = queue_chapter_nums.find(prev_ch)
		var next_q: int = queue_chapter_nums.find(selected_chapter)
		if media_notification_plugin and prev_q >= 0 and next_q == prev_q + 1 and is_playing:
			media_notification_plugin.nextChapter()
		else:
			if media_notification_plugin and (is_playing or is_paused):
				media_notification_plugin.stopQueue()
				is_playing = false
				is_paused = false
				play_pressed = false
				playing_changed.emit(false)
			change_chapter.emit(pos)
		session_changed.emit()

func prev() -> void:
	if pos > 0:
		var cur_ch: int = selected_chapter
		pos -= 1
		selected_chapter = chapter_list[pos]
		var cur_q: int = queue_chapter_nums.find(cur_ch)
		var prev_q: int = queue_chapter_nums.find(selected_chapter)
		if media_notification_plugin and cur_q > 0 and prev_q == cur_q - 1 and is_playing:
			media_notification_plugin.previousChapter()
		else:
			if media_notification_plugin and (is_playing or is_paused):
				media_notification_plugin.stopQueue()
				is_playing = false
				is_paused = false
				play_pressed = false
				playing_changed.emit(false)
			change_chapter.emit(pos)
		session_changed.emit()

func stop() -> void:
	play_pressed = false
	is_playing = false
	is_paused = false
	if media_notification_plugin:
		media_notification_plugin.stopQueue()
		media_notification_plugin.hideMediaNotification()
	playing_changed.emit(false)
	session_changed.emit()

func _on_pause_pressed() -> void:
	if media_notification_plugin:
		media_notification_plugin.playPauseQueue()
		update_media_notification()
	is_playing = !is_playing
	is_paused = !is_playing
	playing_changed.emit(is_playing)
	session_changed.emit()

func _on_play_toggled(toggled_on: bool) -> void:
	play_pressed = toggled_on
	is_playing = toggled_on
	is_paused = false
	if media_notification_plugin:
		if toggled_on:
			_push_chapter_queue()
			_push_smart_download_config()
			apply_tts_settings()
			update_media_notification()
			media_notification_plugin.playChapterQueue()
			prefetch_upcoming(3)
		else:
			media_notification_plugin.stopQueue()
			media_notification_plugin.hideMediaNotification()
	session_changed.emit()

func seek():
	if media_notification_plugin:
		play_pressed = true
		is_playing = true
		is_paused = false
		media_notification_plugin.seekToChunk(tts_index, true)
		session_changed.emit()

# === MEDIA NOTIFICATION HANDLERS ===

func _on_media_button_pressed(button_type: String):
	print("Media button pressed from notification: ", button_type)
	if button_type == "stop":
		play_pressed = false
		is_playing = false
		is_paused = false
		session_changed.emit()

func _on_playback_state_changed(playing: bool):
	is_playing = playing
	if playing:
		play_pressed = true
		is_paused = false
	elif play_pressed:
		is_paused = true
	playing_changed.emit(playing)
	session_changed.emit()

func _on_change_chapter(chapterIndex: int, _chapterTitle: String, _totalChapters: int):
	var actual_chapter: int = selected_chapter
	if chapterIndex >= 0 and chapterIndex < queue_chapter_nums.size():
		actual_chapter = queue_chapter_nums[chapterIndex]
	elif chapterIndex >= 0 and chapterIndex < chap_path_list.size():
		var fname: String = chap_path_list[chapterIndex]
		var num_str: String = fname.replace("chapter_", "").replace(".txt", "")
		if num_str.is_valid_int():
			actual_chapter = num_str.to_int()
	elif chapterIndex >= 0 and chapterIndex < chapter_list.size():
		actual_chapter = int(chapter_list[chapterIndex])

	var prev_chapter: int = selected_chapter
	selected_chapter = actual_chapter
	if actual_chapter > prev_chapter and Globals and not active_novel_key.is_empty():
		var nd: NovelData = Globals.get_novel_data_any(active_novel_key)
		if nd:
			nd.mark_chapter_read(prev_chapter)
			Globals.save_info()
	var list_idx: int = chapter_list.find(actual_chapter)
	pos = list_idx if list_idx >= 0 else 0
	prefetch_upcoming(3)
	change_chapter.emit(pos)
	session_changed.emit()
