extends Page

@onready var colorbg: ColorRect = %colorbg
@onready var top_bar_panel: PanelContainer = %TopBarPanel
@onready var bottom_bar_panel: PanelContainer = %BottomBarPanel
@onready var speed_chip: Button = %SpeedChip
@onready var novel_name: Label = %NovelName
@onready var chapter_num: Label = %ChapterNum
@onready var settings_button: Button = %settings
@onready var play: Button = %play
@onready var pause: Button = %pause
@onready var nextbutton: Button = %nextbutton
@onready var prevbutton: Button = %prevbutton
@onready var autoplay: Button = %autoplay
@onready var chapbody: VBoxContainer = %chapbody
@onready var reader_scroll: ScrollContainer = %ScrollContainer
@onready var readsettings: Control = %readsettings
@onready var error_state: VBoxContainer = %ErrorState
@onready var error_label: Label = %ErrorLabel
@onready var retry_button: Button = %RetryButton
@onready var toast_banner: ToastBanner = %ToastBanner

const USER_SCROLL_COOLDOWN_MS: int = 3000

var pos: int = 0
var chapter_list: Array = []
var voice_id
var tts_chunks: Array = []
var tts_index: int = 0
var auto:bool = false
var stopped_pressed:bool = false
var b_group
var skip_chapters = 0
var tts_model: BaseTTSModel
var _last_user_scroll_ms: int = 0
var _scroll_tween: Tween
var _highlighted_verse_index: int = -1
var _reader_skeleton: SkeletonLoader = null
var _current_chapter_marked_read: bool = false
var _current_chapter_pct: int = 0
var _last_saved_pct: int = 0

const ICON_BACK = preload("res://assets/svg/luxury/back_chevron.svg")
const ICON_SLIDERS = preload("res://assets/svg/luxury/sliders_thin.svg")
const ICON_PLAY = preload("res://assets/svg/luxury/play_thin.svg")
const ICON_PAUSE = preload("res://assets/svg/luxury/pause_thin.svg")
const ICON_PREV = preload("res://assets/svg/luxury/prev_thin.svg")
const ICON_NEXT = preload("res://assets/svg/luxury/next_thin.svg")
const ICON_REPEAT = preload("res://assets/svg/luxury/repeat_thin.svg")
const ICON_CLOSE = preload("res://assets/svg/luxury/close_thin.svg")
const READTHEME = preload("res://assets/themes/readtheme.tres")
# review code
# check if the _ready has been called

func _ready() -> void:
	super._ready()
	if play:
		play.toggle_mode = false
		if play.toggled.is_connected(_on_play_toggled):
			play.toggled.disconnect(_on_play_toggled)
		if not play.pressed.is_connected(_on_play_resume_pressed):
			play.pressed.connect(_on_play_resume_pressed)
	_apply_theme()
	if Globals and Globals.has_signal("theme_changed"):
		Globals.theme_changed.connect(_on_theme_changed)
	if reader_scroll:
		reader_scroll.gui_input.connect(_on_reader_scroll_gui_input)
	b_group = ButtonGroup.new()
	b_group.allow_unpress = true
	if Globals.selected_novel:
		var novel_obj: NovelData = Globals.get_novel_data_any(Globals.selected_novel)
		novel_name.text = (novel_obj.name if (novel_obj and not novel_obj.name.is_empty()) else Globals.selected_novel)
		if novel_obj and novel_obj.max_chapter_num > 0:
			chapter_list = range(1, novel_obj.max_chapter_num + 1)
		elif novel_obj:
			chapter_list = novel_obj.chapters.keys()
			chapter_list.sort()
		else:
			chapter_list = [Globals.selected_chapter]
		tts_model = Globals.get_tts_model()
		var chap_paths: Array[String] = []
		var queue_nums: Array[int] = []
		var base_url: String = ""
		if OS.has_feature("android") and novel_obj:
			var sample_path: String = Globals.novel_data.get_any_chapter_path(Globals.selected_novel, Globals.selected_chapter)
			if not sample_path.is_empty():
				base_url = sample_path.split("/chapter_")[0]
			elif not novel_obj.chapters.is_empty():
				base_url = str(novel_obj.chapters.values()[0]).split("/chapter_")[0]
			else:
				base_url = "%s/%s" % [NovelSave.TEMP_NOVELS_DIR, Globals.selected_novel]

			var downloaded_keys: Array = novel_obj.chapters.keys()
			downloaded_keys.sort()
			# Only include chapters living in the same base_url directory (so permanent & temp never mismatch)
			for k in downloaded_keys:
				var p_str: String = str(novel_obj.chapters[k])
				if p_str.begins_with(base_url + "/"):
					queue_nums.append(int(k))
			if Globals.selected_chapter not in queue_nums:
				queue_nums.append(Globals.selected_chapter)
				queue_nums.sort()
			for qn in queue_nums:
				chap_paths.append("chapter_%d.txt" % qn)
			tts_model.queue_chapter_nums = queue_nums
		if not tts_model.change_chapter.is_connected(_on_change_chapter):
			tts_model.change_chapter.connect(_on_change_chapter)
		if not tts_model.verse_changed.is_connected(_on_verse_changed):
			tts_model.verse_changed.connect(_on_verse_changed)
		if not tts_model.playing_changed.is_connected(_on_playbuttton_changed):
			tts_model.playing_changed.connect(_on_playbuttton_changed)
		if Globals.download_manager:
			if not Globals.download_manager.chapter_downloaded.is_connected(_on_smart_chapter_downloaded):
				Globals.download_manager.chapter_downloaded.connect(_on_smart_chapter_downloaded)
			if not Globals.download_manager.chapter_failed.is_connected(_on_smart_chapter_failed):
				Globals.download_manager.chapter_failed.connect(_on_smart_chapter_failed)
		var reattached: bool = tts_model.configure_session(
			Globals.selected_novel,
			chapter_list,
			Globals.selected_chapter,
			chap_paths,
			base_url
		)
		load_novel()
		if reattached:
			tts_index = tts_model.tts_index
			_sync_play_button_visual()
			update_verse(tts_index, true)
	voice_id = Globals.voice_id

func _sync_play_button_visual() -> void:
	var read_aloud: bool = Globals.is_read_aloud_enabled() if Globals else true
	if play:
		play.visible = read_aloud
		play.icon = ICON_PAUSE if (tts_model and tts_model.is_playing) else ICON_PLAY
	if pause:
		pause.visible = false
	if autoplay:
		autoplay.visible = read_aloud
	if speed_chip:
		speed_chip.visible = read_aloud

func _on_theme_changed() -> void:
	_apply_theme()
	_refresh_verse_styles()

func _apply_theme() -> void:
	var p := AppTheme.get_palette()
	if colorbg:
		colorbg.color = p["bg"]
	if top_bar_panel:
		AppTheme.apply_glassmorphic(top_bar_panel, 24.0, 12.0, 6.0)
	if bottom_bar_panel:
		bottom_bar_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		bottom_bar_panel.custom_minimum_size = Vector2(332, 66)
		AppTheme.apply_glassmorphic(bottom_bar_panel, 33.0, 14.0, 6.0)
	if play:
		play.custom_minimum_size = Vector2(64, 52)
		play.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		play.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		play.add_theme_stylebox_override("normal", AppTheme.make_flat(p["accent"], 26, 0.0, 0.0))
		play.add_theme_stylebox_override("hover", AppTheme.make_flat(p["accent"].lightened(0.08), 26, 0.0, 0.0))
		play.add_theme_stylebox_override("pressed", AppTheme.make_flat(p["accent"].darkened(0.08), 26, 0.0, 0.0))
		play.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		play.add_theme_color_override("icon_normal_color", p["accent_fg"])
		play.add_theme_color_override("icon_hover_color", p["accent_fg"])
		play.add_theme_color_override("icon_pressed_color", p["accent_fg"])
	if chapter_num:
		AppTheme.style_editorial_header(chapter_num, 15)
		chapter_num.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		chapter_num.clip_text = true
	if novel_name:
		novel_name.add_theme_font_size_override("font_size", 11)
		novel_name.add_theme_color_override("font_color", p["muted"])
		novel_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		novel_name.clip_text = true
	if prev_button:
		prev_button.icon = ICON_BACK
		AppTheme.style_ghost_icon_button(prev_button, false)
	if settings_button:
		settings_button.icon = ICON_SLIDERS
		AppTheme.style_ghost_icon_button(settings_button, true)
	if autoplay:
		autoplay.text = ""
		autoplay.icon = ICON_REPEAT
		AppTheme.style_ghost_icon_button(autoplay, auto)
	_sync_play_button_visual()
	if speed_chip:
		var rate: float = float(Globals.novel_data.settings.get("tts_rate", 1.0)) if Globals and Globals.novel_data else 1.0
		speed_chip.text = "%.1f×" % rate
		speed_chip.add_theme_font_size_override("font_size", 12)
		AppTheme.style_ghost_icon_button(speed_chip, false)
		speed_chip.add_theme_color_override("font_color", p["muted"])
	if prevbutton:
		prevbutton.text = ""
		prevbutton.icon = ICON_PREV
		AppTheme.style_ghost_icon_button(prevbutton, false)
	if nextbutton:
		nextbutton.text = ""
		nextbutton.icon = ICON_NEXT
		AppTheme.style_ghost_icon_button(nextbutton, false)
	if chapbody:
		chapbody.add_theme_constant_override("separation", 8)
		var scroll_panel := chapbody.get_parent() as PanelContainer
		if scroll_panel:
			scroll_panel.add_theme_stylebox_override("panel", AppTheme.make_flat(p["bg"], 0, 8.0, 12.0))
	if error_label:
		error_label.add_theme_color_override("font_color", p["muted"])
	if retry_button:
		AppTheme.style_primary_button(retry_button, 21)
	if toast_banner:
		toast_banner.apply_theme()

var _verse_sb_normal: StyleBoxFlat
var _verse_sb_hover: StyleBoxFlat
var _verse_sb_pressed: StyleBoxFlat
var _verse_sb_focus: StyleBoxEmpty

func _rebuild_verse_style_cache() -> void:
	var p := AppTheme.get_palette()
	_verse_sb_normal = AppTheme.make_flat(Color(0, 0, 0, 0), 10, 10.0, 8.0)
	_verse_sb_hover = AppTheme.make_flat(p["surface"], 10, 10.0, 8.0)
	_verse_sb_pressed = AppTheme.make_flat(p["accent_soft"], 10, 10.0, 8.0)
	_verse_sb_focus = StyleBoxEmpty.new()

func _style_verse_button(button: Button) -> void:
	if _verse_sb_normal == null:
		_rebuild_verse_style_cache()
	var p := AppTheme.get_palette()
	var story_font: Font = AppTheme.get_story_font()
	button.add_theme_font_override("font", story_font)
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_stylebox_override("normal", _verse_sb_normal)
	button.add_theme_stylebox_override("hover", _verse_sb_hover)
	button.add_theme_stylebox_override("pressed", _verse_sb_pressed)
	button.add_theme_stylebox_override("focus", _verse_sb_focus)
	button.add_theme_color_override("font_color", p["fg"])
	button.add_theme_color_override("font_hover_color", p["fg"])
	button.add_theme_color_override("font_pressed_color", p["fg"])

func _refresh_verse_styles() -> void:
	_rebuild_verse_style_cache()
	if chapbody == null:
		return
	for child in chapbody.get_children():
		if child is Button:
			_style_verse_button(child)

func _clear_reader_skeleton() -> void:
	if _reader_skeleton and is_instance_valid(_reader_skeleton):
		if _reader_skeleton.get_parent():
			_reader_skeleton.get_parent().remove_child(_reader_skeleton)
		_reader_skeleton.queue_free()
	_reader_skeleton = null

func _exit_tree() -> void:
	_flush_chapter_progress(true)
	if tts_model:
		if tts_model.change_chapter.is_connected(_on_change_chapter):
			tts_model.change_chapter.disconnect(_on_change_chapter)
		if tts_model.verse_changed.is_connected(_on_verse_changed):
			tts_model.verse_changed.disconnect(_on_verse_changed)
		if tts_model.playing_changed.is_connected(_on_playbuttton_changed):
			tts_model.playing_changed.disconnect(_on_playbuttton_changed)
	if Globals and Globals.download_manager:
		if Globals.download_manager.chapter_downloaded.is_connected(_on_smart_chapter_downloaded):
			Globals.download_manager.chapter_downloaded.disconnect(_on_smart_chapter_downloaded)
		if Globals.download_manager.chapter_failed.is_connected(_on_smart_chapter_failed):
			Globals.download_manager.chapter_failed.disconnect(_on_smart_chapter_failed)

func load_novel():
	if Globals.selected_novel:
		var plugin_missing: bool = (tts_model is AndriodTTSModel) and tts_model.media_notification_plugin == null
		chapter_num.text = "Chapter %s%s" % [Globals.selected_chapter, " (TTS plugin missing)" if plugin_missing else ""]
		pos = chapter_list.find(Globals.selected_chapter)
		if tts_model:
			tts_model.selected_chapter = Globals.selected_chapter
			tts_model.pos = max(pos, 0)
		nextbutton.disabled = false if pos < chapter_list.size() - 1 else true
		prevbutton.disabled = false if pos > 0 else true
		var current_novel_data: NovelData = Globals.get_novel_data_any(Globals.selected_novel)
		_current_chapter_marked_read = (current_novel_data != null and current_novel_data.is_chapter_read(Globals.selected_chapter))
		_current_chapter_pct = current_novel_data.get_chapter_progress(Globals.selected_chapter) if current_novel_data else 0
		_last_saved_pct = _current_chapter_pct
		if current_novel_data:
			current_novel_data.current_chapter = Globals.selected_chapter
			Globals.novel_data.record_history(
				Globals.selected_novel,
				current_novel_data.name,
				Globals.selected_chapter
			)
			Globals.save_info()
		if error_state:
			error_state.visible = false
		var loaded_text: String = Globals.novel_data.load_any_chapter_text(Globals.selected_novel, Globals.selected_chapter)
		if loaded_text.is_empty():
			tts_chunks = []
			tts_index = 0
			_highlighted_verse_index = -1
			update_max(0)
			_clear_reader_skeleton()
			_reader_skeleton = SkeletonLoader.create_reader_skeleton()
			chapbody.add_child(_reader_skeleton)
			if Globals.download_manager:
				var is_temp: bool = (not Globals.download_manager.is_smart_download_permanent()) or (not Globals.novel_data.novels.has(Globals.selected_novel))
				Globals.download_manager.enqueue(Globals.selected_novel, Globals.selected_chapter, is_temp, 10)
			_prefetch_upcoming_chapters()
			return
		_clear_reader_skeleton()
		tts_chunks = TextFormater.format_text(loaded_text)
		tts_index = 0
		_highlighted_verse_index = -1
		update_max(tts_chunks.size())
		_prefetch_upcoming_chapters()
		if _current_chapter_pct > 0 and not _current_chapter_marked_read and not (tts_model and tts_model.is_playing):
			call_deferred("_restore_scroll_progress", _current_chapter_pct)

func _prefetch_upcoming_chapters() -> void:
	if not Globals.download_manager or Globals.selected_novel.is_empty():
		return
	var is_temp: bool = (not Globals.download_manager.is_smart_download_permanent()) or (not Globals.novel_data.novels.has(Globals.selected_novel))
	# Sliding onion-skin window around current chapter: +1 (prio 6), +2 (prio 4), -1 (prio 3)
	for entry in [{"offset": 1, "prio": 6}, {"offset": 2, "prio": 4}, {"offset": -1, "prio": 3}]:
		var target_idx: int = pos + int(entry["offset"])
		if target_idx >= 0 and target_idx < chapter_list.size():
			var target_ch: int = int(chapter_list[target_idx])
			if not Globals.novel_data.has_any_chapter(Globals.selected_novel, target_ch):
				Globals.download_manager.enqueue(Globals.selected_novel, target_ch, is_temp, int(entry["prio"]))

func _on_smart_chapter_downloaded(novel_key: String, chapter: int, _is_temp: bool) -> void:
	if novel_key == Globals.selected_novel and chapter == Globals.selected_chapter:
		load_novel()
		if tts_model and tts_model is DefualtTTSModel:
			tts_model.load_novel()

func _on_smart_chapter_failed(novel_key: String, chapter: int, reason: String) -> void:
	if novel_key == Globals.selected_novel and chapter == Globals.selected_chapter:
		if toast_banner:
			toast_banner.show_message("Chapter %d failed: %s" % [chapter, reason], true, 4.5)
		if Globals.novel_data.load_any_chapter_text(novel_key, chapter).is_empty():
			_clear_reader_skeleton()
			if error_label:
				error_label.text = "Could not load Chapter %d\n%s" % [chapter, reason]
			if error_state:
				error_state.visible = true

func _on_retry_chapter_pressed() -> void:
	if error_state:
		error_state.visible = false
	if Globals.download_manager:
		Globals.download_manager.resume_now()
	load_novel()

func update_max(new_max:int):
	_clear_reader_skeleton()
	var old_max:int = chapbody.get_child_count()
	if old_max > new_max:
		var to_remove = chapbody.get_children().slice(new_max, old_max)
		for node in to_remove:
			chapbody.remove_child(node)
			node.queue_free()
	elif old_max == new_max: pass
	else:
		for i in range(old_max, new_max):
			create_verses(i)
	for i in new_max:
		var button = chapbody.get_child(i) as Button
		if button:
			button.text = tts_chunks[i]

func create_verses(num:int):
	var button = PassthroughButton.new()
	button.theme = READTHEME
	button.focus_mode = Control.FOCUS_NONE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.button_group = b_group
	button.toggle_mode = true
	button.pressed.connect(func(): tts_index = num; _seek())
	_style_verse_button(button)
	chapbody.add_child(button)

func _seek(): # can add a check for if playing
	if tts_model:
		tts_model.tts_index = tts_index
		tts_model.seek()
	update_verse(tts_index, true, true)

func remove_filler(text: String) -> String:
	text = text.replace("--", "")
	text = text.replace("__", "")
	#text = text.replace("__", "")
	return text

func _restore_scroll_progress(pct: int) -> void:
	if not is_inside_tree() or reader_scroll == null or pct <= 0:
		return
	await get_tree().process_frame
	if not is_inside_tree() or reader_scroll == null:
		return
	var vbar := reader_scroll.get_v_scroll_bar()
	if vbar == null:
		return
	var max_scroll: float = maxf(0.0, vbar.max_value - vbar.page)
	if max_scroll > 16.0:
		reader_scroll.scroll_vertical = int(round(max_scroll * (float(pct) / 100.0)))

func _flush_chapter_progress(force_save: bool = false) -> void:
	if _current_chapter_marked_read or Globals.selected_novel.is_empty():
		return
	if _current_chapter_pct <= 0:
		return
	var nd: NovelData = Globals.get_novel_data_any(Globals.selected_novel)
	if nd == null:
		return
	nd.set_chapter_progress(Globals.selected_chapter, _current_chapter_pct)
	if _current_chapter_pct >= 95:
		_current_chapter_marked_read = true
		Globals.save_info()
		_last_saved_pct = 100
	elif force_save or abs(_current_chapter_pct - _last_saved_pct) >= 5:
		_last_saved_pct = _current_chapter_pct
		Globals.save_info()

func _update_chapter_progress(pct: int) -> void:
	if _current_chapter_marked_read:
		return
	var clamped: int = clampi(pct, 0, 100)
	if clamped > _current_chapter_pct:
		_current_chapter_pct = clamped
		_flush_chapter_progress(false)

func _mark_current_chapter_read() -> void:
	if _current_chapter_marked_read or Globals.selected_novel.is_empty():
		return
	var nd: NovelData = Globals.get_novel_data_any(Globals.selected_novel)
	if nd:
		nd.mark_chapter_read(Globals.selected_chapter)
		Globals.save_info()
		_current_chapter_marked_read = true
		_current_chapter_pct = 100
		_last_saved_pct = 100

func _check_scroll_read_completion() -> void:
	if _current_chapter_marked_read or reader_scroll == null or tts_chunks.is_empty():
		return
	var vbar := reader_scroll.get_v_scroll_bar()
	if vbar == null:
		return
	var max_scroll: float = vbar.max_value - vbar.page
	if max_scroll <= 16.0:
		# Very short chapter that fits on a single screen: wait for explicit Next or TTS end
		return
	var ratio: float = clampf(float(reader_scroll.scroll_vertical) / max_scroll, 0.0, 1.0)
	var pct: int = int(round(ratio * 100.0))
	if pct >= 95:
		_mark_current_chapter_read()
	else:
		_update_chapter_progress(pct)

func _on_nextbutton_pressed() -> void:
	_mark_current_chapter_read()
	stopped_pressed = true
	next()

func next():
	if tts_model:
		tts_model.next()

func _on_change_chapter(new_chapter):
	if chapter_list.is_empty():
		return
	pos = clampi(new_chapter, 0, chapter_list.size() - 1)
	print("Chapter changed: ", pos)
	Globals.selected_chapter = chapter_list[pos]
	load_novel()

func _on_verse_changed(new_verse):
	update_verse(new_verse, true)
	if not tts_chunks.is_empty():
		if new_verse >= tts_chunks.size() - 1:
			_mark_current_chapter_read()
		else:
			var pct: int = int(round(float(new_verse + 1) * 100.0 / float(tts_chunks.size())))
			_update_chapter_progress(pct)

func _on_prevbutton_pressed() -> void:
	stopped_pressed = true
	if tts_model:
		tts_model.prev()

func _on_play_resume_pressed() -> void:
	if not tts_model:
		return
	if tts_model.is_playing or tts_model.is_paused:
		tts_model._on_pause_pressed()
	else:
		tts_model._on_play_toggled(true)
	_sync_play_button_visual()

func _on_pause_pressed() -> void:
	if not tts_model:
		return
	tts_model._on_pause_pressed()
	_sync_play_button_visual()

func _on_play_toggled(toggled_on: bool) -> void:
	if tts_model:
		tts_model._on_play_toggled(toggled_on)
	stopped_pressed = !toggled_on
	_sync_play_button_visual()

func stop_audio():
	_sync_play_button_visual()
	if not (tts_model and tts_model.is_paused):
		update_verse(tts_index, false)

func play_audio():
	_sync_play_button_visual()

func _on_playbuttton_changed(isplaying: bool) -> void:
	if isplaying:
		play_audio()
	else:
		stop_audio()

func _on_reader_scroll_gui_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag:
		_mark_user_scrolling()
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		_mark_user_scrolling()
	elif event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_mark_user_scrolling()

func _mark_user_scrolling() -> void:
	_last_user_scroll_ms = Time.get_ticks_msec()
	if _scroll_tween:
		_scroll_tween.kill()
	call_deferred("_check_scroll_read_completion")

func update_verse(index: int, value: bool = false, force_scroll: bool = false):
	if index < 0 or index >= chapbody.get_child_count():
		return
	if value and _highlighted_verse_index >= 0 and _highlighted_verse_index != index and _highlighted_verse_index < chapbody.get_child_count():
		var prev_btn := chapbody.get_child(_highlighted_verse_index) as Button
		if prev_btn and prev_btn.button_pressed:
			prev_btn.set_pressed_no_signal(false)
	var update_button := chapbody.get_child(index) as Button
	if update_button == null:
		return
	if update_button.button_pressed != value:
		update_button.set_pressed_no_signal(value)
	if value:
		_highlighted_verse_index = index
		call_deferred("_smooth_scroll_to_verse", index, force_scroll)
	elif _highlighted_verse_index == index:
		_highlighted_verse_index = -1

func _smooth_scroll_to_verse(index: int, force_scroll: bool = false) -> void:
	if not is_inside_tree() or not reader_scroll or index < 0 or index >= chapbody.get_child_count():
		return
	if not force_scroll and _last_user_scroll_ms > 0:
		if Time.get_ticks_msec() - _last_user_scroll_ms < USER_SCROLL_COOLDOWN_MS:
			return
	var btn := chapbody.get_child(index) as Control
	if btn == null:
		return
	var viewport_h: float = reader_scroll.size.y
	if viewport_h <= 0.0:
		return
	var vbar := reader_scroll.get_v_scroll_bar()
	var max_scroll: float = maxf(0.0, (vbar.max_value - vbar.page) if vbar else 0.0)
	var target_y: float = clampf(btn.position.y - viewport_h * 0.30, 0.0, max_scroll)
	if absf(target_y - float(reader_scroll.scroll_vertical)) < 4.0:
		return
	if _scroll_tween:
		_scroll_tween.kill()
	_scroll_tween = create_tween()
	_scroll_tween.tween_property(reader_scroll, "scroll_vertical", int(round(target_y)), 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _on_autoplay_toggled(toggled_on: bool) -> void:
	auto = toggled_on
	AppTheme.style_ghost_icon_button(autoplay, toggled_on)

func handle_back_request() -> void:
	if readsettings and readsettings.visible:
		readsettings.hide()
		return
	on_prev_pressed()

func on_prev_pressed():
	#tts_model.stop()
	super.on_prev_pressed()

func _on_settings_pressed() -> void:
	if readsettings and readsettings.has_method("open_sheet"):
		readsettings.open_sheet()
	elif readsettings:
		readsettings.show()
