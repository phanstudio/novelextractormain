extends Control

@onready var voice_option: OptionButton = %VoiceOption
@onready var speed_slider: HSlider = %SpeedSlider
@onready var speed_value: Label = %SpeedValue
@onready var pitch_slider: HSlider = %PitchSlider
@onready var pitch_value: Label = %PitchValue
@onready var tts_vol_slider: HSlider = %TtsVolSlider
@onready var tts_vol_value: Label = %TtsVolValue
@onready var call_interrupt_option: OptionButton = %CallInterruptOption
@onready var audio_interrupt_option: OptionButton = %AudioInterruptOption
@onready var align_option: OptionButton = %AlignOption
@onready var skip_option: OptionButton = %SkipOption

@export var text_parent: BoxContainer
@export var voice_parent: Control

const INTERRUPT_MODES: Array[String] = ["pause", "duck", "keep"]
const TEXT_ALIGNS: Dictionary = {
	"left": HORIZONTAL_ALIGNMENT_LEFT,
	"center": HORIZONTAL_ALIGNMENT_CENTER,
	"right": HORIZONTAL_ALIGNMENT_RIGHT,
	"fill": HORIZONTAL_ALIGNMENT_FILL,
}

var _voice_ids: PackedStringArray = PackedStringArray()
var _story_font_option: OptionButton = null
var _theme_option: OptionButton = null
var _grabber_bar: Panel = null
var _sheet_tween: Tween = null
const FONT_IDS: Array[String] = ["lora", "garamond", "inter"]
const THEME_IDS: Array[String] = ["dusk", "midnight", "parchment", "oled"]

func _ready() -> void:
	_inject_grabber_handle()
	_inject_literary_controls()
	_populate_voices()
	_load_saved_settings()
	_apply_theme()
	if Globals and Globals.has_signal("theme_changed"):
		Globals.theme_changed.connect(_apply_theme)

func _inject_grabber_handle() -> void:
	var root_vbox := get_node_or_null("PanelContainer/SafeMargin/RootVBox") as VBoxContainer
	if root_vbox == null or _grabber_bar != null:
		return
	var grabber_wrap := CenterContainer.new()
	grabber_wrap.custom_minimum_size = Vector2(0, 10)
	_grabber_bar = Panel.new()
	_grabber_bar.custom_minimum_size = Vector2(40, 4)
	grabber_wrap.add_child(_grabber_bar)
	root_vbox.add_child(grabber_wrap)
	root_vbox.move_child(grabber_wrap, 0)

func open_sheet() -> void:
	visible = true
	var panel := get_node_or_null("PanelContainer") as Control
	if panel == null:
		return
	if _sheet_tween:
		_sheet_tween.kill()
	var target_top: float = 90.0
	panel.offset_top = maxf(target_top + 180.0, get_viewport_rect().size.y * 0.5)
	panel.modulate.a = 0.0
	_sheet_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_sheet_tween.tween_property(panel, "offset_top", target_top, 0.24)
	_sheet_tween.tween_property(panel, "modulate:a", 1.0, 0.18)

func _apply_theme() -> void:
	var p := AppTheme.get_palette()
	for child in get_children():
		if child is PanelContainer:
			var sb := AppTheme.make_flat(p["surface"], 22, 16.0, 14.0, p["hairline"], 1)
			sb.corner_radius_bottom_left = 0
			sb.corner_radius_bottom_right = 0
			child.add_theme_stylebox_override("panel", sb)
	if _grabber_bar:
		_grabber_bar.add_theme_stylebox_override("panel", AppTheme.make_flat(p["faint"], 2, 0.0, 0.0))
	var close_btn := get_node_or_null("PanelContainer/SafeMargin/RootVBox/Header/CloseButton") as Button
	if close_btn:
		AppTheme.style_ghost_icon_button(close_btn, true)
	# Clear hardcoded LabelSettings so light themes (Warm Parchment) render crisp dark ink
	_clear_label_settings_recursive(self, p)

func _clear_label_settings_recursive(node: Node, p: Dictionary) -> void:
	if node is Label:
		if node.label_settings != null:
			node.label_settings = null
			node.add_theme_font_override("font", AppTheme.get_editorial_font())
			node.add_theme_font_size_override("font_size", 16)
		node.add_theme_color_override("font_color", p["fg"])
	for c in node.get_children():
		_clear_label_settings_recursive(c, p)

func _inject_literary_controls() -> void:
	if align_option == null or align_option.get_parent() == null:
		return
	var section_vbox := align_option.get_parent().get_parent() as VBoxContainer
	if section_vbox == null:
		return
	# Story Font row
	var font_row := HBoxContainer.new()
	var font_lbl := Label.new()
	font_lbl.text = "Story Font"
	font_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	font_row.add_child(font_lbl)
	_story_font_option = OptionButton.new()
	_story_font_option.custom_minimum_size = Vector2(160, 38)
	for fid in FONT_IDS:
		_story_font_option.add_item(str(AppTheme.STORY_FONTS[fid]["label"]))
	_story_font_option.select(max(0, FONT_IDS.find(Globals.get_story_font_id())))
	_story_font_option.item_selected.connect(func(idx: int):
		if idx >= 0 and idx < FONT_IDS.size():
			Globals.set_story_font_id(FONT_IDS[idx])
	)
	font_row.add_child(_story_font_option)
	section_vbox.add_child(font_row)
	section_vbox.move_child(font_row, 0)

	# Theme Quick Switch row
	var theme_row := HBoxContainer.new()
	var theme_lbl := Label.new()
	theme_lbl.text = "Theme"
	theme_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	theme_row.add_child(theme_lbl)
	_theme_option = OptionButton.new()
	_theme_option.custom_minimum_size = Vector2(160, 38)
	for tid in THEME_IDS:
		_theme_option.add_item(str(AppTheme.THEMES[tid]["label"]))
	_theme_option.select(max(0, THEME_IDS.find(Globals.get_app_theme_id())))
	_theme_option.item_selected.connect(func(idx: int):
		if idx >= 0 and idx < THEME_IDS.size():
			Globals.set_app_theme_id(THEME_IDS[idx])
	)
	theme_row.add_child(_theme_option)
	section_vbox.add_child(theme_row)
	section_vbox.move_child(theme_row, 1)

func _format_voice_label(raw_id: String, index: int) -> String:
	var cleaned: String = raw_id
	if ":" in cleaned:
		cleaned = cleaned.split(":")[-1]
	cleaned = cleaned.replace("com.samsung.SMT.", "").replace("com.google.android.tts.", "")
	cleaned = cleaned.replace("#", " ").replace("_", " ").replace("-", " ").strip_edges()
	while "  " in cleaned:
		cleaned = cleaned.replace("  ", " ")
	if cleaned.is_empty():
		cleaned = "Voice %d" % (index + 1)
	if cleaned.length() > 24:
		cleaned = cleaned.substr(0, 21) + "..."
	return cleaned

func _populate_voices() -> void:
	voice_option.clear()
	_voice_ids = DisplayServer.tts_get_voices_for_language("en")
	var popup := voice_option.get_popup()
	if popup:
		popup.max_size = Vector2i(360, 320)

	if _voice_ids.is_empty():
		voice_option.add_item("Default Voice", 0)
		voice_option.disabled = true
		return

	voice_option.disabled = false
	for i in range(_voice_ids.size()):
		voice_option.add_item(_format_voice_label(_voice_ids[i], i), i)

func _load_saved_settings() -> void:
	var s: Dictionary = Globals.novel_data.settings if Globals and Globals.novel_data else {}

	var saved_voice: String = str(s.get("tts_voice", Globals.voice_id if Globals.voice_id else ""))
	if not _voice_ids.is_empty():
		var v_idx: int = _voice_ids.find(saved_voice)
		voice_option.select(v_idx if v_idx >= 0 else 0)

	var rate: float = clampf(float(s.get("tts_rate", 1.0)), 0.5, 2.5)
	speed_slider.set_value_no_signal(rate)
	speed_value.text = "%.1fx" % rate

	var pitch: float = clampf(float(s.get("tts_pitch", 1.0)), 0.5, 2.0)
	pitch_slider.set_value_no_signal(pitch)
	pitch_value.text = "%.1f" % pitch

	var tts_vol: int = clampi(int(s.get("tts_volume", 100)), 0, 100)
	tts_vol_slider.set_value_no_signal(tts_vol)
	tts_vol_value.text = "%d%%" % tts_vol

	var call_mode: String = str(s.get("interrupt_calls", "pause"))
	call_interrupt_option.select(max(0, INTERRUPT_MODES.find(call_mode)))

	var audio_mode: String = str(s.get("interrupt_audio", "pause"))
	audio_interrupt_option.select(max(0, INTERRUPT_MODES.find(audio_mode)))

	var align_idx: int = clampi(int(s.get("text_align", 0)), 0, align_option.item_count - 1)
	align_option.select(align_idx)
	_apply_text_alignment(align_idx)

	var skip_idx: int = clampi(int(s.get("skip_last_few", 0)), 0, skip_option.item_count - 1)
	skip_option.select(skip_idx)
	if voice_parent:
		voice_parent.skip_chapters = skip_option.get_item_text(skip_idx).to_int()

func _sync_to_tts_model() -> void:
	if voice_parent and voice_parent.get("tts_model") != null:
		var model = voice_parent.get("tts_model")
		if model.has_method("apply_tts_settings"):
			model.apply_tts_settings()

func _on_button_pressed() -> void:
	Globals.save_info()
	hide()

func _on_voices_item_selected(index: int) -> void:
	if index >= 0 and index < _voice_ids.size():
		Globals.voice_id = _voice_ids[index]
		Globals.novel_data.settings["tts_voice"] = Globals.voice_id
		if voice_parent:
			voice_parent.voice_id = Globals.voice_id
		_sync_to_tts_model()

func _on_speed_changed(val: float) -> void:
	speed_value.text = "%.1fx" % val
	Globals.novel_data.settings["tts_rate"] = val
	if voice_parent and voice_parent.get("speed_chip") != null:
		voice_parent.get("speed_chip").text = "%.1f×" % val
	_sync_to_tts_model()

func _on_pitch_changed(val: float) -> void:
	pitch_value.text = "%.1f" % val
	Globals.novel_data.settings["tts_pitch"] = val
	_sync_to_tts_model()

func _on_sample_pressed() -> void:
	var vid: String = str(Globals.voice_id) if Globals.voice_id else ""
	if vid.is_empty() and not _voice_ids.is_empty():
		vid = _voice_ids[0]
	if vid.is_empty():
		return
	var vol: int = int(tts_vol_slider.value)
	var pitch: float = float(pitch_slider.value)
	var rate: float = float(speed_slider.value)
	DisplayServer.tts_stop()
	DisplayServer.tts_speak("This is a sample of your reading voice.", vid, vol, pitch, rate)

func _on_tts_vol_changed(val: float) -> void:
	tts_vol_value.text = "%d%%" % int(val)
	Globals.novel_data.settings["tts_volume"] = int(val)
	_sync_to_tts_model()

func _on_call_interrupt_selected(index: int) -> void:
	if index >= 0 and index < INTERRUPT_MODES.size():
		Globals.novel_data.settings["interrupt_calls"] = INTERRUPT_MODES[index]
		_sync_to_tts_model()

func _on_audio_interrupt_selected(index: int) -> void:
	if index >= 0 and index < INTERRUPT_MODES.size():
		Globals.novel_data.settings["interrupt_audio"] = INTERRUPT_MODES[index]
		_sync_to_tts_model()

func _apply_text_alignment(index: int) -> void:
	if text_parent and index >= 0 and index < align_option.item_count:
		var key: String = align_option.get_item_text(index)
		if TEXT_ALIGNS.has(key):
			var new_alignment: HorizontalAlignment = TEXT_ALIGNS[key]
			for child in text_parent.get_children():
				if child is Button:
					child.alignment = new_alignment

func _on_text_align_item_selected(index: int) -> void:
	Globals.novel_data.settings["text_align"] = index
	_apply_text_alignment(index)

func _on_skiplastfew_item_selected(index: int) -> void:
	Globals.novel_data.settings["skip_last_few"] = index
	if voice_parent:
		voice_parent.skip_chapters = skip_option.get_item_text(index).to_int()
