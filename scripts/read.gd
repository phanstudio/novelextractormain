extends Page

@onready var novel_name: Label = %NovelName
@onready var chapter_num: Label = %ChapterNum
@onready var play: Button = %play
@onready var pause: Button = %pause
@onready var nextbutton: Button = %nextbutton
@onready var prevbutton: Button = %prevbutton
@onready var autoplay: Button = %autoplay
@onready var chapbody: VBoxContainer = %chapbody
@onready var reader_scroll: ScrollContainer = %ScrollContainer
@onready var readsettings: Control = %readsettings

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

const AUDIO_LINES = preload("res://assets/svg/audio-lines.svg")
const AUDIO_WAVEFORM = preload("res://assets/svg/audio-waveform.svg")
const CIRCLE_PLAY = preload("res://assets/svg/circle-play.svg")
const CIRCLE_STOP = preload("res://assets/svg/circle-stop.svg")
const PLAY = preload("res://assets/svg/play.svg")
const STEP_BACK = preload("res://assets/svg/step-back.svg")
const PAUSE = preload("res://assets/svg/pause.svg")
const STEP_FORWARD = preload("res://assets/svg/step-forward.svg")
const X = preload("res://assets/svg/x.svg")
const READTHEME = preload("res://assets/themes/readtheme.tres")
# review code
# check if the _ready has been called

func _ready() -> void:
	super._ready()
	if reader_scroll:
		reader_scroll.gui_input.connect(_on_reader_scroll_gui_input)
	b_group = ButtonGroup.new()
	b_group.allow_unpress = true
	if Globals.selected_novel:
		var novel_obj: NovelData = Globals.novel_data.novels[Globals.selected_novel]
		novel_name.text = novel_obj.name if not novel_obj.name.is_empty() else Globals.selected_novel
		chapter_list = novel_obj.chapters.keys()
		tts_model = Globals.get_tts_model()
		var chap_paths: Array[String] = []
		var base_url: String = ""
		if OS.has_feature("android"):
			chap_paths = Array(chapter_list.map(func(element): return "chapter_%s.txt" % element), TYPE_STRING, "", null)
			var chap_values := novel_obj.chapters.values()
			if not chap_values.is_empty():
				base_url = str(chap_values[0]).split("/chapter_")[0]
		if not tts_model.change_chapter.is_connected(_on_change_chapter):
			tts_model.change_chapter.connect(_on_change_chapter)
		if not tts_model.verse_changed.is_connected(_on_verse_changed):
			tts_model.verse_changed.connect(_on_verse_changed)
		if not tts_model.playing_changed.is_connected(_on_playbuttton_changed):
			tts_model.playing_changed.connect(_on_playbuttton_changed)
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
			play.set_pressed_no_signal(tts_model.play_pressed)
			if tts_model.is_playing:
				play_audio()
			elif tts_model.is_paused:
				play.icon = CIRCLE_STOP
				pause.show()
				pause.icon = STEP_FORWARD
			update_verse(tts_index, true)
	voice_id = Globals.voice_id

func _exit_tree() -> void:
	if tts_model:
		if tts_model.change_chapter.is_connected(_on_change_chapter):
			tts_model.change_chapter.disconnect(_on_change_chapter)
		if tts_model.verse_changed.is_connected(_on_verse_changed):
			tts_model.verse_changed.disconnect(_on_verse_changed)
		if tts_model.playing_changed.is_connected(_on_playbuttton_changed):
			tts_model.playing_changed.disconnect(_on_playbuttton_changed)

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
		var current_novel_data: NovelData = Globals.novel_data.novels[Globals.selected_novel]
		current_novel_data.current_chapter = Globals.selected_chapter
		current_novel_data.mark_chapter_read(Globals.selected_chapter)
		Globals.novel_data.record_history(
			Globals.selected_novel,
			current_novel_data.name,
			Globals.selected_chapter
		)
		Globals.save_info()
		var loaded_text:String = Globals.novel_data.load_chapter_text(Globals.novel_data.novels[Globals.selected_novel], Globals.selected_chapter)
		tts_chunks = TextFormater.format_text(loaded_text)
		tts_index = 0
		_highlighted_verse_index = -1
		update_max(tts_chunks.size())

func update_max(new_max:int):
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
		button.text = tts_chunks[i]

func create_verses(num:int):
	var button = PassthroughButton.new()
	button.theme = READTHEME
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.button_group = b_group
	button.toggle_mode = true
	button.pressed.connect(func(): tts_index = num; _seek()) # use bind instead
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

func _on_nextbutton_pressed() -> void:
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

func _on_prevbutton_pressed() -> void:
	stopped_pressed = true
	if tts_model:
		tts_model.prev()

func _on_pause_pressed() -> void:
	if not tts_model:
		return
	tts_model._on_pause_pressed()
	if tts_model.is_playing:
		pause.icon = PAUSE
	else:
		pause.icon = STEP_FORWARD

func _on_play_toggled(toggled_on: bool) -> void:
	print(toggled_on, ": tooge in play button")
	if tts_model:
		tts_model._on_play_toggled(toggled_on)
	stopped_pressed = !toggled_on

func stop_audio(): # change to a ui thing
	play.icon = AUDIO_LINES
	pause.hide()
	update_verse(tts_index, false)

func play_audio(): # change to a ui thing
	play.icon = CIRCLE_STOP
	pause.show()
	pause.icon = PAUSE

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
	if toggled_on:
		autoplay.icon = X
	else:
		autoplay.icon = AUDIO_WAVEFORM

func handle_back_request() -> void:
	if readsettings and readsettings.visible:
		readsettings.hide()
		return
	on_prev_pressed()

func on_prev_pressed():
	#tts_model.stop()
	super.on_prev_pressed()

func _on_settings_pressed() -> void:
	readsettings.show()
