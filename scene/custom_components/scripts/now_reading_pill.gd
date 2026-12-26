extends CanvasLayer

@onready var pill: PanelContainer = %Pill
@onready var compact_button: Button = %CompactButton
@onready var expanded_box: HBoxContainer = %ExpandedBox
@onready var info_button: Button = %InfoButton
@onready var play_pause_button: Button = %PlayPauseButton
@onready var close_button: Button = %CloseButton

const PLAY_ICON = preload("res://assets/svg/luxury/play_thin.svg")
const PAUSE_ICON = preload("res://assets/svg/luxury/pause_thin.svg")

const COLLAPSED_HALF_W := 42.0
const COLLAPSED_H := 28.0
const EXPANDED_HALF_W := 148.0
const EXPANDED_H := 72.0

var _top_offset: float = 8.0
var _tween: Tween
var _morph_tween: Tween
var _shown: bool = false
var _expanded: bool = false

func _ready() -> void:
	pill.visible = false
	_apply_theme()
	_position_for_cutout()
	if get_viewport():
		get_viewport().size_changed.connect(_position_for_cutout)
	if Globals and Globals.has_signal("display_settings_changed"):
		Globals.display_settings_changed.connect(_position_for_cutout)
	if Globals and Globals.has_signal("theme_changed"):
		Globals.theme_changed.connect(_apply_theme)

func _apply_theme() -> void:
	if pill == null:
		return
	var p := AppTheme.get_palette()
	var radius: float = 24.0 if _expanded else 14.0
	AppTheme.apply_glassmorphic(pill, radius, 16.0 if _expanded else 10.0, 10.0 if _expanded else 3.0)
	if compact_button:
		compact_button.add_theme_color_override("font_color", p["fg"])
		compact_button.add_theme_color_override("font_hover_color", p["accent"])
	if info_button:
		info_button.add_theme_font_override("font", AppTheme.get_editorial_font())
		info_button.add_theme_color_override("font_color", p["fg"])
		info_button.add_theme_color_override("font_hover_color", p["accent"])
	if play_pause_button:
		play_pause_button.custom_minimum_size = Vector2(36, 36)
		play_pause_button.expand_icon = true
		play_pause_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		AppTheme.style_primary_button(play_pause_button, 18)
	if close_button:
		AppTheme.style_ghost_icon_button(close_button, false)

func _position_for_cutout() -> void:
	if not is_inside_tree() or not pill:
		return
	_top_offset = 8.0
	var window_size: Vector2i = DisplayServer.window_get_size()
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	if window_size.y > 0 and viewport_size.y > 0.0:
		var scale_y: float = float(window_size.y) / viewport_size.y
		var cutouts: Array[Rect2] = DisplayServer.get_display_cutouts()
		var best_cutout_top: float = -1.0
		for rect in cutouts:
			if rect.position.y < float(window_size.y) * 0.15 and rect.size.y > 0.0:
				var logical_top: float = rect.position.y / scale_y
				if best_cutout_top < 0.0 or logical_top < best_cutout_top:
					best_cutout_top = logical_top
		if best_cutout_top >= 0.0:
			_top_offset = maxf(4.0, best_cutout_top)
		else:
			var safe_area: Rect2i = DisplayServer.get_display_safe_area()
			if safe_area.position.y > 0:
				_top_offset = maxf(6.0, float(safe_area.position.y) / scale_y * 0.35)
	_apply_geometry_immediate()

func _apply_geometry_immediate() -> void:
	var hw: float = EXPANDED_HALF_W if _expanded else COLLAPSED_HALF_W
	var h: float = EXPANDED_H if _expanded else COLLAPSED_H
	pill.offset_left = -hw
	pill.offset_right = hw
	pill.offset_top = _top_offset
	pill.offset_bottom = _top_offset + h

func _set_expanded(expand: bool) -> void:
	if _expanded == expand:
		return
	_expanded = expand
	if _morph_tween:
		_morph_tween.kill()

	var hw: float = EXPANDED_HALF_W if _expanded else COLLAPSED_HALF_W
	var h: float = EXPANDED_H if _expanded else COLLAPSED_H
	_apply_theme()

	compact_button.visible = not _expanded
	expanded_box.visible = _expanded
	if _expanded:
		expanded_box.modulate.a = 0.0

	_morph_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_morph_tween.tween_property(pill, "offset_left", -hw, 0.24)
	_morph_tween.tween_property(pill, "offset_right", hw, 0.24)
	_morph_tween.tween_property(pill, "offset_bottom", _top_offset + h, 0.24)
	if _expanded:
		_morph_tween.tween_property(expanded_box, "modulate:a", 1.0, 0.20)

func _process(_delta: float) -> void:
	_refresh_state()

func _is_on_read_scene() -> bool:
	var cur := get_tree().current_scene
	if cur == null:
		return false
	return cur.scene_file_path.ends_with("/read.tscn") or cur.name == "Read"

func _refresh_state() -> void:
	var model: BaseTTSModel = Globals.tts_model if Globals else null
	var read_aloud: bool = Globals.is_read_aloud_enabled() if Globals else true
	var should_show: bool = read_aloud and (model != null) and model.has_active_session() and not _is_on_read_scene()

	if should_show:
		var novel_title: String = model.active_novel_key
		var nd: NovelData = Globals.get_novel_data_any(model.active_novel_key)
		if nd and not nd.name.is_empty():
			novel_title = nd.name
		compact_button.text = "Ch. %d" % model.selected_chapter
		var state_txt: String = "Listening" if model.is_playing else "Paused"
		info_button.text = "%s\nCh. %d · %s" % [novel_title, model.selected_chapter, state_txt]
		play_pause_button.icon = PAUSE_ICON if model.is_playing else PLAY_ICON

	if should_show != _shown:
		_shown = should_show
		if not _shown and _expanded:
			_expanded = false
			compact_button.visible = true
			expanded_box.visible = false
			_apply_geometry_immediate()
		_animate_visibility(_shown)

func _animate_visibility(show_pill: bool) -> void:
	if _tween:
		_tween.kill()
	pill.pivot_offset = pill.size * 0.5
	_tween = create_tween().set_parallel(true)
	if show_pill:
		pill.visible = true
		pill.modulate.a = 0.0
		pill.scale = Vector2(0.88, 0.88)
		_tween.tween_property(pill, "modulate:a", 1.0, 0.20)
		_tween.tween_property(pill, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		_tween.tween_property(pill, "modulate:a", 0.0, 0.15)
		_tween.tween_property(pill, "scale", Vector2(0.90, 0.90), 0.15)
		_tween.chain().tween_callback(func(): pill.visible = false)

func _on_compact_pressed() -> void:
	_set_expanded(true)

func _on_title_button_pressed() -> void:
	_set_expanded(false)
	if Globals:
		Globals.open_active_reading_session()

func _on_play_pause_pressed() -> void:
	var model: BaseTTSModel = Globals.tts_model if Globals else null
	if model:
		model._on_pause_pressed()

func _on_close_pressed() -> void:
	if _expanded:
		_set_expanded(false)
	else:
		var model: BaseTTSModel = Globals.tts_model if Globals else null
		if model:
			model.stop()
