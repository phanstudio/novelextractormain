extends Control

@onready var voice_option: OptionButton = %VoiceOption
@onready var speed_slider: HSlider = %SpeedSlider
@onready var speed_value: Label = %SpeedValue
@onready var pitch_slider: HSlider = %PitchSlider
@onready var pitch_value: Label = %PitchValue
@onready var tts_vol_slider: HSlider = %TtsVolSlider
@onready var tts_vol_value: Label = %TtsVolValue
@onready var music_vol_slider: HSlider = %MusicVolSlider
@onready var music_vol_value: Label = %MusicVolValue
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

func _ready() -> void:
	_populate_voices()
	_load_saved_settings()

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

	var music_vol: int = clampi(int(s.get("music_volume", 50)), 0, 100)
	music_vol_slider.set_value_no_signal(music_vol)
	music_vol_value.text = "%d%%" % music_vol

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

func _on_music_vol_changed(val: float) -> void:
	music_vol_value.text = "%d%%" % int(val)
	Globals.novel_data.settings["music_volume"] = int(val)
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
