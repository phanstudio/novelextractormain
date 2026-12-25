extends BaseTTSModel
class_name AndriodTTSModel

var _plugin_name = "GodotAndroidPluginTemplate"
var media_notification_plugin
var play_pressed: bool = false
var current_title: String = ""
var current_chapter: String = ""
var chap_path_list:Array[String] = []
var chap_url: String = ""

## for loading
func tts_load():
	setup_media_notification()

func _push_chapter_queue() -> void:
	if media_notification_plugin and not chap_path_list.is_empty():
		pos = chapter_list.find(selected_chapter)
		if pos < 0:
			pos = 0
		media_notification_plugin.setChapterQueue(
			PackedStringArray(chap_path_list),
			chap_url,
			pos,
			chap_url + "/cover.jpg"
		)

func setup_media_notification():
	if Engine.has_singleton(_plugin_name):
		media_notification_plugin = Engine.get_singleton(_plugin_name)
		print(media_notification_plugin)
		_push_chapter_queue()
		media_notification_plugin.media_button_pressed.connect(_on_media_button_pressed)
		media_notification_plugin.playback_state_changed.connect(_on_playback_state_changed)
		media_notification_plugin.reading_progress_updated.connect(_on_reading_progress_updated)
		media_notification_plugin.chapter_changed.connect(_on_change_chapter)
		apply_tts_settings()
		update_media_notification()
	else:
		print("MediaStyle notification plugin not available")

func apply_tts_settings() -> void:
	if not media_notification_plugin or Globals == null or Globals.novel_data == null:
		return
	var s: Dictionary = Globals.novel_data.settings
	if media_notification_plugin.has_method("setVoiceSettings"):
		media_notification_plugin.setVoiceSettings(
			str(s.get("tts_voice", "")),
			float(s.get("tts_rate", 1.0)),
			float(s.get("tts_pitch", 1.0))
		)
	if media_notification_plugin.has_method("setAudioVolumes"):
		media_notification_plugin.setAudioVolumes(
			float(s.get("tts_volume", 100)) / 100.0,
			float(s.get("music_volume", 50)) / 100.0
		)
	if media_notification_plugin.has_method("setInterruptionBehavior"):
		media_notification_plugin.setInterruptionBehavior(
			str(s.get("interrupt_calls", "pause")),
			str(s.get("interrupt_audio", "pause"))
		)

func _on_reading_progress_updated(main_chapter: int, total_chapters: int, current_chunk: int, total_chunks: int, is_queue_mode: bool, _chapter_title: String):
	if is_queue_mode:
		# Calculate overall progress across all chapters
		var chapter_progress = float(main_chapter) / float(total_chapters) if total_chapters > 0 else 0.0
		var chunk_progress = float(current_chunk) / float(total_chunks) if total_chunks > 0 else 0.0
		var current_chapter_contribution = chunk_progress / float(total_chapters) if total_chapters > 0 else 0.0
		var overall_progress = chapter_progress + current_chapter_contribution
		print("Reading progress: Chapter %d/%d, Chunk %d/%d (%.1f%%)" % [
			main_chapter + 1, total_chapters, 
			current_chunk + 1, total_chunks,
			overall_progress * 100.0
		])
		verse_changed.emit(current_chunk)
		#change_chapter.emit(main_chapter)
		
		# Check if reading is complete
		#if current_chapter == -1 and current_chunk == -1:
			#chapter_label.text = "Reading Complete

func update_media_notification():
	if media_notification_plugin:
		var novel_display_name: String = Globals.selected_novel
		if Globals.novel_data and Globals.novel_data.novels.has(Globals.selected_novel):
			var nd: NovelData = Globals.novel_data.novels[Globals.selected_novel]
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
		pos += 1
		selected_chapter = chapter_list[pos]
		if media_notification_plugin:
			media_notification_plugin.nextChapter()
		else:
			change_chapter.emit(pos)

func prev() -> void:
	if pos > 0:
		pos -= 1
		selected_chapter = chapter_list[pos]
		if media_notification_plugin:
			media_notification_plugin.previousChapter()
		else:
			change_chapter.emit(pos)

func stop() -> void: # cancel
	if media_notification_plugin:
		media_notification_plugin.stopQueue()

func _on_pause_pressed() -> void:
	is_playing = !is_playing # add in update state
	if media_notification_plugin:
		media_notification_plugin.playPauseQueue()
		update_media_notification()

func _on_play_toggled(toggled_on: bool) -> void:
	play_pressed = toggled_on
	is_playing = toggled_on
	if media_notification_plugin:
		if toggled_on:
			_push_chapter_queue()
			update_media_notification()
			media_notification_plugin.playChapterQueue()
		else:
			media_notification_plugin.stopQueue()
			media_notification_plugin.hideMediaNotification()

func seek():
	if media_notification_plugin:
		media_notification_plugin.seekToChunk(tts_index, true)

# === MEDIA NOTIFICATION HANDLERS ===

func _on_media_button_pressed(button_type: String):
	print("Media button pressed from notification: ", button_type)
	#match button_type:
		#"play_pause":
			#_on_play_toggled(!play_pressed)
			#
		#"previous":
			#_on_prevbutton_pressed()
			#
		#"next":
			#_on_nextbutton_pressed()

func _on_playback_state_changed(playing: bool):
	is_playing = playing
	playing_changed.emit(playing)

func _on_change_chapter(chapterIndex: int, _chapterTitle: String, _totalChapters: int):
	pos = chapterIndex
	if pos >= 0 and pos < chapter_list.size():
		selected_chapter = chapter_list[pos]
	change_chapter.emit(chapterIndex)
